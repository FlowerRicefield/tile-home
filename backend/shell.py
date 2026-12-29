#!/usr/bin/python3
"""Bridge between the Godot UI (stdin/stdout lines) and shell.js inside KWin (D-Bus).

When the UI goes away, stdin closes and every window is put back as it was.
"""
import ctypes
import os
import sys
import threading
from collections import deque

import dbus
import dbus.mainloop.glib
import dbus.service

NAME = "org.tilehome.Shell"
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
        say(str(s))

    @dbus.service.method(NAME, out_signature="s", async_callbacks=("ok", "err"))
    def Next(self, ok, err):
        self.waiting = ok
        self.flush()

    @dbus.service.method(NAME, in_signature="s")
    def Send(self, cmd):
        self.push(str(cmd))


def scripting():
    return dbus.Interface(bus.get_object("org.kde.KWin", "/Scripting"), "org.kde.kwin.Scripting")


def finish():
    try:
        scripting().unloadScript("tile-home-shell", timeout=2)
    except dbus.DBusException:
        pass
    os._exit(0)


def read_stdin():
    def later(cmd):
        def cb(_):
            shell.push(cmd)
            return 0
        f = CB(cb)
        keep.append(f)
        glib.g_idle_add(f, None)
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
sc = scripting()
sc.unloadScript("tile-home-shell")
n = int(sc.loadScript(os.path.join(os.path.dirname(os.path.abspath(__file__)), "shell.js"), "tile-home-shell", signature="ss"))


@CB
def beat(_):
    # Answer the pending call before D-Bus times it out; the script then asks again.
    shell.flush(force=True)
    return 1


glib.g_timeout_add(10000, beat, None)
dbus.Interface(bus.get_object("org.kde.KWin", f"/Scripting/Script{n}"), "org.kde.kwin.Script").run(
    reply_handler=lambda: None, error_handler=lambda e: say('{"ev":"error"}'))
threading.Thread(target=read_stdin, daemon=True).start()
glib.g_main_loop_run(glib.g_main_loop_new(None, 0))
