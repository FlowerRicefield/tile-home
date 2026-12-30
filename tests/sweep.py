"""Ends what a sandbox left running: sweep.py <sandbox folder>. Goes by XDG_RUNTIME_DIR, so the real session is never touched."""
import os, signal, sys
want = ("XDG_RUNTIME_DIR=" + os.path.join(os.path.realpath(sys.argv[1]), "run")).encode()
n = 0
for p in filter(str.isdigit, os.listdir("/proc")):
    try:
        if int(p) != os.getpid() and want in open(f"/proc/{p}/environ", "rb").read().split(b"\0"):
            os.kill(int(p), signal.SIGTERM); n += 1
    except OSError:
        pass
print("left behind:", n)
