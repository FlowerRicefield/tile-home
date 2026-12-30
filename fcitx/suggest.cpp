// Suggests templates and copied things while typing, next to the candidates of the input method.
// Alt+1 to Alt+3 pastes one in place of what was typed. What is typed stays in memory here: it is
// neither stored nor sent anywhere, and password fields are left alone.
#include <fcitx-utils/utf8.h>
#include <fcitx/addonfactory.h>
#include <fcitx/addoninstance.h>
#include <fcitx/addonmanager.h>
#include <fcitx/event.h>
#include <fcitx/inputcontext.h>
#include <fcitx/inputcontextmanager.h>
#include <fcitx/inputpanel.h>
#include <fcitx/instance.h>
#include <fcitx/text.h>
#include <fcitx/userinterface.h>
#include <fstream>
#include <sstream>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

using namespace fcitx;

namespace {

using U32 = std::u32string;

U32 wide(const std::string &s) {
    U32 r;
    if (!utf8::validate(s)) return r;
    for (auto c : utf8::MakeUTF8CharRange(s)) r.push_back(c);
    return r;
}

std::string narrow(const U32 &s) {
    std::string r;
    for (auto c : s) r += utf8::UCS4ToUTF8(c);
    return r;
}

// Hiragana for katakana, small letters for capitals, plain letters for full width ones.
U32 fold(U32 s) {
    for (auto &c : s) {
        if (c >= 0xFF01 && c <= 0xFF5E) c -= 0xFEE0;
        if (c >= U'A' && c <= U'Z') c += 32;
        if (c >= 0x30A1 && c <= 0x30F6) c -= 0x60;
    }
    return s;
}

// Caps Lock and Num Lock count as held keys too; here only the real ones matter.
KeyStates held(const Key &k) { return k.states() & KeyStates{KeyState::Ctrl, KeyState::Alt, KeyState::Shift, KeyState::Super}; }

bool latin(char32_t c) { return c < 0x250; }
bool letter(char32_t c) { return c >= 0x80 || isalnum(static_cast<int>(c)); }

struct Clip {
    std::string id, label, text;
    bool type = false, templ = false;
    std::vector<U32> keys;
    std::vector<U32> words;        // 画像, PDF: what sort of thing it is
};

struct State : public InputContextProperty {
    U32 typed;                     // committed a moment ago, up to the cursor
    std::vector<Clip> shown;       // copies: the list may be read again meanwhile
    size_t length = 0;             // characters the suggestion stands in for
    bool preedit = false;          // they are still being converted
    bool ours = false;             // the panel shows only our line
    void forget() { typed.clear(); shown.clear(); length = 0; }
};

class Suggest : public AddonInstance {
public:
    Suggest(Instance *i) : instance_(i), factory_([](InputContext &) { return new State; }) {
        i->inputContextManager().registerProperty("tileHomeSuggest", &factory_);
        const char *own = getenv("TILE_HOME_CLIPS"), *home = getenv("HOME"), *run = getenv("XDG_RUNTIME_DIR");
        list_ = (own ? std::string(own) : std::string(home ? home : "") + "/.local/share/tile-home-clips") + "/suggest.tsv";
        sock_ = std::string(run ? run : "/tmp") + "/tile-home-clips.sock";

        on(EventType::InputContextKeyEvent, EventWatcherPhase::PreInputMethod, [this](Event &e) { choose(static_cast<KeyEvent &>(e)); });
        on(EventType::InputContextKeyEvent, EventWatcherPhase::PostInputMethod, [this](Event &e) { direct(static_cast<KeyEvent &>(e)); });
        on(EventType::InputContextCommitString, EventWatcherPhase::PostInputMethod, [this](Event &e) {
            auto &c = static_cast<CommitStringEvent &>(e);
            if (!busy_) add(c.inputContext(), wide(c.text()));
        });
        on(EventType::InputContextUpdateUI, EventWatcherPhase::PreInputMethod, [this](Event &e) {
            auto &u = static_cast<InputContextUpdateUIEvent &>(e);
            if (u.component() == UserInterfaceComponent::InputPanel) show(u.inputContext());
        });
        for (auto t : {EventType::InputContextFocusOut, EventType::InputContextFocusIn})
            on(t, EventWatcherPhase::PreInputMethod, [this](Event &e) {
                static_cast<InputContextEvent &>(e).inputContext()->propertyFor(&factory_)->forget();
                paste_.clear();
            });
    }

private:
    void on(EventType t, EventWatcherPhase p, std::function<void(Event &)> f) { watch_.push_back(instance_->watchEvent(t, p, std::move(f))); }

    static bool secret(InputContext *ic) { return ic->capabilityFlags().testAny(CapabilityFlag::PasswordOrSensitive); }

    void load() {
        struct stat st {};
        if (stat(list_.c_str(), &st)) { clips_.clear(); return; }
        if (st.st_mtim.tv_sec == when_.tv_sec && st.st_mtim.tv_nsec == when_.tv_nsec) return;
        when_ = st.st_mtim;
        clips_.clear();
        std::ifstream f(list_);
        for (std::string line; std::getline(f, line);) {
            std::vector<std::string> p;
            std::stringstream s(line);
            for (std::string x; std::getline(s, x, '\t');) p.push_back(plain(x));
            if (p.size() < 6) continue;
            Clip c;
            c.id = p[0]; c.type = p[1] == "type"; c.label = p[2]; c.text = p[3]; c.templ = p[4] == "t";
            for (size_t i = 5; i < p.size(); i++) {
                bool word = !p[i].empty() && p[i][0] == 1;
                if (auto k = fold(wide(word ? p[i].substr(1) : p[i])); !k.empty()) (word ? c.words : c.keys).push_back(k);
            }
            clips_.push_back(std::move(c));
        }
    }

    static std::string plain(const std::string &s) {
        std::string r;
        for (size_t i = 0; i < s.size(); i++) {
            if (s[i] == '\\' && i + 1 < s.size()) { i++; r += s[i] == 'n' ? '\n' : s[i] == 't' ? '\t' : s[i]; }
            else r += s[i];
        }
        return r;
    }

    // The longest end of what was typed that something starts with. Whole: all of it, as in a conversion.
    size_t find(const U32 &typed, bool whole, std::vector<Clip> &out) {
        auto q = fold(typed);
        for (size_t n = std::min<size_t>(q.size(), 24); n >= 2; n--) {
            if (whole && n != q.size()) return 0;
            auto end = q.substr(q.size() - n);
            bool ascii = std::all_of(end.begin(), end.end(), latin);
            if (ascii && n < 3) return 0;
            if (ascii && n < q.size() && letter(q[q.size() - n - 1]) && latin(q[q.size() - n - 1])) continue;   // inside a word
            if (std::none_of(end.begin(), end.end(), letter)) continue;
            for (auto &c : clips_) {
                if (out.size() >= 3) break;
                if (std::any_of(c.keys.begin(), c.keys.end(), [&](auto &k) { return k.compare(0, n, end) == 0; }) ? !(c.type && fold(wide(c.text)) == end)
                    // どう is the start of so much else than 動画: these want three letters, or the whole word.
                    : std::any_of(c.words.begin(), c.words.end(), [&](auto &k) { return k == end || (n >= 3 && !ascii && k.compare(0, n, end) == 0); }))
                    out.push_back(c);
            }
            if (!out.empty()) return n;
        }
        return 0;
    }

    void show(InputContext *ic) {
        auto *s = ic->propertyFor(&factory_);
        s->shown.clear();
        s->length = 0;
        s->ours = false;
        if (busy_ || secret(ic)) return;
        load();
        auto &p = ic->inputPanel();
        auto pre = wide(p.clientPreedit().toString());
        if (pre.empty()) pre = wide(p.preedit().toString());
        s->preedit = !pre.empty();
        if (!s->preedit && p.candidateList()) return;          // another menu is open
        s->length = find(s->preedit ? pre : s->typed, s->preedit, s->shown);
        // A Latin letter at the end of kana is half a syllable: あいs. As it is comes first, for じp (zip).
        if (s->shown.empty() && s->preedit && !latin(fold(pre)[0])) {
            while (!pre.empty() && latin(fold(pre).back())) pre.pop_back();
            s->length = find(pre, true, s->shown);
        }
        if (s->shown.empty()) return;
        Text t;
        for (size_t i = 0; i < s->shown.size(); i++) {
            auto l = wide(s->shown[i].label);
            for (auto &c : l) if (c == U'\n' || c == U'\t') c = U' ';
            if (l.size() > 14) l = l.substr(0, 13) + U"…";
            t.append((i ? "   " : "") + std::string("Alt+") + std::to_string(i + 1) + " ", TextFormatFlag::Bold);
            t.append(narrow(l));
        }
        s->ours = p.empty() || (!s->preedit && !p.candidateList());
        p.setAuxDown(t);
    }

    void refresh(InputContext *ic) {
        auto *s = ic->propertyFor(&factory_);
        if (s->ours) ic->inputPanel().setAuxDown(Text());
        ic->updateUserInterface(UserInterfaceComponent::InputPanel);
    }

    void add(InputContext *ic, const U32 &t) {
        auto *s = ic->propertyFor(&factory_);
        if (secret(ic)) { s->forget(); return; }
        s->typed += t;
        if (auto cut = s->typed.find_last_of(U'\n'); cut != U32::npos) s->typed.erase(0, cut + 1);
        if (s->typed.size() > 40) s->typed.erase(0, s->typed.size() - 40);
        refresh(ic);
    }

    // Keys the input method left to the app.
    void direct(KeyEvent &e) {
        if (e.isRelease() || busy_) return;
        auto *ic = e.inputContext();
        auto *s = ic->propertyFor(&factory_);
        auto k = e.key();
        if (k.isModifier()) return;
        if (!held(k) || held(k) == KeyState::Shift) {
            auto c = Key::keySymToUnicode(k.sym());
            if (k.sym() == FcitxKey_BackSpace) {
                if (!s->typed.empty()) s->typed.pop_back();
                refresh(ic);
                return;
            }
            if (c >= 32 && c != 127) { add(ic, U32(1, c)); return; }
        }
        bool was = s->ours;
        s->forget();                     // the cursor went somewhere else
        if (was) refresh(ic);
    }

    void choose(KeyEvent &e) {
        auto *ic = e.inputContext();
        auto *s = ic->propertyFor(&factory_);
        auto k = e.rawKey();
        if (e.isRelease() && !paste_.empty() && (k.sym() == FcitxKey_Alt_L || k.sym() == FcitxKey_Alt_R || k.sym() == FcitxKey_Meta_L)) {
            if (target_.get() == ic) ask(paste_);
            paste_.clear();
        }
        if (s->shown.empty()) return;
        if (!e.isRelease() && k.sym() == FcitxKey_Escape && s->ours) { s->forget(); refresh(ic); return; }
        if (held(k) != KeyState::Alt || k.sym() < FcitxKey_1 || k.sym() > FcitxKey_3) return;
        size_t i = k.sym() - FcitxKey_1;
        if (i >= s->shown.size()) return;
        e.filterAndAccept();
        if (e.isRelease()) return;
        Clip c = s->shown[i];
        auto n = s->length;
        bool pre = s->preedit;
        busy_ = true;
        if (c.type || ask("copy " + c.id)) {
            if (pre) ic->reset();        // drops the unfinished conversion
            else erase(ic, n);
            if (c.type) ic->commitString(c.text);
            else {
                // Keys sent from here lose their Ctrl in Wayland apps such as Obsidian, which then type a "v".
                // So the shell presses the real ones, once Alt is up: together they would be Ctrl+Alt+V.
                bool term = ic->capabilityFlags().test(CapabilityFlag::Terminal) || ic->program().find("konsole") != std::string::npos;
                paste_ = term ? "paste 1" : "paste 0";
                target_ = ic->watch();
            }
        }
        s->forget();
        ic->inputPanel().reset();
        ic->updatePreedit();
        ic->updateUserInterface(UserInterfaceComponent::InputPanel);
        busy_ = false;
    }

    static void erase(InputContext *ic, size_t n) {
        if (ic->capabilityFlags().test(CapabilityFlag::SurroundingText) && ic->surroundingText().isValid() &&
            ic->surroundingText().cursor() >= n && ic->surroundingText().cursor() == ic->surroundingText().anchor()) {
            ic->deleteSurroundingText(-static_cast<int>(n), n);
            return;
        }
        for (; n; n--) {
            ic->forwardKey(Key(FcitxKey_BackSpace), false);
            ic->forwardKey(Key(FcitxKey_BackSpace), true);
        }
    }

    bool ask(const std::string &line) {
        int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
        sockaddr_un a{};
        a.sun_family = AF_UNIX;
        sock_.copy(a.sun_path, sizeof(a.sun_path) - 1);
        timeval t{0, 500000};
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof t);
        char b[8] = {};
        bool ok = !connect(fd, reinterpret_cast<sockaddr *>(&a), sizeof a) && write(fd, (line + "\n").c_str(), line.size() + 1) > 0 &&
                  read(fd, b, sizeof b - 1) > 0 && b[0] == 'o';
        close(fd);
        return ok;
    }

    Instance *instance_;
    LambdaInputContextPropertyFactory<State> factory_;
    std::vector<std::unique_ptr<HandlerTableEntry<EventHandler>>> watch_;
    std::string list_, sock_;
    timespec when_{};
    std::vector<Clip> clips_;
    bool busy_ = false;
    std::string paste_;            // to ask for when Alt is let go
    TrackableObjectReference<InputContext> target_;
};

class Factory : public AddonFactory {
    AddonInstance *create(AddonManager *m) override { return new Suggest(m->instance()); }
};

} // namespace

FCITX_ADDON_FACTORY(Factory)
