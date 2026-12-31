#!/usr/bin/python3
"""Is everything readable in every combination of look/look.json?  python3 tests/look.py
Contrast after WCAG: 4.5 for text, 3 for shapes that carry meaning. Known exceptions are the standard look as it always was."""
import json, os, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
t = json.load(open("look/look.json"))


def light(h):
    v = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    v = [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in v]
    return .2126 * v[0] + .7152 * v[1] + .0722 * v[2]


def ratio(a, b):
    a, b = sorted((light(a), light(b)), reverse=True)
    return (a + .05) / (b + .05)


bad = 0
for tn, th in t["themes"].items():
    for side in ("light", "dark"):
        c = th[side]
        for name, a, b, least in [("text/bg", c["text"], c["bg"], 4.5), ("text/card", c["text"], c["card"], 4.5), ("sub/bg", c["sub"], c["bg"], 4.5), ("sub/card", c["sub"], c["card"], 4.5)] \
                + [(f"accent {n}/{s}", e[side][0], c[s], 3) for n, e in t["accents"].items() for s in ("bg", "card")] \
                + [(f"warning {n}/{s}", e["warn"][side == "dark"], c[s], 4.5) for n, e in t["accents"].items() if n in ("blue", "none") for s in ("bg", "card")]:
            r = ratio(a, b)
            if r < least:
                print(f"{'known' if tn == 'standard' else 'FAIL '} {tn} {side} {name}: {r:.2f} < {least}")
                bad += tn != "standard"
for n, e in t["accents"].items():
    for side in ("light", "dark"):
        r = ratio(*e[side])
        if r < 4.5:
            print(f"{'known' if n == 'blue' else 'FAIL '} on accent {n} {side}: {r:.2f}"); bad += n != "blue"
print("ok" if not bad else f"{bad} too faint"); sys.exit(bool(bad))
