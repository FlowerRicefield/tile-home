#!/usr/bin/python3
"""Real key/pointer input and screenshots for a throwaway virtual KWin (tests only).

Needs KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 and KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1.
usage: vinput.py key+56 key+15 key-15 key-56 move:x,y click wait:0.5 shot:/path.png
"""
import os, socket, struct, subprocess, sys, time

s = socket.socket(socket.AF_UNIX)
s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"]))


def req(obj, op, data=b""):
    s.sendall(struct.pack("<IHH", obj, op, 8 + len(data)) + data)


def st(x):
    b = x.encode() + b"\0"
    return struct.pack("<I", len(b)) + b + b"\0" * (-len(b) % 4)


req(1, 1, struct.pack("<I", 2))   # get_registry
req(1, 0, struct.pack("<I", 3))   # sync
buf, name, done = b"", None, False
while not done:
    buf += s.recv(65536)
    while len(buf) >= 8:
        o, op, ln = struct.unpack("<IHH", buf[:8])
        if len(buf) < ln:
            break
        d, buf = buf[8:ln], buf[ln:]
        if o == 2 and op == 0:
            n, l = struct.unpack("<II", d[:8])
            if d[8:8 + l - 1] == b"org_kde_kwin_fake_input":
                name = n
        elif o == 3:
            done = True
assert name, "fake input not offered"
req(2, 0, struct.pack("<I", name) + st("org_kde_kwin_fake_input") + struct.pack("<II", 4, 4))
req(4, 0, st("test") + st("test"))


def shot(path):
    import dbus
    r, w = os.pipe()
    i = dbus.Interface(dbus.SessionBus().get_object("org.kde.KWin", "/org/kde/KWin/ScreenShot2"), "org.kde.KWin.ScreenShot2")
    m = i.CaptureWorkspace(dbus.Dictionary({"include-cursor": bool(os.environ.get("SHOT_CURSOR"))}, signature="sv"), dbus.types.UnixFd(w))
    os.close(w)
    need, data = int(m["stride"]) * int(m["height"]), b""
    while len(data) < need:
        c = os.read(r, 1 << 20)
        if not c:
            break
        data += c
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s",
                    f"{int(m['width'])}x{int(m['height'])}", "-i", "-", "-pix_fmt", "rgb24", path], input=data, check=True)


for a in sys.argv[1:]:
    if a.startswith("key"):
        req(4, 10, struct.pack("<II", int(a[4:]), 1 if a[3] == "+" else 0))
    elif a.startswith("move:"):
        x, y = a[5:].split(",")
        req(4, 9, struct.pack("<ii", int(float(x) * 256), int(float(y) * 256)))
    elif a == "click":
        req(4, 2, struct.pack("<II", 0x110, 1))
        time.sleep(0.05)
        req(4, 2, struct.pack("<II", 0x110, 0))
    elif a == "rclick":
        req(4, 2, struct.pack("<II", 0x111, 1))
        time.sleep(0.05)
        req(4, 2, struct.pack("<II", 0x111, 0))
    elif a in ("press", "release"):
        req(4, 2, struct.pack("<II", 0x110, 1 if a == "press" else 0))
    elif a.startswith("wheel:"):         # notches, down is positive
        req(4, 3, struct.pack("<Ii", 0, int(float(a[6:]) * 256)))
    elif a.startswith("wait:"):
        time.sleep(float(a[5:]))
    elif a.startswith("shot:"):
        shot(a[5:])
    time.sleep(0.06)
time.sleep(0.1)
