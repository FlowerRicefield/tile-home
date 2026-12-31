// What QML cannot do by itself: run the helpers, keep the line to shell.py, read and write files, pads, sounds,
// and see every key and click before the page does. The interface itself is in the .qml files beside this one.
#include <QtCore>
#include <QtGui>
#include <QtQml>
#include <QtQuick>
#include <QtOpenGL/QOpenGLFramebufferObject>
#include <SDL3/SDL.h>
#undef signals                        // a name in GLib
#include <librsvg/rsvg.h>
#define signals Q_SIGNALS
#include <csignal>
#include <unistd.h>

// ------------------------------------------------------------ pictures

static QHash<QString, QImage> kept;            // icons; thumbnails are not kept, there can be thousands
static QMutex keptLock;

static QImage readPicture(const QString &path, int most = 0)
{
    if (path.endsWith(".svg", Qt::CaseInsensitive)) {
        // With librsvg: the reader of Qt knows no masks and filters, which leaves black boxes in some icons.
        RsvgHandle *h = rsvg_handle_new_from_file(path.toUtf8().constData(), nullptr);
        if (!h)
            return {};
        double w = 0, t = 0;
        if (!rsvg_handle_get_intrinsic_size_in_pixels(h, &w, &t) || w <= 0 || t <= 0) {
            gboolean a, b, box;
            RsvgLength x, y;
            RsvgRectangle v{0, 0, 1, 1};
            rsvg_handle_get_intrinsic_dimensions(h, &a, &x, &b, &y, &box, &v);
            w = box ? v.width : 1;
            t = box ? v.height : 1;
        }
        const double k = 256.0 / qMax(w, t);
        QImage im(qMax(1, qRound(w * k)), qMax(1, qRound(t * k)), QImage::Format_ARGB32_Premultiplied);
        im.fill(Qt::transparent);
        cairo_surface_t *s = cairo_image_surface_create_for_data(im.bits(), CAIRO_FORMAT_ARGB32, im.width(), im.height(), im.bytesPerLine());
        cairo_t *cr = cairo_create(s);
        const RsvgRectangle all{0, 0, double(im.width()), double(im.height())};
        const bool ok = rsvg_handle_render_document(h, cr, &all, nullptr);
        cairo_destroy(cr);
        cairo_surface_flush(s);
        cairo_surface_destroy(s);
        g_object_unref(h);
        return ok ? im : QImage();
    }
    QImageReader r(path);
    r.setDecideFormatFromContent(true);          // extensions lie sometimes
    QImage im = r.read();
    if (most && !im.isNull() && (im.width() > most || im.height() > most))
        im = im.scaled(most, most, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return im;
}

static QImage icon(const QString &path)
{
    {
        QMutexLocker l(&keptLock);
        if (kept.contains(path))
            return kept.value(path);
    }
    const QImage im = readPicture(path);
    QMutexLocker l(&keptLock);
    kept.insert(path, im);
    return im;
}

class PictureJob : public QQuickImageResponse, public QRunnable
{
public:
    PictureJob(const QString &id) : m_id(id) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? "cannot read " + m_id : QString(); }
    void run() override
    {
        const bool keep = m_id.startsWith("k/");
        const QString path = QUrl::fromPercentEncoding(m_id.mid(2).toUtf8());
        m_image = keep ? icon(path) : readPicture(path);
        emit finished();
    }
    QString m_id;
    QImage m_image;
};

class Pictures : public QQuickAsyncImageProvider
{
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &) override
    {
        auto *j = new PictureJob(id);
        QThreadPool::globalInstance()->start(j);
        return j;
    }
};

class Lines : public QQuickImageProvider        // the line icons of Icons.js: image://line/<colour>/<name>
{
public:
    Lines() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &) override
    {
        const QString color = id.section('/', 0, 0), name = id.section('/', 1);
        const QByteArray svg = QString("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"96\" height=\"96\" viewBox=\"0 0 24 24\" fill=\"none\" "
                                       "stroke=\"#%1\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\">%2</svg>").arg(color, shapes.value(name)).toUtf8();
        QImage im = QImage::fromData(svg, "svg");
        if (size)
            *size = im.size();
        return im;
    }
    QHash<QString, QString> shapes;
};

// ------------------------------------------------------------ the rest

class Host : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool pad READ pad NOTIFY padChanged)
public:
    QQuickWindow *window = nullptr;
    QQmlEngine *engine = nullptr;
    QString backend;
    QFont bold, reg;
    bool sandbox = false, active = false, blocked = false;
    int code = 0;

    // --- the surroundings
    Q_INVOKABLE QString env(const QString &n) { return qEnvironmentVariable(n.toUtf8()); }
    Q_INVOKABLE void setEnv(const QString &n, const QString &v) { qputenv(n.toUtf8(), v.toUtf8()); }
    Q_INVOKABLE void print(const QString &s) { fprintf(stdout, "%s\n", s.toUtf8().constData()); fflush(stdout); }
    Q_INVOKABLE void quit(int c = 0) { code = c; QCoreApplication::exit(c); }
    Q_INVOKABLE void restart() { QProcess::startDetached(QCoreApplication::applicationFilePath(), QCoreApplication::arguments().mid(1)); quit(0); }
    Q_INVOKABLE QString self() { return QCoreApplication::applicationFilePath(); }
    Q_INVOKABLE void setTitle(const QString &t) { if (window) window->setTitle(t); }
    Q_INVOKABLE void hand(bool on) { if (window && on != m_hand) { m_hand = on; on ? window->setCursor(Qt::PointingHandCursor) : window->unsetCursor(); } }
    Q_INVOKABLE double width(bool strong, const QString &s, int size)
    {
        QFont f = strong ? bold : reg;
        f.setPixelSize(size);
        return QFontMetricsF(f).horizontalAdvance(s);
    }
    Q_INVOKABLE void after(double seconds, const QJSValue &f)
    {
        QTimer::singleShot(qMax(0, int(seconds * 1000)), Qt::PreciseTimer, this, [this, f]() { call(f); });
    }

    // --- files
    Q_INVOKABLE bool exists(const QString &p) { return QFileInfo::exists(p); }
    Q_INVOKABLE QString read(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); }
    Q_INVOKABLE bool write(const QString &p, const QString &s)
    {
        // Beside the old one, which then is replaced in one go: there is a whole file at any time.
        QSaveFile f(p);
        return f.open(QIODevice::WriteOnly) && f.write(s.toUtf8()) >= 0 && f.commit();
    }
    Q_INVOKABLE bool copy(const QString &a, const QString &b)
    {
        QFile f(a);
        QSaveFile g(b);
        return f.open(QIODevice::ReadOnly) && g.open(QIODevice::WriteOnly) && g.write(f.readAll()) >= 0 && g.commit();
    }
    Q_INVOKABLE bool remove(const QString &p) { return QFile::remove(p); }
    Q_INVOKABLE void folder(const QString &p) { QDir().mkpath(p); }
    Q_INVOKABLE QString beginning(const QString &p)        // of a file, if it is text at all
    {
        QFile f(p);
        if (!f.open(QIODevice::ReadOnly))
            return {};
        QByteArray b = f.read(6000);
        if (b.isEmpty() || b.contains('\0'))
            return {};
        for (int cut = 0; cut < 4; ++cut) {                // a character may be cut in two at the end
            QStringDecoder d(QStringDecoder::Utf8);
            const QString t = d(b.first(b.size() - cut));
            if (!d.hasError() && !t.contains(QChar(0xfffd)) && t.toUtf8().size() == b.size() - cut)
                return t;
        }
        return {};
    }

    // --- pictures
    Q_INVOKABLE QColor taste(const QString &path)          // the average, where strong colours count for more
    {
        const QImage s = icon(path).convertToFormat(QImage::Format_RGBA8888);
        if (s.isNull())
            return {};
        double sum[3] = {}, w = 0;
        for (int y = 0; y < 16; ++y)
            for (int x = 0; x < 16; ++x) {
                const double u = qBound(0.0, (x + 0.5) * s.width() / 16 - 0.5, s.width() - 1.0), v = qBound(0.0, (y + 0.5) * s.height() / 16 - 0.5, s.height() - 1.0);
                const int x0 = int(u), y0 = int(v), x1 = qMin(x0 + 1, s.width() - 1), y1 = qMin(y0 + 1, s.height() - 1);
                double c[4];
                for (int i = 0; i < 4; ++i) {
                    auto at = [&](int px, int py) { return s.constScanLine(py)[px * 4 + i] / 255.0; };
                    const double a = at(x0, y0) + (at(x1, y0) - at(x0, y0)) * (u - x0), b = at(x0, y1) + (at(x1, y1) - at(x0, y1)) * (u - x0);
                    c[i] = a + (b - a) * (v - y0);
                }
                const double hi = qMax(c[0], qMax(c[1], c[2])), lo = qMin(c[0], qMin(c[1], c[2]));
                const double k = c[3] * (0.05 + (hi > 0 ? (hi - lo) / hi : 0));
                for (int i = 0; i < 3; ++i)
                    sum[i] += c[i] * k;
                w += k;
            }
        return w > 0 ? QColor::fromRgbF(sum[0] / w, sum[1] / w, sum[2] / w) : QColor(Qt::white);
    }
    Q_INVOKABLE bool readable(const QString &p) { return !p.isEmpty() && QFileInfo(p).size() > 0 && (p.endsWith(".svg") || [&] { QImageReader r(p); r.setDecideFormatFromContent(true); return r.canRead(); }()); }

    // --- helpers: every call is a process of its own that answers with one JSON object
    Q_INVOKABLE void api(const QStringList &args, const QJSValue &cb)
    {
        run("/usr/bin/python3", QStringList(backend) + args, cb);
    }
    Q_INVOKABLE void run(const QString &program, const QStringList &args, const QJSValue &cb)
    {
        auto *p = new QProcess(this);
        p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
        p->setStandardInputFile(QProcess::nullDevice());
        auto end = [this, p, cb]() {
            const QString o = QString::fromUtf8(p->readAllStandardOutput());
            p->disconnect(this);
            p->deleteLater();
            if (!m_closing)
                call(cb, {o});
        };
        connect(p, &QProcess::finished, this, end);
        connect(p, &QProcess::errorOccurred, this, [end](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) end(); });
        p->start(program, args);
    }

    // --- shell.py
    Q_INVOKABLE void startShell()
    {
        m_shell = new QProcess(this);
        m_shell->setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(m_shell, &QProcess::readyReadStandardOutput, this, [this]() { while (m_shell && m_shell->canReadLine()) emit shellLine(QString::fromUtf8(m_shell->readLine())); });
        connect(m_shell, &QProcess::finished, this, [this]() {
            m_shell->deleteLater();
            m_shell = nullptr;
            if (!m_closing)
                emit shellEnded();
        });
        m_shell->start("/usr/bin/python3", {QFileInfo(backend).path() + "/shell.py"});
    }
    Q_INVOKABLE void cmd(const QString &c) { if (m_shell) m_shell->write(c.toUtf8() + '\n'); }
    Q_INVOKABLE void killShell() { if (m_shell) m_shell->kill(); }
    void close()
    {
        m_closing = true;
        if (m_shell) {
            m_shell->write("quit\n");
            m_shell->closeWriteChannel();
            m_shell->waitForFinished(8000);
        }
        for (QProcess *p : findChildren<QProcess *>())
            if (p != m_shell && p->state() != QProcess::NotRunning)
                p->waitForFinished(3000);
        if (m_audio)
            SDL_DestroyAudioStream(m_audio);
        SDL_Quit();
    }

    // --- what lies under the pointer: the uppermost item that says it takes the mouse
    Q_INVOKABLE QQuickItem *under(QQuickItem *root, double x, double y) { return find(root, root->mapToScene({x, y}), 0); }
    Q_INVOKABLE QQuickItem *under(QQuickItem *root, double x, double y, int what) { return find(root, root->mapToScene({x, y}), what); }

    // --- sounds
    Q_INVOKABLE void sound(const QString &n)
    {
        if (!m_audio) {
            const SDL_AudioSpec spec = {SDL_AUDIO_S16LE, 1, 44100};
            SDL_SetHint(SDL_HINT_AUDIO_DEVICE_STREAM_NAME, "Tile Home");
            if (m_mute || !SDL_InitSubSystem(SDL_INIT_AUDIO) || !(m_audio = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, nullptr, nullptr))) {
                m_mute = true;                             // no sound device: do not try again for every key
                return;
            }
        }
        static const QHash<QString, std::array<double, 3>> all = {{"move", {1250, 0.035, 0.10}}, {"ok", {880, 0.11, 0.18}}, {"back", {520, 0.09, 0.16}},
                                                                 {"done", {1046, 0.16, 0.13}}, {"note", {660, 0.2, 0.15}}, {"error", {262, 0.24, 0.2}}};
        const auto s = all.value(n);
        QList<qint16> d(int(44100 * s[1]));
        for (int i = 0; i < d.size(); ++i) {
            const double t = i / 44100.0;
            d[i] = qint16(std::sin(2 * M_PI * s[0] * t) * std::exp(-t / s[1] * 5) * qMin(1.0, i / 60.0) * s[2] * 32767);
        }
        SDL_ClearAudioStream(m_audio);
        SDL_PutAudioStreamData(m_audio, d.constData(), d.size() * 2);
        SDL_ResumeAudioStreamDevice(m_audio);
        m_rest.start(1500, this);
    }

    // --- pads. Virtual mice (e.g. Sunshine's) can show up as joysticks that are no gamepads; those are left out.
    bool pad() const { return !m_pads.isEmpty(); }
    Q_INVOKABLE void blockPads(bool on) { blocked = on; }
    void startPads()
    {
        const QString test = qEnvironmentVariable("TILE_HOME_PAD") + ".ui";
        if (sandbox && !QFileInfo::exists(test))
            return;
        if (sandbox)
            SDL_SetHint(SDL_HINT_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT, "0x1234/0x5678");       // never a real one
        SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
        SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");
        if (!SDL_InitSubSystem(SDL_INIT_GAMEPAD))
            return;
        if (sandbox)
            testPad(test);
        m_tick.start(100, Qt::PreciseTimer, this);
    }
    void testPad(const QString &fifo)
    {
        // A pad that exists only in this process, moved with lines like "b 0 1" (button) and "a 0 -32768" (axis): tests/pad.sh
        SDL_VirtualJoystickDesc d;
        SDL_INIT_INTERFACE(&d);
        d.type = SDL_JOYSTICK_TYPE_GAMEPAD;
        d.vendor_id = 0x1234;
        d.product_id = 0x5678;
        d.naxes = SDL_GAMEPAD_AXIS_COUNT;
        d.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
        d.name = "Test pad";
        SDL_Joystick *j = SDL_OpenJoystick(SDL_AttachVirtualJoystick(&d));
        auto *f = new QFile(fifo, this);
        if (!j || !f->open(QIODevice::ReadWrite | QIODevice::Unbuffered))
            return;
        connect(new QSocketNotifier(f->handle(), QSocketNotifier::Read, this), &QSocketNotifier::activated, this, [=]() {
            char b[4096];
            const auto n = ::read(f->handle(), b, sizeof b);
            for (const QByteArray &l : QByteArray(b, qMax<qint64>(0, n)).split('\n')) {
                const auto w = l.split(' ');
                if (w.size() == 3 && w[0] == "b")
                    SDL_SetJoystickVirtualButton(j, w[1].toInt(), w[2].toInt());
                else if (w.size() == 3)
                    SDL_SetJoystickVirtualAxis(j, w[1].toInt(), w[2].toInt());
            }
        });
    }

signals:
    void shellLine(const QString &line);
    void shellEnded();
    void padChanged();
    void padButton(int button);
    void padMove(int x, int y, bool dpad);

protected:
    void timerEvent(QTimerEvent *e) override
    {
        if (e->timerId() == m_rest.timerId()) {
            m_rest.stop();
            if (m_audio)
                SDL_PauseAudioStreamDevice(m_audio);       // or the sound card never sleeps
            return;
        }
        SDL_Event ev;
        while (SDL_PollEvent(&ev)) {
            if (ev.type == SDL_EVENT_GAMEPAD_ADDED) {
                if (SDL_Gamepad *g = SDL_OpenGamepad(ev.gdevice.which))
                    m_pads.insert(ev.gdevice.which, g);
                emit padChanged();
            } else if (ev.type == SDL_EVENT_GAMEPAD_REMOVED) {
                SDL_CloseGamepad(m_pads.take(ev.gdevice.which));
                emit padChanged();
            } else if (ev.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN && counts(ev.gbutton.which)) {
                emit padButton(ev.gbutton.button);
            }
        }
        int x = 0, y = 0;
        bool dpad = false;
        if (active)
            for (auto it = m_pads.begin(); it != m_pads.end(); ++it) {
                if (!counts(it.key()))
                    continue;
                const double a = SDL_GetGamepadAxis(*it, SDL_GAMEPAD_AXIS_LEFTX) / 32767.0, b = SDL_GetGamepadAxis(*it, SDL_GAMEPAD_AXIS_LEFTY) / 32767.0;
                if (qAbs(a) > 0.55 && qAbs(a) >= qAbs(b)) { x = a > 0 ? 1 : -1; y = 0; }
                else if (qAbs(b) > 0.55) { x = 0; y = b > 0 ? 1 : -1; }
                const int u = x, v = y;
                if (SDL_GetGamepadButton(*it, SDL_GAMEPAD_BUTTON_DPAD_LEFT)) { x = -1; y = 0; }
                if (SDL_GetGamepadButton(*it, SDL_GAMEPAD_BUTTON_DPAD_RIGHT)) { x = 1; y = 0; }
                if (SDL_GetGamepadButton(*it, SDL_GAMEPAD_BUTTON_DPAD_UP)) { x = 0; y = -1; }
                if (SDL_GetGamepadButton(*it, SDL_GAMEPAD_BUTTON_DPAD_DOWN)) { x = 0; y = 1; }
                dpad = dpad || x != u || y != v;
            }
        if (x != m_x || y != m_y) {
            m_x = x;
            m_y = y;
            emit padMove(x, y, dpad);
        }
        const int want = m_pads.isEmpty() ? 500 : active ? 7 : 30;
        if (want != m_pace)
            m_tick.start(m_pace = want, Qt::PreciseTimer, this);
    }

    // Every key and click passes here first. root.input() says whether it was used up.
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (o != window)
            return false;
        QVariantMap m;
        switch (e->type()) {
        case QEvent::MouseButtonPress:
        case QEvent::MouseButtonDblClick:
        case QEvent::MouseButtonRelease:
        case QEvent::MouseMove: {
            auto *q = static_cast<QMouseEvent *>(e);
            m = {{"t", e->type() == QEvent::MouseMove ? "move" : e->type() == QEvent::MouseButtonRelease ? "up" : "down"}, {"x", q->position().x()}, {"y", q->position().y()},
                 {"button", int(q->button())}, {"buttons", int(q->buttons())}, {"ctrl", bool(q->modifiers() & Qt::ControlModifier)}, {"shift", bool(q->modifiers() & Qt::ShiftModifier)}};
            break;
        }
        case QEvent::Wheel: {
            auto *q = static_cast<QWheelEvent *>(e);
            const bool finger = !q->pixelDelta().isNull() && q->phase() != Qt::NoScrollPhase;
            m = {{"t", "wheel"}, {"x", q->position().x()}, {"y", q->position().y()}, {"dx", -q->angleDelta().x() / 120.0}, {"dy", -q->angleDelta().y() / 120.0}, {"finger", finger},
                 {"px", -q->pixelDelta().x()}, {"py", -q->pixelDelta().y()}, {"mods", int(q->modifiers() & (Qt::ControlModifier | Qt::ShiftModifier | Qt::AltModifier))}};
            break;
        }
        case QEvent::KeyPress: {
            auto *q = static_cast<QKeyEvent *>(e);
            m = {{"t", "key"}, {"key", q->key()}, {"echo", q->isAutoRepeat()}, {"ctrl", bool(q->modifiers() & Qt::ControlModifier)}, {"shift", bool(q->modifiers() & Qt::ShiftModifier)},
                 {"mods", int(q->modifiers() & (Qt::ControlModifier | Qt::ShiftModifier | Qt::AltModifier | Qt::MetaModifier))}};
            break;
        }
        case QEvent::FocusIn: active = true; m = {{"t", "in"}}; break;
        case QEvent::FocusOut: active = false; m = {{"t", "out"}}; break;
        case QEvent::Close: quit(0); return true;
        default: return false;
        }
        QVariant used;
        QMetaObject::invokeMethod(window, "input", Q_RETURN_ARG(QVariant, used), Q_ARG(QVariant, m));
        return used.toBool();
    }

private:
    void call(const QJSValue &f, const QJSValueList &a = {})
    {
        if (!f.isCallable())
            return;
        const QJSValue r = f.call(a);
        if (r.isError())
            fprintf(stderr, "SCRIPT ERROR: %s\n%s\n", qPrintable(r.toString()), qPrintable(r.property("stack").toString()));
    }
    bool counts(SDL_JoystickID id)
    {
        if (blocked || !m_pads.contains(id))
            return false;
        // Steam mirrors every pad as a virtual one; listening to both would act twice.
        auto mirror = [this](SDL_JoystickID i) { return SDL_GetGamepadVendor(m_pads[i]) == 0x28de && SDL_GetGamepadProduct(m_pads[i]) == 0x11ff; };
        if (mirror(id))
            for (auto it = m_pads.keyBegin(); it != m_pads.keyEnd(); ++it)
                if (*it != id && !mirror(*it))
                    return false;
        return true;
    }
    static QQuickItem *find(QQuickItem *i, const QPointF &p, int what)
    {
        if (!i->isVisible())
            return nullptr;
        const QPointF q = i->mapFromScene(p);
        const bool in = q.x() >= 0 && q.y() >= 0 && q.x() < i->width() && q.y() < i->height();
        if (i->clip() && !in)
            return nullptr;
        QList<QQuickItem *> c = i->childItems();
        std::stable_sort(c.begin(), c.end(), [](QQuickItem *a, QQuickItem *b) { return a->z() < b->z(); });
        for (auto it = c.crbegin(); it != c.crend(); ++it)
            if (QQuickItem *r = find(*it, p, what))
                return r;
        // objectName: "thing" (takes the mouse if `mouse` is set), "veil", "field", or "glide" (only for the wheel)
        const QString n = i->objectName();
        if (n.isEmpty() || !in)
            return nullptr;
        if (what == 1)
            return n == "glide" || n == "veil" ? i : nullptr;
        return n == "veil" || n == "field" || (n == "thing" && i->property("mouse").toBool()) ? i : nullptr;
    }

    QProcess *m_shell = nullptr;
    QHash<SDL_JoystickID, SDL_Gamepad *> m_pads;
    SDL_AudioStream *m_audio = nullptr;
    QBasicTimer m_tick, m_rest;
    int m_x = 0, m_y = 0, m_pace = 100;
    bool m_hand = false, m_mute = false, m_closing = false;
};

static int wake[2];

// Draws one 3D file into a picture and says "ok". A program run of its own: big files take a while, and broken ones may end it.
static int drawModel(QGuiApplication &app, const QString &dir, QString from, const QString &to)
{
    const QString tri = from.endsWith(".tri") ? from : QString();
    if (!tri.isEmpty()) {
        // Plain triangles from previews.py: all points, then all normals, as floats. A glTF around them can be read like the others.
        QFile f(tri);
        if (!f.open(QIODevice::ReadOnly))
            return 1;
        const qint64 half = f.size() / 2, n = half / 12;
        QByteArray d = f.read(half);
        const float *p = reinterpret_cast<const float *>(d.constData());
        float lo[3] = {1e30f, 1e30f, 1e30f}, hi[3] = {-1e30f, -1e30f, -1e30f};
        for (qint64 i = 0; i < n * 3; ++i) {
            lo[i % 3] = qMin(lo[i % 3], p[i]);
            hi[i % 3] = qMax(hi[i % 3], p[i]);
        }
        from = tri + ".gltf";
        QFile g(from);
        if (!g.open(QIODevice::WriteOnly))
            return 1;
        g.write(QString(R"({"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],
"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1},"material":0}]}],
"materials":[{"doubleSided":true,"pbrMetallicRoughness":{"baseColorFactor":[0.342,0.420,0.571,1],"metallicFactor":0,"roughnessFactor":0.7}}],
"buffers":[{"uri":"%1","byteLength":%2}],"bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":%3},{"buffer":0,"byteOffset":%3,"byteLength":%3}],
"accessors":[{"bufferView":0,"componentType":5126,"count":%4,"type":"VEC3","min":[%5,%6,%7],"max":[%8,%9,%10]},{"bufferView":1,"componentType":5126,"count":%4,"type":"VEC3"}]})")
                    .arg(QFileInfo(tri).fileName()).arg(half * 2).arg(half).arg(n).arg(lo[0]).arg(lo[1]).arg(lo[2]).arg(hi[0]).arg(hi[1]).arg(hi[2]).toUtf8());
    }
    // Without a window on the screen: Qt Quick draws into a buffer of ours.
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
    int code = 1;
    QOpenGLContext gl;
    QOffscreenSurface off;
    gl.create();
    off.setFormat(gl.format());
    off.create();
    QQmlEngine engine;
    QQmlComponent part(&engine, QUrl::fromLocalFile(dir + "/Model.qml"));
    std::unique_ptr<QObject> made(part.create());
    auto *r = qobject_cast<QQuickItem *>(made.get());
    if (!r)
        fprintf(stderr, "%s\n", qPrintable(part.errorString()));
    else if (gl.makeCurrent(&off)) {
        QQuickRenderControl control;
        QQuickWindow v(&control);
        v.setGraphicsDevice(QQuickGraphicsDevice::fromOpenGLContext(&gl));
        v.setGeometry(0, 0, 480, 360);
        v.contentItem()->setSize({480, 360});
        r->setParentItem(v.contentItem());
        QOpenGLFramebufferObject fbo(480, 360, QOpenGLFramebufferObject::CombinedDepthStencil);
        if (control.initialize()) {
            v.setRenderTarget(QQuickRenderTarget::fromOpenGLTexture(fbo.texture(), {480, 360}));
            auto draw = [&]() { control.polishItems(); control.beginFrame(); control.sync(); control.render(); control.endFrame(); app.processEvents(); };
            draw();
            r->setProperty("source", QUrl::fromLocalFile(from));
            for (int i = 0; i < 500 && !r->property("ready").toBool() && !r->property("bad").toBool(); ++i) {
                draw();
                QThread::msleep(10);
            }
            draw();
            QVariant aimed;
            if (r->property("ready").toBool())
                QMetaObject::invokeMethod(r, "aim", Q_RETURN_ARG(QVariant, aimed));
            else
                fprintf(stderr, "%s\n", qPrintable(r->property("why").toString()));
            for (int i = 0; i < 3; ++i)
                draw();
            gl.makeCurrent(&off);
            if (aimed.toBool() && fbo.toImage().convertToFormat(QImage::Format_RGB888).save(to, "JPG", 90))
                code = 0;
        }
    }
    if (!tri.isEmpty()) {
        QFile::remove(tri);
        QFile::remove(from);
    }
    if (!code)
        printf("ok\n");
    fflush(stdout);
    _exit(code);
}

int main(int argc, char **argv)
{
    const bool had = qEnvironmentVariableIsSet("QT_WAYLAND_RECONNECT");
    qputenv("QT_WAYLAND_RECONNECT", "1");               // the window stays if KWin starts again
    const bool loop = qEnvironmentVariableIsSet("QSG_RENDER_LOOP");
    if (!loop)
        qputenv("QSG_RENDER_LOOP", "basic");            // the threaded one draws two pictures ahead: a card then trails its window
    QGuiApplication::setDesktopFileName("Tile Home");   // by this name shell.js and the effect know the window
    QQuickWindow::setDefaultAlphaBuffer(false);
    QGuiApplication app(argc, argv);
    if (!had)
        qunsetenv("QT_WAYLAND_RECONNECT");              // not for the apps opened from here
    QCoreApplication::setApplicationName("tile-home");
    SDL_SetAppMetadata("Tile Home", nullptr, "tile-home");

    QString dir = qEnvironmentVariable("TILE_HOME_QML");
    if (dir.isEmpty())
        dir = QFileInfo(QCoreApplication::applicationDirPath() + "/qml/Main.qml").exists() ? QCoreApplication::applicationDirPath() + "/qml" : QCoreApplication::applicationDirPath() + "/../qt";
    dir = QDir(dir).canonicalPath();
    if (argc == 4 && !strcmp(argv[1], "--model"))
        return drawModel(app, dir, QString::fromLocal8Bit(argv[2]), QString::fromLocal8Bit(argv[3]));
    Host host;
    host.backend = qEnvironmentVariable("TILE_HOME_BACKEND");
    if (host.backend.isEmpty())
        host.backend = QDir::cleanPath(dir + "/../backend/th.py");
    host.sandbox = !qEnvironmentVariable("TILE_HOME_FILES").isEmpty();
    auto font = [&](const char *n) {
        const int id = QFontDatabase::addApplicationFont(QDir::cleanPath(dir + "/../fonts/LINESeedJP-") + n + ".ttf");
        const QString family = QFontDatabase::applicationFontFamilies(id).value(0);
        QFont f(family);
        f.setStyleName(n);
        f.setWeight(qstrcmp(n, "Bold") ? QFont::Normal : QFont::Bold);
        f.setHintingPreference(QFont::PreferNoHinting);
        return f;
    };
    host.bold = font("Bold");
    host.reg = font("Regular");

    // An end asked for with a signal is an orderly one: KDE gets its keys back.
    if (pipe(wake) == 0) {
        auto *n = new QSocketNotifier(wake[0], QSocketNotifier::Read, &app);
        QObject::connect(n, &QSocketNotifier::activated, &app, []() { QCoreApplication::exit(0); });
        for (int s : {SIGTERM, SIGINT, SIGHUP})
            signal(s, [](int) { [[maybe_unused]] auto r = write(wake[1], "x", 1); });
    }

    int code;
    {
        QQmlEngine engine;
        host.engine = &engine;
        auto *lines = new Lines;
        QFile f(QDir::cleanPath(dir + "/../icons.gd"));
        if (f.open(QIODevice::ReadOnly)) {
            static const QRegularExpression one("^\\t\"(\\w+)\": '(.*)',$", QRegularExpression::MultilineOption);
            for (const auto &m : one.globalMatch(QString::fromUtf8(f.readAll())))
                lines->shapes.insert(m.captured(1), m.captured(2));
        }
        engine.addImageProvider("line", lines);
        engine.addImageProvider("pic", new Pictures);
        engine.rootContext()->setContextProperty("Host", &host);
        engine.rootContext()->setContextProperty("boldFont", host.bold);
        engine.rootContext()->setContextProperty("regFont", host.reg);
        engine.rootContext()->setContextProperty("lookTable", QString::fromUtf8([&] { QFile l(QDir::cleanPath(dir + "/../look/look.json")); return l.open(QIODevice::ReadOnly) ? l.readAll() : QByteArray("{}"); }()));
        engine.rootContext()->setContextProperty("english", QString::fromUtf8([&] { QFile l(QDir::cleanPath(dir + "/../lang/en.json")); return l.open(QIODevice::ReadOnly) ? l.readAll() : QByteArray("{}"); }()));
        QQmlComponent c(&engine, QUrl::fromLocalFile(dir + "/Main.qml"));
        std::unique_ptr<QObject> root(c.create());
        host.window = qobject_cast<QQuickWindow *>(root.get());
        if (!host.window) {
            fprintf(stderr, "%s\n", qPrintable(c.errorString()));
            return 1;
        }
        host.window->installEventFilter(&host);
        host.window->showFullScreen();
        if (!loop)
            qunsetenv("QSG_RENDER_LOOP");
        host.startPads();
        QMetaObject::invokeMethod(host.window, "begin");
        code = app.exec();
        host.close();
    }
    return code;
}

#include "host.moc"
