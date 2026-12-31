"""The Super key belongs to Tile Home while it runs; KDE gets its shortcuts back afterwards."""
import json
import os

import dbus

META, SHIFT = 0x10000000, 0x02000000
KEY_META = 0x01000022             # Super pressed on its own
SAVED = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "tile-home/kde-shortcuts.json")
LEFT, UP, RIGHT, DOWN = 0x01000012, 0x01000013, 0x01000014, 0x01000015
# action name in super.js: key
OURS = {"TileHomeSuper": KEY_META, "TileHomeTasks": META | 0x01000001, "TileHomeClose": META | ord("Q"), "TileHomeFiles": META | ord("E"), "TileHomeFind": META | ord("F"),
        "TileHomePhotos": META | ord("P"), "TileHomeApps": META | ord("A"), "TileHomeClips": META | ord("V"), "TileHomeSettings": META | ord("I"),
        "TileHomePair": META | ord("W"), "TileHomeLeft": META | LEFT, "TileHomeRight": META | RIGHT,
        "TileHomeTray": META | ord("T"), "TileHomeNarrow": META | SHIFT | LEFT, "TileHomeWide": META | SHIFT | RIGHT,
        "TileHomeMax": META | UP, "TileHomeDown": META | DOWN,
        **{f"TileHomeTile{n}": META | ord(str(n)) for n in range(1, 10)}}


def uses_super(k):
    return bool(k & META) or k == KEY_META


def stays(component, action):
    """Locking, screenshots, and the ways out of a stuck app. Switching windows keeps Alt+Tab; Super+Tab is ours."""
    return (component in ("ksmserver", "kmix", "org.kde.screenreader.desktop", "org.kde.touchpadshortcuts.desktop",
                          "tile-home.desktop")
            or (component == "org.kde.spectacle.desktop" and not action.startswith("Record"))
            or (component == "kwin" and (action.startswith(("TileHome", "Walk Through Windows of"))
                                         or action in ("Kill Window", "disableInputCapture"))))


class Supers:
    def __init__(self, bus):
        self.bus = bus

    def iface(self, path, name):
        return dbus.Interface(self.bus.get_object("org.kde.kglobalaccel", path, introspect=False), "org.kde." + name)

    def actions(self):
        for p in self.iface("/kglobalaccel", "KGlobalAccel").allComponents(timeout=3):
            for i in self.iface(p, "kglobalaccel.Component").allShortcutInfos(timeout=3):
                yield [str(i[2]), str(i[0]), str(i[3]), str(i[1])], [int(k) for k in i[6]]

    def put(self, action, keys):
        self.iface("/kglobalaccel", "KGlobalAccel").setForeignShortcutKeys(
            dbus.Array(action, signature="s"),
            dbus.Array([dbus.Struct([dbus.Array([k, 0, 0, 0], signature="i")]) for k in keys], signature="(ai)"),
            timeout=3)

    def saved(self):
        # Losing these would cost the user KDE's shortcuts, so there are two.
        for p in (SAVED, SAVED + ".bak"):
            try:
                with open(p) as f:
                    return [[a, keys] for a, keys in json.load(f) if len(a) == 4]
            except (OSError, ValueError, TypeError):
                pass
        return []

    def take(self):
        """Free the Super key, noting what was there. Safe to call again; returns False until super.js is ready."""
        saved, now = self.saved(), list(self.actions())
        known = {(a[0], a[1]) for a, _ in saved}
        mine = [a for a, _ in now if a[0] == "kwin" and a[1] in OURS]
        found = [(a, keys) for a, keys in now if any(map(uses_super, keys)) and not stays(a[0], a[1])]
        new = [[a, keys] for a, keys in found if (a[0], a[1]) not in known]
        if new:
            os.makedirs(os.path.dirname(SAVED), exist_ok=True)
            for p in (SAVED, SAVED + ".bak"):
                with open(p + ".new", "w") as f:
                    json.dump(saved + new, f, ensure_ascii=False, indent=1)
                    f.flush()
                    os.fsync(f.fileno())
                os.replace(p + ".new", p)
        for a, keys in found:
            self.put(a, [k for k in keys if not uses_super(k)])
        for a in mine:
            self.put(a, [OURS[a[1]]])
        for a, _ in now:
            if a[1] == "TileHomeZoom":       # Shift+Space in earlier versions
                self.iface("/kglobalaccel", "KGlobalAccel").unRegister(dbus.Array(a, signature="s"), timeout=3)
        return len(mine) == len(OURS)

    def give_back(self):
        for a, keys in list(self.actions()):
            if a[0] == "kwin" and a[1] in OURS and keys:
                self.put(a, [])
        for a, keys in self.saved():
            self.put(a, keys)
        for p in (SAVED, SAVED + ".bak"):
            if os.path.exists(p):
                os.remove(p)


if __name__ == "__main__":        # used by uninstall.sh, or by hand after a crash
    Supers(dbus.SessionBus()).give_back()
