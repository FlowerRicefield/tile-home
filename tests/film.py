#!/usr/bin/python3
"""Film a virtual KWin into a video:  film.py OUT.mkv   (ends when OUT.mkv.stop appears)

Every picture gets the time at which it was taken, so an uneven pace does not change the speed.
"""
import os, subprocess, sys, time
import dbus

out = sys.argv[1]
kwin = dbus.Interface(dbus.SessionBus().get_object("org.kde.KWin", "/org/kde/KWin/ScreenShot2"), "org.kde.KWin.ScreenShot2")
p, n, start = None, 0, time.time()
while not os.path.exists(out + ".stop"):
    r, w = os.pipe()
    m = kwin.CaptureWorkspace(dbus.Dictionary({"include-cursor": bool(os.environ.get("SHOT_CURSOR"))}, signature="sv"), dbus.types.UnixFd(w))
    os.close(w)
    if not p:
        p = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-use_wallclock_as_timestamps", "1", "-f", "rawvideo", "-pix_fmt", "rgb0",
                              "-s", f"{int(m['width'])}x{int(m['height'])}", "-i", "-", "-fps_mode", "vfr", "-enc_time_base", "1:1000",
                              "-c:v", "libx264rgb", "-preset", "ultrafast", "-qp", "0", out], stdin=subprocess.PIPE)
    left = int(m["stride"]) * int(m["height"])
    while left:
        c = os.read(r, min(left, 1 << 20))
        if not c:
            break
        p.stdin.write(c)
        left -= len(c)
    os.close(r)
    n += 1
p.stdin.close()
p.wait()
print(f"{n} pictures, {n / (time.time() - start):.1f} per second")
