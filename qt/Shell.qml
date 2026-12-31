import QtQuick

// The same as main.gd: input, focus, the pages and what they share. The parts (home, stage, ...) reach back through `m`.
Item {
    id: m
    readonly property real margin: 120
    readonly property var tabs: [["すべて", []], ["ゲーム", ["Game"]], ["インターネット", ["Network"]], ["音楽・映像・画像", ["AudioVideo", "Audio", "Video", "Graphics"]], ["仕事・文書", ["Office", "Education", "TextEditor"]], ["開発", ["Development"]], ["ツール・設定", ["Utility", "System", "Settings"]]]
    property var col: colors()
    property bool active: false
    property var cfg: ({ dark: false, night: "", night_on: false, sounds: true, swap: false, rumble: 60, superkey: true, blur: 40, theme: "standard", accent: "blue", lang: "", phone: "", phones: 0, pins: [] })
    property string cfgPath
    property bool firstRun: false
    property bool polling: false
    property var chosenFrom: ({ id: "", at: -100000 })     // the app that Alt+Tab, as it seemed, went to a page from
    property var arrived: null              // {files, from}: dropped by an app that is just making room
    property var apps: []
    property var byId: ({})
    property string user
    property var stat: ({})
    property string page: "home"
    property Item overlay: null
    property var overlayBack: null
    property var lastFocus: ({})
    property var focusItem: null
    property int tab: 0
    property var tabItems: []
    property bool ctrl: false               // Ctrl was held for the current press
    property bool ctrlNext: false
    property var recent: []                 // window ids, last used first
    property var bigs: ({})                 // windows covering the whole screen
    property string opened                  // "files" or "photos" once visited: listed in Alt+Tab until left with "back"
    property string lastPage                // the same, while it was used after any app
    property real allAt: -10000             // Super pressed twice
    property real clickedAt: -10000         // last mouse press on Tile Home itself
    property bool shift: false              // the last press was with Shift
    property bool banding: false            // files are being chosen with a rectangle
    readonly property bool ownSession: Host.env("TILE_HOME_SESSION") !== ""      // chosen on the login screen
    property string browser                 // desktop file of the default browser
    property bool quiet: true
    property string padSide                 // "<" or ">": the hand that should feel the current move
    property bool byPointer: false          // the focus is moving because the mouse passed over something
    property int tasksTab: 0                // 0: apps with a window, 1: apps without one
    property var taskTabs: []
    property var behind: []                 // apps running without a window
    property bool padPush: false            // the move comes from a button (d-pad, LB/RB), not the stick
    property bool cursorOn: false           // the pad is driving the mouse pointer (backend/pad.py)
    property string taskFocus               // window to select when the open-apps page appears
    property string taskBack                // app to return to when Select is pressed again
    readonly property string sandbox: Host.env("TILE_HOME_FILES")
    readonly property bool talk: Host.env("TILE_HOME_LOG") !== ""
    property var thumbQueue: []             // [item, path] waiting for a thumbnail
    property int thumbJobs: 0
    property string cameFrom                // page to return to when a file's app is closed
    property Item toastBox: null
    property var undo: null                 // takes back the last thing, while its message is up
    property var windows: []                // open windows, each with its matching app
    property Item hovered: null
    property Item held: null                // took the last press, and gets everything until the release
    property var pointer: null
    property var settledCbs: []
    readonly property var lib: ({ files: files, photos: photos, clips: clips })
    readonly property alias pages: pagesBox.map
    readonly property alias home: homePart
    readonly property alias stage: stagePart
    readonly property alias link: linkPart
    readonly property alias settings: settingsPart
    readonly property alias forms: formsPart
    readonly property alias files: filesPart
    readonly property alias photos: photosPart
    readonly property alias clips: clipsPart
    readonly property alias halo: halo
    readonly property alias grid: gridScroll.inner
    readonly property alias tasks: tasksScroll.inner
    readonly property alias gridScroll: gridScroll
    readonly property alias tasksScroll: tasksScroll

    onCursorOnChanged: Host.blockPads(cursorOn)
    onWidthChanged: layout()
    onHeightChanged: layout()

    HomePart { id: homePart; m: m }
    StagePart { id: stagePart; m: m }
    LinkPart { id: linkPart; m: m }
    SettingsPart { id: settingsPart; m: m }
    FormsPart { id: formsPart; m: m }
    ClipsPart { id: clipsPart; m: m; root: clipsPage }
    LibraryPart { id: filesPart; m: m; root: filesPage; isPhotos: false }
    LibraryPart { id: photosPart; m: m; root: photosPage; isPhotos: true }
    Component { id: thingC; Thing {} }
    Component { id: fieldC; Field {} }
    Component { id: wordsC; Words {} }
    Component { id: panelC; Rectangle { property bool dead: false; radius: 32; color: m.col.bg } }
    Component { id: veilC; Rectangle { id: v; objectName: "veil"; anchors.fill: parent; z: 5; color: "#99000000"
        property string name; property var cancel: null; property var was: null; property Item label: null; property Item panel: null; property bool dead: false
        function mDown(e) {
            // A click beside it closes it, unless something typed would be lost.
            if (name === "Dialog" && (e.button === 1 || e.button === 2) && m.overlay === v && JSON.stringify(m.typed(v)) === JSON.stringify(was)) m.back();
        } } }

    // ------------------------------------------------------------ small things

    function mix(a, b, k) { a = Qt.color(a); b = Qt.color(b); return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1); }
    function dict(pairs) { const d = {}; for (const [k, v] of pairs) d[k] = v; return d; }
    function look() { return JSON.parse(lookTable); }
    function colors() {
        const t = look(), side = cfg.dark ? "dark" : "light", theme = t.themes[cfg.theme] ?? t.themes.standard, ac = t.accents[cfg.accent] ?? t.accents.blue;
        const c = Object.assign({ high: "#000000", low: "#000000" }, theme[side], { soft: theme.soft, dark: cfg.dark, accent: ac[side][0], on: ac[side][1], danger: ac.warn[cfg.dark ? 1 : 0] });
        // The selection frame breathes between the accent and this one.
        c.accent2 = cfg.accent === "blue" ? (cfg.dark ? "#3ee0d6" : "#35c2e8") : mix(c.accent, cfg.dark ? c.text : "#ffffff", 0.35);
        return c;
    }
    function after(s, f) { Host.after(s, f); }
    function log(s) { if (talk) Host.print(s); }
    function cut(s, w, size, strong) {
        if (Host.width(strong !== false, s, size) <= w) return s;
        while (s.length > 1 && Host.width(strong !== false, s + "…", size) > w) s = s.slice(0, -1);
        return s + "…";
    }
    function api(args, cb) {
        Host.api(args.map(String), out => {
            let d = {};
            try { d = JSON.parse(out); } catch (e) {}
            if (cb) cb(d && typeof d === "object" && !Array.isArray(d) ? d : {});
        });
    }
    function thing(parent, kind, title, icon, props) {
        const p = Object.assign({ m: m, kind: kind, title: title ?? "", icon: icon ?? "" }, props ?? {}), info = p.info;
        delete p.info;
        const o = thingC.createObject(parent, p);
        if (info) o.info = info;            // afterwards: createObject would hand over a copy, and it is compared with ===
        return o;
    }
    function field(parent, x, y, w, h, props) { return fieldC.createObject(parent, Object.assign({ m: m, x: x, y: y, width: w, height: h }, props ?? {})); }
    function words(parent, text, box, size, strong, props) {
        return wordsC.createObject(parent, Object.assign({ text: text, box: box, size: size, strong: !!strong, label: true, color: Qt.binding(() => strong ? m.col.text : m.col.sub) }, props ?? {}));
    }
    function alive(o) { return !!o && o.dead === false; }
    function within(o, box) { for (; o; o = o.parent) if (o === box) return true; return false; }
    function free(o) {
        if (!alive(o)) return;
        if (alive(focusItem) && within(focusItem, o)) release();
        if (hovered && within(hovered, o)) hovered = null;
        if (held && within(held, o)) held = null;
        const kill = x => { for (const c of x.children) kill(c); if (x.dead === false) x.dead = true; };
        kill(o);
        o.visible = false; o.parent = null; o.destroy();
    }
    function clear(box) { for (const c of Array.from(box.children)) if (c.dead === false) free(c); }
    function things(box) { return Array.from(box.children).filter(c => c.objectName === "thing" && c.dead === false); }

    // Movements: step(k) gets 0 to 1 along the curve. kill() stops one where it is.
    property var tweens: []
    readonly property var quad: k => 1 - (1 - k) * (1 - k)
    readonly property var cubic: k => 1 - Math.pow(1 - k, 3)
    readonly property var line: k => k
    function tween(time, ease, step, done, wait) {
        const t = { time, ease, step, done, born: Date.now() + (wait ?? 0) * 1000, dead: false, kill() { t.dead = true; } };
        tweens.push(t); wake();
        return t;
    }
    property bool awake: false              // something moves although nobody is at the page
    function wake() { awake = true; }
    FrameAnimation { running: m.active || m.awake; onTriggered: m.tick(frameTime) }
    function tick(dt) {
        const now = tweens;
        tweens = [];
        const left = [];
        for (const t of now) {
            if (t.dead) continue;
            // By the clock, not by counting pictures: the window of an app moves along at its own pace (effect/).
            const at = (Date.now() - t.born) / 1000;
            if (at < 0) { left.push(t); continue; }
            const k = t.time > 0 ? Math.min(1, at / t.time) : 1;
            t.step(t.ease(k));
            if (k >= 1) { t.dead = true; if (t.done) t.done(); } else left.push(t);
        }
        tweens = left.concat(tweens);
        let moving = tweens.length > 0;
        for (const g of [gridScroll, tasksScroll, settingsPart.scroll, filesPart.scroll, photosPart.scroll, clipsPart.scroll]) if (g) { g.step(dt); moving = moving || g.moving; }
        if (active) halo.step(dt);
        filesPart.process(dt); photosPart.process(dt);
        const cbs = settledCbs;
        settledCbs = [];
        for (const f of cbs) f();
        awake = moving || settledCbs.length > 0;
    }
    function settled(f) { settledCbs.push(f); wake(); }        // on the next frame

    // ------------------------------------------------------------ start

    function begin() {
        const base = (sandbox || Host.env("HOME")) + "/.config/tile-home";
        Host.folder(base);
        cfgPath = base + "/config.json";
        firstRun = !Host.exists(cfgPath) && !Host.exists(cfgPath + ".bak");
        if (!firstRun) loadCfg();
        L.use(cfg.lang);
        Host.setEnv("TILE_HOME_LANG", L.now);       // for the helpers
        col = colors();
        api(["apps"], d => {
            apps = (d.steam ?? []).concat(d.apps ?? []);
            user = d.user ?? "";
            browser = d.browser ?? "";
            byId = dict(apps.map(a => [a.id, a]));
            for (const w of windows) w.app = appFor(w.raw.cls);        // after a crash apps are open already
            if (!cfg.pins.length) home.resetPins();
            home.build();
            buildApps();
            buildTasks();
            files.build(); photos.build(); clips.build();
            stage.build();
            link.start();
            settings.build();
            grab(home.tiles[0]);
            redrawTop();
            const run = Host.env("TILE_HOME_RUN");
            if (byId[run]) launch(byId[run]);
            else if (firstRun) welcome();
        });
        poll();
    }
    Timer { interval: 5000; repeat: true; running: true; onTriggered: {
        if (!link.up) m.poll();
        if (m.active) m.redrawTop();                // the clock
        settings.nightTick();
        link.watch();
        if (m.page === "stage") stage.redrawDock();
    } }

    function poll() {
        if (link.up) link.cmd("status");            // answered by a "status" event
        else if (active && !polling) {              // without shell.py: one that takes long must not pile up
            polling = true;
            api(["status"], d => {
                polling = false;
                if (Object.keys(d).length) { stat = d; setWindows(d.windows ?? []); }
                redrawTop();
            });
        }
    }
    function readCfg(p) {
        try { const d = JSON.parse(Host.read(p)); return d && typeof d === "object" && !Array.isArray(d) ? d : {}; } catch (e) { return {}; }
    }
    function loadCfg() {
        // A damaged file must neither stop us nor be written over with the defaults: it is set aside, and the
        // copy made at the last good start is used.
        let d = readCfg(cfgPath);
        const good = Object.keys(d).length > 0;
        if (!good) {
            if (Host.exists(cfgPath)) Host.copy(cfgPath, cfgPath + ".broken");
            d = readCfg(cfgPath + ".bak");
        }
        const c = Object.assign({}, cfg);
        for (const k in d) if (!(k in c) || (typeof d[k] === typeof c[k] && Array.isArray(d[k]) === Array.isArray(c[k]) && d[k] !== null)) c[k] = d[k];
        c.pins = c.pins.filter(i => typeof i === "string");
        cfg = c;
        if (good) Host.copy(cfgPath, cfgPath + ".bak");
        else if (Object.keys(d).length) save();
    }
    function save() {
        if (!Host.write(cfgPath, JSON.stringify(cfg, null, 2))) toast(L.t("設定を保存できませんでした。空き容量を確かめてください"), "error");
    }

    // ------------------------------------------------------------ focus

    function grab(o) {
        if (!alive(o) || !o.focusable || focusItem === o || !shown(o)) return;
        for (let p = o; p; p = p.parent) if (p.locked === true) return;
        const old = focusItem;
        focusItem = o;
        if (o.objectName === "field") { halo.leave(); o.take(); quiet = false; if (!overlay) redrawHints(); return; }
        if (alive(old) && old.objectName === "field" || win.activeFocusItem !== m) m.forceActiveFocus();
        halo.show(o, quiet);
        onFocus(o);
    }
    function release() { focusItem = null; halo.leave(); m.forceActiveFocus(); }
    function shown(o) { for (; o && o !== m; o = o.parent) if (!o.visible) return false; return !!o; }
    function onFocus(it) {
        if (!quiet) sound("move");
        quiet = false;
        if (overlay) return;
        lastFocus[page] = it;
        switch (it.kind) {
        case "tile": home.lastTile = it; for (const n of home.navs) n.nb.top = it; home.scrollRow(it); break;
        case "nav": home.lastNav = it; for (const t of home.tiles) t.nb.bottom = it; break;
        case "task": ensure(tasksScroll, it); break;
        case "file": lib[page].focused(it); break;
        case "cell": ensure(gridScroll, it); break;
        case "cat": if (settings.cats.indexOf(it) !== settings.cat) settings.showCat(settings.cats.indexOf(it)); break;
        case "row": ensure(settings.scroll, it); break;
        }
        redrawHints();
    }
    function ensure(s, it) {
        const pointed = byPointer;
        settled(() => {
            if (!alive(it) || (pointed && s.wheeling)) return;
            // Where it will be once the list has arrived.
            const y = it.mapToItem(s, 0, 0).y + s.scroll - s.goal;
            if (y < 30) s.send(s.goal + y - 30);
            else if (y + it.height > s.height - 30) s.send(s.goal + y + it.height - s.height + 30);
        });
    }
    function rect(o) { const p = o.mapToItem(m, 0, 0); return { x: p.x, y: p.y, w: o.width, h: o.height }; }
    function gather(root, skip, clamp, res) {
        // What can have the focus, in the order of the tree, with the part of it that can be seen.
        for (const c of root.children) {
            if (!c.visible || c === skip || c.locked === true) continue;
            if (c.dead === false && c.focusable === true) res.push([c, clamp]);
            else if (c.objectName === "glide") {
                const r = rect(c), x = Math.max(r.x, clamp.x), y = Math.max(r.y, clamp.y);
                const n = { x, y, w: Math.min(r.x + r.w, clamp.x + clamp.w) - x, h: Math.min(r.y + r.h, clamp.y + clamp.h) - y };
                if (n.w > 0 && n.h > 0) gather(c.inner, skip, n, res);
            } else if (c.objectName !== "thing" && c.objectName !== "field") gather(c, skip, clamp, res);
        }
        return res;
    }
    function neighbor(from, side) {
        // The same rule as Control::_get_focus_neighbor in Godot, which the pages were laid out for.
        const n = from.nb[side];
        if (n !== undefined && alive(n)) return n;
        const dir = { left: [-1, 0], top: [0, -1], right: [1, 0], bottom: [0, 1] }[side];
        const edge = q => Math.max(dir[0] * q.x + dir[1] * q.y, dir[0] * (q.x + q.w) + dir[1] * (q.y + q.h));
        const r = rect(from);
        let least = edge(r);
        const all = { x: -1e7, y: -1e7, w: 2e7, h: 2e7 };
        const search = list => {
            let best = null, dist = 1e14, turn = 0;
            for (const [c, clamp] of list) {
                if (c === from) continue;
                let q = rect(c);
                const x = Math.max(q.x, clamp.x), y = Math.max(q.y, clamp.y);
                q = { x, y, w: Math.min(q.x + q.w, clamp.x + clamp.w) - x, h: Math.min(q.y + q.h, clamp.y + clamp.h) - y };
                if (q.w <= 0 || q.h <= 0 || edge(q) <= least + 0.00001) continue;
                const cx = q.x + q.w / 2 - r.x - r.w / 2, cy = q.y + q.h / 2 - r.y - r.h / 2;
                const ax = Math.max(0, Math.abs(cx) - q.w / 2 - r.w / 2), ay = Math.max(0, Math.abs(cy) - q.h / 2 - r.h / 2);
                const dd = ax * ax + ay * ay, tt = Math.abs(dir[0] * cy - dir[1] * cx);
                if (dd < dist || dd === dist && tt < turn) { best = c; dist = dd; turn = tt; }
            }
            return best;
        };
        let glide = from;
        while (glide && glide.objectName !== "glide") glide = glide.parent;
        if (glide) {
            const g = rect(glide);
            const res = search(gather(glide.inner, null, g, []));
            if (res) return res;
            // More of the list lies further that way, out of sight.
            const far = search(gather(glide.inner, null, all, []));
            if (far && (side === "top" || side === "bottom")) return far;
            least = edge(g);
        }
        return search(gather(overlay ?? m, glide, all, []));
    }
    function go_(side) {
        const f = focusItem;
        if (!alive(f)) return;
        const n = neighbor(f, side);
        if (n) grab(n);
    }
    function next(d) {
        const all = gather(overlay ?? m, null, { x: -1e7, y: -1e7, w: 2e7, h: 2e7 }, []).map(c => c[0]), i = all.indexOf(focusItem);
        if (all.length) grab(all[(i + d + all.length) % all.length]);
    }

    // ------------------------------------------------------------ input

    function activeChanged_(on) {
        active = on;
        if (on) poll(); else { padX = padY = 0; }
    }
    function input(e) {
        switch (e.t) {
        case "key": return key(e);
        case "wheel": return wheel(e);
        case "down": clickedAt = Date.now(); break;
        case "in": case "out": return false;
        }
        const jumped = !pointer || Math.abs(e.x - pointer.x) + Math.abs(e.y - pointer.y) > 0.01;
        pointer = { x: e.x, y: e.y };
        if (lib[page] && lib[page].input) for (const p of [files, photos]) p.input(e);
        if (e.t === "up" && e.button === 1 && stage.pillDrag) {
            const dx = e.x - stage.pillDrag[1], s = stage.split;
            if (s && Math.abs(dx) > 70 && (dx > 0) === (s.ids.indexOf(stage.pillDrag[0]) === 0)) link.cmd("swap");
            stage.pillDrag = null;
        }
        if (e.t === "down") {
            if (e.button === 8) { back(); return true; }
            const f = e.button === 1 && !overlay ? hintAt(e) : null;
            if (f) { f(); return true; }
        }
        if (held && (e.t === "move" || e.t === "up")) {
            const h = held;
            if (e.t === "up" && e.buttons === 0) held = null;
            if (e.t === "up") { if (h.mUp) h.mUp(e); } else if (h.mMove && jumped) h.mMove(e);
            return true;
        }
        const on = Host.under(win.contentItem, e.wx, e.wy);
        const field = on && on.objectName === "field";
        if (e.t === "move") {
            hovered = on && !field ? on : null;
            Host.hand(!!on && on.objectName === "thing" && on.kind !== undefined && on.kind !== "viewer" || !overlay && !!hintAt(e));
            if (on && !field && on.mMove && jumped) on.mMove(e);
            return !field && e.buttons === 0;
        }
        if (field) return false;
        if (e.t === "down" && on) { held = on; if (on.mDown) on.mDown(e); }
        return true;
    }
    function wheel(e) {
        const on = Host.under(win.contentItem, e.wx, e.wy, 1);
        if (overlay) {
            if (overlay.name === "Viewer" && e.dy) lib[page].step(e.dy < 0 ? -1 : 1);
            return !(Host.under(win.contentItem, e.wx, e.wy) ?? { objectName: "" }).objectName.startsWith("field");
        }
        if (page === "home" && home.lastTile) home.wheelTiles(e.finger ? (Math.abs(e.px) > Math.abs(e.py) ? e.px : e.py) : e.dy || e.dx);
        else if (on && on.objectName === "glide" && !e.mods) on.wheel(e.finger ? e.py * on.height / 8 : e.dy * 130);
        return true;
    }
    function key(e) {
        const K = e.key, f = alive(focusItem) ? focusItem : null, side = { [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "top", [Qt.Key_Down]: "bottom" }[K];
        if (f && f.objectName === "field") {
            // Typing a name: only Esc and the ways out of the box are ours.
            if (K === Qt.Key_Escape) { back(); return true; }
            if (K === Qt.Key_Tab || K === Qt.Key_Backtab) { next(K === Qt.Key_Tab ? 1 : -1); return true; }
            if (!f.many && (side === "top" || side === "bottom")) { go_(side); return true; }
            return false;
        }
        for (const p of [files, photos]) if (p.key(e)) return true;
        const plain = e.mods === 0;
        if (!e.echo) {
            const c = e.ctrl, done = f_ => { f_(); return true; };
            if (K === Qt.Key_Escape || K === Qt.Key_Backspace) return done(back);
            if (K === Qt.Key_Menu || K === Qt.Key_X) return done(options);
            if (K === Qt.Key_Home) return done(() => go("home"));
            if (K === Qt.Key_S && plain) return done(sortFiles);
            if (K === Qt.Key_Space && (page === "files" || page === "photos") && canPeek()) return done(peek);
            if (K === Qt.Key_Z && c && undo) return done(takeBack);
            if (K === Qt.Key_N && page === "files" && c && e.shift && !overlay) return done(files.newFolder);
            if (K === Qt.Key_V && page === "files" && c && !overlay) return done(files.pasteOutside);
            if (K === Qt.Key_C && (page === "files" || page === "photos") && c && !overlay) return done(lib[page].copyCurrent);
            if (K === Qt.Key_R && plain) return done(share);
            if (K === Qt.Key_PageUp || K === Qt.Key_Q) return done(() => switchTab(-1));
            if (K === Qt.Key_PageDown || K === Qt.Key_E) return done(() => switchTab(1));
            if (K === Qt.Key_Return || K === Qt.Key_Enter || K === Qt.Key_Space) return done(() => accept(e));
        }
        if (side) { arrow(side); return true; }
        if (K === Qt.Key_Tab || K === Qt.Key_Backtab) { next(K === Qt.Key_Tab ? 1 : -1); return true; }
        return true;
    }
    function accept(e) {
        const f = focusItem;
        if (!alive(f) || f.objectName === "field") return;
        if (f.kind === "viewer") { if (lib[page].peeking) f.pressed(); else f.moved(1); }
        else f.press(e);
    }
    function arrow(side) {
        const f = focusItem;
        if (!alive(f)) return;
        if (f.kind === "viewer") { if (side === "left") f.moved(-1); else if (side === "right") f.moved(1); }
        else if (f.kind === "row" && f.control === "slider" && (side === "left" || side === "right")) f.setValue(Math.trunc(f.value) + (side === "left" ? -5 : 5));
        else go_(side);
    }
    // Pads. Directions repeat while held.
    property int padX: 0
    property int padY: 0
    Timer { id: again; interval: 400; repeat: true; onTriggered: { interval = 110; m.move(m.padX, m.padY, false); } }
    Connections {
        target: Host
        function onPadMove(x, y, dpad) {
            m.padX = x; m.padY = y;
            again.stop(); again.interval = 400;
            if (!x && !y) return;
            again.start();
            m.padPush = dpad; m.move(x, y, true); m.padPush = false;
        }
        function onPadButton(b) {
            if (b === 5) { if (link.up) link.cmd("guide"); else if (m.active) m.homeKey(); else m.api(["raise"]); return; }      // shell.py counts the presses
            if (!m.active) return;                  // pads are reported even while a game has the focus
            const ok = m.cfg.swap ? 1 : 0;
            if (b === ok) m.accept(null);
            else if (b === 1 - ok) m.back();
            else if (b === 6 && m.lib[m.page] && m.page !== "clips") m.peek();
            else if (b === 2 || b === 6) m.options();
            else if (b === 3) { if (m.undo) m.takeBack(); else m.sortFiles(); }
            else if (b === 8) m.share();
            else if (b === 9) m.switchTab(-1);
            else if (b === 10) m.switchTab(1);
        }
        function onPadChanged() { m.redrawHints(); }
    }
    function move(x, y, once) {
        if (!active) return;
        const f = focusItem;
        padSide = ["<", "", ">"][x + 1];
        arrow(x < 0 ? "left" : x > 0 ? "right" : y < 0 ? "top" : "bottom");
        // A thud when there is nothing further that way (once, not while held).
        if (alive(f) && once && f === focusItem && !(f.kind === "viewer" || (f.control === "slider" && x))) link.cmd("buzz:edge" + padSide);
        padSide = "";
    }
    function canPeek() {
        const f = focusItem;
        return overlay ? overlay.name === "Viewer" : alive(f) && f.kind === "file" && !["folder", "pocket", "new"].includes(f.info.kind ?? "");
    }
    function peek() {
        // A look at a file without opening its app; the same key puts it back.
        if (!canPeek()) return;
        if (overlay) back(); else if (lib[page].peek) lib[page].peek();
    }
    function share() { if (lib[page] && (!overlay || overlay.name === "Viewer")) lib[page].shareCurrent(); }
    function sortFiles() {
        if (overlay) return;
        if (page === "files") files.toggleOrder();
        else if (page === "photos") photos.askFilter();
        else if (page === "clips") clips.search();
    }
    function hintAt(p) {
        const has = r => r && p.x >= r[0] && p.y >= r[1] && p.x < r[0] + r[2] && p.y < r[1] + r[3];
        if (topBar.visible) {
            if (has(topBar.quickHit)) return () => link.cmd("quick");
            if (has(topBar.findHit)) return () => link.cmd("find");
        }
        if (hints.visible) for (const h of hints.list) if (has(h.hit)) return h.call;
        return null;
    }
    function back() {
        if (page === "stage") stage.leave(true);
        else if (overlay) {
            sound("back");
            const c = overlay.cancel;
            closeOverlay();
            if (c) c();
        }
        else if (page === "settings" && settings.subs.length) { sound("back"); settings.closeSub(); }
        else if (page === "settings" && !settings.cats.includes(focusItem)) { sound("back"); grab(settings.cats[settings.cat]); }
        else if (lib[page] && lib[page].up()) sound("back");
        else if (page !== "home") { sound("back"); closePage(); go("home"); }
    }
    DropArea {
        anchors.fill: parent
        onDropped: d => { if (d.hasUrls) { d.accept(Qt.CopyAction); m.dropped(d.urls.map(u => { const s = u.toString(); return s.startsWith("file://") ? decodeURIComponent(s.slice(7)) : s; })); } }
    }
    function dropped(list) {
        // Dragged here from an app: onto the bar below it, or onto an open folder or pocket.
        const found = list.filter(f => f.startsWith("/") && Host.exists(f)), urls = list.filter(f => f.includes(":") && !f.startsWith("/"));
        if (!found.length && !urls.length) return;
        let from = "";
        if (lib[page] && !overlay && chosenFrom.id && Date.now() - chosenFrom.at < 10000 && clickedAt < chosenFrom.at) from = chosenFrom.id;      // it was no Alt+Tab but the start of this
        else if (page === "stage") from = stage.id_;
        if (!urls.length) { takeDrop(found, from, false); return; }
        // A browser hands over only the address of a picture.
        const here = page;
        report(L.t("保存しています…"), "busy");
        api(["files", "fetch", JSON.stringify({ urls })], d => {
            found.push(...(d.paths ?? []));
            if (!found.length) report(d.error ?? L.t("うまくいきませんでした。もう一度試してください"), "error");
            else if (page !== here || overlay || here === "stage" && stage.id_ !== from) report(L.t("「ダウンロード」に保存しました"));      // busy with something else by now
            else {
                if ((d.failed ?? 0) > 0) report(L.f(L.t("（%d個はできませんでした）"), d.failed), "note");
                takeDrop(found, from, true);
            }
        });
    }
    function takeDrop(found, from, saved) {
        if (page === "stage" && from) { arrived = { files: found, from: { back: from, saved } }; link.cmd("home"); }      // answered by "home", and then:
        else if (overlay) return;
        else if (!from && page === "files" && files.path !== files.pockets && (!saved || files.inPocket(files.path))) files.arrive(found);
        else files.choosePocket(found, { back: from, saved });          // never copy into whatever folder happens to be open
    }
    function report(t, sort) { if (page === "stage") link.cmd("tell:" + t); else toast(t, sort); }      // where it can be seen
    function takeIn() { if (arrived) { const a = arrived; arrived = null; files.choosePocket(a.files, a.from); } }
    function closePage() { if (page === opened) { opened = ""; link.cmd("open:"); } }
    function options() {
        const f = focusItem;
        if (alive(f) && f.objectName === "thing" && (!overlay || overlay.name === "Viewer")) { if (f.options) f.options(); }
        else if (!overlay && (page === "files" || page === "clips")) lib[page].pageMenu();
    }

    // ------------------------------------------------------------ pages

    function go(p) {
        if (overlay) closeOverlay();
        if (stage.flight) stage.killFlight();
        if (page === "files" && p !== "files") files.stopLooking();         // listed anew on coming back
        if (page === "clips" && p !== "clips") clips.backTo = "";
        page = p;
        log("PAGE " + p);
        if (p === "files" || p === "photos") { opened = p; lastPage = p; link.cmd("open:" + p); }
        if (p !== "stage") stage.caption("");
        link.cmd("where:" + p);
        if (p === "home") home.showNow();
        for (const k in pages) pages[k].visible = k === p;
        if (alive(focusItem) && !shown(focusItem)) release();
        const c = pages[p];
        if (p !== "stage") { c.opacity = 0; tween(0.12, line, k => { if (page === p) c.opacity = k; else c.opacity = 1; }); } else c.opacity = 1;
        quiet = true;
        topBar.visible = hints.visible = p !== "stage";
        if (p === "stage") release();
        else if (p === "settings") { settings.showCat(settings.cat); grab(settings.cats[settings.cat]); }
        else if (p === "tasks") { release(); tasksTab = 0; loadBehind(); fillTasks(); refreshWindows(); }
        else if (lib[p]) { release(); lib[p].enter(); }
        else if (p === "apps") { if (things(grid).length) grab(things(grid)[0]); }
        else if (alive(lastFocus.home)) grab(lastFocus.home);
        else if (home.tiles.length) grab(home.tiles[0]);
        redrawTop(); redrawHints();
    }
    function layout() { home.layout(); if (stage.card) { if (page === "stage") { stage.place(stage.card, stage.area()); stage.fillDock(); } } redrawHints(); redrawTop(); }

    function buildApps() {
        let x = margin;
        tabItems = tabs.map((t, i) => {
            const w = Host.width(true, L.t(t[0]), 24) + 56, o = thing(appsPage, "tab", L.t(t[0]), "", { focusable: false, x, y: 150, width: w, height: 56 });
            o.pressed = () => switchTab(i - tab);
            x += w + 8;
            return o;
        });
        fillGrid();
    }
    function flow(box, scroll, cols, gap) {
        // Lays the things in a box out in columns; returns nothing, the list knows its height afterwards.
        let y = 0, i = 0, h = 0, x = 0;
        for (const t of things(box)) {
            if (i && i % cols === 0) { y += h + gap; x = 0; h = 0; }
            t.x = x; t.y = y; x += t.width + gap; h = Math.max(h, t.height); i++;
        }
        scroll.long_ = y + h + 48;
    }
    function fillGrid() {
        clear(grid);
        gridScroll.jump(0);
        tabItems.forEach((t, i) => t.selected = i === tab);
        const want = tabs[tab][1];
        for (const a of apps) {
            if (want.length && !(a.kind === "steam" && tab === 1) && !(a.categories ?? []).some(c => want.includes(c))) continue;
            const o = thing(grid, "cell", a.name, "", { width: 218, height: 204, selected: cfg.pins.includes(a.id), info: a });
            o.pressed = () => launch(a);
            o.options = () => home.tileMenu(a);
            setIcon(o, a);
        }
        flow(grid, gridScroll, 7, 24);
    }

    // ---- open windows
    function buildTasks() {
        taskTabs = [0, 1].map(i => { const t = thing(tasksPage, "tab", "", "", { focusable: false, x: margin + i * 318, y: 150, width: 310, height: 56 }); t.pressed = () => showTasks(i); return t; });
    }
    function appFor(cls) {
        if (cls.startsWith("steam_app_")) return byId["steam:" + cls.slice(10)] ?? {};
        if (byId[cls + ".desktop"]) return byId[cls + ".desktop"];
        const c = cls.toLowerCase();
        if (!c) return {};
        return apps.find(a => a.kind === "app" && (a.wmclass.toLowerCase() === c || a.id.toLowerCase() === c + ".desktop"))
            ?? apps.find(a => a.kind === "app" && a.id.toLowerCase().endsWith("." + c + ".desktop")) ?? {};
    }
    function nameOf(w) { return w.app.name ?? w.title; }
    function refreshWindows() { if (link.up) link.cmd("status"); else api(["windows"], d => setWindows(d.windows ?? [])); }
    function setWindows(list) {
        if (JSON.stringify(list) === JSON.stringify(windows.map(w => w.raw))) return;
        windows = list.map(w => ({ raw: w, id: w.id, title: w.title, app: appFor(w.cls) }));
        if (page === "home") home.showNow();
        home.markRunning();
        if (page === "tasks" && !overlay) fillTasks();
        else if (page === "stage") stage.fillDock();
        redrawHints();
    }
    function found(e) {
        // Something was chosen in the search bar (find.qml), over an app or over one of our pages.
        if (overlay) closeOverlay();
        const a = byId[e.what === "web" ? browser : e.id];
        if (e.what === "file") {
            if (e.where || e.kind === "folder") {
                if (e.front) link.cmd("home");
                if (page === "stage") stage.leave(false);
                files.reveal(e.where ? e.id : e.id + "/.");         // reveal() opens the folder that something is in
                return;
            }
            const then = () => {
                if (!Object.keys(files.icons).length) api(["places"], d => files.icons = d.icons ?? {});
                if (page !== "stage") openFile({ id: e.id, name: e.title, kind: e.kind });
            };
            if (e.front) goHome(then); else then();
            return;
        }
        let url = e.what === "web" ? e.id : "";
        if (!a) { if (url) open(url); return; }
        const ids = windowsOf(a.id);
        if (url && ids.length) { open(url); url = ""; }             // a new tab there
        if (e.front && page === "stage" && ids.length) { if (!ids.includes(stage.id_)) link.cmd("activate:" + ids[0]); return; }
        if (e.front || page === "stage") goHome(() => launch(a, false, url)); else launch(a, false, url);
    }
    function goHome(then) { link.cmd("home"); if (page === "stage") stage.leave(false); after(stage.fly_, then); }
    function windowsOf(id) { return windows.filter(w => w.app.id !== undefined && w.app.id === id).map(w => w.id); }
    function showTasks(i) { tasksTab = i; sound("move"); fillTasks(); loadBehind(); }
    function loadBehind() {
        api(["background"], d => {
            const now = d.items ?? [];
            if (JSON.stringify(now) === JSON.stringify(behind)) return;
            behind = now;
            if (page === "tasks" && !overlay) fillTasks();
        });
    }
    function behindOpen(b) {
        // Ask the tray icon first: that shows the running app instead of starting it again.
        const start = () => { if (byId[b.appid]) launch(byId[b.appid]); else toast(L.t("画面を出せないアプリです"), "note"); };
        if (!b.tray) { start(); return; }
        api(["tray-press", b.tray]);
        after(1.5, () => { if (page === "tasks") start(); });
    }
    function behindStop(b) {
        dialog(L.f(L.t("「%s」を終了します"), b.name), [[L.t("やめる"), null, false], [L.t("終了する"), () => { sound("back"); api(["stop-app", b.id], () => loadBehind()); }, true]]);
    }
    function fillTasks() {
        const f = alive(focusItem) && focusItem.kind === "task" ? focusItem : null, at = f ? things(tasks).indexOf(f) : 0;
        const keep = f ? f.info.id : tasksTab ? "" : taskFocus;
        [L.f(L.t("画面に出ている  %d"), windows.length), L.f(L.t("裏で動いている  %d"), behind.length)].forEach((t, i) => { taskTabs[i].title = t; taskTabs[i].selected = i === tasksTab; });
        tasksEmpty.text = tasksTab ? L.t("裏で動いているアプリはありません") : L.t("開いているアプリはありません");
        clear(tasks);
        const list = tasksTab ? behind : windows;
        tasksEmpty.visible = !list.length;
        let target = null;
        for (const w of list) {
            const o = thing(tasks, "task", tasksTab ? w.name : nameOf(w), "", { width: 540, height: 200 });
            if (tasksTab) {
                const mb = Math.trunc(w.memory / 1048576);
                o.sub = L.t("裏で待機中") + (mb ? L.f(L.t("・メモリ %d MB"), mb) : "");
                o.info = { id: w.id, app: { id: w.appid, name: w.name, icon: w.icon, kind: "app" } };
                o.pressed = () => behindOpen(w); o.closed = () => behindStop(w);
                o.options = () => dialog(w.name, [[L.t("開く"), () => behindOpen(w), false], [L.t("終了する"), () => behindStop(w), true], [L.t("閉じる"), null, false]]);
                if (w.icon) setIcon(o, o.info.app);
            } else {
                o.sub = w.title; o.info = w;
                o.pressed = () => switchTo(w.id); o.closed = () => closeWindows([w.id]);
                o.options = () => dialog(o.title, [[L.t("切り替える"), () => switchTo(w.id), false], [L.t("アプリを閉じる"), () => closeWindows([w.id]), true], [L.t("やめる"), null, false]]);
                if (w.app.id) setIcon(o, w.app);
            }
            if (w.id === keep) target = o;
        }
        flow(tasks, tasksScroll, 3, 30);
        const made = things(tasks);
        if (!target && made.length) target = made[tasksTab ? 0 : Math.max(0, Math.min(at, made.length - 1))];
        if (target) { quiet = true; grab(target); }
        redrawHints();
    }
    function switchTo(id) {
        const w = windows.find(w => w.id === id);
        if (!w) return;
        if (ctrl) { stage.openBeside(w.app, w.title, id); return; }
        stage.open(w.app, w.title, id);
        stage.id_ = id;
        // The window joins while the card is still growing; a pair waits for its places.
        const wait = stage.split ? 0.2 : 0.05;
        after(wait, () => {
            if (page !== "stage" || stage.id_ !== id) return;
            stage.tell(">", rect(stage.card), stage.fly_ - wait);
            settled(() => link.cmd("activate:" + id));
        });
    }
    function closeWindows(ids) { sound("back"); for (const id of ids) link.cmd("close:" + id); }       // each that really closes is reported ("list")
    function switchTab(d) { padSide = d < 0 ? "<" : ">"; padPush = true; turnTab(d); padPush = false; padSide = ""; }
    function turnTab(d) {
        if (overlay) return;
        if (lib[page]) { lib[page].switchTab(d); return; }
        if (page === "tasks") { showTasks(1 - tasksTab); return; }
        if (page !== "apps") return;
        tab = (tab + d + tabs.length) % tabs.length;
        fillGrid();
        sound("move");
        quiet = true;
        const l = things(grid);
        if (l.length) grab(l[0]); else release();
    }

    // ------------------------------------------------------------ actions

    function web() {
        // A new tab in the browser that is already open, shown like any other app.
        const start = "https://www.google.com", ids = windowsOf(browser);
        if (ids.length) { open(start); switchTo(ids[0]); }
        else if (byId[browser]) launch(byId[browser], false, start);
        else open(start);
    }
    function launch(a, another, url) {
        if (page === "stage") return;
        const ids = windowsOf(a.id);
        if (ids.length && !another) { switchTo(ids[0]); return; }       // already open: go back to it
        if (ctrl) { stage.openBeside(a, a.name, ""); return; }
        stage.open(a, a.name);
        const n = stage.n;
        if (a.kind === "steam") api(["launch-steam", a.appid]);
        else if (url) open(url);
        else api(["launch", a.path]);
        const waiting = () => n === stage.n && stage.id_ === "" && page === "stage";
        after(1.2, () => { if (waiting()) stage.card.sub = L.t("開いています…"); });
        after(1.2 + (a.kind === "steam" ? 60 : 15), () => { if (waiting()) stage.leave(true); });
    }
    function homeKey() {
        // Super, or the home button of a pad, while Tile Home is in front: home, and from there back to what was used last.
        if (page === "stage") stage.leave(false);
        else if (overlay && page === "home") back();
        else if (page !== "home") { sound("ok"); go("home"); }
        else {
            sound("ok");
            const last = recent.filter(r => windows.some(w => w.id === r));
            if (lastPage && lastPage === opened) go(lastPage);
            else if (last.length) switchTo(last[0]);
            else go("apps");
        }
    }
    function openFile(e) {
        const from = page, f = focusItem, pic = alive(f) && f.kind === "file" ? f.thumb : "";
        stage.open({ id: "file", name: e.name, kind: "app", icon: files.icons[e.kind] ?? "" }, e.name);
        if (pic) { stage.card.coverKeep = false; stage.card.coverPath = pic; }
        cameFrom = from;
        const n = stage.n;
        let opener = null;
        api(["open-file", e.id], d => opener = d.app ?? "");
        const waiting = () => n === stage.n && stage.id_ === "" && page === "stage";
        after(1.4, () => {
            if (!waiting()) return;
            stage.card.sub = L.t("開いています…");
            // An app that was already open shows the file there without coming forward itself.
            const ids = opener !== null ? windowsOf(opener) : [];
            if (ids.length) link.cmd("activate:" + ids[0]);
        });
        after(13.4, () => { if (waiting()) { stage.leave(true); toast(L.t("開けませんでした。もう一度試してください"), "error"); } });
    }
    function toast(t, sort, back) {
        // sort: "done", "error", "note" (something to know or do first), or "busy" (still at it: no mark, no sound).
        sort = sort ?? "done";
        if (toastBox) free(toastBox);
        undo = back ?? null;
        const b = thing(m, "toast", t, "", { control: sort, focusable: false, z: 50, opacity: 0, mouse: !!back });
        b.sub = back ? (Host.pad ? "Y" : "Ctrl+Z") + "  " + L.t("元に戻す") : "";
        const more = b.sub ? Host.width(true, b.sub, 24) + 72 : 0;
        b.value = more;
        b.z = 50;
        b.width = Math.min(Host.width(true, t, 26) + 80 + (sort !== "busy" ? 64 : 0) + more, width - 200);
        b.height = 72; b.x = (width - b.width) / 2; b.y = height - 180;
        b.pressed = takeBack;
        toastBox = b;
        if (sort !== "busy" && cfg.sounds && active) Host.sound(sort);
        const mine = f => k => { if (alive(b)) f(k); };
        tween(0.15, line, mine(k => b.opacity = k), () => after(back ? 7 : 3.5, () => tween(0.3, line, mine(k => b.opacity = 1 - k), () => {
            if (toastBox === b) { toastBox = null; undo = null; }
            free(b);
        })));
    }
    function takeBack() { const f = undo; undo = null; if (f) f(); }
    function ask(t, value, done, same) {
        // A dialog with one text field; Enter confirms.
        dialog(t, [["", null, false], [L.t("決定"), null, false], [L.t("やめる"), null, false]]);
        const p = overlay.panel, slots = things(p), e = field(p, slots[0].x, slots[0].y, slots[0].width, slots[0].height);
        const ok = () => { const v = e.text.trim(); closeOverlay(); if (v && (same || v !== value)) done(v); };
        free(slots[0]);
        slots[1].pressed = ok;
        e.text = value; e.submitted = ok;
        overlay.was = typed(overlay);
        grab(e);
        const dot = value.lastIndexOf(".");
        if (dot > 0) e.mark(dot); else e.all();
    }
    function wantThumb(it, path) { thumbQueue.push([it, path]); pumpThumbs(); }
    function pumpThumbs() {
        // Two helpers at a time, a few files each, so the first ones show up quickly.
        settled(() => {
            while (thumbJobs < 2 && thumbQueue.length) {
                const batch = [];
                while (batch.length < 6 && thumbQueue.length) { const q = thumbQueue.shift(); if (alive(q[0])) batch.push(q); }
                if (!batch.length) return;
                thumbJobs++;
                api(["scaled", 480, 360].concat(batch.map(q => q[1])), d => {
                    thumbJobs--;
                    for (const q of batch) {
                        const pic = (d.files ?? {})[q[1]] ?? "";
                        if (pic.startsWith("3d:")) { const at = pic.indexOf(".jpg:"); models.push([pic.slice(at + 5), pic.slice(3, at + 4), q[0]]); nextModel(); }
                        else setThumb(q[0], pic);
                    }
                    pumpThumbs();
                });
            }
        });
    }
    function setThumb(it, pic) { if (alive(it) && pic) { it.video = it.info.kind === "video"; it.thumb = pic; } }
    property var models: []                 // 3D files, drawn one at a time by a program of its own
    property bool modeling: false
    function nextModel() {
        if (modeling || !models.length) return;
        modeling = true;
        const [from, to, it] = models.shift();
        Host.run(Host.self(), ["--model", from, to], out => {
            modeling = false;
            if (out.trim() === "ok") setThumb(it, to);
            nextModel();
        });
    }
    function open(target) { api(["open", target]); }
    function welcome() {
        // Shown once. The Super key changing hands is the one thing nobody may be left to find out alone.
        const rows = [["Super", L.t("ホームとアプリを行き来。2回で、すべてのアプリ")], ["Super + F", L.t("アプリやファイルをさがす")], ["Super + S", L.t("音量や明るさ")], ["Alt + Tab", L.t("アプリの切り替え")]];
        const p = forms.panel(L.t("Tile Homeへようこそ"), 1160, 640);
        rows.forEach((r, i) => { words(p, r[0], [80, 122 + i * 62, 260, 44], 28); words(p, r[1], [350, 122 + i * 62, 760, 44], 28); });
        words(p, L.t("Superキーは、Tile Homeを使っている間だけ借りています。"), [80, 392, 1020, 40], 24);
        words(p, L.t("終わるとき: 設定 → Tile Home →「Tile Homeを終了する」。KDEは元どおりになります。"), [80, 436, 1020, 40], 24);
        grab(forms.button(p, 280, 520, 600, 84, L.t("はじめる"), closeOverlay));
    }
    function powerMenu() {
        const b = (t, c, d) => [L.t(t), () => api(["power", c]), d];
        dialog(L.t("電源"), [[L.t("スリープ"), () => api(["power", "suspend"]), false], [L.t("再起動"), () => api(["power", "reboot"]), false], [L.t("電源を切る"), () => api(["power", "shutdown"]), true], [L.t("ログアウト"), () => api(["power", "logout"]), false], [L.t("やめる"), null, false]]);
    }
    function reloadApps() {
        // Something was installed or removed. Only what really changed is built again.
        api(["apps"], d => { if (d.apps) takeApps(d); });
    }
    function takeApps(d) {
        if (overlay) { after(0.5, () => takeApps(d)); return; }         // a menu may belong to a tile
        browser = d.browser ?? browser;
        const now = (d.steam ?? []).concat(d.apps);
        if (JSON.stringify(now) === JSON.stringify(apps)) return;
        const pinned = () => JSON.stringify(cfg.pins.map(i => byId[i] ?? {})), was = pinned();
        apps = now;
        byId = dict(apps.map(a => [a.id, a]));
        for (const w of windows) w.app = appFor(w.raw.cls);
        const f = alive(focusItem) ? focusItem : null, id = f && (f.kind === "tile" || f.kind === "cell") ? f.info.id ?? "" : "", nav = home.navs.indexOf(f);
        if (pinned() !== was) {
            home.build();
            if (page === "home") { quiet = true; grab(nav >= 0 ? home.navs[nav] : home.tiles.find(t => id && t.info.id === id) ?? home.tiles[0]); }
        } else { if (page === "home") home.showNow(); home.markRunning(); }
        fillGrid();
        if (page === "apps") { const l = things(grid); if (l.length) { quiet = true; grab(l.find(c => c.info.id === id) ?? l[0]); } }
        else if (page === "tasks") fillTasks();
        else if (page === "stage") stage.fillDock();
    }

    // ---- over the page
    function typed(o) { const res = []; const look = x => { for (const c of x.children) { if (c.objectName === "field" && c.dead === false) res.push(c.text); else look(c); } }; look(o); return res; }
    function showOverlay(n) {
        if (overlay) closeOverlay();
        overlayBack = focusItem;
        if (toastBox) { free(toastBox); toastBox = null; undo = null; }
        pages[page].locked = true;
        release();
        overlay = veilC.createObject(m, { name: n });
        const o = overlay;
        settled(() => { if (alive(o)) o.was = typed(o); });
    }
    function closeOverlay() {
        const o = overlay;
        overlay = null;
        free(o);
        pages[page].locked = false;
        quiet = true;
        if (alive(overlayBack)) grab(overlayBack);
        redrawHints();
    }
    function dialog(t, buttons) {
        showOverlay("Dialog");
        const wide = buttons.length > 6, w = wide ? 1160 : 720, h = 150 + (wide ? Math.ceil(buttons.length / 2) : buttons.length) * 104, o = overlay;
        const p = panelC.createObject(o, { width: w, height: h, x: Qt.binding(() => (o.width - w) / 2), y: Qt.binding(() => (o.height - h) / 2) });
        o.panel = p;
        o.label = words(p, t, [40, 33, w - 80, 50], 32, true, { horizontalAlignment: Text.AlignHCenter });
        let first = null;
        buttons.forEach((b, n) => {
            const i = thing(p, "button", b[0], "", { danger: b[2], x: wide ? 60 + n % 2 * 530 : 60, y: 120 + (wide ? Math.floor(n / 2) : n) * 104, width: wide ? 510 : 600, height: 84 });
            i.pressed = () => { closeOverlay(); if (b[1]) b[1](); };
            first = first ?? i;
        });
        quiet = true;
        grab(first);
    }

    // ---- pictures
    function setIcon(it, a) {
        const big = it.kind === "tile" || it.kind === "card";
        if (a.kind === "steam") {
            const im = a.images;
            if (big) {
                const k = (it.kind === "card" ? ["library_hero"] : []).concat(["library_600x900", "library_hero", "library_header", "header", "other"]).find(k => Host.readable(im[k] ?? ""));
                if (k) { it.coverPath = im[k]; if (k === "library_hero") it.logo = im.logo ?? ""; }
            } else it.tex = im.logo ?? im.header ?? im.other ?? "";
        } else it.tex = a.icon && Host.exists(a.icon) ? a.icon : "";
    }
    function sound(n) {
        if (!active) return;
        link.cmd("buzz:" + (n === "move" ? (padPush ? "push" : "move") + padSide : n));
        if (cfg.sounds) Host.sound(n);
    }

    // ------------------------------------------------------------ chrome

    function redrawTop() {
        const n = new Date(), right = width - margin;
        topBar.clock = n.getHours() + ":" + String(n.getMinutes()).padStart(2, "0");
        topBar.date = L.date(n);
        topBar.head = page === "home" ? "" : ({ settings: L.t("設定"), apps: L.t("すべてのアプリ"), tasks: L.t("開いているアプリ") })[page] ?? (lib[page] ? lib[page].title_() : "");
        const x0 = right - Host.width(true, topBar.clock, 40), x1 = x0 - Host.width(false, topBar.date, 24) - 24;
        topBar.x0 = x0; topBar.x1 = x1;
        const net = stat.net ? stat.net.connected : null;
        topBar.net = net ? (net.length ? (net[0].type === "wifi" ? "wifi" : "net") : "offline") : "";
        topBar.vol = stat.muted ? "mute" : "sound";
        topBar.quickHit = net ? [x1 - 130, 50, 118, 70] : null;
        topBar.findHit = net ? [x1 - 184, 50, 58, 70] : null;
    }
    function redrawHints() {
        const pad = Host.pad, f = alive(focusItem) ? focusItem : null;
        const h = [[pad ? (cfg.swap ? "B" : "A") : "Enter", L.t("決定"), () => accept(null)]];
        if (page !== "home") h.push([pad ? (cfg.swap ? "A" : "B") : "Esc", L.t("もどる"), back]);
        if (f && f.info.id !== undefined) {
            h.push(["X", L.t("メニュー"), options]);
            if (windows.length && !pad && !lib[page] && !(page === "tasks" && tasksTab)) h.push(["Ctrl + Enter", L.t("並べて開く"), () => { ctrlNext = true; accept(null); }]);
        }
        if (pad && page === "home") h.push(["L3", L.t("カーソル"), () => {}]);
        if (pad && (page === "home" || page === "tasks")) h.push(["SELECT", page === "home" ? L.t("開いているアプリ") : L.t("もとの画面"), () => link.cmd("tasks")]);
        if (page === "clips" && clips.backTo) h[0][1] = L.t("貼り付け");
        else if (lib[page] && page !== "clips") {
            h.push([pad ? "R3" : "R", L.t("スマホに送る"), share]);
            if (Object.keys(lib[page].marks).length) h[1][1] = L.t("選択を外す");
            if (canPeek() && !overlay) h.push([pad ? "START" : "Space", L.t("中を見る"), peek]);
        }
        if (page === "files") h.push([pad ? "Y" : "S", files.newest ? L.t("名前順にする") : L.t("新しい順にする"), sortFiles]);
        if (page === "photos" || page === "clips") h.push([pad ? "Y" : "S", L.t("さがす"), sortFiles]);
        if (page === "apps" || page === "tasks" || lib[page]) h.push([pad ? "LR" : "Q / E", L.t("種類を切りかえ"), () => switchTab(1)]);
        let x = width - margin;
        const y = height - 74, res = [];
        for (const k of h.reverse()) {
            const right = x;
            x -= Host.width(false, k[1], 24);
            const at = x, bw = Math.max(36, Host.width(true, k[0], 20) + 22);
            x -= bw + 10;
            res.push({ key: k[0], text: k[1], at, x, bw, hit: [x - 12, y + 4, right - x + 24, 70], call: k[2] });
            x -= 36;
        }
        hints.list = res;
    }

    Item {
        id: topBar
        width: parent.width; height: 140
        property string clock; property string date; property string head; property string net; property string vol
        property real x0: 0; property real x1: 0
        property var quickHit: null; property var findHit: null
        Item { visible: m.page === "home"
            Rectangle { x: 118; y: 46; width: 76; height: 76; radius: 38; color: m.col.accent }
            Words { x: 156 - width / 2; base: 97; strong: true; size: 36; text: m.user.charAt(0).toUpperCase(); color: "white" }
            Words { x: 214; base: 94; size: 28; text: m.user; color: m.col.text } }
        Words { visible: m.page !== "home"; x: 120; base: 98; strong: true; size: 40; text: topBar.head; color: m.col.text }
        Rectangle { visible: m.page !== "home"; x: 80; y: 133; width: m.width - 160; height: 2; color: m.col.line }
        Words { x: topBar.x0; base: 98; strong: true; size: 40; text: topBar.clock; color: m.col.text }
        Words { x: topBar.x1; base: 94; size: 24; text: topBar.date; color: m.col.sub }
        Item { visible: topBar.net !== ""; x: topBar.x1; y: 66
            Line { x: -62; width: 38; height: 38; name: topBar.net; tint: m.col.text }
            Line { x: -116; width: 38; height: 38; name: topBar.vol; tint: m.col.text }
            Line { x: -170; width: 38; height: 38; name: "find"; tint: m.col.text }
            Rectangle { visible: m.cursorOn; x: -253; y: -11; width: 60; height: 60; radius: 30; color: m.col.accent
                Line { x: 11; y: 11; width: 38; height: 38; name: "gamepad"; tint: "#ffffff" } } }
    }
    Item {
        id: hints
        property var list: []
        y: m.height - 74; width: m.width; height: 74
        Rectangle { x: 80; y: -1; width: m.width - 160; height: 2; color: m.col.line }
        Repeater { model: hints.list
            Item { required property var modelData
                Rectangle { x: modelData.x; y: 20; width: modelData.bw; height: 36; radius: 18; color: m.col.text }
                Words { x: modelData.x + (modelData.bw - width) / 2; base: 45; strong: true; size: 20; text: modelData.key; color: m.col.bg }
                Words { x: modelData.at; base: 47; size: 24; text: modelData.text; color: m.col.text } } }
    }
    component Page: Item { property bool locked: false; width: m.width; height: m.height; visible: false }
    component Empty: Words { box: [0, 0, m.width, m.height]; horizontalAlignment: Text.AlignHCenter; size: 32; color: m.col.sub; visible: false }
    Item {
        id: pagesBox
        width: m.width; height: m.height
        readonly property var map: ({ home: homePage, apps: appsPage, tasks: tasksPage, settings: settingsPage, files: filesPage, photos: photosPage, clips: clipsPage, stage: stagePage })
        Page { id: homePage; visible: true }
        Page { id: appsPage; Glide { id: gridScroll; m: m; x: 96; y: 226; width: m.width - 176; height: m.height - 326 } }
        Page { id: tasksPage
            Glide { id: tasksScroll; m: m; x: 96; y: 222; width: m.width - 176; height: m.height - 322 }
            Empty { id: tasksEmpty } }
        Page { id: settingsPage }
        Page { id: filesPage }
        Page { id: photosPage }
        Page { id: clipsPage }
        Page { id: stagePage }
    }
    Halo { id: halo; m: m; visible: false }
}
