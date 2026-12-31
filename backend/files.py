"""Files, photos and thumbnails for the Tile Home pages."""
import errno
import hashlib
import json
import mimetypes
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.parse
import zipfile

import lang

HOME = os.environ.get("TILE_HOME_FILES") or os.path.expanduser("~")
# Where other drives turn up. A test sandbox never looks at the real ones.
MEDIA = os.environ.get("TILE_HOME_MEDIA") or (os.path.join(HOME, ".media") if os.environ.get("TILE_HOME_FILES") else os.path.join("/run/media", os.environ.get("USER", "")))
THUMBS = os.path.join(os.path.expanduser("~"), ".cache", "tile-home", "thumbs")
IMAGE = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".avif", ".heic", ".tif", ".tiff", ".jxl"}
VIDEO = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".mpg", ".mpeg", ".wmv", ".flv"}
ICONS = {
    "folder": ["folder"], "image": ["image-x-generic"], "video": ["video-x-generic"],
    "audio": ["audio-x-generic"], "pdf": ["application-pdf"], "text": ["text-x-generic", "text-plain"],
    "archive": ["application-zip", "package-x-generic"], "code": ["text-x-script", "text-x-generic"],
    "doc": ["x-office-document"], "sheet": ["x-office-spreadsheet"], "slides": ["x-office-presentation"],
    "note": ["text-x-markdown", "text-markdown", "text-x-generic"], "model": ["application-x-blender", "package-x-generic"],
    "pocket": ["folder-bookmark", "folder-favorites", "folder"], "new": ["folder-new", "list-add", "folder"],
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
        with open(os.path.join(HOME, ".config/user-dirs.dirs")) as f:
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
    res.append((lang.t("ポケット"), POCKETS))
    if os.path.isdir(MEDIA):
        res += [(n, os.path.join(MEDIA, n)) for n in sorted(os.listdir(MEDIA))]
    return [{"name": n, "path": p} for n, p in res if p == POCKETS or os.path.isdir(p)]


# Tags and project live on the file itself, so they follow it when it is renamed or moved.
# user.xdg.tags is what Dolphin and Baloo use too.
# Anything else is written "key: value", one to a line.
TAGS, PROJECT, MORE = "user.xdg.tags", "user.tile-home.project", "user.tile-home.more"
FIELDS = {"project": ("projects", PROJECT, "\n"), "tag": ("tags", TAGS, ","), "more": ("more", MORE, "\n")}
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
    projects = [p.strip() for p in attr(path, PROJECT).split("\n") if p.strip()]      # one to a line
    if projects:
        res["projects"] = projects
    more = [x.strip() for x in attr(path, MORE).split("\n") if x.strip()]
    if more:
        res["more"] = more
    return res


def split_list(s):
    """What was typed in one box: separated by commas of either sort."""
    return list(dict.fromkeys(x for x in (y.strip().lstrip("#").strip() for y in re.split("[、,，\n]", s)) if x))


def split_more(s):
    """The same for "key: value"; what has no key or no value is left out."""
    pairs = ([y.strip() for y in x.replace("：", ":").split(":", 1)] for x in split_list(s))
    return list(dict.fromkeys(": ".join(p) for p in pairs if len(p) == 2 and all(p)))


def known():
    """Every tag and project used so far, latest first."""
    try:
        with open(KNOWN) as f:
            d = json.load(f)
        return {"tags": d["tags"], "projects": d["projects"], "more": d.get("more", []), "files": d.get("files", []), "far": d.get("far", [])}
    except FileNotFoundError:
        pass
    except (ValueError, KeyError, TypeError, AttributeError):
        os.replace(KNOWN, KNOWN + ".broken")       # only the lists to choose from; the tags are on the files
    except OSError:
        pass
    return {"tags": [], "projects": [], "more": [], "files": [], "far": []}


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


def label(paths, add, remove, project, deep=False, more=(), less=()):
    """project None: leave as it is. deep: what is in the folders too. more, less: "key: value" to add and remove."""
    every = list(dict.fromkeys([*paths, *(q for p in paths if deep and os.path.isdir(p) and not os.path.islink(p) for q in inside(p))]))
    projects = None if project is None else split_list(project)
    done, error = [], None
    for p in every:
        try:
            tags = [t for t in labels(p).get("tags", []) if t not in remove]
            set_attr(p, TAGS, ",".join(tags + [t for t in add if t not in tags]))
            if projects is not None:
                set_attr(p, PROJECT, "\n".join(projects))
            if more or less:
                rest = [x for x in labels(p).get("more", []) if x not in less]
                set_attr(p, MORE, "\n".join(rest + [x for x in more if x not in rest]))
            done.append(p)
        except OSError as e:
            error = error or e
    if not done and error:
        raise error
    remember(done, add, projects or [], list(more))
    return {"ok": True, "count": len(done), "failed": len(every) - len(done)}


def remember(done, tags, projects, more=()):
    k = known()
    k["tags"] = (tags + [t for t in k["tags"] if t not in tags])[:200]
    k["projects"] = (projects + [x for x in k["projects"] if x not in projects])[:200]
    k["more"] = ([*more] + [x for x in k["more"] if x not in more])[:200]
    # For the gallery. A file moved by another program is found again when it gets its next tag.
    mine = [p for p in done if kind_of(p) in GROUPS and os.path.isfile(p) and labels(p)]
    was = set(done)
    k["files"] = (mine + [p for p in k["files"] if p not in was and os.path.isfile(p)])[:20000]
    # On other drives, so that a pocket can show them at once and not only when the search gets there.
    k["far"] = ([p for p in done if on_drive(p) and labels(p)] + [p for p in k["far"] if p not in was])[:5000]
    keep_known(k)


def follow(old, new):
    """A tagged file (or a folder with some inside) has a new place."""
    k = known()
    there = lambda ps: [new + p[len(old):] if p == old or p.startswith(old + os.sep) else p for p in ps]
    files, far = there(k["files"]), there(k["far"])
    if files != k["files"] or far != k["far"]:
        k["files"], k["far"] = files, far
        keep_known(k)


def keep_known(k):
    keep_json(KNOWN, k)


def keep_json(path, data):
    """The old file stays whole until the new one is written."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".new", "w") as f:
        json.dump(data, f, ensure_ascii=False)
        f.flush()
        os.fsync(f.fileno())
    os.replace(path + ".new", path)


# Pockets: a name and the attributes that what is in it has. Nothing is ever stored in one. The files stay
# where they are, and each look goes through the home folder afresh, so there is no index that could be wrong.
POCKETS = "pocket:"
POCKET_FILE = os.path.join(HOME, ".config", "tile-home", "pockets.json")


def pockets():
    try:
        with open(POCKET_FILE) as f:
            return [p for p in json.load(f) if p["id"] and p["rules"]]
    except FileNotFoundError:
        return []
    except (ValueError, KeyError, TypeError):
        os.replace(POCKET_FILE, POCKET_FILE + ".broken")       # kept, not written over
        return []


def pocket_of(ident):
    p = next((p for p in pockets() if p["id"] == ident.removeprefix(POCKETS)), None)
    if not p:
        raise FileNotFoundError(errno.ENOENT, ident)
    return p


def pocket_entry(p):
    side = lambda key: [v for k, v in p["rules"] if k == key]
    res = {"id": POCKETS + p["id"], "name": p["name"], "kind": "pocket", "size": 0, "mtime": p["made"], "rules": p["rules"], "all": p["all"]}
    return {**res, **{k: v for k, v in ((field, side(key)) for key, (field, _, _) in FIELDS.items()) if v}}


def pocket_save(ident, name, projects, tags, every, more=""):
    rules = [["project", v] for v in split_list(projects)] + [["tag", v] for v in split_list(tags)] + [["more", v] for v in split_more(more)]
    if not rules:
        return {"ok": False, "error": lang.t("プロジェクトかタグを1つ以上入れてください")}
    ps = pockets()
    old = next((p for p in ps if p["id"] == ident.removeprefix(POCKETS)), None)
    new = {"id": old["id"] if old else format(time.time_ns(), "x"), "name": name.strip() or rules[0][1], "rules": rules,
           "all": bool(every), "made": old["made"] if old else int(time.time())}
    keep_json(POCKET_FILE, [new if p is old else p for p in ps] if old else ps + [new])
    remember([], *([v for k, v in rules if k == key] for key in ("tag", "project", "more")))
    return {"ok": True, "path": POCKETS + new["id"]}


def pocket_drop(ident):
    keep_json(POCKET_FILE, [p for p in pockets() if p["id"] != ident.removeprefix(POCKETS)])
    return {"ok": True}


def has(have, rule):
    return rule[1] in have.get(FIELDS[rule[0]][0], [])


def fits(have, p):
    return bool(have) and (all if p["all"] else any)(has(have, r) for r in p["rules"])


SKIP = ("node_modules", "__pycache__")


def gather(p):
    return [x for x in search(p, HOME) if x]      # one may have gone just now


def search(p, root, skip=()):
    """All that fits. What lies in a folder that fits comes along with it, instead of beside it."""
    todo = [root]
    while todo:
        here = todo.pop()
        try:
            it = os.scandir(here)
        except OSError:
            continue
        with it:
            for e in it:
                try:
                    if e.name.startswith(".") or e.is_symlink() or (here == root and e.name in skip):
                        continue
                    if marked(e.path) and fits(labels(e.path), p):
                        yield entry(e)
                    elif e.is_dir() and e.name not in SKIP:
                        todo.append(e.path)
                except OSError:
                    continue


def marked(path):
    """One question instead of three; nearly every file has nothing."""
    return not {TAGS, PROJECT, MORE}.isdisjoint(os.listxattr(path))


def on_drive(path):
    return path.startswith(MEDIA + os.sep)


def far(p):
    """What is known to be on other drives, as long as it still fits."""
    res = []
    for x in known()["far"]:
        up, inside_one = os.path.dirname(x), False
        while on_drive(up) and not inside_one:
            inside_one = fits(labels(up), p)
            up = os.path.dirname(up)
        if not inside_one and os.path.lexists(x) and fits(labels(x), p):
            st = os.stat(x)
            res.append({"id": x, "name": os.path.basename(x), "kind": "folder" if os.path.isdir(x) else kind_of(x),
                        "size": st.st_size, "mtime": int(st.st_mtime), **labels(x)})
    return res


def attributes(paths, add, remove):
    """Rules put on or taken off; everything else a file has stays as it is."""
    done, error = [], None
    for p in paths:
        try:
            have = labels(p)
            for key, (field, name, sep) in FIELDS.items():
                was = have.get(field, [])
                now = [v for v in was if [key, v] not in remove]
                now += [v for k, v in add if k == key and v not in now]
                if now != was:
                    set_attr(p, name, sep.join(now))
            done.append(p)
        except OSError as e:
            error = error or e
    if not done and error:
        raise error
    remember(done, *([v for k, v in add if k == key] for key in ("tag", "project", "more")))
    return {"ok": True, "count": len(done), "failed": len(paths) - len(done)}


def kept(path):
    """For relabel()."""
    return [path, *(attr(path, name) for name in (PROJECT, TAGS, MORE))]


def pocket_put(ident, paths, rule=None):
    """rule: which one to add, for a pocket where any of several will do."""
    p = pocket_of(ident)
    todo = [x for x in paths if not fits(labels(x), p)]
    if not todo:
        return {"ok": True, "count": len(paths), "failed": 0}
    was = [kept(x) for x in todo]
    try:
        r = attributes(todo, p["rules"] if p["all"] else [rule if rule in p["rules"] else p["rules"][0]], [])
    except OSError as e:
        if e.errno != errno.ENOTSUP:
            raise
        return {"ok": False, "error": lang.t("このドライブのファイルはポケットに入れられません。ホームにコピーすると入れられます")}
    return {**r, "count": len(paths) - r["failed"], "undo": was}


def pocket_take(ident, paths):
    """Out of the pocket, never off the disk. A folder's contents go with it, or they would turn up one by one."""
    p = pocket_of(ident)
    failed, was = 0, []
    for x in paths:
        every = [x] + ([q for q in inside(x) if any(has(labels(q), r) for r in p["rules"])] if os.path.isdir(x) else [])
        was += [kept(q) for q in every]
        failed += attributes(every, [], p["rules"])["failed"] > 0
    return {"ok": True, "count": len(paths) - failed, "failed": failed, "undo": was}


def rename_many(pairs):
    """[[path, new name]]: all of them or none, also when names are swapped around."""
    froms = {p for p, _ in pairs}
    news = [os.path.join(os.path.dirname(p), n) for p, n in pairs]
    if any(bad_name(n) or len(n.encode()) > 255 for _, n in pairs):
        return {"ok": False, "error": lang.t("使えない名前があります")}
    if len(set(news)) < len(news):
        return {"ok": False, "error": lang.t("同じ名前が2つできてしまいます")}
    if any(os.path.lexists(n) and n not in froms for n in news):
        return {"ok": False, "error": lang.t("同じ名前のものがあります。別の名前にしてください")}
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
            relabel([[dst, *kept(p)[1:]]])
        except Exception:
            failed += 1
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
    return {"ok": bool(made), "path": made[0] if made else "", "count": len(made), "failed": failed,
            "error": "" if made else lang.t("変換できませんでした。ほかの形式を試してください")}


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
            return label(a["paths"], a["add"], a["remove"], a["project"], a.get("deep", False), a.get("more", []), a.get("less", []))
        if op == "known":
            return known()
        if op == "pocket-save":
            return pocket_save(a["id"], a["name"], a["projects"], a["tags"], a["all"], a.get("more", ""))
        if op == "pocket-drop":
            return pocket_drop(a["id"])
        if op == "put":
            return pocket_put(a["id"], a["paths"], a.get("rule"))
        if op == "take":
            return pocket_take(a["id"], a["paths"])
        if op == "fetch":
            import fetch
            return fetch.fetch(a["urls"])
        if op == "restore":
            return restore(a["pairs"])
        if op == "unmove":
            return unmove(a["backs"])
        if op == "relabel":
            return relabel(a["was"])
        # trash, copy, move: one after the other; the first problem is reported
        done, error, path, undo, lost, backs = 0, "", "", [], 0, []
        for p in a["paths"]:
            r = operate(op, p, *([a["to"]] if "to" in a else []))
            if r["ok"]:
                done += 1
                path = path or r.get("path", "")
                undo += [r["undo"]] if r.get("undo") else []
                lost += r.get("lost", 0)
                backs += [r["back"]] if "back" in r else []
            else:
                error = error or r.get("error", "")
        return {"ok": done > 0, "count": done, "failed": len(a["paths"]) - done, "path": path, "error": error,
                "undo": undo if len(undo) == done else [], "lost": lost, "backs": backs}
    except OSError as e:
        return {"ok": False, "error": why(e)}


def why(e):
    return {errno.ENOENT: lang.t("元のファイルが見つかりません"), errno.EACCES: lang.t("書き込みが許可されていません"),
            errno.EPERM: lang.t("書き込みが許可されていません"), errno.EROFS: lang.t("書き込みが許可されていません"),
            errno.ENOSPC: lang.t("空き容量が足りません"), errno.ENOTSUP: lang.t("この場所のファイルにはタグを付けられません")}.get(getattr(e, "errno", None), lang.t("うまくいきませんでした。もう一度試してください"))


def entry(e):
    try:
        st = e.stat()
        folder = e.is_dir()
    except OSError:
        return None
    return {"id": e.path, "name": e.name, "kind": "folder" if folder else kind_of(e.name),
            "size": st.st_size, "mtime": int(st.st_mtime), **labels(e.path)}


def listing(path):
    extra = {}
    try:
        if path == POCKETS:
            res = [pocket_entry(p) for p in pockets()]
        elif path.startswith(POCKETS):
            p = pocket_of(path)
            import drives
            extra = {"pocket": pocket_entry(p), "drives": bool(drives.searchable())}
            res = gather(p) + far(p)
        else:
            with os.scandir(path) as it:
                res = [x for x in (entry(e) for e in it if not e.name.startswith(".")) if x]
    except OSError as e:
        return {"path": path, "entries": [], "error": e.strerror}
    natural = lambda x: [int(t) if t.isdigit() else t for t in re.split(r"(\d+)", x["name"].lower())]
    res.sort(key=lambda x: (x["kind"] != "folder", [(isinstance(t, str), t) for t in natural(x)]))
    if path == POCKETS:
        res.append({"id": POCKETS + "new", "name": lang.t("新しいポケット"), "kind": "new", "size": 0, "mtime": 0})
    return {"path": path, "entries": res, **extra}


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


def bin_folders(path):
    """The trash cans a file may end up in: the user's own, and those at the top of its drive."""
    top = os.path.dirname(os.path.abspath(path))
    while not os.path.ismount(top):
        top = os.path.dirname(top)
    data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    return [(os.path.join(data, "Trash"), "/"), (os.path.join(top, ".Trash", str(os.getuid())), top), (os.path.join(top, f".Trash-{os.getuid()}"), top)]


def bins(path):
    res = set()
    for b, _ in bin_folders(path):
        try:
            res.update(os.path.join(b, "info", n) for n in os.listdir(os.path.join(b, "info")))
        except OSError:
            pass
    return res


def in_bin(path, before):
    """[its note in the trash can, where it was], or None when that is not certain."""
    path = os.path.join(os.path.realpath(os.path.dirname(os.path.abspath(path))), os.path.basename(path))
    for b, top in bin_folders(path):
        try:
            new = [n for n in os.listdir(os.path.join(b, "info")) if os.path.join(b, "info", n) not in before]
        except OSError:
            continue
        for n in new:
            info = os.path.join(b, "info", n)
            with open(info, encoding="utf-8", errors="replace") as f:
                was = next((urllib.parse.unquote(x[5:].strip()) for x in f if x.startswith("Path=")), "")
            was = os.path.join(top, was)
            if os.path.join(os.path.realpath(os.path.dirname(was)), os.path.basename(was)) == path:
                return [info, path]
    return None


def restore(pairs):
    """Back out of the trash can. A name taken meanwhile is left alone; the file then gets a free one."""
    done, error, path = 0, None, ""
    for info, was in pairs:
        try:
            kept = os.path.join(os.path.dirname(os.path.dirname(info)), "files", os.path.basename(info).removesuffix(".trashinfo"))
            if not os.path.lexists(kept):
                raise FileNotFoundError(errno.ENOENT, kept)
            os.makedirs(os.path.dirname(was), exist_ok=True)
            dst = free_name(os.path.dirname(was), os.path.basename(was)) if os.path.lexists(was) else was
            shutil.move(kept, dst)
            os.remove(info)
            done += 1
            path = path or dst
        except OSError as e:
            error = error or e
    if not done and error:
        raise error
    return {"ok": True, "count": done, "failed": len(pairs) - done, "path": path}


def relabel(was):
    """Attributes as they were before something was taken out of a pocket: [[path, projects, tags, more]]"""
    done = []
    for p, *values in was:
        try:
            for name, value in zip((PROJECT, TAGS, MORE), values):
                set_attr(p, name, value)
            done.append(p)
        except OSError:
            pass
    remember(done, [], [])
    return {"ok": bool(done), "count": len(done), "failed": len(was) - len(done)}


def unmove(backs):
    """Moved to where attributes cannot be kept: back to its place, with them. [[where it is, where it was, kept() of each]]"""
    done, error, path = 0, None, ""
    for now, was, marks in backs:
        try:
            dst = free_name(os.path.dirname(was), os.path.basename(was)) if os.path.lexists(was) else was
            shutil.move(now, dst)
            follow(now, dst)
            relabel([[dst + h[0][len(was):], *h[1:]] for h in marks])
            done += 1
            path = path or dst
        except (OSError, shutil.Error) as e:
            error = error or e
    if not done and error:
        raise error if isinstance(error, OSError) else OSError(errno.EIO, str(error))
    return {"ok": True, "count": done, "failed": len(backs) - done, "path": path}


def operate(op, *a):
    """Nothing here ever overwrites or permanently deletes a file."""
    try:
        if op == "trash":
            before = bins(a[0])
            r = subprocess.run(["gio", "trash", "--", a[0]], capture_output=True, text=True)
            if r.returncode:
                print("trash:", r.stderr.strip(), file=sys.stderr)
                return {"ok": False, "error": lang.t("ごみ箱に入れられませんでした")}
            return {"ok": True, "undo": in_bin(a[0], before)}
        if op == "rename":
            dst = os.path.join(os.path.dirname(a[0]), a[1])
            if bad_name(a[1]):
                return {"ok": False, "error": lang.t("その名前は使えません。別の名前にしてください")}
            if os.path.lexists(dst):
                return {"ok": False, "error": lang.t("同じ名前のものがあります。別の名前にしてください")}
            os.rename(a[0], dst)
            follow(a[0], dst)
            return {"ok": True, "path": dst}
        if op == "mkdir":
            if bad_name(a[1]):
                return {"ok": False, "error": lang.t("その名前は使えません。別の名前にしてください")}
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
            # Some drives (FAT) keep no attributes, and say nothing when they get lost.
            had = []
            if os.stat(src).st_dev != os.stat(folder).st_dev:
                had = [kept(q) for q in [src, *(inside(src) if os.path.isdir(src) and not os.path.islink(src) else [])] if labels(q)]
            if op == "move":
                shutil.move(src, dst)
                follow(src, dst)
            elif os.path.isdir(src) and not os.path.islink(src):
                shutil.copytree(src, dst, symlinks=True)
            else:
                shutil.copy2(src, dst, follow_symlinks=False)
            lost = [h for h in had if kept(dst + h[0][len(src):])[1:] != h[1:]]
            return {"ok": True, "path": dst, "lost": len(lost), **({"back": [dst, src, lost]} if lost and op == "move" else {})}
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
