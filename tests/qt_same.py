#!/usr/bin/python3
"""How far the Qt version is from the Godot one:  python3 tests/qt_same.py GODOT_SANDBOX QT_SANDBOX
after running the same scenario twice, once with UI=qt in front. For each picture: the share of pixels
off by more than 24 of 255, and where most of them are (x, y of a 40 pixel square: how many of its 1600)."""
import glob, os, subprocess, sys
W, H, B = 1920, 1080, 40
read = lambda p: subprocess.run(["/usr/bin/ffmpeg", "-v", "error", "-i", p, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
for p in sorted(glob.glob(sys.argv[1] + "/*.png")):
    q = f"{sys.argv[2]}/{os.path.basename(p)}"
    if not os.path.exists(q):
        continue
    a, b, off, cells = read(p), read(q), 0, {}
    for y in range(H):
        r, s = a[y * W * 3:(y + 1) * W * 3], b[y * W * 3:(y + 1) * W * 3]
        if r == s:
            continue
        hit = {i // 3 for i, (u, v) in enumerate(zip(r, s)) if u - v > 24 or v - u > 24}
        off += len(hit)
        for x in hit:
            k = (x // B * B, y // B * B)
            cells[k] = cells.get(k, 0) + 1
    print(f"{os.path.basename(p)[:-4]:12} {off / W / H:7.3%} ", " ".join(f"{x},{y}:{n}" for (x, y), n in sorted(cells.items(), key=lambda c: -c[1])[:6]))
