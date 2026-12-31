#!/usr/bin/python3
"""Every Japanese sentence needs English in lang/en.json, with the same %s and %d:  python3 tests/lang.py"""
import glob, json, os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
table = json.load(open("lang/en.json", encoding="utf-8"))
ja = re.compile("[ぁ-んァ-ヶ一-龠]")
lit = r'"((?:[^"\\\n]|\\.)*)"'
used, bad = set(), 0
OWN = {"日本語", "Language / 言語", "あ/A", "日月火水木金土"}


def code(line, mark):
    """The line without its comment."""
    return re.sub(r'^((?:[^"' + mark[0] + r']|"(?:[^"\\]|\\.)*"|' + mark[0] + r'(?!' + mark[1:] + r'))*?)' + mark + r'.*$', r"\1", line) if mark else line


for f in sorted(glob.glob("*.gd")) + sorted(glob.glob("backend/*.qml") + glob.glob("backend/*.js")):
    for n, line in enumerate(open(f, encoding="utf-8"), 1):
        line = re.sub(r"^\s*(#|//).*", "", line.rstrip("\n"))
        for m in re.finditer(lit, line):
            s = m.group(1)
            if f == "lang.gd" or not (ja.search(s) or s in table):
                continue
            used.add(s)
            wrapped = f.endswith((".qml", ".js")) or line[:m.start()].endswith("L.t(") or re.match(r"(const |\t\[\"(Super|Alt))", line)
            if s not in table and s not in OWN:
                print(f"{f}:{n}: no English: {s}"); bad += 1
            elif not wrapped and ja.search(s) and s not in OWN and 'KEEP' not in line and 'in ["ダウンロード"' not in line:
                print(f"{f}:{n}: not translated: {s}"); bad += 1
for f in sorted(glob.glob("backend/*.py")):
    for m in re.finditer(r"lang\.t\(" + lit + r"\)", open(f, encoding="utf-8").read()):
        used.add(m.group(1))
        if m.group(1) not in table:
            print(f"{f}: no English: {m.group(1)}"); bad += 1
import ast
for node in ast.parse(open("backend/health.py", encoding="utf-8").read()).body:      # names translated where they are used
    if isinstance(node, ast.Assign) and getattr(node.targets[0], "id", "") == "NAMES":
        for s in ast.literal_eval(node.value).values():
            used.add(s)
            if s not in table:
                print("backend/health.py: no English:", s); bad += 1
for group in json.load(open("look/look.json", encoding="utf-8")).values():
    for e in group.values():
        used.add(e["name"])
        if e["name"] not in table:
            print("look.json: no English:", e["name"]); bad += 1
marks = lambda s: re.findall(r"%[\d.]*[sdf]", s)
for a, b in table.items():
    if marks(a) != marks(b):
        print("placeholders differ:", a, "|", b); bad += 1
    if a not in used:
        print("no longer used:", a)
print("ok" if not bad else f"{bad} problems")
sys.exit(bool(bad))
