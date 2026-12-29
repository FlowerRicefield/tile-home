"""Turns desktop notifications into what the overlay (osd.qml) shows."""
import configparser
import hashlib
import html
import os
import re
import urllib.parse

import th

DIR = os.path.join(th.CACHE, "notes")


def plain(s):
    s = re.sub(r"<br\s*/?>|</p>", "\n", str(s), flags=re.I)
    return html.unescape(re.sub(r"</?[a-zA-Z][^>]*>", "", s)).strip()


def picture(hints):
    """Avatars and album covers arrive as raw pixels."""
    raw = hints.get("image-data") or hints.get("image_data") or hints.get("icon_data")
    if raw:
        try:
            from gi.repository import GdkPixbuf, GLib
            w, h, stride, alpha, bits, _ch, data = raw
            data = bytes(data)
            path = os.path.join(DIR, hashlib.md5(data).hexdigest() + ".png")
            if not os.path.exists(path):
                os.makedirs(DIR, exist_ok=True)
                old = sorted((e.path for e in os.scandir(DIR)), key=os.path.getmtime)
                for p in old[:-40]:
                    os.remove(p)
                pb = GdkPixbuf.Pixbuf.new_from_bytes(GLib.Bytes.new(data), GdkPixbuf.Colorspace.RGB, bool(alpha),
                                                     int(bits), int(w), int(h), int(stride))
                pb.savev(path, "png", [], [])
            return path
        except Exception:
            pass
    p = str(hints.get("image-path") or hints.get("image_path") or "")
    if p.startswith("file://"):
        p = urllib.parse.unquote(p[7:])
    return p if p.startswith("/") and os.path.exists(p) else th.resolve_icon(p)


def app_of(name, hints):
    """The installed application behind a notification, or None."""
    entry = str(hints.get("desktop-entry") or "").lower().removesuffix(".desktop")
    for a in th.known_apps():
        did = a["id"].lower().removesuffix(".desktop")
        if entry and (entry == did or did.endswith("." + entry)):
            return a
    for a in th.known_apps():
        if name and name.lower() == a["name"].lower():
            return a
    return None


def muted_in_settings(app):
    """Respect "show popups" being off for this app in the system settings."""
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        cp.read(os.path.join(th.HOME, ".config/plasmanotifyrc"))
        did = app["id"].removesuffix(".desktop") if app else ""
        return cp.get(f"Applications][{did}", "ShowPopups", fallback="true").lower() == "false"
    except Exception:
        return False


def make(nid, name, icon, title, body, actions, hints):
    app = app_of(str(name), hints)
    pic = picture(hints) or th.resolve_icon(str(icon)) or (app["icon"] if app else "")
    pairs = [(str(k), str(v)) for k, v in zip(actions[::2], actions[1::2])]
    return {"t": "note", "id": int(nid), "app": app["name"] if app else str(name), "appid": app["id"] if app else "",
            "title": plain(title), "body": plain(body), "pic": "file://" + urllib.parse.quote(pic) if pic else "",
            "default": any(k == "default" for k, _ in pairs),
            "actions": [{"key": k, "label": v} for k, v in pairs if k != "default" and v][:2],
            "urgent": int(hints.get("urgency", 1)) == 2, "popup": not muted_in_settings(app)}
