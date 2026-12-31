"""Checks backend/files.py on throwaway files: python3 tests/files_backend.py"""
import os, subprocess, sys, tempfile, zipfile
T = tempfile.mkdtemp(dir=os.path.expanduser("~/.cache"))
os.environ["TILE_HOME_FILES"] = T
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "backend"))
import files as F
D = T + "/d"; os.makedirs(D + "/sub/deep")
P = lambda n: D + "/" + n
def put(n, s="x"): open(P(n), "w").write(s); return P(n)
def ff(*a): subprocess.run(["ffmpeg", "-v", "error", "-y", *a], check=True)
def ok(name, c): print("ok  " if c else "FAIL", name); global bad; bad += not c
bad = 0
a, b, c = put("a.txt", "A"), put("b.txt", "B"), put("c.txt", "C")
ok("swap names", F.many("rename", {"pairs": [[a, "b.txt"], [b, "a.txt"]]})["ok"] and open(a).read() == "B")
ok("refuse taken name", not F.many("rename", {"pairs": [[a, "c.txt"]]})["ok"] and open(c).read() == "C")
ok("refuse doubles", not F.many("rename", {"pairs": [[a, "z.txt"], [b, "z.txt"]]})["ok"] and os.path.exists(a))
ok("refuse slash", not F.many("rename", {"pairs": [[a, "x/y"]]})["ok"])
real = os.rename
def broken(s, d):
    if d.endswith("n2.txt"): raise OSError(28, "full")
    real(s, d)
os.rename = broken
r = F.many("rename", {"pairs": [[a, "b.txt"], [b, "n2.txt"]]}); os.rename = real
ok("failed rename goes back", not r["ok"] and open(a).read() == "B" and open(b).read() == "A" and not [n for n in os.listdir(D) if n[0] == "."])
ok("label", F.many("label", {"paths": [a, b], "add": ["仕事", "旅行"], "remove": [], "project": "P-01"})["ok"] and F.labels(a) == {"tags": ["仕事", "旅行"], "projects": ["P-01"]})
F.many("label", {"paths": [a], "add": [], "remove": ["旅行"], "project": None})
ok("remove one tag, keep project", F.labels(a) == {"tags": ["仕事"], "projects": ["P-01"]} and F.known()["tags"] == ["仕事", "旅行"])
r = F.many("rename", {"pairs": [[a, "renamed.txt"]]}); a = P("renamed.txt")
r = F.many("copy", {"paths": [a], "to": D + "/sub"})
ok("tags follow rename and copy", F.labels(a)["tags"] == ["仕事"] and F.labels(D + "/sub/renamed.txt")["projects"] == ["P-01"])
ok("listing carries tags", any(e.get("projects") == ["P-01"] for e in F.listing(D)["entries"]))
put("sub/deep/日本語.txt"); os.makedirs(P("sub/.git")); put("sub/.git/config"); put("sub/deep/絵.png")
r = F.many("label", {"paths": [D + "/sub"], "add": ["素材"], "remove": [], "project": "P-02", "deep": True})
ok("folder with everything in it", r["count"] == 5 and all(F.labels(P(n)).get("projects") == ["P-02"] for n in ("sub", "sub/deep", "sub/deep/日本語.txt", "sub/renamed.txt")) and "仕事" in F.labels(P("sub/renamed.txt"))["tags"])
ok("hidden left alone, gallery finds the picture", not F.labels(P("sub/.git/config")) and P("sub/deep/絵.png") in [e["id"] for e in F.gallery()["entries"]])
F.many("label", {"paths": [D + "/sub"], "add": [], "remove": ["素材"], "project": None, "deep": True})
ok("taken off again everywhere", "素材" not in F.labels(P("sub/deep/絵.png")).get("tags", []) and F.labels(P("sub/deep/絵.png"))["projects"] == ["P-02"])
r = F.many("zip", {"paths": [D + "/sub", b]}); z = zipfile.ZipFile(r["path"])
ok("zip", z.testzip() is None and {"sub/deep/日本語.txt", "b.txt"} <= set(z.namelist()))
ok("zip again does not overwrite", F.many("zip", {"paths": [D + "/sub", b]})["path"] != r["path"])
ff("-f", "lavfi", "-i", "testsrc=s=321x241:d=1", "-f", "lavfi", "-i", "sine=d=1", "-c:v", "mpeg4", "-c:a", "aac", P("clip.mov"))
ff("-f", "lavfi", "-i", "sine=d=1", P("s.wav")); ff("-f", "lavfi", "-i", "testsrc=s=64x48", "-frames:v", "1", P("p.webp"))
ff("-f", "lavfi", "-i", "color=red@0.5:s=40x30,format=rgba", "-frames:v", "1", P("t.png"))
def probe(p): return subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=codec_name,width,height", "-of", "csv=p=0", p], capture_output=True, text=True).stdout.split()
for src, to in (("clip.mov", "mp4"), ("clip.mov", "mp3"), ("s.wav", "mp3"), ("p.webp", "png"), ("p.webp", "jpg"), ("t.png", "webp"), ("t.png", "jpg")):
    r = F.many("convert", {"paths": [P(src)], "to": to}); print("    ", src, to, probe(r["path"]) if r["ok"] else r); ok("convert " + src + " " + to, r["ok"] and r["path"].endswith(to))
put("broken.mov", "no"); r = F.many("convert", {"paths": [P("broken.mov")], "to": "mp4"})
ok("broken file reported, nothing left", not r["ok"] and not os.path.exists(P("broken.mp4")) and not [n for n in os.listdir(D) if n[0] == "."])
r = F.many("details", {"paths": [D]}); print("    ", r); ok("details folder", r["folders"] == 4 and r["files"] > 8)
r = F.many("details", {"paths": [P("clip.mov")]}); ok("details video", r["pixels"] == "321 × 241" and r["seconds"] == 1)
# --- pockets
os.makedirs(T + "/dl"); os.makedirs(T + "/work/src"); os.makedirs(T + "/.hidden")
def at(n, s="x"): open(T + "/" + n, "w").write(s); return T + "/" + n
one, two, three, hid, code = at("dl/one.txt"), at("work/two.txt"), at("dl/three.txt"), at(".hidden/h.txt"), at("work/src/code.py")
pk = lambda name, pro, tags="", every=False, i="": F.many("pocket-save", {"id": i, "name": name, "projects": pro, "tags": tags, "all": every})["path"]
see = lambda p: sorted(os.path.relpath(e["id"], T) for e in F.listing(p)["entries"])
lab = lambda p, **k: F.many("label", {"paths": [p], "add": k.get("add", []), "remove": [], "project": k.get("project")})
w = pk("", "タイルウィンドウ")
ok("named after its attribute, empty at first", F.listing(F.POCKETS)["entries"][0]["name"] == "タイルウィンドウ" and see(w) == [])
ok("needs an attribute", not F.many("pocket-save", {"id": "", "name": "x", "projects": " ", "tags": "", "all": False})["ok"])
lab(two, project="タイルウィンドウ"); lab(hid, project="タイルウィンドウ")
ok("gathers from anywhere, not hidden", see(w) == ["work/two.txt"])
F.many("put", {"id": w, "paths": [one]})
ok("putting in records it, file stays", see(w) == ["dl/one.txt", "work/two.txt"] and F.labels(one) == {"projects": ["タイルウィンドウ"]})
lab(three, project="別", add=["大事"]); F.many("put", {"id": w, "paths": [three]})
ok("another project is kept", F.labels(three) == {"projects": ["別", "タイルウィンドウ"], "tags": ["大事"]})
x = pk("x", "別"); ok("in both pockets", see(x) == ["dl/three.txt"] and "dl/three.txt" in see(w))
F.many("take", {"id": w, "paths": [three]})
ok("taken out: only that attribute goes", os.path.exists(three) and F.labels(three) == {"projects": ["別"], "tags": ["大事"]} and see(x) == ["dl/three.txt"])
any_ = pk("any", "タイルウィンドウ、別"); both = pk("both", "別", "大事, 急ぎ", True)
ok("any of them", see(any_) == ["dl/one.txt", "dl/three.txt", "work/two.txt"]); ok("all of them", see(both) == [])
F.many("put", {"id": both, "paths": [three, one]})
ok("all: gets what is missing", see(both) == ["dl/one.txt", "dl/three.txt"] and F.labels(one) == {"projects": ["タイルウィンドウ", "別"], "tags": ["大事", "急ぎ"]})
F.many("put", {"id": any_, "paths": [code], "rule": ["project", "別"]}); ok("any: the chosen one", F.labels(code) == {"projects": ["別"]})
F.many("label", {"paths": [T + "/work"], "add": [], "remove": [], "project": "箱", "deep": True}); b = pk("b", "箱")
ok("a folder once, not all in it", see(b) == ["work"])
F.many("take", {"id": b, "paths": [T + "/work"]}); ok("folder out, nothing left over", see(b) == [] and os.path.exists(code))
r = F.many("rename", {"pairs": [[one, "uno.txt"]]}); ok("follows a new name", "dl/uno.txt" in see(both))
ident = pk("改名", "別", i=x); ok("edit keeps the id", ident == x and len(F.pockets()) == 5)
before = F.labels(three); F.many("pocket-drop", {"id": x}); ok("pocket gone, files as they were", F.labels(three) == before and "error" in F.listing(x))
ok("put in a pocket that is gone", not F.many("put", {"id": x, "paths": [three]})["ok"])
os.symlink(T, T + "/dl/loop"); ok("a link in circles", see(w) is not None)
open(F.POCKET_FILE, "w").write("[{"); ok("a broken list is set aside", F.pockets() == [] and open(F.POCKET_FILE + ".broken").read() == "[{")
# --- attributes of any name
lab2 = lambda p, more=(), less=(): F.many("label", {"paths": [p], "add": [], "remove": [], "project": None, "more": list(more), "less": list(less)})
m1 = at("dl/請求 1.pdf"); m2 = at("work/請求 2.pdf"); F.set_attr(m1, F.PROJECT, "箱"); F.set_attr(m1, F.TAGS, "紙")
lab2(m1, ["取引先: A社", "状態: 確認待ち"])
ok("written beside project and tags", F.labels(m1) == {"projects": ["箱"], "tags": ["紙"], "more": ["取引先: A社", "状態: 確認待ち"]} and F.known()["more"][:2] == ["取引先: A社", "状態: 確認待ち"])
lab2(m1, ["状態: 済み"], ["状態: 確認待ち"]); ok("changed", F.labels(m1)["more"] == ["取引先: A社", "状態: 済み"])
ok("typed freely", F.split_more("取引先：A社、 状態 :済み, なし, :x, y:, 場所: http://a:80") == ["取引先: A社", "状態: 済み", "場所: http://a:80"])
r = F.many("pocket-save", {"id": "", "name": "", "projects": "", "tags": "", "more": "取引先：A社", "all": False}); mp = r["path"]
ok("a pocket for it", see(mp) == ["dl/請求 1.pdf"] and F.listing(mp)["pocket"]["name"] == "取引先: A社" and F.listing(mp)["pocket"]["more"] == ["取引先: A社"])
r = F.many("put", {"id": mp, "paths": [m2]}); ok("put in", F.labels(m2) == {"more": ["取引先: A社"]} and len(see(mp)) == 2)
F.many("relabel", {"was": r["undo"]}); ok("undone", F.labels(m2) == {} and len(see(mp)) == 1)
r = F.many("take", {"id": mp, "paths": [m1]}); ok("taken out, the rest stays", F.labels(m1) == {"projects": ["箱"], "tags": ["紙"], "more": ["状態: 済み"]})
F.many("relabel", {"was": r["undo"]}); lab2(m1, [], ["取引先: A社", "状態: 済み"]); ok("removed", F.labels(m1) == {"projects": ["箱"], "tags": ["紙"]})
w1 = T + "/dl/色.png"; ff("-f", "lavfi", "-i", "color=red:s=32x32", "-frames:v", "1", w1); F.set_attr(w1, F.PROJECT, "箱"); lab2(w1, ["状態: 済み"])
r = F.many("convert", {"paths": [w1], "to": "jpg"}); ok("a converted copy keeps them all", F.labels(r["path"]) == {"projects": ["箱"], "more": ["状態: 済み"]})
# --- the trash can and back
os.environ["XDG_DATA_HOME"] = T + "/.data"
a1 = at("dl/同じ 名前%20.txt", "one"); F.set_attr(a1, F.PROJECT, "箱"); a2 = at("work/同じ 名前%20.txt", "two")
os.makedirs(T + "/dl/sub"); at("dl/sub/x.txt", "x")
r = F.many("trash", {"paths": [a1, a2, T + "/dl/sub"]})
ok("trashed, and it knows the way back", r["ok"] and len(r["undo"]) == 3 and not any(map(os.path.exists, (a1, a2, T + "/dl/sub"))))
at("work/同じ 名前%20.txt", "new"); r2 = F.many("restore", {"pairs": r["undo"]})
ok("all back, with contents and attributes", r2["count"] == 3 and open(a1).read() == "one" and F.labels(a1) == {"projects": ["箱"]} and os.path.exists(T + "/dl/sub/x.txt"))
ok("a new file in its place is not overwritten", open(a2).read() == "new" and any(open(os.path.join(T, "work", n)).read() == "two" for n in os.listdir(T + "/work") if n.startswith("同じ")))
ok("nothing left in the trash can", os.listdir(T + "/.data/Trash/info") == [] and os.listdir(T + "/.data/Trash/files") == [])
ok("twice: says so", not F.many("restore", {"pairs": r["undo"]})["ok"])
lab(three, project="箱、別", add=["大事"]); before = F.labels(three); q = pk("q", "箱")
r = F.many("take", {"id": q, "paths": [three]}); ok("taken out", F.labels(three) != before)
F.many("relabel", {"was": r["undo"]}); ok("and put back as it was", F.labels(three) == before)
# --- other drives: a real second file system, and one that keeps no attributes (as FAT does)
import errno, json, shutil
import drives as V
M = tempfile.mkdtemp(dir="/dev/shm"); F.MEDIA = M; os.makedirs(M + "/disk/仕事 1/深い"); os.makedirs(M + "/disk/Windows"); os.makedirs(M + "/fat")
real_set = os.setxattr
def no_fat(p, *a, **k):
    if str(p).startswith(M + "/fat"): raise OSError(errno.ENOTSUP, "no")
    return real_set(p, *a, **k)
os.setxattr = no_fat
def on(n, pro=None):
    p = M + "/" + n; open(p, "w").write(n)
    if pro: F.set_attr(p, F.PROJECT, pro)
    return p
d1 = on("disk/仕事 1/深い/図.png", "外"); on("disk/Windows/x.txt", "外"); on("disk/仕事 1/他.txt"); fat1 = on("fat/a.txt")
o = pk("外", "外"); ids = lambda: [e["id"] for e in F.listing(o)["entries"]]
def look():
    import io, contextlib
    b = io.StringIO(); nice, os.nice = os.nice, lambda n: 0
    with contextlib.redirect_stdout(b): V.run(o)
    os.nice = nice; r = [json.loads(x) for x in b.getvalue().splitlines()]
    return [e["id"] for x in r for e in x["entries"]], r[-1].get("done")
ok("the pocket says there are drives", F.listing(o)["drives"] and ids() == [])
ok("found there, not among the system's", look() == ([d1], True))
ok("and at once the next time", ids() == [d1])
d2 = on("disk/新しい.txt"); ok("put in from a drive: there at once", F.many("put", {"id": o, "paths": [d2]})["ok"] and sorted(ids()) == sorted([d1, d2]))
F.many("rename", {"pairs": [[d2, "別名.txt"]]}); d2 = M + "/disk/別名.txt"; ok("renamed", d2 in ids())
F.many("take", {"id": o, "paths": [d1]}); ok("taken out", ids() == [d2])
F.attributes([M + "/disk"], [["project", "外"]], []); ok("a folder that fits stands for its contents", d2 not in ids()); F.attributes([M + "/disk"], [], [["project", "外"]])
r = F.many("put", {"id": o, "paths": [fat1]}); ok("FAT: says so: " + r.get("error", ""), not r["ok"] and "ホームにコピー" in r["error"])
os.makedirs(T + "/送る/中"); s1 = at("送る/中/表.csv"); s2 = at("送る/何もない.txt"); F.set_attr(s1, F.PROJECT, "外"); F.set_attr(s1, F.TAGS, "大事")
r = F.many("copy", {"paths": [T + "/送る"], "to": M + "/disk"}); ok("a copy on a drive keeps them", r["ok"] and r["lost"] == 0 and F.labels(M + "/disk/送る/中/表.csv") == {"projects": ["外"], "tags": ["大事"]})
r = F.many("copy", {"paths": [T + "/送る"], "to": M + "/fat"}); ok("a copy on FAT: told, nothing to undo", r["ok"] and r["lost"] == 1 and r["backs"] == [] and F.labels(s1)["tags"] == ["大事"])
r = F.many("move", {"paths": [T + "/送る"], "to": M + "/fat"}); ok("moved to FAT: told", r["ok"] and r["lost"] == 1 and not os.path.exists(s1))
r = F.many("unmove", {"backs": r["backs"]}); ok("and back with all of them", r["ok"] and F.labels(s1) == {"projects": ["外"], "tags": ["大事"]} and os.path.exists(s2) and not os.path.exists(M + "/fat/送る (2)"))
os.setxattr = real_set; shutil.rmtree(M); ok("drive gone: no trouble", ids() == [s1] and look() == ([], True))
shutil.rmtree(T); print("FAILED", bad) if bad else print("all good"); sys.exit(bad)
