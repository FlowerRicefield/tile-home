"""Where Plasma's own shell (plasmashell) is not running, two of its jobs are done here: taking notifications, and
showing the volume and the like. As soon as it appears it gets both back.

Its name, org.kde.plasmashell, is never taken: plasmashell would then refuse to start, just when it may be needed.
What is sent to that name is only listened to."""
import json
import subprocess
import sys
import threading
import time

import dbus
import dbus.service

import lang

NAME = "org.freedesktop.Notifications"
OSD = "org.kde.osdService"
EXPIRED, DISMISSED, CLOSED = 1, 2, 3
ON_SCREEN = 8000                 # ms; a card is up for 7 s (osd.qml), and its buttons must work that long


class Server(dbus.service.Object):
    """The notification service itself. center (shell.py) shows them and keeps the last ones."""

    def __init__(self, bus, center, after):
        super().__init__(bus, "/org/freedesktop/Notifications")
        self.me, self.center, self.after = bus.get_unique_name(), center, after
        self.last = int(time.time()) % 1000000 * 100      # an app may still hold a number from before a restart
        self.live = {}                                    # id: [times shown, stays after an action]

    @dbus.service.method(NAME, in_signature="susssasa{sv}i", out_signature="u")
    def Notify(self, app, replaces, icon, title, body, actions, hints, timeout):
        nid = int(replaces)
        if nid not in self.live:
            self.last += 1
            nid = self.last
        times = self.live.get(nid, [0])[0] + 1
        self.live[nid] = [times, bool(hints.get("resident", False))]
        self.center.Notify(nid, app, replaces, icon, title, body, actions, hints, timeout)
        passing = bool(hints.get("transient", False))
        if timeout > 0 or passing:
            self.after(max(int(timeout), ON_SCREEN), lambda _: self.expire(nid, times, passing))
        return dbus.UInt32(nid)

    def expire(self, nid, times, passing):
        if self.live.get(nid, [0])[0] == times:           # not shown anew meanwhile
            self.center.stale(nid, passing)
            self.gone(nid, EXPIRED)

    def gone(self, nid, reason):
        if self.live.pop(nid, None):
            self.NotificationClosed(dbus.UInt32(nid), dbus.UInt32(reason))

    @dbus.service.method(NAME, in_signature="u", sender_keyword="sender")
    def CloseNotification(self, nid, sender=None):
        if int(nid) in self.live:
            if sender != self.me:
                self.center.stale(int(nid), True)
                self.center.CloseNotification(nid)
            self.gone(int(nid), DISMISSED if sender == self.me else CLOSED)

    @dbus.service.method(NAME, out_signature="as")
    def GetCapabilities(self):
        return ["body", "body-markup", "icon-static", "actions", "persistence", "x-kde-display-appname"]

    @dbus.service.method(NAME, out_signature="ssss")
    def GetServerInformation(self):
        return "Tile Home", "Tile Home", "1", "1.2"

    @dbus.service.signal(NAME, signature="uu")
    def NotificationClosed(self, nid, reason):
        pass

    @dbus.service.signal(NAME, signature="us")
    def ActionInvoked(self, nid, key):
        pass

    # What center asks of Plasma, answered here in the same way.
    @dbus.service.method("org.kde.NotificationManager")
    def RegisterWatcher(self):
        pass

    @dbus.service.method("org.kde.NotificationManager", in_signature="us")
    def InvokeAction(self, nid, key):
        nid = int(nid)
        if nid in self.live:
            self.ActionInvoked(dbus.UInt32(nid), key)
            if not self.live[nid][1]:
                self.gone(nid, DISMISSED)


def osd(member, data):
    """What plasmashell would show: (icon, text, value, top), or None."""
    v = data[0] if data else None
    if member in ("volumeChanged", "mediaPlayerVolumeChanged"):
        top = data[1] if member == "volumeChanged" and len(data) > 1 else 100
        return "audio-volume-high" if v > 0 else "audio-volume-muted", "", max(0, v), top
    if member == "microphoneVolumeChanged":
        return "microphone-sensitivity-high" if v > 0 else "microphone-sensitivity-muted", "", max(0, v), 100
    if member in ("screenBrightnessChanged", "brightnessChanged", "keyboardBrightnessChanged"):
        return "brightness", "", max(0, v), 100
    if member == "showText":
        return data[0], data[1], -1, 100
    if member == "kbdLayoutChanged":
        return "keyboard", v, -1, 100
    if member == "powerProfileChanged":
        name = {"power-saver": lang.t("省電力"), "balanced": lang.t("バランス"), "performance": lang.t("高パフォーマンス")}.get(v)
        return ("info", name, -1, 100) if name else None
    words = {"touchpadEnabledChanged": (lang.t("タッチパッド: オン"), lang.t("タッチパッド: オフ")),
             "wifiEnabledChanged": (lang.t("Wi-Fi: オン"), lang.t("Wi-Fi: オフ")),
             "bluetoothEnabledChanged": (lang.t("Bluetooth: オン"), lang.t("Bluetooth: オフ")),
             "wwanEnabledChanged": (lang.t("モバイル通信: オン"), lang.t("モバイル通信: オフ")),
             "virtualKeyboardEnabledChanged": (lang.t("画面のキーボード: オン"), lang.t("画面のキーボード: オフ"))}.get(member)
    return ("info", words[0 if v else 1], -1, 100) if words else None


class StandIn:
    def __init__(self, bus, server, show, after, wait):
        self.bus, self.server, self.show, self.after, self.wait = bus, server, show, after, wait
        self.since = None                # plasmashell has been away from here on; None while it is there
        self.ours = False
        self.ear = None
        bus.watch_name_owner("org.kde.plasmashell", self.plasma)

    def plasma(self, owner):
        if not owner:
            self.since = time.monotonic()
            # It may only be starting, or starting again after a crash.
            self.after(int(self.wait * 1000) + 100, lambda _: self.tick())
            return
        self.since = None
        if self.ours:
            self.ours = False
            self.bus.release_name(NAME)
            print("standin: plasmashell is back", file=sys.stderr, flush=True)
        if self.ear:
            self.ear.kill()              # listen() ends with it

    def tick(self):
        """Also every ten seconds, in case somebody else had the job until now."""
        if self.since is None or time.monotonic() - self.since < self.wait:
            return
        got = self.bus.request_name(NAME, dbus.bus.NAME_FLAG_ALLOW_REPLACEMENT | dbus.bus.NAME_FLAG_DO_NOT_QUEUE)
        ours = got in (dbus.bus.REQUEST_NAME_REPLY_PRIMARY_OWNER, dbus.bus.REQUEST_NAME_REPLY_ALREADY_OWNER)
        if ours and not self.ours:
            print("standin: taking notifications", file=sys.stderr, flush=True)
        self.ours = ours
        if not self.ear or self.ear.poll() is not None:
            try:
                self.ear = subprocess.Popen(["setpriv", "--pdeathsig", "KILL", "busctl", "--user", "--json=short", "--match",
                                             f"type='method_call',interface='{OSD}'", "monitor"],
                                            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
                threading.Thread(target=self.listen, args=(self.ear,), daemon=True).start()
            except OSError as e:
                print("standin:", repr(e), file=sys.stderr, flush=True)

    def listen(self, ear):
        for line in ear.stdout:
            try:
                e = json.loads(line)
                if e.get("interface") == OSD and self.since is not None:
                    hit = osd(e["member"], e["payload"]["data"])
                    if hit:
                        self.show(*hit)
            except (ValueError, KeyError, IndexError, TypeError) as x:
                print("standin:", repr(x), line[:200], file=sys.stderr, flush=True)
        ear.wait()
