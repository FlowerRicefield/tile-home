"""What the search bar (find.qml) shows: apps, files, the web, and a question for Hermes."""
import json
import os
import re
import shutil
import subprocess
import time
import unicodedata
import urllib.parse

import files
import lang
import th

SKIP = ("node_modules", "__pycache__", "venv", "site-packages", "target", "cpython-*", "terminfo", "dist-info")
SEARCH = "https://www.google.com/search?q="      # "search_url" in config.json overrides it
PLUGIN = "tile-home-ask"                         # hermes/plugin.js picks questions up from its data folder
HERMES = "com.nousresearch.hermes"
ASK = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(th.HOME, ".config"), "Hermes/plugin-files/data", PLUGIN)
HOME = os.environ.get("TILE_HOME_FILES") or th.HOME
_words, _icons = {}, {}


def fold(s):
    """Full-width, case and katakana make no difference."""
    s = unicodedata.normalize("NFKC", s).lower()
    return "".join(chr(ord(c) - 0x60) if "ァ" <= c <= "ヶ" else c for c in s)


def app_words(a):
    """(name, other names) of an app, English ones and keywords included."""
    if a["id"] not in _words:
        e = th.read_desktop(a["path"]) if a.get("path") else None
        e = e or {}
        more = [e.get("Name", ""), a.get("generic", ""), e.get("GenericName", ""), *th.loc(e, "Keywords").split(";"), *e.get("Keywords", "").split(";")]
        _words[a["id"]] = (fold(a["name"]), [fold(w) for w in more if w])
    return _words[a["id"]]


def score(name, words):
    """0: not at all. Every word has to be in it; the start of the name counts most."""
    res = 0
    for w in words:
        i = name.find(w)
        if i < 0:
            return 0
        res += 100 if name == w else 60 if i == 0 else 40 if not name[i - 1].isalnum() else 15
    return res / len(words)


def find_apps(words):
    res = []
    for a in th.list_steam_known() + th.known_apps():
        if a["id"] == "tile-home.desktop":
            continue
        name, more = app_words(a)
        s = score(name, words) or max([score(m, words) for m in more], default=0) * 0.6
        if s >= 9:
            res.append((-s, len(name), a))
    res.sort(key=lambda x: x[:2])
    return [a for _s, _n, a in res]


def paths(words):
    """Files and folders below home whose name has all the words. Hidden ones are left out."""
    fd = shutil.which("fd") or shutil.which("fdfind")
    if fd:
        cmd = [fd, "--no-ignore", "--ignore-case", "--fixed-strings", "--color=never", "--max-results=4000"]
        for s in SKIP:
            cmd += ["--exclude", s]
        for w in words[1:]:
            cmd += ["--and", w]
        try:
            out = subprocess.run([*cmd, "--", words[0], HOME], capture_output=True, text=True, errors="surrogateescape", timeout=3).stdout
        except (OSError, subprocess.TimeoutExpired):
            return []
        return [p.rstrip("/") for p in out.splitlines()]
    res, end = [], time.time() + 1.5
    for dp, dns, fns in os.walk(HOME):
        dns[:] = [d for d in dns if not d.startswith((".", "cpython-")) and d not in SKIP]
        res += [os.path.join(dp, n) for n in dns + fns if not n.startswith(".") and all(w in n.lower() for w in words)]
        if time.time() > end or len(res) > 4000:
            break
    return res


def find_files(words, most):
    cand = []
    for p in paths(words):
        rel = p[len(HOME) + 1:]
        name = fold(os.path.basename(p))
        stem = os.path.splitext(name)[0]
        s = max(score(name, words), score(stem, words)) or 10
        cand.append((s - 4 * rel.count("/"), p))
    cand.sort(key=lambda x: -x[0])
    res, now = [], time.time()
    for s, p in cand[:200]:
        try:
            st = os.stat(p)
        except OSError:
            continue
        days = max(0, now - st.st_mtime) / 86400
        res.append((s + 25 / (1 + days / 7), p))      # what was touched lately comes first
    res.sort(key=lambda x: -x[0])
    return [p for _s, p in res[:most]]


def icon(kind):
    if kind not in _icons:
        _icons[kind] = next(filter(None, map(th.resolve_icon, files.ICONS.get(kind) or files.ICONS["other"])), "")
    return _icons[kind]


def hermes():
    return next((a for a in th.known_apps() if a["id"].startswith(HERMES)), None)


def setting(key, default):
    try:
        with open(os.path.join(HOME, ".config/tile-home/config.json")) as f:
            return json.load(f).get(key) or default
    except (OSError, ValueError):
        return default


def address(q):
    if re.match(r"https?://\S+$", q):
        return q
    if re.match(r"([a-z0-9-]+\.)+(com|net|org|jp|io|dev|ai|app|me|tv|gg|co|info|edu|gov)(/\S*)?$", q, re.I):
        return "https://" + q
    return ""


def find(q):
    """Rows for the panel, best first."""
    q = unicodedata.normalize("NFKC", q).strip()
    if not q:
        return []
    words = [w for w in fold(q).split() if w]
    plain = [w for w in q.lower().split() if w]
    rows = []
    url = address(q)
    if url:
        rows.append({"what": "web", "id": url, "title": q, "sub": lang.t("ページを開く"), "pic": "", "icon": "web"})
    apps = find_apps(words)[:4]
    rows += [{"what": "app", "id": a["id"], "title": a["name"], "sub": lang.t("ゲーム") if a["kind"] == "steam" else a.get("generic") or lang.t("アプリ"),
              "pic": a.get("icon", ""), "icon": "apps"} for a in apps]
    # One Latin letter would match nearly every file.
    if len(q) > 1 or not q.isascii():
        for p in find_files(plain, 5 if len(rows) > 1 else 6):
            kind = "folder" if os.path.isdir(p) else files.kind_of(p)
            where = os.path.relpath(os.path.dirname(p), HOME)
            pic = p if kind == "image" and p.lower().endswith((".png", ".jpg", ".jpeg", ".webp")) and os.path.getsize(p) < 30e6 else icon(kind)
            rows.append({"what": "file", "id": p, "title": os.path.basename(p), "kind": kind, "pic": pic, "icon": "files",
                         "sub": lang.t("ホーム") if where == "." else where.replace("/", "  ›  ")})
    if not url:
        rows.append({"what": "web", "id": setting("search_url", SEARCH) + urllib.parse.quote_plus(q), "title": q, "sub": lang.t("ウェブで検索"), "pic": "", "icon": "web"})
    a = hermes()
    if a:
        rows.append({"what": "ai", "id": a["id"], "title": q, "sub": lang.t("Hermesに聞く"), "pic": a["icon"], "icon": "ai"})
    return rows


def ask(text):
    """Leave a question where the Hermes plugin finds it. Returns its path."""
    os.makedirs(ASK, mode=0o700, exist_ok=True)
    for n in os.listdir(ASK):
        if n.startswith("taken-"):
            os.remove(os.path.join(ASK, n))
    path, now = os.path.join(ASK, "ask.json"), int(time.time() * 1000)
    fd = os.open(path + ".new", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump({"id": str(now), "at": now, "text": text}, f, ensure_ascii=False)
    os.replace(path + ".new", path)
    return path


if __name__ == "__main__":
    import sys
    t = time.time()
    for r in find(" ".join(sys.argv[1:])):
        print(r["what"], r["title"], "|", r["sub"])
    print(f"{time.time() - t:.3f}s")
