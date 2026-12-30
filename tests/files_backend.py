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
ok("label", F.many("label", {"paths": [a, b], "add": ["仕事", "旅行"], "remove": [], "project": "P-01"})["ok"] and F.labels(a) == {"tags": ["仕事", "旅行"], "project": "P-01"})
F.many("label", {"paths": [a], "add": [], "remove": ["旅行"], "project": None})
ok("remove one tag, keep project", F.labels(a) == {"tags": ["仕事"], "project": "P-01"} and F.known()["tags"] == ["仕事", "旅行"])
r = F.many("rename", {"pairs": [[a, "renamed.txt"]]}); a = P("renamed.txt")
r = F.many("copy", {"paths": [a], "to": D + "/sub"})
ok("tags follow rename and copy", F.labels(a)["tags"] == ["仕事"] and F.labels(D + "/sub/renamed.txt")["project"] == "P-01")
ok("listing carries tags", any(e.get("project") == "P-01" for e in F.listing(D)["entries"]))
put("sub/deep/日本語.txt"); os.makedirs(P("sub/.git")); put("sub/.git/config"); put("sub/deep/絵.png")
r = F.many("label", {"paths": [D + "/sub"], "add": ["素材"], "remove": [], "project": "P-02", "deep": True})
ok("folder with everything in it", r["count"] == 5 and all(F.labels(P(n)).get("project") == "P-02" for n in ("sub", "sub/deep", "sub/deep/日本語.txt", "sub/renamed.txt")) and "仕事" in F.labels(P("sub/renamed.txt"))["tags"])
ok("hidden left alone, gallery finds the picture", not F.labels(P("sub/.git/config")) and P("sub/deep/絵.png") in [e["id"] for e in F.gallery()["entries"]])
F.many("label", {"paths": [D + "/sub"], "add": [], "remove": ["素材"], "project": None, "deep": True})
ok("taken off again everywhere", "素材" not in F.labels(P("sub/deep/絵.png")).get("tags", []) and F.labels(P("sub/deep/絵.png"))["project"] == "P-02")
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
import shutil; shutil.rmtree(T); print("FAILED", bad) if bad else print("all good"); sys.exit(bad)
