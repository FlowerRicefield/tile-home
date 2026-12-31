"""Pockets on other drives. They can be large and slow, so they are searched by a process of their own (th.py drives),
which says what it finds as it goes and is ended as soon as nobody looks at the pocket any more."""
import json
import os
import re
import subprocess
import sys
import threading
import time

import files

NO_ATTRIBUTES = {"vfat", "msdos", "exfat", "iso9660", "udf"}
# At the top of a drive: nothing in there is the user's.
SYSTEM = {"$RECYCLE.BIN", "System Volume Information", "lost+found", "Windows", "Program Files", "Program Files (x86)", "ProgramData", "Recovery"}


def searchable():
    """The connected drives that can have files with attributes."""
    kinds = {}
    with open("/proc/self/mountinfo") as f:
        for line in f:
            left, right = line.split(" - ", 1)
            at = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), left.split()[4])      # a space is \040
            kinds[at.encode("latin-1", "replace").decode(errors="replace")] = right.split()[0]
    try:
        names = sorted(os.listdir(files.MEDIA))
    except OSError:
        return []
    every = [os.path.join(files.MEDIA, n) for n in names]
    return [p for p in every if os.path.isdir(p) and kinds.get(p) not in NO_ATTRIBUTES]


def run(ident):
    os.nice(15)
    subprocess.run(["ionice", "-c3", "-p", str(os.getpid())], stderr=subprocess.DEVNULL, check=False)
    batch, every, lock = [], [], threading.Lock()

    def tell(**more):
        with lock:
            if batch or more:
                print(json.dumps({"ev": "drive", "pocket": ident, "entries": batch, **more}, ensure_ascii=False), flush=True)
                batch.clear()

    def keep_telling():
        # Not from the search itself: one folder of a sleeping disk can take many seconds.
        while True:
            time.sleep(0.4)
            tell()

    threading.Thread(target=keep_telling, daemon=True).start()
    try:
        p = files.pocket_of(ident)
        for d in searchable():
            for x in files.search(p, d, SYSTEM):
                if x:
                    every.append(x["id"])
                    with lock:
                        batch.append(x)
        files.remember(every, [], [])
    except OSError as e:
        print("drives:", repr(e), file=sys.stderr)
    tell(done=True)


class Search:
    def __init__(self, say):
        self.say = say
        self.now = None

    def look(self, ident):
        """Only ever one; "" just ends it."""
        old, self.now = self.now, None
        if old and old.poll() is None:
            old.kill()
        if ident:
            th = os.path.join(os.path.dirname(os.path.abspath(__file__)), "th.py")
            self.now = subprocess.Popen(["setpriv", "--pdeathsig", "KILL", sys.executable, th, "drives", ident], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, text=True)
            threading.Thread(target=self.hear, args=(self.now, ident), daemon=True).start()

    def hear(self, p, ident):
        ended = False
        for line in p.stdout:
            ended = '"done": true' in line
            if self.now is p:
                self.say(line.strip())
        p.wait()
        if self.now is p and not ended:
            self.say(json.dumps({"ev": "drive", "pocket": ident, "entries": [], "done": True}))
