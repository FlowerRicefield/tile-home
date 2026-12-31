#!/usr/bin/python3
"""Settings for whoever asks in words: an assistant runs  tile-home settings  and Tile Home changes them, says so, and can take it back.

    tile-home settings                       what there is, and how it is now
    tile-home settings set dark=on volume=30
    tile-home settings undo

Only what is listed here can be changed this way. Power, files, network, Bluetooth, resolution and the Super key are left out on purpose.
"""
import json
import os
import re
import sys
import threading

NAME = "org.tilehome.Shell"


class No(Exception):
    pass


def choices(sort):
    import look
    return look.table()[sort]


def settings():
    """name: (label, kind, more)"""
    import lang
    return {
        "dark": (lang.t("暗い画面"), "switch", None),
        "night": (lang.t("夜は自動で暗くする"), "hours", None),
        "text-size": (lang.t("文字やボタンの大きさ"), "number", (100, 200)),
        "brightness": (lang.t("画面の明るさ"), "number", (5, 100)),
        "volume": (lang.t("音量"), "number", (0, 100)),
        "muted": (lang.t("音を消す"), "switch", None),
        "theme": (lang.t("テーマ"), "choice", choices("themes")),
        "accent": (lang.t("目立たせる色"), "choice", choices("accents")),
        "blur": (lang.t("動きのぼかし"), "number", (0, 100)),
        "sounds": (lang.t("操作音を鳴らす"), "switch", None),
        "rumble": (lang.t("コントローラーの振動"), "number", (0, 100)),
        "swap": (lang.t("右のボタンで決定する"), "switch", None),
    }


OURS = ("dark", "night", "theme", "accent", "blur", "sounds", "rumble", "swap")      # kept by the window itself (settings.gd)


def allowed(kind, more):
    if kind == "number":
        return f"{more[0]} to {more[1]}"
    return ", ".join(more) if kind == "choice" else {"switch": "on, off", "hours": "off, or from-to such as 19:00-06:00"}[kind]


def parse(name, raw):
    if name not in settings():
        raise No(f"There is no setting '{name}' here. There is: {', '.join(settings())}")
    _, kind, more = settings()[name]
    s = str(raw).strip().lower().rstrip("%")
    if kind == "switch" and s in ("on", "off", "true", "false"):
        return s in ("on", "true")
    if kind == "hours":
        m = re.fullmatch(r"(\d{1,2}):(\d\d)\s*-\s*(\d{1,2}):(\d\d)", s)
        if s in ("off", ""):
            return ""
        if m and all(int(m[i]) < 24 and int(m[i + 1]) < 60 for i in (1, 3)) and (int(m[1]), m[2]) != (int(m[3]), m[4]):
            return f"{int(m[1]):02}:{m[2]}-{int(m[3]):02}:{m[4]}"
    if kind == "number" and re.fullmatch(r"\d+", s) and more[0] <= int(s) <= more[1]:
        return int(s)
    if kind == "choice" and s in more:
        return s
    raise No(f"'{raw}' does not fit {name}. It takes: {allowed(kind, more)}")


def words(name, v):
    import lang
    _, kind, more = settings()[name]
    if kind == "switch":
        return lang.t("オン") if v else lang.t("オフ")
    if kind == "hours":
        return v.replace("-", " 〜 ") if v else lang.t("オフ")
    return f"{v}%" if kind == "number" else lang.t(more[v]["name"])


class Tuner:
    """Inside shell.py. say: a line to the window. card(id, title, body): shown on top of everything, with a button to undo."""

    def __init__(self, say, card, tell, drop):
        self.say, self.card, self.tell, self.drop = say, card, tell, drop
        self.past, self.count = [], 0                    # [id, how it was, the size of each monitor]
        self.n, self.cfg, self.got = 0, {}, threading.Event()
        self.lock = threading.Lock()

    def ui(self, changes):
        self.n += 1
        self.got.clear()
        self.say(json.dumps({"ev": "cfg", "n": self.n, "set": changes}, ensure_ascii=False))
        if not self.got.wait(5):
            raise No("Tile Home does not answer. Nothing was changed.")
        return self.cfg

    def heard(self, line):
        n, cfg = line.split(":", 1)
        if int(n) == self.n:
            self.cfg = json.loads(cfg)
            self.got.set()

    def now(self, only=None):
        import th
        cfg = self.ui({})
        res = {k: (int(cfg[k]) if settings()[k][1] == "number" else cfg[k]) for k in OURS}
        if only is None or {"volume", "muted"} & set(only):
            v, muted = th.get_volume()
            if v is not None:
                res.update({"volume": v, "muted": muted})
        if only is None or "brightness" in only:
            b = th.get_brightness()
            if b is not None:
                res["brightness"] = b
        if only is None or "text-size" in only:
            d = th.displays()
            if d:
                res["text-size"] = round(d[0]["scale"] * 100)
        return res

    def apply(self, want, sizes=None):
        import th
        ours = {k: v for k, v in want.items() if k in OURS}
        if ours:
            self.ui(ours)
        if "volume" in want:
            th.run(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", f"{want['volume']}%"])
        if "muted" in want:
            th.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", str(int(want["muted"]))])
        if "brightness" in want:
            th.set_brightness(want["brightness"])
        if "text-size" in want:
            for d in th.displays():
                th.run(["kscreen-doctor", f"output.{d['name']}.scale.{(sizes or {}).get(d['name'], want['text-size'] / 100)}"], timeout=10)

    def do(self, e):
        with self.lock:
            try:
                return {"list": self.list, "set": self.set, "undo": self.undo}[e.get("do", "list")](e)
            except No as x:
                return {"ok": False, "error": str(x)}

    def list(self, _e):
        now = self.now()
        return {"ok": True, "settings": [{"name": k, "label": label, "now": show(k, now[k]), "takes": allowed(kind, more)}
                                         for k, (label, kind, more) in settings().items() if k in now]}

    def set(self, e):
        import th
        want = {k: parse(k, v) for k, v in e["changes"].items()}
        if not want:
            raise No("Nothing to change. Example: tile-home settings set dark=on")
        was = self.now(want)
        gone = [k for k in want if k not in was]
        if gone:
            raise No(f"This computer has no {', '.join(gone)} to change. Nothing was changed.")
        want = {k: v for k, v in want.items() if v != was[k]}
        if not want:
            return {"ok": True, "changed": {}, "note": "It is like that already."}
        back = {k: was[k] for k in want}
        if "night" in want:
            back["dark"] = was["dark"]                   # which the hours may change at once
        sizes = {d["name"]: d["scale"] for d in th.displays()} if "text-size" in want else None
        self.count += 1
        self.past = self.past[-19:] + [[self.count, back, sizes]]
        self.apply(want)
        after = self.now(want)
        # A monitor or a sound card may round a little.
        off = [k for k in want if (abs(after.get(k, -99) - want[k]) > 2 if settings()[k][1] == "number" else after.get(k) != want[k])]
        done = {k: v for k, v in want.items() if k not in off}
        if done:
            self.note(self.count, done)
        res = {"ok": not off, "changed": {k: {"from": show(k, was[k]), "to": show(k, after[k])} for k in done}}
        if off:
            res["error"] = f"This did not take effect: {', '.join(off)}"
        return res

    def note(self, n, done):
        import lang
        lines = [f"{settings()[k][0]}: {words(k, v)}" for k, v in done.items()]
        self.card(n, lines[0] if len(lines) == 1 else lang.t("設定を%d個変えました") % len(lines), "" if len(lines) == 1 else "\n".join(lines))

    def undo(self, e):
        import lang
        hit = next((p for p in reversed(self.past) if e.get("id") in (None, p[0])), None)
        if not hit:
            raise No("There is nothing to undo.")
        self.past.remove(hit)
        self.drop(hit[0])
        self.apply(hit[1], hit[2])
        self.tell(lang.t("元に戻しました"))
        return {"ok": True, "now": {k: show(k, v) for k, v in hit[1].items()}}


def show(name, v):
    kind = settings()[name][1]
    return ("on" if v else "off") if kind == "switch" else (v or "off") if kind == "hours" else v


def main(a):
    if a and a[0] not in ("list", "set", "undo"):
        return {"ok": False, "error": "Use: tile-home settings [list | set NAME=VALUE ... | undo]"}
    e = {"do": a[0] if a else "list"}
    if e["do"] == "set":
        if any("=" not in x for x in a[1:]):
            return {"ok": False, "error": "Write each as NAME=VALUE, for example dark=on"}
        e["changes"] = dict(x.split("=", 1) for x in a[1:])
    os.environ.setdefault("DBUS_SESSION_BUS_ADDRESS", f"unix:path=/run/user/{os.getuid()}/bus")
    import dbus
    try:
        bus = dbus.SessionBus()
        if not bus.name_has_owner(NAME):
            return {"ok": False, "error": "Tile Home is not running. Nothing was changed."}
        return json.loads(bus.get_object(NAME, "/Shell", introspect=False).Tune(json.dumps(e), dbus_interface=NAME, timeout=60))
    except dbus.DBusException as x:
        return {"ok": False, "error": f"Tile Home did not answer ({x.get_dbus_name()})."}


if __name__ == "__main__":
    r = main(sys.argv[1:])
    print(json.dumps(r, ensure_ascii=False, indent=1))
    sys.exit(not r["ok"])
