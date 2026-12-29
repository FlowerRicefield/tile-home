#!/usr/bin/python3
"""Bridge between the Godot UI (stdin/stdout lines) and shell.js inside KWin (D-Bus).

When the UI goes away, stdin closes and every window is put back as it was.
"""
import ctypes
import hashlib
import json
import os
import sys
import threading
from collections import deque

import dbus
import dbus.mainloop.glib
import dbus.service

import th

NAME = "org.tilehome.Shell"
HERE = os.path.dirname(os.path.abspath(__file__))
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

    def push(self, cmd):
        if cmd == "quick":
            quick_toggle()
            return
        if cmd == "settings":
            say('{"ev":"settings"}')
            cmd = "home"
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
        if s.startswith('{"ev":"keys"'):
            idle(lambda: mode("tile-home-keys", "keys.js", "true" in s))
            return
        if s.startswith('{"ev":"float"'):
            idle(lambda: mode("tile-home-float", "float.qml", "true" in s))
            return
        say(str(s))

    @dbus.service.method(NAME, out_signature="s", async_callbacks=("ok", "err"))
    def Next(self, ok, err):
        self.waiting = ok
        self.flush()

    @dbus.service.method(NAME, in_signature="s")
    def Send(self, cmd):
        self.push(str(cmd))


    # The quick settings panel (quick.qml). Slow work runs on a thread so that KWin's
    # window commands are never held up by it.
    @dbus.service.method(NAME, in_signature="b", out_signature="s", async_callbacks=("ok", "err"))
    def Quick(self, full, ok, err):
        def work():
            try:
                s = json.dumps(th.quick(bool(full)), ensure_ascii=False)
            except Exception as e:
                s = json.dumps({"error": str(e)})
            idle(lambda: ok(s))
        threading.Thread(target=work, daemon=True).start()

    @dbus.service.method(NAME, in_signature="ss", out_signature="s", async_callbacks=("ok", "err"))
    def Do(self, what, arg, ok, err):
        def work():
            try:
                th.quick_do(str(what), str(arg))
            finally:
                idle(lambda: ok(""))
        threading.Thread(target=work, daemon=True).start()


def quick_toggle():
    # The panel owns the shortcut; pressing it from here keeps a single way in.
    bus.get_object("org.kde.kglobalaccel", "/component/kwin").invokeShortcut(
        "TileHomeQuick", dbus_interface="org.kde.kglobalaccel.Component",
        reply_handler=lambda: None, error_handler=lambda e: None)


def scripting():
    return dbus.Interface(bus.get_object("org.kde.KWin", "/Scripting"), "org.kde.kwin.Scripting")


def fresh(path):
    """Copy a QML file to a folder named after its content.

    KWin outlives our updates and remembers both folder listings and compiled QML, so a
    file added or changed in a folder it has already read would fail to load or stay old.
    """
    with open(path, "rb") as f:
        data = f.read()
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
        sc.loadScript(path, name, signature="ss")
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


def finish():
    effect("unloadEffect", "tile_home_motion")
    for name in paused:
        effect("loadEffect", name)
    for name in ("tile-home-keys", "tile-home-float", "tile-home-quick", "tile-home-shell"):
        try:
            scripting().unloadScript(name, timeout=2)
        except dbus.DBusException:
            pass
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
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
dbus.mainloop.glib.threads_init()
bus = dbus.SessionBus()
shell = Shell(bus)

@CB
def beat(_):
    # Answer the pending call before D-Bus times it out; the script then asks again.
    shell.flush(force=True)
    return 1


glib.g_timeout_add(10000, beat, None)
for extra in ("tile-home-keys", "tile-home-float", "tile-home-quick"):
    scripting().unloadScript(extra)
# KWin's own animations would run on top of ours. The minimize ones could even get
# stuck when a window is brought straight back, leaving it drawn at its old size.
paused = [n for n in ("maximize", "squash", "magiclamp") if effect("isEffectLoaded", n)]
for n in paused:
    effect("unloadEffect", n)
effect("loadEffect", "tile_home_motion")
load("tile-home-shell", "shell.js")
load("tile-home-quick", "quick.qml")
threading.Thread(target=read_stdin, daemon=True).start()
glib.g_main_loop_run(glib.g_main_loop_new(None, 0))
