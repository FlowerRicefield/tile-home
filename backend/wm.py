"""Everything that depends on the window manager (KWin) lives here.

To support another compositor, reimplement these functions.
"""
import os
import re
import subprocess
import time

CACHE = os.path.join(os.path.expanduser("~"), ".cache", "tile-home")
HOME_TITLE = "Tile Home"


def _q(*args):
    try:
        return subprocess.run(["qdbus6", "org.kde.KWin", *args], capture_output=True, text=True,
                              timeout=5).stdout.strip()
    except Exception:
        return ""


def _script(js):
    """Run a one-off KWin script (the way to raise windows on Wayland)."""
    os.makedirs(CACHE, exist_ok=True)
    name = f"tile-home-{os.getpid()}"
    p = os.path.join(CACHE, name + ".js")
    with open(p, "w") as f:
        f.write(js)
    n = _q("/Scripting", "org.kde.kwin.Scripting.loadScript", p, name)
    if n.isdigit():
        _q("/Scripting", "org.kde.kwin.Scripting.start")
        time.sleep(0.1)   # start() returns before the script has run
    _q("/Scripting", "org.kde.kwin.Scripting.unloadScript", name)
    os.remove(p)
    return {"ok": n.isdigit()}


def _on_window(wid, js):
    if not re.fullmatch(r"\{[0-9a-f-]{36}\}", wid):
        return {"ok": False}
    return _script(f'const w = workspace.windowList().find(w => String(w.internalId) === "{wid}"); if (w) {{ {js} }}')


def list_windows(bus=None):
    """[{id, title, cls, minimized}] of normal application windows."""
    try:
        import dbus
        bus = bus or dbus.SessionBus()
        runner = dbus.Interface(bus.get_object("org.kde.KWin", "/WindowsRunner"), "org.kde.krunner1")
        kwin = dbus.Interface(bus.get_object("org.kde.KWin", "/KWin"), "org.kde.KWin")
        ids = []
        for m in runner.Match(""):
            wid = str(m[0]).split("_", 1)[-1]
            if wid not in ids:
                ids.append(wid)
        res = []
        for wid in ids:
            i = kwin.getWindowInfo(wid)
            title = str(i.get("caption", ""))
            cls = str(i.get("desktopFile") or i.get("resourceClass") or "")
            if not i or not cls or i.get("skipTaskbar") or title.startswith(HOME_TITLE):
                continue
            res.append({"id": wid, "title": title,
                        "cls": cls,
                        "minimized": bool(i.get("minimized"))})
        return res
    except Exception:
        return []


def send(cmd):
    """Hand a command to the running shell (shell.py). False if it is not running."""
    try:
        import dbus
        bus = dbus.SessionBus()
        if not bus.name_has_owner("org.tilehome.Shell"):
            return False
        dbus.Interface(bus.get_object("org.tilehome.Shell", "/Shell"), "org.tilehome.Shell").Send(cmd)
        return True
    except Exception:
        return False


def activate(wid):
    return _on_window(wid, "w.minimized = false; workspace.activeWindow = w;")


def close(wid):
    return _on_window(wid, "w.closeWindow();")


def raise_home():
    if send("toggle"):
        return {"ok": True}
    return _script(f'const w = workspace.windowList().find(w => w.caption.startsWith("{HOME_TITLE}") && w.fullScreen);'
                   "if (w) { w.minimized = false; workspace.activeWindow = w; }")


def show_desktop():
    if send("desktop"):
        return {"ok": True}
    return _script("for (const w of workspace.windowList()) if (w.minimizable) w.minimized = true;")
