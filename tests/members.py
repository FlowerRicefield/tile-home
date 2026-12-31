#!/usr/bin/python3
"""Does everything that is used across the .gd files exist?  python3 tests/members.py
Godot only notices a call to something that is not there when it happens."""
import glob, os, re, subprocess, sys, tempfile
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
ask = """extends SceneTree
func _init():
	for c in ["Control", "RefCounted"]:
		for m in ClassDB.class_get_method_list(c): print("@", c, " ", m.name)
		for m in ClassDB.class_get_property_list(c): print("@", c, " ", m.name)
		for m in ClassDB.class_get_signal_list(c): print("@", c, " ", m.name)
		for m in ClassDB.class_get_integer_constant_list(c): print("@", c, " ", m)
	quit()
"""
with tempfile.NamedTemporaryFile("w", suffix=".gd") as f:
    f.write(ask); f.flush()
    out = subprocess.run([os.environ.get("GODOT") or os.path.expanduser("~/.local/bin/godot"), "--headless", "--script", f.name], capture_output=True, text=True, cwd=tempfile.gettempdir()).stdout
built = {"Control": set(), "RefCounted": set()}
for line in out.splitlines():
    if line.startswith("@"):
        c, n = line[1:].split(" ", 1); built[c].add(n)
assert len(built["Control"]) > 300, "Godot did not answer"
plain = lambda s: re.sub(r'"(?:[^"\\\n]|\\.)*"|#[^\n]*', '""', s)
src = {f: plain(open(f, encoding="utf-8").read()) for f in glob.glob("*.gd")}
own = lambda s: set(re.findall(r"^(?:static )?(?:func|var|const|signal|enum)\s+(\w+)", s, re.M))
main = own(src["main.gd"]) | built["Control"]
parts = {v: own(next(s for s in src.values() if re.search(rf"^class_name {c}$", s, re.M))) | built["RefCounted"]
         for v, c in re.findall(r"^var (\w+) := (\w+)\.new\(self\)", src["main.gd"], re.M)}
bad = 0


def wrong(f, s, at, what):
    global bad
    bad += 1
    print(f"{f}:{s.count(chr(10), 0, at) + 1}: {what} does not exist")


for f, s in src.items():
    if f != "main.gd":
        names = "main|m" if re.search(r"^var m\b", s, re.M) or f == "forms.gd" else "main"      # elsewhere m is a material
        for q in re.finditer(rf"(?<![\w.])({names})\.(\w+)(?:\.(\w+))?", s):
            if q[2] not in main:
                wrong(f, s, q.start(), "main." + q[2])
            elif q[2] in parts and q[3] and q[3] not in parts[q[2]]:
                wrong(f, s, q.start(), f"main.{q[2]}.{q[3]}")
        if re.search(r"^var m: Main$", s, re.M):
            for q in re.finditer(r"\b(?:var|for) (m)\b(?!: Main$)", s, re.M):
                wrong(f, s, q.start(), "a second m, which hides main: it")
    else:
        for q in re.finditer(r"(?<![\w.])(" + "|".join(parts) + r")\.(\w+)", s):
            if q[2] not in parts[q[1]]:
                wrong(f, s, q.start(), f"{q[1]}.{q[2]}")
print("ok" if not bad else f"{bad} problems", f"({len(parts)} parts)")
sys.exit(bool(bad))
