#!/usr/bin/python3
"""Try the home page drawn with Qt:  python3 qt/try.py
With your own tiles, theme and colour. It fills the screen like the real one; Esc closes it. Changes no settings."""
import getpass
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import quote

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../backend"))
import lang
import look
import wm

HOME = os.environ.get("TILE_HOME_FILES") or os.path.expanduser("~")
TH = [sys.executable, os.path.join(HERE, "../backend/th.py")]
NAVS = [("すべてのアプリ", "apps"), ("開いているアプリ", "tasks"), ("インターネット", "web"), ("ファイル", "files"), ("ギャラリー", "photo"), ("クリップボード", "clip"), ("設定", "settings"), ("デスクトップ", "desktop"), ("電源", "power")]


def ask(*args):
    r = subprocess.run([*TH, *args], capture_output=True, text=True)
    try:
        return json.loads(r.stdout)
    except ValueError:
        return {}


def mix(a, b, k):
    a, b = ([int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in (a, b))
    return "#" + "".join(f"{round(x + (y - x) * k):02x}" for x, y in zip(a, b))


def app_for(cls, apps):
    """The same rules as app_for in main.gd."""
    if cls.startswith("steam_app_"):
        return apps.get("steam:" + cls.removeprefix("steam_app_"))
    if cls + ".desktop" in apps:
        return apps[cls + ".desktop"]
    c = cls.lower()
    plain = [a for a in apps.values() if a["kind"] == "app"] if c else []
    return next((a for a in plain if c == a["wmclass"].lower() or a["id"].lower() == c + ".desktop"), None) \
        or next((a for a in plain if a["id"].lower().endswith("." + c + ".desktop")), None)


def tile(a, **more):
    """What is on a tile, chosen as set_icon in main.gd does."""
    d = {"id": a["id"], "name": a["name"], "icon": "", "running": False, "now": False,
         "run": "launch-steam " + str(a["appid"]) if a["kind"] == "steam" else "launch " + a["path"]}
    url = lambda p: "file://" + quote(p) if p and os.path.exists(p) else ""
    if a["kind"] == "steam":
        pics = a["images"]
        k = next((k for k in ("library_600x900", "library_hero", "library_header", "header", "other") if url(pics.get(k))), "")
        d["cover"] = url(pics.get(k))
        d["logo"] = url(pics.get("logo")) if k == "library_hero" else ""
    else:
        d["icon"] = url(a["icon"])
    return {**d, **more}


def last_used():
    """Window ids, the uppermost first. Only a script inside KWin knows, and it can answer over D-Bus only."""
    import dbus.service
    from dbus.mainloop.glib import DBusGMainLoop
    from gi.repository import GLib
    loop, got = GLib.MainLoop(), []

    class Ear(dbus.service.Object):
        @dbus.service.method("org.tilehome.Trial", in_signature="s")
        def Order(self, s):
            got.extend(s.split())
            loop.quit()
    bus = dbus.SessionBus(mainloop=DBusGMainLoop())
    ear = Ear(bus, "/Trial")
    GLib.timeout_add(1500, loop.quit)
    threading.Thread(target=wm._script, args=(f'callDBus("{bus.get_unique_name()}", "/Trial", "org.tilehome.Trial", "Order", '
                                              'workspace.stackingOrder.map(w => String(w.internalId)).reverse().join(" "));',)).start()
    loop.run()
    ear.remove_from_connection()
    return got


def main():
    try:
        with open(os.path.join(HOME, ".config/tile-home/config.json")) as f:
            cfg = json.load(f)
    except (OSError, ValueError):
        cfg = {}
    dark = bool(cfg.get("dark"))
    side = "dark" if dark else "light"
    theme, accent = look.chosen()
    col = {**theme[side], "accent": accent[side][0], "on": accent[side][1], "danger": accent["warn"][dark]}
    # As in look.gd: the frame breathes between the accent and this one.
    col["accent2"] = ("#3ee0d6" if dark else "#35c2e8") if accent is look.table()["accents"]["blue"] else mix(col["accent"], col["text"] if dark else "#ffffff", 0.35)
    found = ask("apps")
    apps = {a["id"]: a for a in found.get("steam", []) + found.get("apps", [])}
    stat = ask("status")
    windows = [w for w in stat.get("windows", []) if w["title"] != "Qt - Tile Home"]
    order = last_used() if len(windows) > 1 else []
    windows.sort(key=lambda w: order.index(w["id"]) if w["id"] in order else 99)
    owners = [app_for(w["cls"], apps) for w in windows]
    busy = {a["id"] for a in owners if a}
    tiles = [tile(apps[i], running=i in busy) for i in cfg.get("pins", []) if i in apps]
    if windows:
        w, a = windows[0], owners[0]
        base = tile(a) if a else {"name": w["title"], "icon": ""}
        tiles.insert(0, {**base, "now": True, "running": True, "run": "activate " + w["id"]})
    own = os.path.exists(os.path.join(os.environ.get("XDG_RUNTIME_DIR", ""), "tile-home-session"))      # no desktop behind it
    navs = [n for n in NAVS if not (own and n[1] == "desktop")]
    now = time.localtime()
    day = (now.tm_wday + 1) % 7
    date = f"{now.tm_mon}月{now.tm_mday}日（{'日月火水木金土'[day]}）" if lang.current() == "ja" else time.strftime("%a, %b ", now) + str(now.tm_mday)
    with tempfile.TemporaryDirectory() as tmp:
        with open(os.path.join(HERE, "../icons.gd"), encoding="utf-8") as f:
            shapes = dict(re.findall(r"^\t\"(\w+)\": '(.*)',$", f.read(), re.M))

        def line(n, color):
            path = f"{tmp}/{n}-{color}.svg"
            with open(path, "w") as f:
                f.write('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" '
                        f'stroke="{col[color]}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{shapes[n]}</svg>')
            return "file://" + path
        tiles.append({"name": lang.t("すべてのアプリ"), "icon": "", "line": line("apps", "sub"), "running": False, "now": False, "run": ""})
        net = stat.get("net", {}).get("connected", [])
        state = [("wifi" if net[0]["type"] == "wifi" else "net") if net else "offline", "mute" if stat.get("muted") else "sound", "find"]
        data = {"col": col, "soft": theme["soft"], "dark": dark, "user": found.get("user") or getpass.getuser(), "date": date,
                "fonts": "file://" + os.path.abspath(os.path.join(HERE, "../fonts")), "shutter": cfg.get("blur", 40) / 100 * 0.033,
                "tiles": tiles, "windows": len(windows), "state": [line(n, "text") for n in state],
                "navs": [{"name": lang.t(n), "icon": line(i, "danger" if i == "power" else "text"), "count": len(windows) if i == "tasks" else 0} for n, i in navs],
                "words": {"only": "この試作で動くのは、上のタイルだけです" if lang.current() == "ja" else "In this trial only the tiles above work",
                          "ok": lang.t("決定"), "menu": lang.t("メニュー"), "beside": lang.t("並べて開く"), "open": lang.t("開いています")}}
        qml = shutil.which("qml6") or "/usr/lib/qt6/bin/qml"
        p = subprocess.Popen([qml, os.path.join(HERE, "home.qml"), "--", json.dumps(data, ensure_ascii=False)], stderr=subprocess.PIPE, text=True,
                             env={**os.environ, "QT_FORCE_STDERR_LOGGING": "1", "QT_WAYLAND_RECONNECT": "1", "QT_QPA_PLATFORM": "wayland"})
        signal.signal(signal.SIGTERM, lambda *_: p.terminate())
        for line in p.stderr:
            hit = re.search(r"\bDO (launch|launch-steam|activate) (.+)$", line.strip())
            if hit:
                subprocess.Popen([*TH, hit[1], hit[2]], stdout=subprocess.DEVNULL, start_new_session=True)
            else:
                print(line, end="", file=sys.stderr, flush=True)
        return p.wait()


if __name__ == "__main__":
    sys.exit(main())
