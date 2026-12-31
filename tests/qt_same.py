#!/usr/bin/python3
"""How far two pictures of one state differ:  python3 tests/qt_same.py SANDBOX  (after tests/qt_same.sh)
Prints for each state the share of pixels off by more than 24 of 255, and where the largest differences lie."""
import subprocess, sys
W, H, B = 1920, 1080, 40
read = lambda p: subprocess.run(["/usr/bin/ffmpeg", "-v", "error", "-i", p, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
for n in "1234":
    a, b = read(f"{sys.argv[1]}/g-{n}.png"), read(f"{sys.argv[1]}/q-{n}.png")
    off, cells = 0, {}
    for i in range(0, W * H * 3, 3):
        if a[i:i + 3] != b[i:i + 3]:
            e = max(abs(a[i + c] - b[i + c]) for c in range(3))
            if e > 24:
                off += 1
                k = (i // 3 % W // B * B, i // 3 // W // B * B)
                cells[k] = cells.get(k, 0) + 1
    print(n, f"{off / W / H:.3%}", sorted(cells.items(), key=lambda c: -c[1])[:6])
