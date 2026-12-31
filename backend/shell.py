#!/usr/bin/python3
"""Bridge between the Godot UI (stdin/stdout lines) and shell.js inside KWin (D-Bus).

When the UI goes away, stdin closes and every window is put back as it was.
"""
import ctypes
import faulthandler
import hashlib
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.parse
from collections import deque

CACHE = os.environ.get("TILE_HOME_CACHE") or os.path.expanduser("~/.cache/tile-home")
LOG = os.path.join(CACHE, "shell.log")


def keep_log():
    """Nobody reads our stderr, so errors go to a file."""
    try:
        os.makedirs(CACHE, exist_ok=True)
        big = os.path.exists(LOG) and os.path.getsize(LOG) > 200000
        f = open(LOG, "w" if big else "a", buffering=1)
        os.dup2(f.fileno(), 2)
        faulthandler.enable()
        print(time.strftime("== %Y-%m-%d %H:%M:%S started, pid ") + str(os.getpid()), file=sys.stderr, flush=True)
    except OSError:
        pass


keep_log()                # before the rest: a missing package has to show up in there
import dbus
import dbus.mainloop.glib
import dbus.service

import notes
import find
import lang
import pad
import supers
import ring
import th
import tray

NAME = "org.tilehome.Shell"
HERE = os.path.dirname(os.path.abspath(__file__))
PAUSED = os.path.join(th.CACHE, "paused")     # KWin effects to put back, also after a crash


glib = ctypes.CDLL("libglib-2.0.so.0")
glib.g_main_loop_new.restype = ctypes.c_void_p
glib.g_main_loop_run.argtypes = [ctypes.c_void_p]
CB = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_void_p)
glib.g_idle_add.argtypes = [CB, ctypes.c_void_p]
glib.g_timeout_add.argtypes = [ctypes.c_uint, CB, ctypes.c_void_p]


def say(line):
    try:
        sys.stdout.write(line + "\n")
        sys.stdout.flush()
    except OSError:
        pass


class Shell(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(dbus.service.BusName(NAME, bus, do_not_queue=True), "/Shell")
        self.queue = deque()
        self.waiting = None
        self.shows = deque()      # for osd.qml
        self.showing = None
        self.away = False         # the plain KDE desktop is showing
        self.front = None
        self.front_id = ""
        self.osk = False
        self.page = "home"
        self.super_at = 0
        self.find_ready = self.find_wanted = False
        self.keys_on = None
        self.line = {"on": False, "rects": []}

    def push(self, cmd):
        if cmd in ("toggle", "guide"):    # Super, home button of a pad
            now = time.monotonic()
            twice = now - self.super_at < 0.4
            self.super_at = 0 if twice else now
            if twice:
                say('{"ev":"all"}')
                cmd = "home"              # also when an app is only just coming back
        if cmd == "guide":
            if self.front is None and not self.away:
                say('{"ev":"again"}')
                return
            cmd = "home"
        if cmd == "find":
            self.find_open()
            return
        if cmd in ("quick", "tray"):
            panel_toggle("TileHomeQuick" if cmd == "quick" else "TileHomeTray")
            return
        if cmd == "settings":
            say('{"ev":"settings"}')
            cmd = "home"
        if cmd == "tasks":
            say('{"ev":"tasks"}')
            if self.front is None and not self.away:
                return            # home is already in front
            cmd = "home"
        if cmd.startswith("page:"):
            say(json.dumps({"ev": "page", "page": cmd[5:]}))
            if self.front is None and not self.away:
                return
            cmd = "home"
        if cmd.startswith("tile:"):
            say(json.dumps({"ev": "tile", "n": int(cmd[5:])}))
            return
        if cmd.startswith("super:"):
            super_key(cmd[6:] == "1")
            return
        if cmd.startswith("where:"):
            self.page = cmd[6:]
            if self.page == "clips":
                pads.ready_keys()
            self.at_tiles()
            return
        if cmd.startswith("paste:"):
            self.paste(cmd[6:])
            return
        if cmd == "cursor":
            pads.set_cursor(not pads.cursor)
            return
        if cmd == "shot":
            threading.Thread(target=screenshot, daemon=True).start()
            return
        if cmd.startswith("type:"):
            pads.type(*map(int, cmd[5:].split(":")))
            return
        if cmd == "ime":
            bus.call_async("org.fcitx.Fcitx5", "/controller", "org.fcitx.Fcitx.Controller1", "Toggle", "", (), None, None)
            return
        if cmd.startswith("osk"):
            on = not self.osk if cmd == "osk" else cmd[4:] == "1"
            if on == self.osk:
                return
            self.osk = on
            mode("tile-home-osk", "osk.qml", on)
            cmd = f"osk:{int(on)}"        # shell.js: the pointer must not pick another app meanwhile
        if cmd.startswith("buzz:"):
            pads.buzz(cmd[5:])
            return
        if cmd.startswith("pad:"):
            strength, swap = cmd[4:].split(":")
            pads.configure(int(strength), swap == "1")
            return
        self.queue.append(cmd)
        self.flush()

    def flush(self, force=False):
        if self.waiting and (self.queue or force):
            reply, self.waiting = self.waiting, None
            reply(self.queue.popleft() if self.queue else "")

    @dbus.service.method(NAME, in_signature="s")
    def Event(self, s):
        if s == '{"ev":"bye"}':
            finish()
        if s.startswith('{"ev":"float"'):
            idle(lambda: mode("tile-home-float", "float.qml", "true" in s))
            return
        if s.startswith('{"ev":"rim"'):
            e = json.loads(s)
            pads.at_rim(e["x"], e["y"])
            return
        self.watch(json.loads(s))
        if s.startswith('{"ev":"front"'):
            return
        say(str(s))

    @dbus.service.method(NAME, out_signature="s", async_callbacks=("ok", "err"))
    def Next(self, ok, err):
        self.waiting = ok
        self.flush()

    @dbus.service.method(NAME, in_signature="s")
    def Send(self, cmd):
        self.push(str(cmd))


    def watch(self, e):
        """Keep track of what is in front."""
        if e["ev"] == "layout":
            line = {"on": bool(e.get("line")), "rects": e.get("rects") or []}
            if line != self.line and (line["on"] or self.line["on"]):
                self.line = line
                self.show(t="line", dark=dark(), **line)
        if e["ev"] in ("stage", "home", "desktop"):
            self.away = e["ev"] == "desktop"
            if self.away:
                self.show(t="clear")
        if e["ev"] in ("home", "desktop"):
            self.front = None
            pads.front("")
            pads.game = False
            self.app_keys()
        elif e["ev"] in ("stage", "front"):
            self.front = now = (e["cls"], e["full"])
            self.front_id = e.get("id", "")
            pads.front(e["cls"])
            if e["cls"].startswith("steam_app_"):
                pads.game = True
                self.app_keys()
                return

            def work():
                game = th.is_game(*now)
                if self.front == now:
                    pads.game = game
                    idle(self.app_keys)
            threading.Thread(target=work, daemon=True).start()

    def paste(self, wid, tries=30):
        """Ctrl+V in that window, once it is in front again."""
        def go(_):
            if self.front is None or self.front_id != wid:
                if tries:
                    self.paste(wid, tries - 1)
            else:
                term = re.search(r"konsole|terminal|kitty|alacritty|foot|wezterm|ghostty|ptyxis|xterm", self.front[0], re.I)
                after(250, lambda _: pads.keys(47, True, bool(term)) or 0)
            return 0
        after(60, go)

    def at_tiles(self):
        pads.tiles = self.page == "home" and self.front is None and not self.away

    def app_keys(self):
        self.at_tiles()
        on = not pads.game and not self.away
        if on != self.keys_on:
            self.keys_on = on
            mode("tile-home-keys", "keys.js", on)

    # Things to show on top of everything (osd.qml): volume, notifications, short messages.
    def show(self, **e):
        if e["t"] == "osd" and self.shows and self.shows[-1]["t"] == "osd":
            self.shows.pop()
        if e["t"] == "line":
            self.shows = deque(s for s in self.shows if s["t"] != "line")
        self.shows.append(e)
        self.flush_show()

    def flush_show(self, force=False):
        if self.showing and (self.shows or force):
            reply, self.showing = self.showing, None
            reply(json.dumps(self.shows.popleft(), ensure_ascii=False) if self.shows else "")

    @dbus.service.method(NAME, out_signature="s", async_callbacks=("ok", "err"))
    def Show(self, ok, err):
        self.showing = ok
        self.flush_show()

    # The search bar (find.qml) runs in its own process, started on first use and kept.
    @dbus.service.signal(NAME, signature="s")
    def FindOpen(self, s):
        pass

    def find_open(self):
        global finder
        if finder and finder.poll() is None and self.find_ready:
            self.FindOpen(json.dumps({"dark": dark(), "full": bool(self.front and self.front[1])}))
            return
        self.find_wanted = True
        if not finder or finder.poll() is not None:
            finder_start()

    @dbus.service.method(NAME)
    def FindReady(self):
        self.find_ready = True
        if self.find_wanted:
            self.find_wanted = False
            self.find_open()

    @dbus.service.method(NAME, in_signature="s")
    def FindState(self, on):
        """The grip between two apps lies above everything, so also above the search bar."""
        if self.line["on"]:
            self.show(t="line", dark=dark(), **{**self.line, "on": on != "1"})

    @dbus.service.method(NAME, in_signature="s", out_signature="s", async_callbacks=("ok", "err"))
    def Find(self, q, ok, err):
        def work():
            try:
                s = json.dumps(find.find(str(q)), ensure_ascii=False)
            except Exception as e:
                print("find:", repr(e), file=sys.stderr, flush=True)
                s = "[]"
            s = s.encode("utf-8", "replace").decode()
            idle(lambda: ok(s))
        threading.Thread(target=work, daemon=True).start()

    @dbus.service.method(NAME, in_signature="s")
    def FindDo(self, s):
        e = json.loads(s)
        if e["what"] == "ai":
            a = find.hermes()
            if not a:
                return
            path = find.ask(e["text"])
            e["id"] = a["id"]

            def check(_):
                if os.path.exists(path):          # nobody took it: do not send it much later
                    os.remove(path)
                    say(json.dumps({"ev": "toast", "text": lang.t("Hermesに送れませんでした")}))
                return 0
            after(90000, check)
        say(json.dumps({**e, "ev": "found", "front": self.front is not None or self.away}, ensure_ascii=False))

    # The quick settings panel (quick.qml). Slow work runs on a thread so that KWin's
    # window commands are never held up by it.
    @dbus.service.method(NAME, in_signature="b", out_signature="s", async_callbacks=("ok", "err"))
    def Quick(self, full, ok, err):
        def work():
            try:
                q = th.quick(bool(full))
                q["dnd"] = center.dnd
                q["notes"] = [{k: n[k] for k in ("id", "app", "title", "body", "pic")} for n in center.past[:3]]
                s = json.dumps(q, ensure_ascii=False)
            except Exception as e:
                s = json.dumps({"error": str(e)})
            idle(lambda: ok(s))
        threading.Thread(target=work, daemon=True).start()

    @dbus.service.method(NAME, in_signature="ssi", out_signature="s", async_callbacks=("ok", "err"))
    def Tray(self, what, key, i, ok, err):
        def work():
            try:
                s = tray_answer(str(what), str(key), int(i))
            except Exception:
                s = {"rows": [{"type": "none", "label": lang.t("応答がありませんでした"), "enabled": False}], "key": str(key)}
            s["dark"] = dark()
            idle(lambda: ok(json.dumps(s, ensure_ascii=False)))
        threading.Thread(target=work, daemon=True).start()

    @dbus.service.method(NAME, in_signature="ss", out_signature="s", async_callbacks=("ok", "err"))
    def Do(self, what, arg, ok, err):
        if what.startswith("note") or what == "dnd":
            center.do(str(what), str(arg))
            ok("")
            return
        def work():
            try:
                th.quick_do(str(what), str(arg))
            finally:
                idle(lambda: ok(""))
        threading.Thread(target=work, daemon=True).start()


class Center(dbus.service.Object):
    """Receives a copy of every notification; Plasma stays the notification service."""

    def __init__(self, bus):
        super().__init__(bus, "/NotificationWatcher")
        self.past = []            # newest first
        self.flag = os.path.join(th.CACHE, "dnd")
        self.dnd = os.path.exists(self.flag)
        bus.watch_name_owner("org.freedesktop.Notifications", lambda o: o and self.register())
        bus.add_signal_receiver(lambda icon, v, top, text: self.osd(icon, text, v, top), "osdProgress", "org.kde.osdService")
        bus.add_signal_receiver(lambda icon, text: self.osd(icon, text), "osdText", "org.kde.osdService")

    def server(self, iface="org.kde.NotificationManager"):
        return dbus.Interface(bus.get_object("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                             introspect=False), iface)

    def register(self):
        self.server().RegisterWatcher(reply_handler=lambda: None, error_handler=lambda e: None)

    def osd(self, icon, text, value=-1, top=100):
        if not shell.away:
            shell.show(t="osd", icon=str(icon), text=str(text), value=int(value), top=int(top), dark=dark())

    @dbus.service.method("org.kde.NotificationWatcher", in_signature="ususssasa{sv}i")
    def Notify(self, nid, app, replaces, icon, title, body, actions, hints, timeout):
        if hints.get("x-kde-eventId") == "inhibitionSummary":
            return                # Plasma's "you missed some"; they were shown here
        def work():
            n = notes.make(nid, app, icon, title, body, actions, hints)
            idle(lambda: self.arrived(n))
        threading.Thread(target=work, daemon=True).start()

    @dbus.service.method("org.kde.NotificationWatcher", in_signature="u")
    def CloseNotification(self, nid):
        shell.show(t="gone", id=int(nid))

    def arrived(self, n):
        self.past = [n] + [o for o in self.past if o["id"] != n["id"]][:19]
        quiet = (self.dnd or pads.game or not n["popup"]) and not n["urgent"]
        if shell.away or quiet:
            return
        shell.show(**n, dark=dark())
        if not pads.game:
            pads.buzz("note")

    def do(self, what, arg):
        if what == "dnd":
            self.dnd = arg == "on"
            if self.dnd:
                open(self.flag, "w").close()
            elif os.path.exists(self.flag):
                os.remove(self.flag)
            return
        if what == "noteclear":
            self.past.clear()
            return
        nid = int(what.split(":")[1])
        n = next((n for n in self.past if n["id"] == nid), None)
        self.past = [o for o in self.past if o["id"] != nid]
        quiet = {"reply_handler": lambda *a: None, "error_handler": lambda e: None}
        if what.startswith("noteclose:"):
            self.server("org.freedesktop.Notifications").CloseNotification(dbus.UInt32(nid), **quiet)
            return
        if not n:
            return
        if arg or n["default"]:
            self.server().InvokeAction(dbus.UInt32(nid), arg or "default", **quiet)
        if not arg or n["default"]:
            threading.Thread(target=self.bring, args=(n["appid"].removesuffix(".desktop").lower(),), daemon=True).start()

    def bring(self, appid):
        """Show the app the notification came from, if it has a window."""
        r = subprocess.run([sys.executable, os.path.join(HERE, "th.py"), "windows"], capture_output=True, text=True)
        for w in json.loads(r.stdout or "{}").get("windows", []):
            c = w["cls"].lower()
            if appid and (c == appid or appid.endswith("." + c)):
                idle(lambda: shell.push("activate:" + w["id"]))
                return


def tray_answer(what, key, i):
    """What tray.qml shows next."""
    b = tray.connect()
    try:
        if what == "press" and not next((t["only"] for t in tray.items(b) if t["key"] == key), False) and tray.press(b, key):
            return {"close": True}
        if what == "choose":
            tray.choose(b, key, i)
            return {"close": True}
        if what == "list":
            rows = [{"type": "app", "key": t["key"], "label": t["name"], "note": t["sub"], "own": t["own"], "menu": t["menu"],
                     "pic": "file://" + urllib.parse.quote(t["icon"]) if t["icon"] else ""} for t in tray.items(b)]
            return {"key": "", "rows": rows or [{"type": "none", "label": lang.t("常駐しているアプリはありません"), "enabled": False}]}
        title = what[5:] or next((t["name"] for t in tray.items(b) if t["key"] == key), "")
        return {"key": key, "title": title, "rows": tray.menu(b, key, i)
                or [{"type": "none", "label": lang.t("メニューはありません"), "enabled": False}]}
    finally:
        b.close()


def dark():
    try:
        with open(os.path.join(find.HOME, ".config/tile-home/config.json")) as f:
            return bool(json.load(f).get("dark"))
    except Exception:
        return False


ring_lock = threading.Lock()


def round_pointer(on):
    with ring_lock:
        if on == pads.cursor:          # not switched again meanwhile
            ring.use(on)


def screenshot():
    base = os.environ.get("TILE_HOME_FILES")
    base = base + "/画像" if base else th.run(["xdg-user-dir", "PICTURES"]).strip() or os.path.expanduser("~")
    path = os.path.join(base, lang.t("スクリーンショット"), time.strftime("%Y-%m-%d_%H-%M-%S.png"))
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        subprocess.run(["spectacle", "-b", "-n", "-f", "-o", path], capture_output=True, timeout=15)
    except (OSError, subprocess.TimeoutExpired):
        pass
    ok, copied = os.path.exists(path), False
    if ok:
        try:
            p = subprocess.Popen(["/usr/bin/python3", os.path.join(os.path.dirname(os.path.abspath(__file__)), "clip.py"), path],
                                 stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True)
            copied = p.stdout.readline().strip() == b"ready"
            threading.Thread(target=p.wait, daemon=True).start()
        except OSError:
            pass
    idle(lambda: shell.show(t="shot", ok=ok, copied=copied, dark=dark()))


def pad_event(what):
    def go():
        if what.startswith("cursor:"):
            on = what[-1] == "1"
            say(json.dumps({"ev": "cursor", "on": on}))
            shell.push("rim:" + what[-1])
            if not on:
                shell.push("osk:0")
            threading.Thread(target=round_pointer, args=(on,), daemon=True).start()
            shell.show(t="cursor", on=on, swap=pads.swap, dark=dark())
        else:
            shell.push(what)
    idle(go)


def panel_toggle(name):
    # The panel owns the shortcut; pressing it from here keeps a single way in.
    bus.get_object("org.kde.kglobalaccel", "/component/kwin").invokeShortcut(
        name, dbus_interface="org.kde.kglobalaccel.Component",
        reply_handler=lambda: None, error_handler=lambda e: None)


def scripting():
    return dbus.Interface(bus.get_object("org.kde.KWin", "/Scripting"), "org.kde.kwin.Scripting")


def fresh(path):
    """Copy a QML file to a folder named after its content.

    KWin outlives our updates and remembers both folder listings and compiled QML, so a
    file added or changed in a folder it has already read would fail to load or stay old.
    """
    with open(path, encoding="utf-8") as f:
        data = lang.render(f.read()).encode()
    folder = os.path.join(th.CACHE, "qml", hashlib.md5(data).hexdigest())
    copy = os.path.join(folder, os.path.basename(path))
    if not os.path.exists(copy):
        os.makedirs(folder, exist_ok=True)
        with open(copy + ".tmp", "wb") as f:
            f.write(data)
        os.replace(copy + ".tmp", copy)
    return copy


def load(name, file):
    sc = scripting()
    sc.unloadScript(name)
    path = os.path.join(HERE, file)
    if file.endswith(".qml"):
        sc.loadDeclarativeScript(fresh(path), name, signature="ss")
    else:
        sc.loadScript(fresh(path), name, signature="ss")
    # Not /Scripting/Script<n>.run: KWin reuses those numbers after an unload, so
    # they can point at someone else's script. start() runs whatever is not running yet.
    sc.start(reply_handler=lambda: None, error_handler=lambda e: say('{"ev":"error"}'))


def mode(name, file, on):
    """Small extras that exist only while they are needed."""
    try:
        if on:
            load(name, file)
        else:
            scripting().unloadScript(name)
    except dbus.DBusException:
        pass


def effect(method, name):
    try:
        return dbus.Interface(bus.get_object("org.kde.KWin", "/Effects"), "org.kde.kwin.Effects").get_dbus_method(
            method)(name, timeout=2)
    except dbus.DBusException:
        return False


finder = None


def finder_start():
    global finder
    shell.find_ready = False
    qml = next((p for p in ("/usr/lib/qt6/bin/qml", "/usr/lib64/qt6/bin/qml") if os.path.exists(p)), "qml6")
    env = {**os.environ, "QT_WAYLAND_DISABLE_WINDOWDECORATION": "1", "QT_FORCE_STDERR_LOGGING": "1", "QT_QUICK_CONTROLS_STYLE": "Basic"}
    env.pop("QT_WAYLAND_SHELL_INTEGRATION", None)
    try:
        finder = subprocess.Popen(["setpriv", "--pdeathsig", "TERM", qml, fresh(os.path.join(HERE, "find.qml"))], env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    except OSError as e:
        print("find.qml:", e, file=sys.stderr, flush=True)


def super_key(on):
    """Hand the Super key to Tile Home, or back to KDE."""
    global super_on
    super_on = on
    if on:
        mode("tile-home-super", "super.js", True)
        super_take(20)
        return
    try:
        superkeys.give_back()
    except dbus.DBusException:
        pass
    mode("tile-home-super", "super.js", False)


def super_take(tries):
    def go(_):
        if super_on:
            try:
                ready = superkeys.take()
            except dbus.DBusException:
                ready = False
            if not ready and tries > 1:
                super_take(tries - 1)
        return 0
    after(200, go)


def after(ms, fn):
    f = CB(fn)
    keep_timers.append(f)
    del keep_timers[:-50]
    glib.g_timeout_add(ms, f, None)


def watch_apps():
    """Tell Tile Home when an app was installed or removed: by pacman, Flatpak, Steam or by hand."""
    def look():
        now = []
        for base in th.data_dirs():
            for dp, _dns, _fns in os.walk(os.path.join(base, "applications")):
                try:
                    now.append((dp, os.stat(dp).st_mtime_ns))
                except OSError:
                    pass
        try:
            now.append(sorted(g["id"] for g in th.list_steam()))
        except Exception:
            pass
        return now
    told = last = look()
    while True:
        time.sleep(3)
        now = look()
        if now != told and now == last:        # an installation still going on is waited for
            told = now
            say('{"ev":"apps"}')
        last = now


clip_keeper = None


def keep_clips():
    """The clipboard history runs on its own, so that nothing here can take the clipboard down."""
    global clip_keeper
    while True:
        try:
            clip_keeper = subprocess.Popen(["/usr/bin/python3", os.path.join(os.path.dirname(os.path.abspath(__file__)), "clips.py"), "daemon"],
                                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, text=True)
            pads.ready_keys()
            for line in clip_keeper.stdout:         # a suggestion was chosen while typing
                if line.startswith("paste"):
                    time.sleep(0.05)
                    pads.keys(47, True, line.split()[1:] == ["1"])
            clip_keeper.wait()
        except OSError:
            pass
        time.sleep(3)


def finish():
    if clip_keeper:
        clip_keeper.terminate()
    ring.use(False)
    if super_on:
        super_key(False)
    effect("unloadEffect", "tile_home_motion")
    for name in paused:
        effect("loadEffect", name)
    if os.path.exists(PAUSED):
        os.remove(PAUSED)
    for name in ("tile-home-keys", "tile-home-osk", "tile-home-float", "tile-home-quick", "tile-home-tray", "tile-home-osd", "tile-home-shell"):
        try:
            scripting().unloadScript(name, timeout=2)
        except dbus.DBusException:
            pass
    if finder and finder.poll() is None:
        finder.terminate()
    os._exit(0)


def idle(fn):
    """Run fn on the D-Bus thread once it is free."""
    def cb(_):
        fn()
        return 0
    f = CB(cb)
    keep.append(f)
    del keep[:-200]
    glib.g_idle_add(f, None)


def read_stdin():
    def later(cmd):
        idle(lambda: shell.push(cmd))
    for line in sys.stdin:
        if line.strip():
            later(line.strip())
    later("quit")
    threading.Timer(3, os._exit, [1]).start()


keep = []
keep_timers = []
super_on = False
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
dbus.mainloop.glib.threads_init()
bus = dbus.SessionBus()
pads = pad.Pads(pad_event)
shell = Shell(bus)
center = Center(bus)
superkeys = supers.Supers(bus)

@CB
def beat(_):
    # Answer the pending call before D-Bus times it out; the script then asks again.
    shell.flush(force=True)
    shell.flush_show(force=True)
    return 1


glib.g_timeout_add(10000, beat, None)
for extra in ("tile-home-keys", "tile-home-osk", "tile-home-float", "tile-home-quick", "tile-home-tray", "tile-home-osd"):
    scripting().unloadScript(extra)
# KWin's own animations would run on top of ours. The minimize ones could even get
# stuck when a window is brought straight back, leaving it drawn at its old size.
paused = [n for n in ("maximize", "squash", "magiclamp") if effect("isEffectLoaded", n)]
try:
    paused += [n for n in open(PAUSED).read().split() if n not in paused]    # the last run crashed
except OSError:
    pass
with open(PAUSED, "w") as f:
    f.write(" ".join(paused))
for n in paused:
    effect("unloadEffect", n)
effect("loadEffect", "tile_home_motion")
load("tile-home-shell", "shell.js")
load("tile-home-quick", "quick.qml")
load("tile-home-tray", "tray.qml")
load("tile-home-osd", "osd.qml")
ring.use(False)          # in case the last run ended in the middle of cursor mode
pads.start()
shell.app_keys()
# Plasma registers its shortcuts whenever it starts, which at login may be after us.
bus.watch_name_owner("org.kde.plasmashell", lambda o: o and after(6000, lambda _: super_take(1) or 0))
threading.Thread(target=read_stdin, daemon=True).start()
threading.Thread(target=keep_clips, daemon=True).start()
if not os.environ.get("TILE_HOME_FILES") or os.environ.get("TILE_HOME_WATCH"):
    threading.Thread(target=watch_apps, daemon=True).start()
after(4000, lambda _: 0 if finder else finder_start() or 0)     # ready before it is first asked for
glib.g_main_loop_run(glib.g_main_loop_new(None, 0))
