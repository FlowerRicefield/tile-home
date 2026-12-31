#!/usr/bin/python3
"""Does anything vanish while it scrolls?  python3 tests/scroll.py SANDBOX   after tests/scroll.sh, in either version.
Looks at every picture of the films: how much of the row or list differs from the plain background."""
import subprocess, sys
bad = 0
for name, y0, y1 in (("row", 80, 168), ("list", 60, 240)):
    n = 480 * (y1 - y0)
    raw = subprocess.run(["/usr/bin/ffmpeg", "-v", "error", "-i", f"{sys.argv[1]}/{name}.mkv", "-vf", f"scale=480:270,crop=480:{y1 - y0}:0:{y0},format=gray",
                          "-fps_mode", "passthrough", "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    full = []
    for i in range(len(raw) // n):
        x = raw[i * n:(i + 1) * n]
        mean = sum(x) / n
        full.append(sum(abs(p - mean) > 12 for p in x) / n)
    usual = sorted(full)[len(full) // 2]
    gone = sum(f < usual / 2 for f in full)
    bad += gone or not full
    print(("FAIL" if gone or not full else "ok  "), f"{name}: {gone} of {len(full)} pictures nearly empty; least {min(full, default=0):.3f}, usual {usual:.3f}")
sys.exit(bool(bad))
