"""Looks after the parts of Tile Home while shell.py runs. A part that has stopped is started again without a
word; only when that does not help is the user told what is missing.

Checks run on their own thread and their own D-Bus connection, so that a slow answer never holds up the Super key.
"""
import json
import os
import sys
import threading
import time

import dbus
import dbus.mainloop

import lang
import supers

EVERY, PATIENCE, SLOWER = 10, 3, 60      # seconds; tries before the user hears of it; seconds between later tries
NAMES = {"windows": "ウィンドウの配置", "super": "Superキー", "osd": "音量と通知の表示", "panels": "クイック設定とトレイ",
         "clips": "クリップボードの履歴", "find": "検索バー", "base": "Tile Homeの土台"}


class Health:
    def __init__(self, parts, idle, tell, log):
        """parts: {name: (is it well?, start it again)}. The first runs on our thread, the second through idle()."""
        self.parts, self.idle, self.tell, self.log = parts, idle, tell, log
        self.bad = {}                     # name: tries so far
        self.next_try = {}
        self.lock = threading.Lock()
        self.bus = None

    def start(self, wait=20):
        threading.Thread(target=self.run, args=(wait,), daemon=True).start()

    def run(self, wait):
        time.sleep(wait)
        while True:
            self.look()
            time.sleep(EVERY)

    # --- what the checks ask

    def ask(self, service, path, iface, method, *a):
        if not self.bus:
            self.bus = dbus.bus.BusConnection(dbus.bus.BusConnection.TYPE_SESSION, mainloop=dbus.mainloop.NULL_MAIN_LOOP)
        return self.bus.get_object(service, path, introspect=False).get_dbus_method(method, iface)(*a, timeout=5)

    def loaded(self, *names):
        return all(self.ask("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "isScriptLoaded", n) for n in names)

    def keys_ours(self):
        infos = self.ask("org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component", "allShortcutInfos")
        have = {str(i[0]): [int(k) for k in i[6]] for i in infos}
        return all(k in have.get(n, []) for n, k in supers.OURS.items())

    # --- looking and mending

    def well(self, name):
        try:
            return bool(self.parts[name][0]())
        except dbus.DBusException as e:
            self.bus = None
            print("health:", name, e.get_dbus_name(), file=sys.stderr, flush=True)
            return None                   # KWin did not answer: nothing can be said about the part itself
        except Exception as e:
            print("health:", name, repr(e), file=sys.stderr, flush=True)
            return False

    def look(self, now=False):
        """Returns {name: well?}. now: the user asks, so nothing waits for its next turn."""
        with self.lock:
            res = {}
            for name in self.parts:
                ok = self.well(name)
                res[name] = ok is not False
                if ok is None:
                    continue
                if ok:
                    if name in self.bad:
                        note(self.log, name)
                        print("health: mended", name, file=sys.stderr, flush=True)
                        del self.bad[name]
                    continue
                if not now and time.monotonic() < self.next_try.get(name, 0):
                    continue
                n = self.bad[name] = self.bad.get(name, 0) + 1
                self.next_try[name] = time.monotonic() + (SLOWER if n > PATIENCE else 0)
                print("health:", name, "has stopped, try", n, file=sys.stderr, flush=True)
                self.idle(self.parts[name][1])
                if n == PATIENCE + 1:
                    self.idle(lambda name=name: self.tell(lang.t("いま使えません: %s。直し続けています") % lang.t(NAMES[name])))
            return res

    def report(self):
        res = self.look(now=True)
        if not all(res.values()):         # give what was just started a moment, then look again
            time.sleep(2.5)
            res = self.look()
        return {"parts": [{"name": lang.t(NAMES["base"]), "ok": True}] + [{"name": lang.t(NAMES[n]), "ok": ok} for n, ok in res.items()],
                "mended": recent(self.log)}


def note(log, name):
    """One line for each repair, the last hundred."""
    try:
        lines = open(log).read().splitlines()[-99:] if os.path.exists(log) else []
        with open(log + ".new", "w") as f:
            f.write("\n".join(lines + [f"{int(time.time())} {name}"]) + "\n")
        os.replace(log + ".new", log)
    except (OSError, UnicodeDecodeError):
        pass


def recent(log):
    res = []
    try:
        for line in reversed(open(log).read().splitlines()):
            at, _, name = line.partition(" ")
            if time.time() - int(at) < 7 * 86400 and name in NAMES and len(res) < 5:
                res.append({"at": time.strftime("%-m/%-d %-H:%M", time.localtime(int(at))), "name": lang.t(NAMES[name])})
    except (OSError, ValueError):
        pass
    return res
