#!/usr/bin/python3
"""Try the home page drawn with Qt:  python3 qt/try.py
With your own tiles, theme and colour. It is a window like any other app; close it as usual. Changes no settings."""
import getpass
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../backend"))
import look

HOME = os.environ.get("TILE_HOME_FILES") or os.path.expanduser("~")
TH = [sys.executable, os.path.join(HERE, "../backend/th.py")]
NAVS = [("すべてのアプリ", "apps"), ("開いているアプリ", "tasks"), ("インターネット", "web"), ("ファイル", "files"), ("ギャラリー", "photo"), ("クリップボード", "clip"), ("設定", "settings"), ("電源", "power")]


def main():
    try:
        with open(os.path.join(HOME, ".config/tile-home/config.json")) as f:
            cfg = json.load(f)
    except (OSError, ValueError):
        cfg = {}
    side = "dark" if cfg.get("dark") else "light"
    theme, accent = look.chosen()
    col = {**theme[side], "accent": accent[side][0]}
    col.setdefault("high", "transparent")
    col.setdefault("low", "transparent")
    apps = {a["id"]: a for a in json.loads(subprocess.run([*TH, "apps"], capture_output=True, text=True, check=True).stdout)["apps"]}
    pins = [apps[i] for i in cfg.get("pins", []) if i in apps] or list(apps.values())[:6]
    with tempfile.TemporaryDirectory() as tmp:
        with open(os.path.join(HERE, "../icons.gd"), encoding="utf-8") as f:
            shapes = dict(re.findall(r"^\t\"(\w+)\": '(.*)',$", f.read(), re.M))
        for _, n in NAVS:
            color = accent["warn"][side == "dark"] if n == "power" else col["text"]
            with open(f"{tmp}/{n}.svg", "w") as f:
                f.write('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" '
                        f'stroke="{color}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{shapes[n]}</svg>')
        data = {"col": col, "soft": theme["soft"], "user": getpass.getuser(), "fonts": "file://" + os.path.abspath(os.path.join(HERE, "../fonts")),
                "tiles": [{"name": a["name"], "icon": "file://" + a["icon"] if a["icon"] else "",
                           "run": "launch-steam " + str(a["appid"]) if a["kind"] == "steam" else "launch " + a["path"]} for a in pins],
                "navs": [{"name": n, "icon": f"file://{tmp}/{i}.svg"} for n, i in NAVS],
                "words": {"only": "この試作で動くのは、上のタイルだけです"}}
        qml = shutil.which("qml6") or "/usr/lib/qt6/bin/qml"
        p = subprocess.Popen([qml, os.path.join(HERE, "home.qml"), "--", json.dumps(data, ensure_ascii=False)], stderr=subprocess.PIPE, text=True,
                             env={**os.environ, "QT_FORCE_STDERR_LOGGING": "1", "QT_WAYLAND_RECONNECT": "1", "QT_QPA_PLATFORM": "wayland"})
        signal.signal(signal.SIGTERM, lambda *_: p.terminate())
        for line in p.stderr:
            hit = re.search(r"\bDO (launch(?:-steam)?) (.+)$", line.strip())
            if hit:
                subprocess.Popen([*TH, hit[1], hit[2]], stdout=subprocess.DEVNULL, start_new_session=True)
            else:
                print(line, end="", file=sys.stderr, flush=True)
        return p.wait()


if __name__ == "__main__":
    sys.exit(main())
