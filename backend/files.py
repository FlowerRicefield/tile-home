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
import zipfile

import lang

HOME = os.environ.get("TILE_HOME_FILES") or os.path.expanduser("~")
THUMBS = os.path.join(os.path.expanduser("~"), ".cache", "tile-home", "thumbs")
IMAGE = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".avif", ".heic", ".tif", ".tiff", ".jxl"}
VIDEO = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".mpg", ".mpeg", ".wmv", ".flv"}
ICONS = {
    "folder": ["folder"], "image": ["image-x-generic"], "video": ["video-x-generic"],
    "audio": ["audio-x-generic"], "pdf": ["application-pdf"], "text": ["text-x-generic", "text-plain"],
    "archive": ["application-zip", "package-x-generic"], "code": ["text-x-script", "text-x-generic"],
    "doc": ["x-office-document"], "sheet": ["x-office-spreadsheet"], "slides": ["x-office-presentation"],
    "note": ["text-x-markdown", "text-markdown", "text-x-generic"], "model": ["application-x-blender", "package-x-generic"],
    "app": ["application-x-executable"], "other": ["unknown", "application-octet-stream", "text-x-generic"],
}
EXT = {
    "archive": "zip 7z rar tar gz xz zst bz2 iso", "pdf": "pdf",
    "code": "py js ts json gd sh c cpp h rs go html css qml yaml yml toml xml",
    "doc": "doc docx odt rtf", "sheet": "xls xlsx ods csv", "slides": "ppt pptx odp",
    "app": "appimage exe desktop bin", "text": "txt log ini conf cfg srt", "note": "md markdown",
    "model": "glb gltf fbx obj stl ply blend 3mf", "audio": "mp3 wav flac ogg opus m4a aac wma aiff mid",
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
    res = [(lang.t("ダウンロード"), user_dir("DOWNLOAD", lang.t("ダウンロード"))), (lang.t("ドキュメント"), user_dir("DOCUMENTS", lang.t("ドキュメント"))),
           (lang.t("画像"), user_dir("PICTURES", lang.t("画像"))), (lang.t("ビデオ"), user_dir("VIDEOS", lang.t("ビデオ"))),
           (lang.t("音楽"), user_dir("MUSIC", lang.t("音楽"))), (lang.t("デスクトップ"), user_dir("DESKTOP", lang.t("デスクトップ"))), (lang.t("ホーム"), HOME)]
    media = os.path.join("/run/media", os.environ.get("USER", ""))
    if os.path.isdir(media):
        res += [(n, os.path.join(media, n)) for n in sorted(os.listdir(media))]
    return [{"name": n, "path": p} for n, p in res if os.path.isdir(p)]


# Tags and project live on the file itself, so they follow it when it is renamed or moved.
# user.xdg.tags is what Dolphin and Baloo use too.
TAGS, PROJECT = "user.xdg.tags", "user.tile-home.project"
KNOWN = os.path.join(HOME, ".config", "tile-home", "labels.json")


def attr(path, name):
    try:
        return os.getxattr(path, name).decode(errors="replace").strip()
    except OSError:
        return ""


def labels(path):
    res = {}
    tags = [t.strip() for t in attr(path, TAGS).split(",") if t.strip()]
    if tags:
        res["tags"] = tags
    project = attr(path, PROJECT)
    if project:
        res["project"] = project
    return res


def known():
    """Every tag and project used so far, latest first."""
    try:
        with open(KNOWN) as f:
            d = json.load(f)
        return {"tags": d["tags"], "projects": d["projects"], "files": d.get("files", [])}
    except (OSError, ValueError, KeyError):
        return {"tags": [], "projects": [], "files": []}


def set_attr(path, name, value):
    if value:
        os.setxattr(path, name, value.encode())
    elif attr(path, name):
        os.removexattr(path, name)


def inside(folder):
    """Everything in a folder, except hidden things and what tools put there (.git, node_modules)."""
    for dp, dns, fns in os.walk(folder):
        dns[:] = [d for d in dns if not d.startswith(".") and d not in ("node_modules", "__pycache__")]
        for n in dns + fns:
            p = os.path.join(dp, n)
            if not n.startswith(".") and not os.path.islink(p):
                yield p


def label(paths, add, remove, project, deep=False):
    """project None: leave as it is. deep: what is in the folders too."""
    every = list(dict.fromkeys([*paths, *(q for p in paths if deep and os.path.isdir(p) and not os.path.islink(p) for q in inside(p))]))
    done, error = [], None
    for p in every:
        try:
            tags = [t for t in labels(p).get("tags", []) if t not in remove]
            set_attr(p, TAGS, ",".join(tags + [t for t in add if t not in tags]))
            if project is not None:
                set_attr(p, PROJECT, project)
            done.append(p)
        except OSError as e:
            error = error or e
    if not done and error:
        raise error
    k = known()
    k["tags"] = (add + [t for t in k["tags"] if t not in add])[:200]
    if project:
        k["projects"] = ([project] + [x for x in k["projects"] if x != project])[:200]
    # For the gallery. A file moved by another program is found again when it gets its next tag.
    mine = [p for p in done if kind_of(p) in GROUPS and os.path.isfile(p) and labels(p)]
    was = set(done)
    k["files"] = (mine + [p for p in k["files"] if p not in was and os.path.isfile(p)])[:20000]
    keep_known(k)
    return {"ok": True, "count": len(done), "failed": len(every) - len(done)}


def follow(old, new):
    """A tagged file (or a folder with some inside) has a new place."""
    k = known()
    files = [new + p[len(old):] if p == old or p.startswith(old + os.sep) else p for p in k["files"]]
    if files != k["files"]:
        k["files"] = files
        keep_known(k)


def keep_known(k):
    os.makedirs(os.path.dirname(KNOWN), exist_ok=True)
    with open(KNOWN + ".new", "w") as f:
        json.dump(k, f, ensure_ascii=False)
    os.replace(KNOWN + ".new", KNOWN)


def rename_many(pairs):
    """[[path, new name]]: all of them or none, also when names are swapped around."""
    froms = {p for p, _ in pairs}
    news = [os.path.join(os.path.dirname(p), n) for p, n in pairs]
    if any(bad_name(n) or len(n.encode()) > 255 for _, n in pairs):
        return {"ok": False, "error": lang.t("使えない名前があります")}
    if len(set(news)) < len(news):
        return {"ok": False, "error": lang.t("同じ名前が2つできてしまいます")}
    if any(os.path.lexists(n) and n not in froms for n in news):
        return {"ok": False, "error": lang.t("同じ名前のものがあります")}
    done = []
    try:
        for i, (p, _) in enumerate(pairs):
            tmp = os.path.join(os.path.dirname(p), f".tile-home-{os.getpid()}-{i}")
            os.rename(p, tmp)
            done.append((p, tmp))
        for i, n in enumerate(news):
            os.rename(done[i][1], n)
            done[i] = (done[i][0], n)
    except OSError:
        # Two steps back as well: an old name may be taken by a new one.
        for i, (p, now) in enumerate(done):
            tmp = os.path.join(os.path.dirname(p), f".tile-home-{os.getpid()}-{i}")
            if now != tmp:
                os.rename(now, tmp)
            done[i] = (p, tmp)
        for p, tmp in done:
            os.rename(tmp, p)
        raise
    for (p, _), n in zip(pairs, news):
        follow(p, n)
    return {"ok": True, "path": news[0], "count": len(news)}


def pack(paths):
    folder = os.path.dirname(paths[0])
    first = os.path.basename(paths[0])
    if len(paths) > 1:
        name = os.path.basename(folder) or lang.t("まとめ")
    else:
        name = first if os.path.isdir(paths[0]) else os.path.splitext(first)[0]
    dst = free_name(folder, name + ".zip")
    tmp = os.path.join(folder, f".tile-home-{os.getpid()}.zip")
    try:
        with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED, strict_timestamps=False) as z:
            for p in paths:
                base = os.path.dirname(p)
                z.write(p, os.path.relpath(p, base))
                if os.path.isdir(p):
                    for dp, dns, fns in os.walk(p):
                        for n in dns + fns:
                            q = os.path.join(dp, n)
                            if os.path.isfile(q) or os.path.isdir(q):
                                z.write(q, os.path.relpath(q, base))
        os.rename(tmp, dst)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    return {"ok": True, "path": dst}


CONVERT = {
    "png": ["image"], "jpg": ["image"], "webp": ["image"], "mp4": ["video"], "mp3": ["audio", "video"], "wav": ["audio", "video"],
}


def convert_one(src, to, dst):
    if to in ("png", "jpg"):
        import gi
        gi.require_version("GdkPixbuf", "2.0")
        from gi.repository import GdkPixbuf
        try:
            pb = GdkPixbuf.Pixbuf.new_from_file(src)
        except Exception:
            pb = None                     # a format only ffmpeg knows
        if pb:
            pb = pb.apply_embedded_orientation() or pb
            if to == "jpg" and pb.get_has_alpha():
                pb = pb.composite_color_simple(pb.get_width(), pb.get_height(), GdkPixbuf.InterpType.NEAREST,
                                               255, 16, 0xFFFFFF, 0xFFFFFF)
            pb.savev(dst, "png" if to == "png" else "jpeg", *(([], []) if to == "png" else (["quality"], ["93"])))
            return
    args = {
        "png": ["-frames:v", "1"], "jpg": ["-frames:v", "1", "-q:v", "2"], "webp": ["-quality", "90"],
        "mp3": ["-vn", "-c:a", "libmp3lame", "-q:a", "2"], "wav": ["-vn", "-c:a", "pcm_s16le"],
        # Even sizes and 4:2:0, or phones and browsers refuse to play it.
        "mp4": ["-map", "0:v:0", "-map", "0:a:0?", "-c:v", "libx264", "-crf", "20", "-preset", "fast", "-pix_fmt", "yuv420p",
                "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"],
    }[to]
    codec = ""
    if to == "mp4":
        codec = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=codec_name,pix_fmt",
                                "-of", "csv=p=0", src], capture_output=True, text=True).stdout.strip()
        if codec == "h264,yuv420p":       # already right inside: no need to lose quality
            args = ["-map", "0:v:0", "-map", "0:a:0?", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"]
    r = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", src, *args, dst], capture_output=True, text=True)
    if r.returncode or not os.path.getsize(dst):
        raise ValueError(r.stderr[-200:])


def convert(paths, to):
    made, failed = [], 0
    for p in paths:
        if kind_of(p) not in CONVERT[to] or p.lower().endswith("." + to):
            continue
        folder, name = os.path.split(p)
        tmp = os.path.join(folder, f".tile-home-{os.getpid()}.{to}")
        try:
            convert_one(p, to, tmp)
            dst = free_name(folder, os.path.splitext(name)[0] + "." + to)
            os.rename(tmp, dst)
            made.append(dst)
            have = labels(p)
            set_attr(dst, TAGS, ",".join(have.get("tags", [])))
            set_attr(dst, PROJECT, have.get("project", ""))
        except Exception:
            failed += 1
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
    return {"ok": bool(made), "path": made[0] if made else "", "count": len(made), "failed": failed,
            "error": "" if made else lang.t("変換できませんでした")}


def details(paths):
    size = files = folders = newest = 0
    for p in paths:
        st = os.lstat(p)
        newest = max(newest, st.st_mtime)
        if not os.path.isdir(p) or os.path.islink(p):
            files += 1
            size += st.st_size
            continue
        folders += 1
        for dp, dns, fns in os.walk(p):
            folders += len(dns)
            for n in fns:
                try:
                    st = os.lstat(os.path.join(dp, n))
                except OSError:
                    continue
                files += 1
                size += st.st_size
                newest = max(newest, st.st_mtime)
    res = {"ok": True, "size": size, "files": files, "folders": folders, "mtime": int(newest)}
    if len(paths) == 1:
        res.update(labels(paths[0]))
        if kind_of(paths[0]) in ("image", "video", "audio") and os.path.isfile(paths[0]):
            try:
                d = json.loads(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=width,height:format=duration", "-of", "json",
                                               paths[0]], capture_output=True, text=True, timeout=10).stdout)
                v = next((s for s in d.get("streams", []) if s.get("width")), {})
                if v and kind_of(paths[0]) != "audio":
                    res["pixels"] = f"{v['width']} × {v['height']}"
                if kind_of(paths[0]) != "image" and d.get("format", {}).get("duration"):
                    res["seconds"] = round(float(d["format"]["duration"]))
            except Exception:
                pass
    return res


def many(op, a):
    try:
        if op == "rename":
            return rename_many(a["pairs"])
        if op == "zip":
            return pack(a["paths"])
        if op == "convert":
            return convert(a["paths"], a["to"])
        if op == "details":
            return details(a["paths"])
        if op == "label":
            return label(a["paths"], a["add"], a["remove"], a["project"], a.get("deep", False))
        if op == "known":
            return known()
        # trash, copy, move: one after the other; the first problem is reported
        done, error, path = 0, "", ""
        for p in a["paths"]:
            r = operate(op, p, *([a["to"]] if "to" in a else []))
            if r["ok"]:
                done += 1
                path = path or r.get("path", "")
            else:
                error = error or r.get("error", "")
        return {"ok": done > 0, "count": done, "failed": len(a["paths"]) - done, "path": path, "error": error}
    except OSError as e:
        return {"ok": False, "error": why(e)}


def why(e):
    return {errno.ENOENT: lang.t("元のファイルが見つかりません"), errno.EACCES: lang.t("書き込みが許可されていません"),
            errno.EPERM: lang.t("書き込みが許可されていません"), errno.EROFS: lang.t("書き込みが許可されていません"),
            errno.ENOSPC: lang.t("空き容量が足りません"), errno.ENOTSUP: lang.t("この場所のファイルにはタグを付けられません")}.get(getattr(e, "errno", None), lang.t("うまくいきませんでした"))


def entry(e):
    try:
        st = e.stat()
        folder = e.is_dir()
    except OSError:
        return None
    return {"id": e.path, "name": e.name, "kind": "folder" if folder else kind_of(e.name),
            "size": st.st_size, "mtime": int(st.st_mtime), **labels(e.path)}


def listing(path):
    try:
        with os.scandir(path) as it:
            res = [x for x in (entry(e) for e in it if not e.name.startswith(".")) if x]
    except OSError as e:
        return {"path": path, "entries": [], "error": e.strerror}
    natural = lambda x: [int(t) if t.isdigit() else t for t in re.split(r"(\d+)", x["name"].lower())]
    res.sort(key=lambda x: (x["kind"] != "folder", [(isinstance(t, str), t) for t in natural(x)]))
    return {"path": path, "entries": res}


GROUPS = {"image": "image", "video": "video", "audio": "audio", "model": "model",
          "pdf": "paper", "note": "paper", "doc": "paper", "sheet": "paper", "slides": "paper"}


def gallery():
    """Everything with a face, from the usual folders, plus whatever was given a tag elsewhere."""
    res, seen = [], set()

    def add(p, album):
        kind = kind_of(p)
        real = os.path.realpath(p)
        if kind not in GROUPS or real in seen:
            return
        try:
            mt = int(os.stat(p).st_mtime)
        except OSError:
            return
        seen.add(real)
        res.append({"id": p, "name": os.path.basename(p), "kind": kind, "group": GROUPS[kind], "mtime": mt, "album": album, **labels(p)})

    for name, root in ((lang.t("画像"), user_dir("PICTURES", lang.t("画像"))), (lang.t("ビデオ"), user_dir("VIDEOS", lang.t("ビデオ"))), (lang.t("音楽"), user_dir("MUSIC", lang.t("音楽"))),
                       (lang.t("ドキュメント"), user_dir("DOCUMENTS", lang.t("ドキュメント"))), (lang.t("ダウンロード"), user_dir("DOWNLOAD", lang.t("ダウンロード"))),
                       (lang.t("デスクトップ"), user_dir("DESKTOP", lang.t("デスクトップ")))):
        if os.path.realpath(root) == os.path.realpath(HOME):      # an unset folder points at the home folder
            continue
        for dp, dns, fns in os.walk(root):
            dns[:] = [d for d in dns if not d.startswith(".") and d not in ("node_modules", "__pycache__")]
            rel = os.path.relpath(dp, root)
            for fn in fns:
                if not fn.startswith("."):
                    add(os.path.join(dp, fn), name if rel == "." else rel.split(os.sep)[0])
    for p in known()["files"]:
        if os.path.isfile(p):
            add(p, os.path.basename(os.path.dirname(p)))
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
    kind = kind_of(path)
    if kind == "model" and not path.lower().endswith((".blend", ".3mf")):
        import previews
        return previews.model(path, base)        # drawn by Tile Home itself (model.gd)
    if kind not in ("image", "video"):
        try:
            import previews
            if previews.draw(kind, path, tmp, w, h):
                os.replace(tmp, base + ".jpg")
                return base + ".jpg"
        except Exception:
            pass
        if os.path.exists(tmp):
            os.remove(tmp)
        return ""
    if kind == "image":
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
                return {"ok": False, "error": lang.t("その名前は使えません")}
            if os.path.lexists(dst):
                return {"ok": False, "error": lang.t("同じ名前のものがあります")}
            os.rename(a[0], dst)
            follow(a[0], dst)
            return {"ok": True, "path": dst}
        if op == "mkdir":
            if bad_name(a[1]):
                return {"ok": False, "error": lang.t("その名前は使えません")}
            dst = free_name(a[0], a[1])
            os.mkdir(dst)
            return {"ok": True, "path": dst}
        if op in ("copy", "move"):
            src, folder = a
            real = os.path.realpath(src)
            if os.path.isdir(src) and (os.path.realpath(folder) + os.sep).startswith(real + os.sep):
                return {"ok": False, "error": lang.t("フォルダーを自分の中には入れられません")}
            if op == "move" and os.path.dirname(real) == os.path.realpath(folder):
                return {"ok": True, "path": src}
            dst = free_name(folder, os.path.basename(src))
            if op == "move":
                shutil.move(src, dst)
                follow(src, dst)
            elif os.path.isdir(src) and not os.path.islink(src):
                shutil.copytree(src, dst, symlinks=True)
            else:
                shutil.copy2(src, dst, follow_symlinks=False)
            return {"ok": True, "path": dst}
    except (OSError, shutil.Error) as e:
        return {"ok": False, "error": why(e)}
    return {"ok": False, "error": "?"}


def default_app(path):
    try:
        mime = subprocess.run(["xdg-mime", "query", "filetype", path], capture_output=True, text=True,
                              timeout=5).stdout.strip()
        return subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True,
                              timeout=5).stdout.strip()
    except Exception:
        return ""
