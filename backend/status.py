"""Volume, network and open windows for the top bar: told when they change, instead of being asked for every few seconds.

Everything runs on one thread with its own D-Bus connection, so that a slow answer never holds up the Super key.
"""
import json
import os
import subprocess
import sys
import threading
import time

import dbus
import dbus.mainloop

import th
import wm


class Status:
    def __init__(self, say):
        self.say = say
        self.want = {"volume", "net", "windows"}     # what may have changed
        self.asked = True                            # Tile Home wants an answer even if nothing did
        self.told = {}
        self.wake = threading.Event()
        self.wake.set()
        self.lock = threading.Lock()
        self.bus = None

    def start(self):
        threading.Thread(target=self.run, daemon=True).start()
        threading.Thread(target=self.hear_sound, daemon=True).start()
        try:                                         # on the main loop, like every other signal
            self.system = dbus.SystemBus()
            for name in ("StateChanged", "DeviceAdded", "DeviceRemoved"):
                self.system.add_signal_receiver(lambda *_a: self.changed("net"), name, bus_name="org.freedesktop.NetworkManager")
        except dbus.DBusException as e:
            print("status: no network news:", e.get_dbus_name(), file=sys.stderr, flush=True)

    def changed(self, *what, asked=False):
        with self.lock:
            self.want.update(what)
            self.asked = self.asked or asked
        self.wake.set()

    def ask(self):
        self.changed("volume", "net", "windows", asked=True)

    def hear_sound(self):
        while True:
            try:
                p = subprocess.Popen(["setpriv", "--pdeathsig", "TERM", "pactl", "subscribe"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                     stderr=subprocess.DEVNULL, text=True, env={**os.environ, "LC_ALL": "C"})
                for line in p.stdout:
                    if "on sink #" in line or "on server" in line:
                        self.changed("volume")
                p.wait()
            except OSError:
                pass
            time.sleep(10)                           # the sound server is starting again, or there is none
            self.changed("volume")

    def run(self):
        while True:
            self.wake.wait()
            time.sleep(0.1)                          # a slider sends many changes at once
            self.wake.clear()
            with self.lock:
                want, asked, self.want, self.asked = self.want, self.asked, set(), False
            try:
                self.tell(want, asked)
            except Exception as e:
                self.bus = None
                print("status:", repr(e), file=sys.stderr, flush=True)

    def tell(self, want, asked):
        now = {}
        if "volume" in want:
            now["volume"], now["muted"] = th.get_volume()
        if "net" in want:
            now["net"] = th.network()
        if "windows" in want:
            if not self.bus:
                self.bus = dbus.bus.BusConnection(dbus.bus.BusConnection.TYPE_SESSION, mainloop=dbus.mainloop.NULL_MAIN_LOOP)
            now["windows"] = wm.list_windows(self.bus)
        new = now if asked else {k: v for k, v in now.items() if self.told.get(k) != v}
        self.told.update(now)
        if new:
            self.say(json.dumps({"ev": "status", **new}, ensure_ascii=False))
