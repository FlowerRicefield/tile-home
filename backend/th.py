#!/usr/bin/env python3
"""Tile Home backend: system queries and actions for the Godot UI.

Every command prints one JSON document to stdout.
"""
import configparser
import glob
import html
import gzip
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time

import files
import lang
import wm

HOME = os.path.expanduser("~")
CACHE = os.environ.get("TILE_HOME_CACHE") or os.path.join(HOME, ".cache", "tile-home")
STEAM_ROOT = os.path.join(HOME, ".var/app/com.valvesoftware.Steam/.local/share/Steam")
if not os.path.isdir(STEAM_ROOT):
    STEAM_ROOT = os.path.join(HOME, ".local/share/Steam")


def out(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False))
    sys.stdout.flush()


def run(cmd, timeout=5):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.stdout.strip()
    except Exception:
        return ""


def html_text(s):
    return html.unescape(re.sub(r"<[a-zA-Z/][^>]*>", "", s)).strip()


def spawn(cmd, cwd=None):
    subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)


# ---------------------------------------------------------------- apps

def data_dirs():
    dirs = [os.path.join(HOME, ".local/share")]
    env = os.environ.get("XDG_DATA_DIRS", "")
    dirs += [d for d in env.split(":") if d]
    dirs += ["/usr/local/share", "/usr/share", "/var/lib/flatpak/exports/share",
             os.path.join(HOME, ".local/share/flatpak/exports/share")]
    seen, res = set(), []
    for d in dirs:
        d = os.path.realpath(d)
        if d not in seen and os.path.isdir(d) and "hermes" not in d:
            seen.add(d)
            res.append(d)
    return res


def read_desktop(path):
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    cp.optionxform = str
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            cp.read_string(f.read())
        return dict(cp["Desktop Entry"])
    except Exception:
        return None


def loc(entry, key):
    for k in (key + "[ja_JP]", key + "[ja]", key) if lang.current() == "ja" else (key,):
        if entry.get(k):
            return entry[k]
    return ""


def icon_theme():
    theme = ""
    try:
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        cp.read(os.path.join(HOME, ".config/kdeglobals"))
        theme = cp.get("Icons", "Theme", fallback="")
    except Exception:
        pass
    return theme or "breeze"


_icon_index = None


def build_icon_index():
    """name -> list of (score, path)."""
    global _icon_index
    if _icon_index is not None:
        return _icon_index
    themes = [icon_theme()]
    # follow Inherits
    i = 0
    while i < len(themes):
        for base in data_dirs():
            idx = os.path.join(base, "icons", themes[i], "index.theme")
            if os.path.exists(idx):
                cp = configparser.ConfigParser(interpolation=None, strict=False)
                try:
                    cp.read(idx)
                    for t in cp.get("Icon Theme", "Inherits", fallback="").split(","):
                        t = t.strip()
                        if t and t not in themes:
                            themes.append(t)
                except Exception:
                    pass
        i += 1
    if "hicolor" in themes:
        themes.remove("hicolor")
    themes.append("hicolor")
    index = {}
    for rank, theme in enumerate(themes):
        for base in data_dirs() + [os.path.join(HOME, ".icons")]:
            root = os.path.join(base if base.endswith(".icons") else os.path.join(base, "icons"), theme)
            if base.endswith(".icons"):
                root = os.path.join(base, theme)
            if not os.path.isdir(root):
                continue
            for dp, _dn, fns in os.walk(root):
                rel = dp[len(root):]
                if "/apps" not in rel and "/places" not in rel and "/devices" not in rel \
                        and "/categories" not in rel and "/preferences" not in rel \
                        and "/mimetypes" not in rel and "/actions" not in rel and "/status" not in rel:
                    continue
                m = re.search(r"/(\d+)(?:x\d+)?(?:@\d)?(?:/|$)", rel + "/")
                size = int(m.group(1)) if m else (512 if "scalable" in rel else 32)
                for fn in fns:
                    name, ext = os.path.splitext(fn)
                    if ext not in (".svg", ".svgz", ".png"):
                        continue
                    if name.endswith("-symbolic"):
                        continue
                    score = min(size, 512) + (1 if ext != ".png" else 0) - rank * 1000
                    if "/apps" in rel:
                        score += 5
                    index.setdefault(name, []).append((score, os.path.join(dp, fn)))
    for d in ("/usr/share/pixmaps",):
        if os.path.isdir(d):
            for fn in os.listdir(d):
                name, ext = os.path.splitext(fn)
                if ext in (".svg", ".png", ".xpm"):
                    index.setdefault(name, []).append((-5000, os.path.join(d, fn)))
    _icon_index = index
    return index


def usable_icon(path):
    if path.endswith(".svgz"):
        os.makedirs(os.path.join(CACHE, "icons"), exist_ok=True)
        dst = os.path.join(CACHE, "icons", hashlib.md5(path.encode()).hexdigest() + ".svg")
        if not os.path.exists(dst):
            try:
                with gzip.open(path) as f, open(dst, "wb") as g:
                    g.write(f.read())
            except Exception:
                return ""
        return dst
    if path.endswith(".xpm"):
        return ""
    return path


def resolve_icon(name):
    if not name:
        return ""
    if os.path.isabs(name):
        return usable_icon(name) if os.path.exists(name) else ""
    cands = build_icon_index().get(name)
    if not cands:
        return ""
    cands.sort(reverse=True)
    for _s, p in cands:
        u = usable_icon(p)
        if u:
            return u
    return ""


def current_desktops():
    return [d.lower() for d in os.environ.get("XDG_CURRENT_DESKTOP", "KDE").split(":") if d]


def list_apps():
    desks = current_desktops()
    apps, seen = [], set()
    for base in data_dirs():
        adir = os.path.join(base, "applications")
        if not os.path.isdir(adir):
            continue
        for path in sorted(glob.glob(os.path.join(adir, "**/*.desktop"), recursive=True)):
            did = os.path.relpath(path, adir).replace("/", "-")
            if did in seen:
                continue
            seen.add(did)
            e = read_desktop(path)
            if not e or e.get("Type") != "Application":
                continue
            if e.get("NoDisplay", "").lower() == "true" or e.get("Hidden", "").lower() == "true":
                continue
            if not e.get("Exec"):
                continue
            only = [d.lower() for d in e.get("OnlyShowIn", "").split(";") if d]
            if only and not set(only) & set(desks):
                continue
            nots = [d.lower() for d in e.get("NotShowIn", "").split(";") if d]
            if set(nots) & set(desks):
                continue
            te = e.get("TryExec")
            if te and not (os.path.exists(te) or shutil.which(te)):
                continue
            cats = [c for c in e.get("Categories", "").split(";") if c]
            if "Settings" in cats and did.startswith(("kcm_", "org.kde.kcm")):
                continue
            apps.append({
                "id": did,
                "path": path,
                "name": loc(e, "Name"),
                "generic": loc(e, "GenericName"),
                "comment": loc(e, "Comment"),
                "icon": resolve_icon(e.get("Icon", "")),
                "categories": cats,
                "wmclass": e.get("StartupWMClass", ""),
                "kind": "app",
            })
    apps.sort(key=lambda a: a["name"].lower())
    return apps


def expand_exec(e, path):
    exe = e.get("Exec", "")
    exe = exe.replace("%%", "\x00")
    exe = re.sub(r"%[fFuUdDnNvm]", "", exe)
    icon = e.get("Icon", "")
    exe = exe.replace("%i", ("--icon " + shlex.quote(icon)) if icon else "")
    exe = exe.replace("%c", shlex.quote(loc(e, "Name")))
    exe = exe.replace("%k", shlex.quote(path))
    exe = exe.replace("\x00", "%")
    try:
        return shlex.split(exe)
    except ValueError:
        return exe.split()


def launch(path):
    if os.environ.get("TILE_HOME_FILES") and "hermes" in os.path.basename(path):
        return {"ok": False}      # test sandbox: never start the real one
    e = read_desktop(path)
    if not e:
        return {"ok": False, "error": "not found"}
    argv = expand_exec(e, path)
    if not argv:
        return {"ok": False, "error": "empty exec"}
    if e.get("Terminal", "").lower() == "true":
        term = shutil.which("konsole") or shutil.which("alacritty") or shutil.which("kitty")
        if term:
            argv = [term, "-e"] + argv
    cwd = e.get("Path") or None
    if cwd and not os.path.isdir(cwd):
        cwd = None
    spawn(argv, cwd=cwd or HOME)
    return {"ok": True}


# ---------------------------------------------------------------- steam

SKIP_STEAM = re.compile(r"proton|steam linux runtime|steamworks|redistributable|steamvr", re.I)


def steam_images(appid):
    base = os.path.join(STEAM_ROOT, "appcache/librarycache", str(appid))
    found = {}
    if os.path.isdir(base):
        for p in glob.glob(os.path.join(base, "**/*"), recursive=True):
            fn = os.path.basename(p)
            for key in ("library_hero.jpg", "logo.png", "library_600x900.jpg", "header.jpg",
                        "library_header.jpg"):
                if fn == key:
                    found[key.split(".")[0]] = p
        if not found:
            jpgs = glob.glob(os.path.join(base, "*.jpg"))
            if jpgs:
                found["other"] = jpgs[0]
    # older flat layout
    flat = os.path.join(STEAM_ROOT, "appcache/librarycache")
    for key, fn in (("library_hero", f"{appid}_library_hero.jpg"), ("logo", f"{appid}_logo.png"),
                    ("library_600x900", f"{appid}_library_600x900.jpg"), ("header", f"{appid}_header.jpg")):
        p = os.path.join(flat, fn)
        if key not in found and os.path.exists(p):
            found[key] = p
    return found


def list_steam():
    games = []
    libs = [os.path.join(STEAM_ROOT, "steamapps")]
    vdf = os.path.join(STEAM_ROOT, "steamapps/libraryfolders.vdf")
    if os.path.exists(vdf):
        for m in re.finditer(r'"path"\s+"([^"]+)"', open(vdf, errors="replace").read()):
            p = os.path.join(m.group(1), "steamapps")
            if p not in libs:
                libs.append(p)
    for lib in libs:
        for acf in glob.glob(os.path.join(lib, "appmanifest_*.acf")):
            txt = open(acf, errors="replace").read()
            am = re.search(r'"appid"\s+"(\d+)"', txt)
            nm = re.search(r'"name"\s+"([^"]+)"', txt)
            if not am or not nm or SKIP_STEAM.search(nm.group(1)):
                continue
            lu = re.search(r'"LastPlayed"\s+"(\d+)"', txt)
            games.append({
                "id": "steam:" + am.group(1),
                "appid": am.group(1),
                "name": nm.group(1),
                "images": steam_images(am.group(1)),
                "last_played": int(lu.group(1)) if lu else 0,
                "kind": "steam",
            })
    games.sort(key=lambda g: -g["last_played"])
    return games


def launch_steam(appid):
    if os.environ.get("TILE_HOME_FILES"):   # test sandbox
        return {"ok": False}
    url = f"steam://rungameid/{appid}"
    if os.path.isdir(os.path.join(HOME, ".var/app/com.valvesoftware.Steam")):
        spawn(["flatpak", "run", "com.valvesoftware.Steam", url])
    else:
        spawn(["steam", url])
    return {"ok": True}


# ---------------------------------------------------------------- status / settings

def brightness_display():
    names = run(["qdbus6", "org.kde.ScreenBrightness", "/org/kde/ScreenBrightness",
                 "org.kde.ScreenBrightness.DisplaysDBusNames"]).split()
    return names[0] if names else ""


def get_brightness():
    d = brightness_display()
    if d:
        obj = "/org/kde/ScreenBrightness/" + d
        cur = run(["qdbus6", "org.kde.ScreenBrightness", obj, "org.kde.ScreenBrightness.Display.Brightness"])
        mx = run(["qdbus6", "org.kde.ScreenBrightness", obj, "org.kde.ScreenBrightness.Display.MaxBrightness"])
        try:
            return round(int(cur) * 100 / max(1, int(mx)))
        except ValueError:
            pass
    o = run(["ddcutil", "getvcp", "10", "--brief"], timeout=8)
    m = re.search(r"C (\d+) (\d+)", o)
    if m:
        return round(int(m.group(1)) * 100 / max(1, int(m.group(2))))
    return None


def set_brightness(pct):
    pct = max(0, min(100, int(pct)))
    d = brightness_display()
    if d:
        obj = "/org/kde/ScreenBrightness/" + d
        mx = run(["qdbus6", "org.kde.ScreenBrightness", obj, "org.kde.ScreenBrightness.Display.MaxBrightness"])
        try:
            val = round(int(mx) * pct / 100)
            run(["qdbus6", "org.kde.ScreenBrightness", obj,
                 "org.kde.ScreenBrightness.Display.SetBrightness", str(val), "0"])
            return {"ok": True}
        except ValueError:
            pass
    run(["ddcutil", "setvcp", "10", str(pct)], timeout=10)
    return {"ok": True}


def get_volume():
    o = run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
    m = re.search(r"([\d.]+)", o)
    return (round(float(m.group(1)) * 100) if m else None), ("MUTED" in o)


def audio():
    vol, muted = get_volume()
    default = run(["pactl", "get-default-sink"])
    sinks = []
    try:
        for s in json.loads(run(["pactl", "-f", "json", "list", "sinks"]) or "[]"):
            sinks.append({"name": s.get("name"), "description": s.get("description"),
                          "default": s.get("name") == default})
    except Exception:
        pass
    return {"volume": vol, "muted": muted, "sinks": sinks}


def network():
    devs = []
    for line in run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "dev"]).splitlines():
        parts = line.split(":")
        if len(parts) >= 4 and parts[1] in ("ethernet", "wifi") and parts[2].startswith("connected") \
                and "externally" not in parts[2]:
            devs.append({"device": parts[0], "type": parts[1], "connection": ":".join(parts[3:])})
    wifi = run(["nmcli", "radio", "wifi"])
    has_wifi = "wifi" in run(["nmcli", "-t", "-f", "TYPE", "dev"])
    return {"connected": devs, "wifi_enabled": wifi == "enabled", "has_wifi": has_wifi}


def bluetooth():
    show = run(["bluetoothctl", "show"])
    if not show or "No default controller" in show:
        return {"available": False, "powered": False, "devices": []}
    powered = "Powered: yes" in show
    devices = []
    for line in run(["bluetoothctl", "devices", "Paired"]).splitlines():
        m = re.match(r"Device ([0-9A-F:]{17}) (.+)", line)
        if m:
            info = run(["bluetoothctl", "info", m.group(1)])
            devices.append({"mac": m.group(1), "name": m.group(2), "connected": "Connected: yes" in info})
    return {"available": True, "powered": powered, "devices": devices}


def status():
    vol, muted = get_volume()
    net = network()
    return {"volume": vol, "muted": muted, "net": net, "windows": wm.list_windows()}


def sysinfo():
    def readf(p):
        try:
            return open(p).read()
        except Exception:
            return ""
    osname = re.search(r'PRETTY_NAME="([^"]+)"', readf("/etc/os-release"))
    cpu = re.search(r"model name\s*:\s*(.+)", readf("/proc/cpuinfo"))
    mem = {k: int(v) for k, v in re.findall(r"(\w+):\s+(\d+) kB", readf("/proc/meminfo"))}
    st = os.statvfs(HOME)
    up = float(readf("/proc/uptime").split()[0] or 0)
    gpu = run(["nvidia-smi", "--query-gpu=name", "--format=csv,noheader"]) or ""
    return {
        "hostname": os.uname().nodename,
        "os": osname.group(1) if osname else "Linux",
        "kernel": os.uname().release,
        "cpu": cpu.group(1).strip() if cpu else "",
        "gpu": gpu.splitlines()[0] if gpu else "",
        "mem_total": mem.get("MemTotal", 0) * 1024,
        "mem_used": (mem.get("MemTotal", 0) - mem.get("MemAvailable", 0)) * 1024,
        "disk_total": st.f_blocks * st.f_frsize,
        "disk_free": st.f_bavail * st.f_frsize,
        "uptime": int(up),
        "desktop": os.environ.get("XDG_CURRENT_DESKTOP", ""),
    }


def power(action):
    if os.environ.get("TILE_HOME_FILES"):   # test sandbox
        return {"ok": False}
    kde = "kde" in current_desktops()
    if action == "lock":
        run(["loginctl", "lock-session"])
    elif action == "suspend":
        run(["systemctl", "suspend"])
    elif action == "logout":
        if kde:
            spawn(["qdbus6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.logout"])
        else:
            spawn(["gnome-session-quit", "--logout", "--no-prompt"])
    elif action == "reboot":
        if kde:
            spawn(["qdbus6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.logoutAndReboot"])
        else:
            spawn(["systemctl", "reboot"])
    elif action == "shutdown":
        if kde:
            spawn(["qdbus6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.logoutAndShutdown"])
        else:
            spawn(["systemctl", "poweroff"])
    return {"ok": True}


# ---------------------------------------------------------------- display

ROT = {1: "none", 2: "left", 4: "inverted", 8: "right"}
REVERT = os.path.join(CACHE, "display-revert.json")


def displays():
    try:
        outs = json.loads(run(["kscreen-doctor", "-j"]))["outputs"]
    except Exception:
        return []
    res = []
    for o in outs:
        if not (o.get("connected") and o.get("enabled")):
            continue
        modes = {}
        for m in o["modes"]:
            key = (m["size"]["width"], m["size"]["height"], round(m["refreshRate"]))
            if key not in modes or m["id"] == o["currentModeId"]:
                modes[key] = m["id"]
        cur = next((m for m in o["modes"] if m["id"] == o["currentModeId"]), None)
        res.append({
            "name": o["name"], "scale": o.get("scale", 1), "rotation": ROT.get(o.get("rotation", 1), "none"),
            "mode": o["currentModeId"],
            "w": cur["size"]["width"] if cur else 0, "h": cur["size"]["height"] if cur else 0,
            "hz": round(cur["refreshRate"]) if cur else 0,
            "modes": [{"w": k[0], "h": k[1], "hz": k[2], "id": v}
                      for k, v in sorted(modes.items(), reverse=True)],
        })
    return res


def display_set(name, key, val):
    """Apply one change; a detached watchdog undoes it unless display-keep runs."""
    if key not in ("mode", "scale", "rotation"):
        return {"ok": False}
    cur = next((d for d in displays() if d["name"] == name), None)
    if not cur:
        return {"ok": False}
    os.makedirs(CACHE, exist_ok=True)
    token = str(os.getpid())
    pre = f"output.{name}."
    with open(REVERT, "w") as f:
        json.dump({"token": token, "args": [f"{pre}mode.{cur['mode']}", f"{pre}scale.{cur['scale']}",
                                            f"{pre}rotation.{cur['rotation']}"]}, f)
    spawn([sys.executable, os.path.abspath(__file__), "display-watch", token])
    run(["kscreen-doctor", f"{pre}{key}.{val}"], timeout=10)
    return {"ok": True}


def display_revert(token=None):
    try:
        with open(REVERT) as f:
            d = json.load(f)
    except Exception:
        return {"ok": False}
    if token and d["token"] != token:
        return {"ok": False}
    os.remove(REVERT)
    run(["kscreen-doctor"] + d["args"], timeout=10)
    return {"ok": True}


# ---------------------------------------------------------------- sound / network / bluetooth details

def pct(vol):
    try:
        return int(next(iter(vol.values()))["value_percent"].strip("%"))
    except Exception:
        return 0


def pactl_json(kind):
    try:
        return json.loads(run(["pactl", "-f", "json", "list", kind]) or "[]")
    except Exception:
        return []


def audio_detail():
    default = run(["pactl", "get-default-source"])
    src = [{"name": s["name"], "description": s["description"], "default": s["name"] == default,
            "volume": pct(s["volume"]), "muted": s["mute"]}
           for s in pactl_json("sources") if not s["name"].endswith(".monitor")]
    streams = []
    for s in pactl_json("sink-inputs"):
        p = s.get("properties", {})
        name = p.get("application.name") or p.get("media.name") or "?"
        if name != "Tile Home":
            streams.append({"index": s["index"], "name": name, "media": p.get("media.name", ""),
                            "volume": min(100, pct(s["volume"]))})
    return {"sources": src, "streams": streams}


def sink_label(s):
    """Short names a person would use instead of the driver's description."""
    d = s.get("description") or s.get("name") or ""
    port = next((p for p in s.get("ports", []) if p.get("name") == s.get("active_port")), {})
    screen = re.search(r"\[([^\]]+)\]\s*$", d)
    if "hdmi" in s.get("name", "") or port.get("type") == "HDMI":
        return (lang.t("モニター（%s）") % screen.group(1) if screen else lang.t("モニター")), "monitor"
    short = re.sub(r"\s*(アナログ|デジタル)?(ステレオ|サラウンド|モノ).*$|\s*(Analog|Digital) Stereo.*$", "", d).strip() or d
    if "iec958" in s.get("name", ""):
        short += lang.t("（デジタル）")
    kind = port.get("type", "")
    head = kind in ("Headphones", "Headset") or re.search(r"head|bluez|lightspeed|wireless", d + s.get("name", ""), re.I)
    return short, "headphones" if head else "speaker"


_apps = None
_apps_at = 0.0


def known_apps():
    """list_apps() for long-running callers, refreshed now and then."""
    global _apps, _apps_at
    if _apps is None or time.time() - _apps_at > 300:
        _apps, _apps_at = list_apps(), time.time()
    return _apps


_steam, _steam_at = [], 0


def list_steam_known():
    global _steam, _steam_at
    if time.time() - _steam_at > 60:
        _steam, _steam_at = list_steam(), time.time()
    return _steam


def is_game(cls, full):
    """Games keep their buttons and are not covered by notifications."""
    c = cls.lower()
    if c.startswith("steam_app_") or c.endswith(".exe") or c == "gamescope":
        return True
    if not c or c in ("steam", "tile home"):
        return False
    for a in known_apps():
        did = a["id"].lower().removesuffix(".desktop")
        if c in (did, a["wmclass"].lower()) or did.endswith("." + c):
            return "Game" in a["categories"] and "steam" not in did
    return bool(full)     # nothing installed under that name, and it fills the screen


def stream_app(p):
    """(name, icon) of the application behind a sound stream."""
    keys = [str(p.get(k) or "").lower() for k in ("pipewire.access.portal.app_id", "application.id",
                                                  "application.process.binary", "application.name")]
    for k in filter(None, keys):
        for a in known_apps():
            did = a["id"].lower().removesuffix(".desktop")
            if k in (did, a["wmclass"].lower(), a["name"].lower()) or did.endswith("." + k):
                return a["name"], a["icon"]
    return p.get("application.name") or p.get("media.name") or "?", ""


def quick(full=True):
    """State for the quick settings panel; the slow parts only when it opens."""
    vol, muted = get_volume()
    default = run(["pactl", "get-default-sink"])
    sinks = []
    for s in pactl_json("sinks"):
        label, icon = sink_label(s)
        sinks.append({"name": s["name"], "label": label, "icon": icon, "on": s["name"] == default})
    streams = []
    for s in pactl_json("sink-inputs"):
        p = s.get("properties", {})
        if p.get("application.name") == "Tile Home" or p.get("media.role") == "event":
            continue
        name, icon = stream_app(p)
        media = p.get("media.name") or ""
        if media.lower() in ("playback", "audiostream", "audio stream", "playstream", "output", "-"):
            media = ""
        streams.append({"index": s["index"], "label": name, "sub": media, "icon": icon,
                        "volume": min(100, pct(s["volume"])), "muted": bool(s["mute"])})
    mic = run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"])
    res = {"volume": vol or 0, "muted": muted, "sinks": sinks, "streams": streams,
           "mic": "MUTED" not in mic if mic else None}
    try:
        with open(os.path.join(HOME, ".config/tile-home/config.json")) as f:
            res["dark"] = bool(json.load(f).get("dark"))
    except Exception:
        res["dark"] = False
    if full:
        res["brightness"] = get_brightness()
        show = run(["bluetoothctl", "show"])
        res["bluetooth"] = "Powered: yes" in show if "Powered:" in show else None
    return res


def quick_do(what, arg):
    if what == "volume":
        run(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", f"{max(0, min(100, int(arg)))}%"])
    elif what == "mute":
        run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
    elif what == "sink":
        run(["pactl", "set-default-sink", arg])
    elif what.startswith("stream:"):
        run(["pactl", "set-sink-input-volume", str(int(what[7:])), f"{max(0, min(100, int(arg)))}%"])
    elif what.startswith("streammute:"):
        run(["pactl", "set-sink-input-mute", str(int(what[11:])), "toggle"])
    elif what == "mic":
        run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])
    elif what == "brightness":
        set_brightness(arg)
    elif what == "bluetooth":
        run(["bluetoothctl", "power", arg])


def net_detail():
    res = network()
    for c in res["connected"]:
        o = run(["nmcli", "-t", "-e", "no", "-f", "GENERAL.HWADDR,IP4", "dev", "show", c["device"]])
        kv = [l.split(":", 1) for l in o.splitlines() if ":" in l]
        c["mac"] = next((v for k, v in kv if k == "GENERAL.HWADDR"), "")
        c["ip"] = next((v.split("/")[0] for k, v in kv if k.startswith("IP4.ADDRESS")), "")
        c["gateway"] = next((v for k, v in kv if k == "IP4.GATEWAY"), "")
        c["dns"] = "、".join(v for k, v in kv if k.startswith("IP4.DNS"))
    res["connectivity"] = run(["nmcli", "-t", "networking", "connectivity"])
    return res


def bt_lines(*args):
    return dict(re.findall(r"Device ([0-9A-F:]{17}) (.+)", run(["bluetoothctl", "devices", *args])))


def bt_scan():
    run(["bluetoothctl", "--timeout", "8", "scan", "on"], timeout=12)
    paired = bt_lines("Paired")
    return {"devices": [{"mac": m, "name": n} for m, n in bt_lines().items()
                        if m not in paired and n.replace("-", ":") != m]}


def bt_pair(mac):
    # Keep discovery running: BlueZ forgets unpaired devices soon after it stops.
    spawn(["bluetoothctl", "--timeout", "25", "scan", "on"])
    run(["bluetoothctl", "--agent", "NoInputNoOutput", "pair", mac], timeout=25)
    ok = "Paired: yes" in run(["bluetoothctl", "info", mac])
    if ok:
        run(["bluetoothctl", "trust", mac])
        run(["bluetoothctl", "connect", mac], timeout=15)
    return {"ok": ok}


def main():
    a = sys.argv[1:]
    if not a:
        out({"error": "no command"})
        return
    c = a[0]
    if c == "apps":
        out({"apps": list_apps(), "steam": list_steam(), "user": os.environ.get("USER", ""),
             "browser": run(["xdg-settings", "get", "default-web-browser"]),
             "face": next((p for p in (os.path.join(HOME, ".face.icon"), os.path.join(HOME, ".face"))
                           if os.path.exists(p)), "")})
    elif c == "icon":
        out({"path": resolve_icon(a[1])})
    elif c == "launch":
        out(launch(a[1]))
    elif c == "launch-steam":
        out(launch_steam(a[1]))
    elif c == "open":
        spawn(["xdg-open", os.path.expanduser(a[1])])
        out({"ok": True})
    elif c == "status":
        out(status())
    elif c == "brightness":
        out({"brightness": get_brightness()})
    elif c == "set-brightness":
        out(set_brightness(a[1]))
    elif c == "audio":
        out(audio())
    elif c == "set-volume":
        run(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", f"{max(0, min(100, int(a[1])))}%"])
        out({"ok": True})
    elif c == "toggle-mute":
        run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
        out({"ok": True})
    elif c == "set-sink":
        run(["pactl", "set-default-sink", a[1]])
        out({"ok": True})
    elif c == "network":
        out(network())
    elif c == "wifi":
        run(["nmcli", "radio", "wifi", a[1]])
        out({"ok": True})
    elif c == "bluetooth":
        out(bluetooth())
    elif c == "bt-power":
        run(["bluetoothctl", "power", a[1]])
        out({"ok": True})
    elif c == "bt-connect":
        run(["bluetoothctl", "connect", a[1]], timeout=15)
        out({"ok": True})
    elif c == "bt-disconnect":
        run(["bluetoothctl", "disconnect", a[1]], timeout=10)
        out({"ok": True})
    elif c == "sysinfo":
        out(sysinfo())
    elif c == "super-back":
        import dbus
        import supers
        supers.Supers(dbus.SessionBus()).give_back()
        out({"ok": True})
    elif c == "raise":
        out(wm.raise_home())
    elif c == "desktop":
        out(wm.show_desktop())
    elif c == "windows":
        out({"windows": wm.list_windows()})
    elif c == "activate":
        out(wm.activate(a[1]))
    elif c == "close":
        for wid in a[1:]:
            wm.close(wid)
        out({"ok": True})
    elif c == "power":
        out(power(a[1]))
    elif c == "displays":
        out({"displays": displays()})
    elif c == "display-set":
        out(display_set(a[1], a[2], a[3]))
    elif c == "display-keep":
        if os.path.exists(REVERT):
            os.remove(REVERT)
        out({"ok": True})
    elif c == "display-revert":
        out(display_revert())
    elif c == "display-watch":
        time.sleep(17)
        display_revert(a[1])
    elif c == "audio-detail":
        out(audio_detail())
    elif c == "set-source":
        run(["pactl", "set-default-source", a[1]])
        out({"ok": True})
    elif c == "set-mic":
        run(["pactl", "set-source-volume", "@DEFAULT_SOURCE@", f"{max(0, min(100, int(a[1])))}%"])
        out({"ok": True})
    elif c == "mute-mic":
        run(["pactl", "set-source-mute", "@DEFAULT_SOURCE@", a[1]])
        out({"ok": True})
    elif c == "set-stream":
        run(["pactl", "set-sink-input-volume", str(int(a[1])), f"{max(0, min(100, int(a[2])))}%"])
        out({"ok": True})
    elif c == "net-detail":
        out(net_detail())
    elif c == "bt-scan":
        out(bt_scan())
    elif c == "bt-pair":
        out(bt_pair(a[1]))
    elif c == "bt-remove":
        run(["bluetoothctl", "remove", a[1]])
        out({"ok": True})
    elif c == "places":
        files.prune()
        out({"places": files.places(),
             "icons": {k: next(filter(None, map(resolve_icon, v)), "") for k, v in files.ICONS.items()}})
    elif c == "ls":
        out(files.listing(a[1]))
    elif c == "drives":
        import drives
        drives.run(a[1])
    elif c == "photos":
        out(files.gallery())
    elif c == "scaled":
        out({"files": {p: files.scaled(p, int(a[1]), int(a[2])) for p in a[3:]}})
    elif c == "file":
        out(files.operate(*a[1:]))
    elif c == "files":        # several at once: files OP JSON
        out(files.many(a[1], json.loads(a[2])))
    elif c == "clips":
        import clips
        out(clips.command(a[1], json.loads(a[2]) if len(a) > 2 else {}))
    elif c == "open-file":
        spawn(["xdg-open", a[1]])
        out({"app": files.default_app(a[1])})
    elif c == "quick":
        out(quick())
    elif c in ("background", "stop-app", "tray-press", "phones", "share", "pair", "pair-code"):
        import tray
        if c == "background":
            out({"items": tray.background(wm.list_windows())})
        elif c == "stop-app":
            out({"ok": tray.stop(a[1], wm.list_windows())})
        elif c == "tray-press":
            out({"ok": tray.press(tray.connect(), a[1])})
        elif c == "phones":
            out(tray.phones())
        elif c == "share":
            out(tray.share(a[1], a[2:]))
        elif c == "pair":
            out(tray.pair(a[1]))
        else:
            out(tray.pair_code(a[1]))
    else:
        out({"error": "unknown command " + c})


if __name__ == "__main__":
    main()
