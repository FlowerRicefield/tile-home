"""A round mouse pointer while the pad drives it, as a cursor theme KWin switches to."""
import math
import os
import struct
import subprocess

import cairo
import dbus
import dbus.lowlevel
import dbus.mainloop

import look

NAME = "TileHomeRing"
HOME = os.path.expanduser("~")
FOLDER = os.path.join(os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share", "icons", NAME)
KEPT = os.path.join(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config", "tile-home", "cursor-theme")
NAMES = {"ring": ("default", "left_ptr", "arrow", "top_left_arrow"),
         "hand": ("pointer", "hand1", "hand2", "pointing_hand", "link"),
         "text": ("text", "ibeam", "xterm")}


def draw(kind, size):
    px = round(size * 1.9)
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, px, px)
    c = cairo.Context(s)
    c.scale(px / 36, px / 36)
    accent = look.colors("dark")["accent"]
    blue = (.18, .5, 1) if accent == "#4f9dff" else tuple(int(accent[i:i + 2], 16) / 255 for i in (1, 3, 5))
    c.arc(18, 18, 13, 0, 2 * math.pi)
    c.set_source_rgba(*blue, .85 if kind == "hand" else .16)
    c.fill_preserve()
    c.set_source_rgba(1, 1, 1, .95)      # a white edge keeps it visible on blue and on dark
    c.set_line_width(7)
    c.stroke_preserve()
    c.set_source_rgb(*blue)
    c.set_line_width(3.6)
    c.stroke()
    for colour, more in (((1, 1, 1), 1.3), (blue, 0)):
        if kind == "hand" and not more:
            break
        c.set_source_rgb(*colour)
        if kind == "text":
            c.rectangle(17 - more, 11 - more, 2 + 2 * more, 14 + 2 * more)
        else:
            c.arc(18, 18, 2.4 + more, 0, 2 * math.pi)
        c.fill()
    s.flush()
    return px, bytes(s.get_data())


def build():
    """Write the theme in the Xcursor format. Everything else comes from Breeze."""
    folder = os.path.join(FOLDER, "cursors")
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(FOLDER, "index.theme"), "w") as f:
        f.write(f"[Icon Theme]\nName={NAME}\nInherits=breeze_cursors\nHidden=true\n")
    sizes = (24, 32, 36, 48, 64, 72, 96)
    for kind, names in NAMES.items():
        toc, body, at = b"", b"", 16 + 12 * len(sizes)
        for size in sizes:
            px, data = draw(kind, size)
            toc += struct.pack("<3I", 0xFFFD0002, size, at + len(body))
            body += struct.pack("<9I", 36, 0xFFFD0002, size, 1, px, px, px // 2, px // 2, 0) + data
        for n in names:
            with open(os.path.join(folder, n), "wb") as f:
                f.write(b"Xcur" + struct.pack("<3I", 16, 0x10000, len(sizes)) + toc + body)


def config(*args):
    return subprocess.run([args[0], "--file", "kcminputrc", "--group", "Mouse", "--key", "cursorTheme", *args[1:]],
                          capture_output=True, text=True, timeout=5).stdout.strip()


def use(on):
    """Switch over, or back to the user's own theme (also after a crash)."""
    now = config("kreadconfig6")
    if on == (now == NAME):
        return
    if on:
        build()
        os.makedirs(os.path.dirname(KEPT), exist_ok=True)
        with open(KEPT, "w") as f:
            f.write(now)
        config("kwriteconfig6", NAME)
    else:
        try:
            old = open(KEPT).read().strip()
        except OSError:
            old = ""
        config("kwriteconfig6", *([old] if old else ["--delete"]))
    # Kept off the main loop: there, libdbus ends the whole process when a connection is closed.
    bus = dbus.SessionBus(private=True, mainloop=dbus.mainloop.NULL_MAIN_LOOP)
    m = dbus.lowlevel.SignalMessage("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange")
    m.append(dbus.Int32(5), dbus.Int32(0))       # 5: the cursor changed
    bus.send_message(m)
    bus.flush()
    bus.close()


if __name__ == "__main__":
    use(False)
