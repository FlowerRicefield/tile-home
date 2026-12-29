"""Files, photos and thumbnails for the Tile Home pages."""
import errno
import hashlib
import json
import mimetypes
import os
import re
import shutil
import subprocess
import time

HOME = os.environ.get("TILE_HOME_FILES") or os.path.expanduser("~")
THUMBS = os.path.join(os.path.expanduser("~"), ".cache", "tile-home", "thumbs")
IMAGE = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".avif", ".heic", ".tif", ".tiff", ".jxl"}
VIDEO = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".mpg", ".mpeg", ".wmv", ".flv"}
ICONS = {
    "folder": ["folder"], "image": ["image-x-generic"], "video": ["video-x-generic"],
    "audio": ["audio-x-generic"], "pdf": ["application-pdf"], "text": ["text-x-generic", "text-plain"],
    "archive": ["application-zip", "package-x-generic"], "code": ["text-x-script", "text-x-generic"],
    "doc": ["x-office-document"], "sheet": ["x-office-spreadsheet"], "slides": ["x-office-presentation"],
    "app": ["application-x-executable"], "other": ["unknown", "application-octet-stream", "text-x-generic"],
}
EXT = {
    "archive": "zip 7z rar tar gz xz zst bz2 iso", "pdf": "pdf",
    "code": "py js ts json gd sh c cpp h rs go html css qml yaml yml toml xml",
    "doc": "doc docx odt rtf", "sheet": "xls xlsx ods csv", "slides": "ppt pptx odp",
    "app": "appimage exe desktop bin", "text": "txt md log ini conf cfg srt",
}
KIND = {"." + e: k for k, v in EXT.items() for e in v.split()}


def user_dir(key, fallback):
    try:
        with open(os.path.expanduser("~/.config/user-dirs.dirs")) as f:
            m = re.search(rf'^XDG_{key}_DIR="([^"]+)"', f.read(), re.M)
        if m:
            return m.group(1).replace("$HOME", HOME)
    except OSError:
        pass
    return os.path.join(HOME, fallback)


def kind_of(name):
    ext = os.path.splitext(name)[1].lower()
    if ext in IMAGE:
        return "image"
    if ext in VIDEO:
        return "video"
    if ext in KIND:
        return KIND[ext]
    mime = mimetypes.guess_type(name)[0] or ""
    return {"audio": "audio", "text": "text"}.get(mime.split("/")[0], "other")


def places():
    res = [("ダウンロード", user_dir("DOWNLOAD", "ダウンロード")), ("ドキュメント", user_dir("DOCUMENTS", "ドキュメント")),
           ("画像", user_dir("PICTURES", "画像")), ("ビデオ", user_dir("VIDEOS", "ビデオ")),
           ("音楽", user_dir("MUSIC", "音楽")), ("デスクトップ", user_dir("DESKTOP", "デスクトップ")), ("ホーム", HOME)]
    media = os.path.join("/run/media", os.environ.get("USER", ""))
    if os.path.isdir(media):
        res += [(n, os.path.join(media, n)) for n in sorted(os.listdir(media))]
    return [{"name": n, "path": p} for n, p in res if os.path.isdir(p)]


def entry(e):
    try:
        st = e.stat()
        folder = e.is_dir()
    except OSError:
        return None
    return {"id": e.path, "name": e.name, "kind": "folder" if folder else kind_of(e.name),
            "size": st.st_size, "mtime": int(st.st_mtime)}


def listing(path):
    try:
        with os.scandir(path) as it:
            res = [x for x in (entry(e) for e in it if not e.name.startswith(".")) if x]
    except OSError as e:
        return {"path": path, "entries": [], "error": e.strerror}
    natural = lambda x: [int(t) if t.isdigit() else t for t in re.split(r"(\d+)", x["name"].lower())]
    res.sort(key=lambda x: (x["kind"] != "folder", [(isinstance(t, str), t) for t in natural(x)]))
    return {"path": path, "entries": res}


def photos():
    res, seen = [], set()
    for root in (user_dir("PICTURES", "画像"), user_dir("VIDEOS", "ビデオ")):
        for dp, dns, fns in os.walk(root):
            dns[:] = [d for d in dns if not d.startswith(".")]
            rel = os.path.relpath(dp, root)
            for fn in fns:
                kind = kind_of(fn)
                p = os.path.join(dp, fn)
                if fn.startswith(".") or kind not in ("image", "video") or p in seen:
                    continue
                seen.add(p)
                try:
                    mt = int(os.stat(p).st_mtime)
                except OSError:
                    continue
                res.append({"id": p, "name": fn, "kind": kind, "mtime": mt,
                            "album": "" if rel == "." else rel.split(os.sep)[0]})
    res.sort(key=lambda x: -x["mtime"])
    return {"entries": res}


def scaled(path, w, h):
    """Path of a cached copy that fits w x h, turned upright; "" if it cannot be read."""
    try:
        st = os.stat(path)
    except OSError:
        return ""
    base = os.path.join(THUMBS, hashlib.md5(f"{path}|{st.st_mtime_ns}|{st.st_size}|{w}x{h}".encode()).hexdigest())
    for ext in (".jpg", ".png"):
        if os.path.exists(base + ext):
            os.utime(base + ext)
            return base + ext
    os.makedirs(THUMBS, exist_ok=True)
    tmp = f"{base}.{os.getpid()}"
    if kind_of(path) == "image":
        try:
            import gi
            gi.require_version("GdkPixbuf", "2.0")
            from gi.repository import GdkPixbuf
            pb = GdkPixbuf.Pixbuf.new_from_file(path)
            pb = pb.apply_embedded_orientation() or pb
            k = min(1.0, w / pb.get_width(), h / pb.get_height())
            if path.lower().endswith(".svg"):
                pb = GdkPixbuf.Pixbuf.new_from_file_at_scale(path, w, h, True)
            elif k < 1:
                pb = pb.scale_simple(max(1, round(pb.get_width() * k)), max(1, round(pb.get_height() * k)),
                                     GdkPixbuf.InterpType.BILINEAR)
            if pb.get_has_alpha():
                out = base + ".png"
                pb.savev(tmp, "png", ["compression"], ["1"])
            else:
                out = base + ".jpg"
                pb.savev(tmp, "jpeg", ["quality"], ["90"])
            os.replace(tmp, out)
            return out
        except Exception:
            pass
    try:
        subprocess.run(["ffmpegthumbnailer", "-i", path, "-o", tmp, "-c", "jpeg", "-q", "9", "-s", str(max(w, h))],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20, check=True)
        os.replace(tmp, base + ".jpg")
        return base + ".jpg"
    except Exception:
        return ""


def prune():
    """Forget thumbnails nobody has looked at for a month."""
    try:
        for e in os.scandir(THUMBS):
            if time.time() - e.stat().st_mtime > 30 * 86400:
                os.remove(e.path)
    except OSError:
        pass


def free_name(folder, name):
    stem, ext = os.path.splitext(name)
    p, n = os.path.join(folder, name), 2
    while os.path.lexists(p):
        p = os.path.join(folder, f"{stem} ({n}){ext}")
        n += 1
    return p


def bad_name(name):
    return not name.strip() or "/" in name or name in (".", "..")


def operate(op, *a):
    """Nothing here ever overwrites or permanently deletes a file."""
    try:
        if op == "trash":
            r = subprocess.run(["gio", "trash", "--", a[0]], capture_output=True, text=True)
            return {"ok": r.returncode == 0, "error": r.stderr.strip()}
        if op == "rename":
            dst = os.path.join(os.path.dirname(a[0]), a[1])
            if bad_name(a[1]):
                return {"ok": False, "error": "その名前は使えません"}
            if os.path.lexists(dst):
                return {"ok": False, "error": "同じ名前のものがあります"}
            os.rename(a[0], dst)
            return {"ok": True, "path": dst}
        if op == "mkdir":
            if bad_name(a[1]):
                return {"ok": False, "error": "その名前は使えません"}
            dst = free_name(a[0], a[1])
            os.mkdir(dst)
            return {"ok": True, "path": dst}
        if op in ("copy", "move"):
            src, folder = a
            real = os.path.realpath(src)
            if os.path.isdir(src) and (os.path.realpath(folder) + os.sep).startswith(real + os.sep):
                return {"ok": False, "error": "フォルダーを自分の中には入れられません"}
            if op == "move" and os.path.dirname(real) == os.path.realpath(folder):
                return {"ok": True, "path": src}
            dst = free_name(folder, os.path.basename(src))
            if op == "move":
                shutil.move(src, dst)
            elif os.path.isdir(src) and not os.path.islink(src):
                shutil.copytree(src, dst, symlinks=True)
            else:
                shutil.copy2(src, dst, follow_symlinks=False)
            return {"ok": True, "path": dst}
    except (OSError, shutil.Error) as e:
        why = {errno.ENOENT: "元のファイルが見つかりません", errno.EACCES: "書き込みが許可されていません",
               errno.EPERM: "書き込みが許可されていません", errno.EROFS: "書き込みが許可されていません",
               errno.ENOSPC: "空き容量が足りません"}
        return {"ok": False, "error": why.get(getattr(e, "errno", None), "うまくいきませんでした")}
    return {"ok": False, "error": "?"}


def default_app(path):
    try:
        mime = subprocess.run(["xdg-mime", "query", "filetype", path], capture_output=True, text=True,
                              timeout=5).stdout.strip()
        return subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True,
                              timeout=5).stdout.strip()
    except Exception:
        return ""
