"""Tray icons, apps without a window, and sending files with KDE Connect."""
import hashlib
import os
import re
import subprocess
import time
import urllib.parse

import dbus
import dbus.mainloop

import th

PROPS = "org.freedesktop.DBus.Properties"
ITEM = "org.kde.StatusNotifierItem"
MENU = "com.canonical.dbusmenu"


def connect():
    """A connection of its own, so that it can be used from any thread."""
    return dbus.SessionBus(private=True, mainloop=dbus.mainloop.NULL_MAIN_LOOP)


# ---------------------------------------------------------------- which app is it

def cgroup(pid):
    try:
        with open(f"/proc/{pid}/cgroup") as f:
            return f.read().strip().split("::", 1)[1]
    except (OSError, IndexError):
        return ""


def unit_app(path):
    """The app id in a systemd unit name such as app-flatpak-org.example.App-123.scope."""
    m = re.match(r"app-(?:flatpak-)?(.+?)(?:-\d+\.scope|@[^/]*\.service|\.service|\.scope)$", os.path.basename(path))
    return re.sub(r"\\x([0-9a-f]{2})", lambda x: chr(int(x[1], 16)), m[1]) if m else ""


def find_app(name):
    name = name.lower().removesuffix(".desktop")
    if not name:
        return None
    apps = th.known_apps()
    ids = [(a["id"].lower().removesuffix(".desktop"), a) for a in apps]
    return next((a for d, a in ids if d == name), None) \
        or next((a for _, a in ids if name in (a["wmclass"].lower(), a["name"].lower())), None) \
        or next((a for d, a in ids if d.endswith("." + name)), None)


# ---------------------------------------------------------------- tray

def picture(props):
    """The item's own icon, as a file."""
    name, folder = str(props.get("IconName", "")), str(props.get("IconThemePath", ""))
    if name and folder:
        for ext in ("svg", "png"):
            p = os.path.join(folder, f"{name}.{ext}")
            if os.path.exists(p):
                return p
    p = th.resolve_icon(name)
    if p:
        return p
    maps = sorted(props.get("IconPixmap", []), key=lambda m: int(m[0]))
    if not maps:
        return ""
    w, h, data = next((m for m in maps if m[0] >= 32), maps[-1])
    raw = bytearray(bytes(data))                       # ARGB, big endian
    raw[0::4], raw[1::4], raw[2::4], raw[3::4] = raw[1::4], raw[2::4], raw[3::4], raw[0::4]
    path = os.path.join(th.CACHE, "tray", hashlib.md5(raw).hexdigest() + ".png")
    if not os.path.exists(path):
        from gi.repository import GdkPixbuf, GLib
        os.makedirs(os.path.dirname(path), exist_ok=True)
        for old in sorted(os.scandir(os.path.dirname(path)), key=lambda e: e.stat().st_mtime)[:-60]:
            os.remove(old.path)
        GdkPixbuf.Pixbuf.new_from_bytes(GLib.Bytes.new(bytes(raw)), GdkPixbuf.Colorspace.RGB, True, 8, int(w), int(h),
                                        int(w) * 4).savev(path, "png", [], [])
    return path


def split(key):
    service, _, path = key.partition("/")
    return service, "/" + (path or "StatusNotifierItem")


def items(bus):
    try:
        keys = bus.get_object("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", introspect=False).Get(
            "org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems", dbus_interface=PROPS, timeout=2)
    except dbus.DBusException:
        return []
    res = []
    for key in map(str, keys):
        service, path = split(key)
        try:
            p = bus.get_object(service, path, introspect=False).GetAll(ITEM, dbus_interface=PROPS, timeout=1)
            pid = int(bus.get_object("org.freedesktop.DBus", "/org/freedesktop/DBus", introspect=False)
                      .GetConnectionUnixProcessID(service, dbus_interface="org.freedesktop.DBus"))
        except dbus.DBusException:
            continue
        group = cgroup(pid)
        app = find_app(unit_app(group)) or find_app(str(p.get("Id", ""))) or find_app(str(p.get("Title", "")))
        tip = p.get("ToolTip") or ("", [], "", "")
        name = str(p.get("Title") or "") or (app["name"] if app else "") or str(tip[2]) or str(p.get("Id", "")) or "?"
        res.append({"key": key, "name": app["name"] if app else name, "appid": app["id"] if app else "", "pid": pid,
                    "group": group, "icon": (app["icon"] if app else "") or picture(p), "own": not app,
                    "sub": th.html_text(str(tip[2])) if str(tip[2]) not in ("", name) else "",
                    "menu": str(p.get("Menu", "")) not in ("", "/NO_DBUSMENU"), "only": bool(p.get("ItemIsMenu", False))})
    res.sort(key=lambda i: i["name"].lower())
    return res


def press(bus, key):
    """A click on the icon. False when the item only has a menu."""
    service, path = split(key)
    try:
        bus.get_object(service, path, introspect=False).Activate(0, 0, dbus_interface=ITEM, timeout=3)
        return True
    except dbus.DBusException as e:
        return e.get_dbus_name() == "org.freedesktop.DBus.Error.NoReply"


def menu_object(bus, key):
    service, path = split(key)
    m = bus.get_object(service, path, introspect=False).Get(ITEM, "Menu", dbus_interface=PROPS, timeout=2)
    return dbus.Interface(bus.get_object(service, m, introspect=False), MENU)


def menu(bus, key, parent=0):
    m = menu_object(bus, key)
    try:
        m.AboutToShow(dbus.Int32(parent), timeout=1)
    except dbus.DBusException:
        pass
    _rev, (_id, _p, kids) = m.GetLayout(dbus.Int32(parent), dbus.Int32(1), dbus.Array([], signature="s"), timeout=2)
    rows = []
    for i, p, _k in kids:
        if not p.get("visible", True):
            continue
        if p.get("type") == "separator":
            if rows and rows[-1]["type"] != "sep":
                rows.append({"type": "sep", "id": 0, "label": "", "enabled": False, "sub": False, "check": False})
            continue
        label = re.sub(r"_(.)", r"\1", str(p.get("label", "")))
        rows.append({"type": "item", "id": int(i), "label": label, "enabled": bool(p.get("enabled", True)),
                     "sub": p.get("children-display") == "submenu",
                     "check": bool(p.get("toggle-type")) and int(p.get("toggle-state", 0)) == 1})
    while rows and rows[-1]["type"] == "sep":
        rows.pop()
    return rows


def choose(bus, key, i):
    menu_object(bus, key).Event(dbus.Int32(i), "clicked", dbus.String("", variant_level=1),
                                dbus.UInt32(int(time.time()) & 0xFFFFFFFF), timeout=3)


# ---------------------------------------------------------------- apps running without a window

def used(group):
    try:
        with open("/sys/fs/cgroup" + group + "/memory.current") as f:
            return int(f.read())
    except (OSError, ValueError):
        return 0


def background(windows):
    """Apps that are running although none of their windows is open."""
    shown = {a["id"] for a in (find_app(w["cls"]) for w in windows) if a}
    own = cgroup(os.getpid())
    found = {}
    bus = connect()
    for t in items(bus):
        if t["appid"] in shown:
            continue
        k = t["appid"] or t["key"]
        found.setdefault(k, {"id": k, "name": t["name"], "icon": t["icon"], "appid": t["appid"], "tray": t["key"],
                             "pid": t["pid"], "groups": set()})
        if t["group"] and unit_app(t["group"]) and t["group"] != own:
            found[k]["groups"].add(t["group"])
    bus.close()
    base = f"/user.slice/user-{os.getuid()}.slice/user@{os.getuid()}.service/app.slice"
    for root, _dirs, names in os.walk("/sys/fs/cgroup" + base):
        group = root[len("/sys/fs/cgroup"):]
        a = find_app(unit_app(group)) if "cgroup.procs" in names else None
        if not a or a["id"] in shown or a["id"] == "tile-home.desktop" or group == own:
            continue
        try:
            if not open(root + "/cgroup.procs").read().strip():
                continue
        except OSError:
            continue
        found.setdefault(a["id"], {"id": a["id"], "name": a["name"], "icon": a["icon"], "appid": a["id"], "tray": "",
                                   "pid": 0, "groups": set()})["groups"].add(group)
    res = []
    for f in found.values():
        f["groups"] = sorted(f["groups"])
        f["memory"] = sum(map(used, f["groups"]))
        res.append(f)
    return sorted(res, key=lambda f: f["name"].lower())


def stop(app_id, windows):
    """End everything belonging to one entry of background()."""
    f = next((f for f in background(windows) if f["id"] == app_id), None)
    if not f:
        return False
    if any("/app-flatpak-" in g for g in f["groups"]):
        subprocess.run(["flatpak", "kill", f["appid"].removesuffix(".desktop")], capture_output=True, timeout=10)
    elif f["groups"]:
        subprocess.run(["systemctl", "--user", "stop", *map(os.path.basename, f["groups"])], capture_output=True, timeout=15)
    elif f["pid"]:
        os.kill(f["pid"], 15)
    return True


# ---------------------------------------------------------------- KDE Connect

KC = "org.kde.kdeconnect"


def device(bus, i, iface="device", path=""):
    return dbus.Interface(bus.get_object(KC, f"/modules/kdeconnect/devices/{i}{path}", introspect=False), f"{KC}.{iface}")


def phones(search=False):
    """Devices in reach: paired ones first."""
    try:
        bus = connect()
        daemon = dbus.Interface(bus.get_object(KC, "/modules/kdeconnect", introspect=False), KC + ".daemon")
        for attempt in range(6):
            res = []
            for i in map(str, daemon.devices(timeout=3)):
                p = bus.get_object(KC, "/modules/kdeconnect/devices/" + i, introspect=False).GetAll(
                    KC + ".device", dbus_interface=PROPS, timeout=2)
                if p.get("isReachable"):
                    res.append({"id": i, "name": str(p.get("name", i)), "type": str(p.get("type", "")), "paired": bool(p.get("isPaired")),
                                "share": "kdeconnect_share" in p.get("supportedPlugins", [])})
            if res or attempt == 5:
                break
            if attempt == 0:
                daemon.forceOnNetworkChange(timeout=3)       # look around again
            time.sleep(.6)
        bus.close()
        return {"devices": sorted(res, key=lambda d: (not d["paired"], d["name"].lower()))}
    except dbus.DBusException as e:
        return {"devices": [], "error": e.get_dbus_name()}


def share(i, paths):
    try:
        bus = connect()
        for p in paths:
            device(bus, i, "device.share", "/share").shareUrl("file://" + urllib.parse.quote(p), timeout=10)
        bus.close()
        return {"ok": True}
    except dbus.DBusException as e:
        return {"ok": False, "error": str(e)}


def pair(i):
    """Ask the phone, then wait for the answer given there."""
    try:
        bus = connect()
        d = device(bus, i)
        d.requestPairing(timeout=5)
        end = time.time() + 32
        while time.time() < end:
            time.sleep(.5)
            if d.Get(KC + ".device", "isPaired", dbus_interface=PROPS, timeout=2):
                bus.close()
                return {"ok": True}
            if not d.Get(KC + ".device", "isPairRequested", dbus_interface=PROPS, timeout=2) and time.time() > end - 30:
                break
        bus.close()
    except dbus.DBusException as e:
        return {"ok": False, "error": str(e)}
    return {"ok": False}


def pair_code(i):
    """The number both sides show while pairing."""
    try:
        bus = connect()
        code = str(device(bus, i).Get(KC + ".device", "verificationKey", dbus_interface=PROPS, timeout=2))
        bus.close()
        return {"code": code}
    except dbus.DBusException:
        return {"code": ""}
