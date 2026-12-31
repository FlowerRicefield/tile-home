"""Clipboard history and templates.

clips.py daemon      remembers what is copied and puts old things back on the clipboard
clips.py list ...    see command() at the end; the Tile Home page uses it through th.py

Everything offered with a copy is kept (text, formatted text, pictures, file lists, app formats), so
pasting it later gives the same result. Copies marked secret by a password manager are never read.
"""
import hashlib
import json
import os
import re
import selectors
import shutil
import socket
import sqlite3
import struct
import sys
import threading
import time
import urllib.parse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clip
import lang

BASE = os.environ.get("TILE_HOME_CLIPS") or (
    os.path.join(os.environ["TILE_HOME_FILES"], ".clips") if os.environ.get("TILE_HOME_FILES")
    else os.path.expanduser("~/.local/share/tile-home-clips"))
SOCK = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "tile-home-clips.sock")
KEEP, KEEP_BYTES, ONE_BYTES = 300, 500_000_000, 100_000_000
SECRET = "x-kde-passwordManagerHint"
OURS = "application/x-tile-home-clip"
PLAIN = ("text/plain;charset=utf-8", "text/plain;charset=UTF-8", "UTF8_STRING", "text/plain", "TEXT", "STRING")
PICTURES = ("image/png", "image/jpeg", "image/webp", "image/gif", "image/svg+xml")
SKIP = re.compile(r"^(TARGETS|MULTIPLE|TIMESTAMP|SAVE_TARGETS|DELETE|INCR|COMPOUND_TEXT|text/plain.*|UTF8_STRING|TEXT|STRING|image/.*"
                  r"|application/x-qt-image|chromium/.*|text/_moz.*)$", re.I)


# --- the store

def db():
    os.makedirs(BASE, mode=0o700, exist_ok=True)
    c = sqlite3.connect(os.path.join(BASE, "clips.sqlite"), timeout=5)
    c.row_factory = sqlite3.Row
    c.execute("""create table if not exists clips (id integer primary key, kind text, text text default '', title text default '',
                 reading text default '', template integer default 0, hash text, bytes integer, used real)""")
    c.execute("create table if not exists settings (name text primary key, value text)")
    return c


def sound():
    """At every start: is the history readable? A damaged one is set aside and the copy from the last start takes its place."""
    path = os.path.join(BASE, "clips.sqlite")
    good = path + ".bak"
    for _ in range(2):
        try:
            c = db()
            fine = c.execute("pragma quick_check").fetchone()[0] == "ok"
            if fine:
                b = sqlite3.connect(good + ".new")
                c.backup(b)
                b.close()
                os.chmod(good + ".new", 0o600)
                os.replace(good + ".new", good)
            c.close()
            if fine:
                return
        except sqlite3.OperationalError as e:       # busy, or no room: not damaged
            print("clips:", e, file=sys.stderr, flush=True)
            return
        except sqlite3.DatabaseError:
            pass
        print("clips: the history was damaged; the last good copy is used", file=sys.stderr, flush=True)
        os.replace(path, path + ".broken")
        for x in ("-wal", "-shm", "-journal"):
            if os.path.exists(path + x):
                os.remove(path + x)
        if os.path.exists(good):
            os.replace(good, path)


def setting(c, name, default="1"):
    r = c.execute("select value from settings where name=?", (name,)).fetchone()
    return r[0] if r else default


def folder(i):
    return os.path.join(BASE, str(i))


def paths_of(data):
    """The files named by a text/uri-list."""
    return [urllib.parse.unquote(x[7:]) for x in data.decode(errors="replace").split() if x.startswith("file:///")]


def look(data):
    """What is it, and what is its text?"""
    if "text/uri-list" in data and paths_of(data["text/uri-list"]):
        return "files", "\n".join(paths_of(data["text/uri-list"]))
    text = data.get("text/plain", b"").decode(errors="replace")
    if text.strip():
        return "text", text
    if any(k.startswith("image/") for k in data):
        return "image", ""
    return "other", ""


def put(c, data, **more):
    """data: {mime: bytes}. The same thing copied again only moves to the front."""
    kind, text = look(data)
    main = data.get("text/uri-list") if kind == "files" else data.get("text/plain") if kind == "text" else \
        next((data[k] for k in PICTURES if k in data), None) or b"".join(data[k] for k in sorted(data))
    h = hashlib.sha256(kind.encode() + b"\0" + main).hexdigest()
    old = None if more.get("template") else c.execute("select id from clips where hash=? order by template desc", (h,)).fetchone()
    if old:
        c.execute("update clips set used=? where id=?", (time.time(), old[0]))
        c.commit()
        return old[0]
    n = sum(map(len, data.values()))
    i = c.execute("insert into clips (kind, text, title, reading, template, hash, bytes, used) values (?,?,?,?,?,?,?,?)",
                  (kind, text, more.get("title", ""), more.get("reading", ""), int(more.get("template", 0)), h, n, time.time())).lastrowid
    write(i, data)
    c.commit()
    trim(c)
    return i


def part(i, n, mime):
    """Pictures get their usual ending, which the thumbnails go by."""
    return os.path.join(folder(i), str(n) + ({"image/jpeg": ".jpg", "image/svg+xml": ".svg"}.get(mime, "." + mime[6:]) if mime in PICTURES else ""))


def write(i, data):
    shutil.rmtree(folder(i), ignore_errors=True)
    os.makedirs(folder(i), mode=0o700)
    for n, (mime, b) in enumerate(data.items()):
        with open(part(i, n, mime), "wb") as f:
            f.write(b)
    with open(os.path.join(folder(i), "mimes.json"), "w") as f:
        json.dump(list(data), f)


def read(i):
    with open(os.path.join(folder(i), "mimes.json")) as f:
        mimes = json.load(f)
    return {m: open(part(i, n, m), "rb").read() for n, m in enumerate(mimes)}


def drop(c, ids):
    for i in ids:
        c.execute("delete from clips where id=?", (i,))
    c.commit()
    for i in ids:
        shutil.rmtree(folder(i), ignore_errors=True)


def trim(c):
    total, gone = 0, []
    for n, r in enumerate(c.execute("select id, bytes from clips where template=0 order by used desc").fetchall()):
        total += r["bytes"]
        if n >= KEEP or (total > KEEP_BYTES and n):
            gone.append(r["id"])
    drop(c, gone)


def picture(i):
    try:
        with open(os.path.join(folder(i), "mimes.json")) as f:
            mimes = json.load(f)
    except (OSError, ValueError):
        return ""
    return next((part(i, mimes.index(m), m) for m in PICTURES if m in mimes), "")


def day(t):
    d, now = time.localtime(t), time.localtime()
    clock = f"{d.tm_hour}:{d.tm_min:02d}"
    return clock if d[:3] == now[:3] else f"{d.tm_mon}/{d.tm_mday} {clock}"


def name(r):
    if r["title"]:
        return r["title"]
    if r["kind"] == "files":
        p = r["text"].split("\n")
        return os.path.basename(p[0].rstrip("/")) + (lang.t(" ほか%d個") % (len(p) - 1) if len(p) > 1 else "")
    if r["kind"] == "text":
        return " ".join(r["text"].split())[:80]
    return (("Picture" if lang.current() == "en" else "画像") if r["kind"] == "image" else lang.t("データ")) + " " + day(r["used"])


# What people call each sort of file. The endings (zip, mp3) are added as they are.
WORDS = {
    "image": "画像 がぞう 写真 しゃしん image photo picture", "video": "動画 どうが ビデオ びでお video movie", "audio": "音楽 おんがく 曲 きょく 音声 おんせい オーディオ music song audio",
    "pdf": "PDF ぴーでぃーえふ", "archive": "zip じｐ じっぷ ジップ 圧縮 あっしゅく compressed archive", "doc": "文書 ぶんしょ ワード わーど word document",
    "sheet": "表計算 ひょうけいさん エクセル えくせる excel spreadsheet", "slides": "スライド すらいど パワーポイント ぱわーぽいんと powerpoint slides presentation",
    "note": "ノート のーと マークダウン まーくだうん markdown note", "model": "3D すりーでぃー モデル もでる model", "text": "テキスト てきすと text",
    "folder": "フォルダー ふぉるだ folder"}


def words(r):
    """Words for the sort of thing it is, marked so that they only count once (nearly) typed out."""
    if r["kind"] == "image":
        return ["\x01" + w for w in WORDS["image"].split()]
    if r["kind"] != "files":
        return []
    import files
    res = ["ファイル", "ふぁいる"]
    for p in r["text"].split("\n")[:20]:
        kind = "folder" if os.path.isdir(p) else files.kind_of(p)
        res += WORDS.get(kind, "").split()
        ext = os.path.splitext(p)[1][1:]
        if ext and kind != "folder":
            res.append(ext)
    return ["\x01" + w for w in dict.fromkeys(res)]


def index(c):
    """What the input method add-on may suggest while typing (fcitx/suggest.cpp reads it).
    One line each: id, how to paste, label, text to type, then what to look for."""
    esc = lambda s: s.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "")
    out = []
    if setting(c, "suggest") == "1":
        for r in c.execute("select * from clips order by template desc, used desc limit 400"):
            label = name(r)
            keys = [k for k in re.split(r"[、,\s]+", r["reading"]) if k]
            keys.append(label)
            keys += words(r)
            if r["kind"] == "files":
                if not any(os.path.lexists(p) for p in r["text"].split("\n")):
                    continue                    # deleted or moved since
                keys += [os.path.basename(p) for p in r["text"].split("\n")[:5]]
            # A line break typed into a chat or a terminal would send it, so such text goes through the clipboard.
            typed = r["kind"] == "text" and len(r["text"]) <= 2000 and not re.search(r"[\n\t]", r["text"].strip("\n")) and not \
                os.path.exists(os.path.join(folder(r["id"]), "1"))
            if r["kind"] == "text" and not r["title"] and len(r["text"].strip()) < 4:
                continue                    # quicker to type
            out.append("\t".join([str(r["id"]), "type" if typed else "paste", esc(label), esc(r["text"].strip("\n")) if typed else "",
                                  "t" if r["template"] else "h", *map(esc, dict.fromkeys(keys))]))
    tmp = os.path.join(BASE, "suggest.tsv.new")
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        f.write("\n".join(out) + "\n")
    os.replace(tmp, os.path.join(BASE, "suggest.tsv"))


# --- the clipboard itself

class Board:
    """Reads and owns the clipboard over data-control, without a window."""
    DEVICE_EVENTS = {0: "offer", 1: "selection", 2: "finished"}

    def __init__(self):
        self.w = clip.Wire()
        self.next = 10
        self.offers = {}                # id: [mimes]
        self.source = None              # (id, {mime: bytes})
        self.current = None
        w = self.w
        w.send(clip.DISPLAY, 1, struct.pack("<I", clip.REGISTRY))
        w.send(clip.DISPLAY, 0, struct.pack("<I", clip.SYNC))
        found = {}
        for obj, op, d in w.events():
            if obj == clip.REGISTRY and op == 0:
                n, ln = struct.unpack("<II", d[:8])
                found[d[8:8 + ln - 1]] = n
            elif obj == clip.SYNC:
                break
        kind = next((n for n in clip.NAMES if n in found), None)
        if not kind:
            raise SystemExit("no data-control")
        # New objects must be numbered without gaps.
        self.manager, self.seat, self.device = 4, 5, 6
        self.next = 7
        for nm, new in ((kind, self.manager), (b"wl_seat", self.seat)):
            w.send(clip.REGISTRY, 0, struct.pack("<I", found[nm]) + clip.text(nm) + struct.pack("<II", 1, new))
        w.send(self.manager, 1, struct.pack("<II", self.device, self.seat))
        self.lock = threading.Lock()

    def own(self, data):
        """Put data on the clipboard."""
        with self.lock:
            i, self.next = self.next, self.next + 1
            self.w.send(self.manager, 0, struct.pack("<I", i))
            mimes = list(data)
            if "text/plain" in data:
                mimes = [*(m for m in PLAIN if m != "text/plain"), *mimes]
            for m in [*mimes, OURS]:
                self.w.send(i, 0, clip.text(m.encode()))
            self.source = (i, data)
            self.w.send(self.device, 0, struct.pack("<I", i))

    def serve(self, mime, fd):
        data = self.source[1] if self.source else {}
        b = data.get(mime, data.get("text/plain", b"") if mime in PLAIN else b"")

        def go():
            try:
                with os.fdopen(fd, "wb") as f:
                    f.write(b)
            except OSError:
                pass
        threading.Thread(target=go, daemon=True).start()

    def receive(self, offer, mime):
        r, wr = os.pipe()
        b = clip.text(mime.encode())
        with self.lock:
            self.w.s.sendmsg([struct.pack("<IHH", offer, 0, 8 + len(b)) + b], [(socket.SOL_SOCKET, socket.SCM_RIGHTS, struct.pack("i", wr))])
        os.close(wr)
        return r

    def run(self, copied):
        for obj, op, d in self.w.events():
            if obj == clip.DISPLAY and op == 0:
                raise SystemExit("wayland: " + d[12:].decode(errors="replace"))
            if obj == self.device and op == 0:
                self.offers[struct.unpack("<I", d)[0]] = []
            elif obj in self.offers and op == 0:
                n = struct.unpack("<I", d[:4])[0]
                self.offers[obj].append(d[4:4 + n - 1].decode(errors="replace"))
            elif obj == self.device and op == 1:
                i = struct.unpack("<I", d)[0]
                if i:
                    self.fetch(i, self.offers.get(i, []), copied)
                self.release(i)
            elif obj == self.device and op == 3:         # the middle-click selection is not remembered
                pass
            elif self.source and obj == self.source[0]:
                if op == 0 and self.w.fds:
                    n = struct.unpack("<I", d[:4])[0]
                    self.serve(d[4:4 + n - 1].decode(errors="replace"), self.w.fds.pop(0))
                elif op == 1:
                    self.source = None

    def release(self, now):
        """Forget the offers before the current one."""
        for i in [i for i in self.offers if i < now]:
            del self.offers[i]
            with self.lock:
                self.w.send(i, 1)

    def fetch(self, offer, mimes, copied):
        if OURS in mimes or SECRET in mimes:
            return
        plain = next((m for m in PLAIN if m in mimes), None)
        want = {plain: "text/plain"} if plain else {}
        pic = next((m for m in PICTURES if m in mimes), None) or next((m for m in mimes if m.startswith("image/")), None)
        if pic:
            want[pic] = pic
        want.update({m: m for m in mimes if not SKIP.match(m)})
        fds = {self.receive(offer, m): k for m, k in list(want.items())[:12]}
        threading.Thread(target=self.read, args=(fds, copied), daemon=True).start()

    @staticmethod
    def read(fds, copied):
        data, size, end = {k: b"" for k in fds.values()}, 0, time.monotonic() + 10
        parts = {fd: [] for fd in fds}
        sel = selectors.DefaultSelector()
        for fd in fds:
            os.set_blocking(fd, False)
            sel.register(fd, selectors.EVENT_READ)
        whole = True
        while sel.get_map():
            if time.monotonic() > end or size > ONE_BYTES:
                whole = False
                break
            for key, _ in sel.select(1):
                b = os.read(key.fd, 1 << 20)
                size += len(b)
                if b:
                    parts[key.fd].append(b)
                else:
                    sel.unregister(key.fd)
        for fd, k in fds.items():
            os.close(fd)
            data[k] = b"".join(parts[fd])
        data = {k: b for k, b in data.items() if b}
        if whole and data:
            copied(data)


def daemon():
    try:
        s = socket.socket(socket.AF_UNIX)
        s.settimeout(3)
        s.connect(SOCK)
        s.sendall(b"quit\n")             # one left over from a crash: take its place
        s.recv(10)
        time.sleep(0.3)
    except OSError:
        pass
    if os.path.exists(SOCK):
        os.remove(SOCK)
    os.umask(0o077)
    sound()
    board, lock = Board(), threading.Lock()
    with db() as c:
        trim(c)
        index(c)

    now = {"files": []}                 # on the clipboard at this moment; kept only here, also without a history

    def copied(data):
        now["files"] = paths_of(data.get("text/uri-list", b""))
        with lock:
            c = db()
            if setting(c, "history") == "1":
                put(c, data)
                index(c)
            c.close()

    def answer(con):
        with con:
            con.settimeout(3)
            try:
                op, _, arg = con.recv(200).decode().strip().partition(" ")
                if op == "quit":
                    con.sendall(b"ok\n")
                    os._exit(0)
                if op == "ping":
                    con.sendall(b"ok\n")
                    return
                if op == "files":
                    con.sendall(json.dumps(now["files"]).encode() + b"\n")
                    return
                if op == "paste":            # shell.py reads this and presses Ctrl+V
                    print("paste", arg, flush=True)
                    con.sendall(b"ok\n")
                    return
                with lock:
                    c = db()
                    if op == "copy":
                        r = c.execute("select * from clips where id=?", (int(arg),)).fetchone()
                        if r and r["kind"] == "files" and not any(os.path.lexists(p) for p in r["text"].split("\n")):
                            index(c)
                            raise ValueError("the files are gone")
                        data = read(int(arg))
                        now["files"] = paths_of(data.get("text/uri-list", b""))
                        board.own(data)
                        c.execute("update clips set used=? where id=?", (time.time(), int(arg)))
                        c.commit()
                    index(c)
                    c.close()
                con.sendall(b"ok\n")
            except (OSError, ValueError) as e:
                print("clips:", e, file=sys.stderr, flush=True)

    def listen():
        srv = socket.socket(socket.AF_UNIX)
        srv.bind(SOCK)
        srv.listen(8)
        while True:
            threading.Thread(target=answer, args=(srv.accept()[0],), daemon=True).start()
    threading.Thread(target=listen, daemon=True).start()
    board.run(copied)
    return 0


# --- for the page

def tell(line):
    try:
        s = socket.socket(socket.AF_UNIX)
        s.settimeout(3)
        s.connect(SOCK)
        s.sendall(line.encode() + b"\n")
        return s.recv(10) == b"ok\n"
    except OSError:
        return False


def files_now():
    try:
        s = socket.socket(socket.AF_UNIX)
        s.settimeout(3)
        s.connect(SOCK)
        s.sendall(b"files\n")
        b = b""
        while part := s.recv(1 << 16):
            b += part
        return {"files": [p for p in json.loads(b) if os.path.lexists(p)]}
    except (OSError, ValueError):
        return {"files": []}


def command(op, a):
    if op == "files-now":
        return files_now()
    c = db()
    if op == "list":
        res = []
        for r in c.execute("select * from clips order by used desc"):
            e = {"id": str(r["id"]), "kind": "clip", "what": r["kind"], "name": name(r), "title": r["title"], "reading": r["reading"],
                 "template": bool(r["template"]), "when": day(r["used"]), "text": r["text"][:600], "picture": ""}
            if r["kind"] == "image":
                e["picture"] = picture(r["id"])
            elif r["kind"] == "files":
                import files
                p = r["text"].split("\n")
                if files.kind_of(p[0]) in ("image", "video") and os.path.isfile(p[0]):
                    e["picture"] = p[0]
                e["gone"] = not os.path.lexists(p[0])
            res.append(e)
        return {"clips": res, "history": setting(c, "history") == "1", "suggest": setting(c, "suggest") == "1"}
    if op == "copy":
        return {"ok": tell("copy " + str(int(a["id"])))}
    if op == "files":                    # copied on the files page or in the gallery
        uris = ["file://" + urllib.parse.quote(p) for p in a["paths"]]
        i = put(c, {"text/uri-list": "".join(u + "\r\n" for u in uris).encode(), "text/plain": "\n".join(a["paths"]).encode(),
                    "x-special/gnome-copied-files": "\n".join(["copy", *uris]).encode()})
        ok = tell("copy " + str(i))
        if setting(c, "history") != "1" and not c.execute("select template from clips where id=?", (i,)).fetchone()[0]:
            drop(c, [i])                 # still on the clipboard, but not remembered
            tell("index")
        return {"ok": ok}
    if op == "full":
        r = c.execute("select * from clips where id=?", (int(a["id"]),)).fetchone()
        return {"ok": bool(r), "text": r["text"] if r else ""}
    if op == "save":                     # a template: new, changed, or made from the history
        i = int(a.get("id") or 0)
        r = c.execute("select * from clips where id=?", (i,)).fetchone() if i else None
        if r and (r["kind"] != "text" or a.get("text") == r["text"]):
            c.execute("update clips set title=?, reading=?, template=1 where id=?", (a["title"], a["reading"], i))
        else:
            if not a.get("text"):
                return {"ok": False, "error": lang.t("中身がありません")}
            if r and r["template"]:
                drop(c, [i])
            i = put(c, {"text/plain": a["text"].encode()}, title=a["title"], reading=a["reading"], template=1)
        c.commit()
        res = {"ok": True, "id": str(i)}
    elif op == "delete":
        drop(c, [int(i) for i in a["ids"]])
        res = {"ok": True}
    elif op == "clear":
        drop(c, [r[0] for r in c.execute("select id from clips where template=0")])
        c.execute("vacuum")
        res = {"ok": True}
    elif op == "set":
        c.execute("insert or replace into settings values (?,?)", (a["name"], "1" if a["on"] else "0"))
        c.commit()
        res = {"ok": True}
    else:
        return {"ok": False}
    if not tell("index"):
        index(c)
    return res


if __name__ == "__main__":
    if sys.argv[1] == "daemon":
        sys.exit(daemon())
    print(json.dumps(command(sys.argv[1], json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}), ensure_ascii=False))
