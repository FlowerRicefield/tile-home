"""The colours of the interface, for what is drawn outside of it. Same table as look.gd: look/look.json."""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
_table = None


def table():
    global _table
    if _table is None:
        path = next(p for p in (os.path.join(HERE, "look/look.json"), os.path.join(HERE, "../look/look.json")) if os.path.exists(p))
        with open(path, encoding="utf-8") as f:
            _table = json.load(f)
    return _table


def chosen():
    """(theme, accent, warning colour) from the settings."""
    d, t = {}, table()
    home = os.environ.get("TILE_HOME_FILES") or os.path.expanduser("~")
    try:
        with open(os.path.join(home, ".config/tile-home/config.json")) as f:
            d = json.load(f)
    except (OSError, ValueError):
        pass
    pick = lambda group, key, default: t[group].get(str(d.get(key)), t[group][default])
    return pick("themes", "theme", "standard"), pick("accents", "accent", "blue"), pick("warns", "warn", "red")


def colors(side):
    theme, accent, warn = chosen()
    c = theme[side]
    # In the panels, whose cards have no shade of their own, a soft theme needs a little more difference.
    card = c["card"] if not theme["soft"] else {"light": "#f6f8fb", "dark": "#3d414b"}[side]
    return {"bg": c["bg"], "card": card, "ink": c["text"], "sub": c["sub"], "rail": c["line"],
            "accent": accent[side][0], "letter": accent[side][1], "warn": warn[side]}


def paint(source):
    """Fills in the colours of a QML file. In there they are written as
    `readonly property color NAME: dark ? "#…" : "#…"`, and what stands there is the standard look."""
    side = {"dark": colors("dark"), "light": colors("light")}
    plain = chosen()[0] is table()["themes"]["standard"]

    def one(m):
        name = m.group(2)
        if name not in side["dark"] or (plain and name in ("bg", "card", "ink", "sub", "rail")):
            return m.group(0)
        alpha = lambda s: s[1:3] if len(s) == 9 else ""
        return f'{m.group(1)}{name}: dark ? "#{alpha(m.group(3))}{side["dark"][name][1:]}" : "#{alpha(m.group(4))}{side["light"][name][1:]}"'
    # Panels that lie over apps are dark on both sides; these say `dark: true`.
    if "readonly property bool dark: true" in source:
        side["light"] = side["dark"]
    return re.sub(r'(property color )(\w+): dark \? "(#\w+)" : "(#\w+)"', one, source)


def tell_tabbox(folder):
    """For the Alt+Tab switcher, which KWin loads without us."""
    c = colors("dark")
    path = os.path.join(folder, "look.ini")
    with open(path + ".new", "w") as f:
        f.write("[General]\n" + "".join(f'{k}="{c[k]}"\n' for k in ("bg", "card", "ink", "sub", "accent")))
    os.replace(path + ".new", path)
