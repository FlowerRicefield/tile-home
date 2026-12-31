"""English for what the helpers say. The same table as the interface (lang/en.json, lang.gd)."""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
JAPANESE = re.compile("[ぁ-んァ-ヶ一-龠]")
_table = None


def current():
    """"ja" or "en": the setting, else the language of the computer."""
    now = os.environ.get("TILE_HOME_LANG", "")
    if not now:
        home = os.environ.get("TILE_HOME_FILES") or os.path.expanduser("~")
        try:
            with open(os.path.join(home, ".config/tile-home/config.json")) as f:
                now = json.load(f).get("lang", "")
        except (OSError, ValueError):
            pass
    if now in ("ja", "en"):
        return now
    where = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    return "ja" if where.startswith("ja") else "en"


def table():
    global _table
    if _table is None:
        _table = {}
        if current() == "en":
            for p in (os.path.join(HERE, "lang/en.json"), os.path.join(HERE, "../lang/en.json")):
                if os.path.exists(p):
                    with open(p, encoding="utf-8") as f:
                        _table = json.load(f)
                    break
    return _table


def t(s):
    return table().get(s, s)


def render(source):
    """A QML or JS file with its sentences translated: KWin loads these, and they cannot look things up."""
    def one(m):
        s = m.group(1)
        return '"' + t(s).replace('"', '\\"') + '"' if JAPANESE.search(s) else m.group(0)
    return re.sub(r'"((?:[^"\\\n]|\\.)*)"', one, source) if table() else source
