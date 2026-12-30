"""Gamepads outside the Godot window: Select, cursor mode and rumble.

Reads the kernel's event devices directly, so it also works while an app has focus.
With TILE_HOME_PAD=<fifo> (tests) it never touches real devices: events come from the
fifo as "k CODE VALUE" / "a CODE VALUE" and everything it would send goes to <fifo>.log.
"""
import fcntl
import os
import select
import struct
import subprocess
import threading
import time

EVENT = struct.Struct("llHHi")
EV_SYN, EV_KEY, EV_REL, EV_ABS, EV_FF = 0, 1, 2, 3, 0x15
A, B, X, Y, LB, RB = 0x130, 0x131, 0x133, 0x134, 0x136, 0x137
SELECT, START, GUIDE, L3, R3, SHARE = 0x13A, 0x13B, 0x13C, 0x13D, 0x13E, 0xA7
LX, LY, LT, RX, RY, RT, HATX, HATY = 0, 1, 2, 3, 4, 5, 16, 17
LEFT, RIGHT, SIDE = 0x110, 0x111, 0x113
ESC, CTRL, UP, PGUP, KLEFT, KRIGHT, DOWN, PGDN = 1, 29, 103, 104, 105, 106, 108, 109
SHIFT, ALT = 42, 56
# Browser class -> keys that show all its tabs. Zen keeps them in a sidebar that is hidden in compact mode.
TABS = {"zen": (CTRL, ALT, 31), "epiphany": (CTRL, SHIFT, 24),
        **dict.fromkeys(("firefox", "librewolf", "chrom", "brave", "vivaldi", "edge"), (CTRL, SHIFT, 30))}
WHEEL, HWHEEL, WHEEL_HI, HWHEEL_HI = 8, 6, 11, 12
STEAM_VIRTUAL = "28de:11ff"
# Short kicks feel like a click, long ones like a phone buzzing: the motors are spinning weights,
# so they are cut off before they really get going. The weak motor is the crisp one.
# The strong motor sits in the left grip and the weak one in the right, so "<" kinds are felt left
# and ">" kinds right. The left one is heavier and needs a little longer to be felt.
# kind: (left motor, right motor, milliseconds, times, milliseconds to wait before each)
# "push" is for LB/RB and the d-pad: pressing those jolts the hand, so it is strong and comes after the jolt.
RUMBLE = {"move": (.3, .45, 17, 1, 0), "move<": (.95, 0, 30, 1, 0), "move>": (0, 1.05, 26, 1, 0),
          "push": (.8, .8, 40, 1, 35), "push<": (1.2, 0, 55, 1, 35), "push>": (0, 1.2, 50, 1, 35),
          "edge": (.8, .8, 45, 1, 30), "edge<": (1.2, 0, 60, 1, 30), "edge>": (0, 1.2, 55, 1, 30),
          "ok": (0, .9, 24, 1, 0), "back": (0, .7, 20, 1, 0), "note": (0, .7, 22, 2, 70), "mode": (.7, 0, 28, 2, 70),
          "press": (0, .9, 22, 1, 0), "release": (0, .6, 16, 1, 0), "scroll": (0, .42, 12, 1, 0),
          "tick": (.42, 0, 16, 1, 0), "rim": (.95, 0, 34, 1, 0)}
FINE = ("tick", "scroll")    # these come in rows and give way to everything else
TICK, NOTCH = 110, 120       # pixels of travel per tick, wheel units per scroll tick


class Device:
    def __init__(self, node):
        self.node = node
        self.fake = node is None
        self.grabbed = False
        self.keys = set()
        self.axes = {}
        self.effects = {}
        self.text = b""
        if self.fake:
            path = os.environ["TILE_HOME_PAD"]
            self.fd = os.open(path, os.O_RDWR | os.O_NONBLOCK)
            self.log = open(path + ".log", "a", buffering=1)
            self.range = {a: (-32768, 32767) for a in (LX, LY, RX, RY)} | {LT: (0, 1023), RT: (0, 1023)}
            return
        self.fd = os.open(node, os.O_RDWR | os.O_NONBLOCK)
        self.range = {}
        for a in (LX, LY, LT, RX, RY, RT):
            try:
                v = struct.unpack("6i", fcntl.ioctl(self.fd, 0x80184540 + a, bytes(24)))
                self.range[a] = (v[1], v[2])
            except OSError:
                pass

    def read(self):
        if self.fake:
            self.text += os.read(self.fd, 4096)
            *lines, self.text = self.text.split(b"\n")
            for l in lines:
                t, c, v = l.split()
                yield (EV_KEY if t == b"k" else EV_ABS), int(c), int(v)
            return
        data = os.read(self.fd, EVENT.size * 64)
        for i in range(0, len(data), EVENT.size):
            _, _, t, c, v = EVENT.unpack_from(data, i)
            yield t, c, v

    def stick(self, a):
        lo, hi = self.range.get(a, (0, 0))
        if hi <= lo or a not in self.axes:
            return 0.0
        return max(-1.0, min(1.0, (self.axes[a] - (lo + hi) / 2) / ((hi - lo) / 2)))

    def trigger(self, a):
        lo, hi = self.range.get(a, (0, 0))
        return (self.axes.get(a, lo) - lo) / (hi - lo) if hi > lo else 0.0

    def neutral(self):
        return not self.keys and all(abs(self.stick(a)) < .25 for a in (LX, LY, RX, RY))

    def grab(self, on):
        """While grabbed, apps, games and Steam do not see this pad."""
        try:
            if self.fake:
                self.log.write(f"grab {int(on)}\n")
            else:
                fcntl.ioctl(self.fd, 0x40044590, int(on))
        except OSError:
            pass
        self.grabbed = on

    def play(self, kind, strength):
        if self.fake:
            self.log.write(f"buzz {kind}\n")
            return
        left, right, ms, times, wait = RUMBLE[kind]
        side = "right" if right else "left"
        level = [min(0xFFFF, int(v * strength / 100 * 1.6 * 0xFFFF)) for v in (left, right)]
        # A pad has only 16 effect slots for everyone, games included: use one per side.
        buf = bytearray(struct.pack("<HhHHHHH2xHH28x", 0x50, self.effects.get(side, -1), 0, 0, 0, ms,
                                    wait, *level))
        try:
            fcntl.ioctl(self.fd, 0x40304580, buf)
            self.effects[side] = struct.unpack_from("<h", buf, 2)[0]
            other = self.effects.get("left" if right else "right")
            if kind[-1] in "<>" and other is not None:
                os.write(self.fd, EVENT.pack(0, 0, EV_FF, other, 0))   # keep the other hand still
            os.write(self.fd, EVENT.pack(0, 0, EV_FF, self.effects[side], times))
        except OSError:
            pass


class Mouse:
    """A virtual mouse (plus the few keys cursor mode needs)."""
    NAME = "Tile Home Cursor"

    def __init__(self, log=None):
        self.log = log
        self.down = set()
        if log:
            return
        self.fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
        for e in (EV_KEY, EV_REL):
            fcntl.ioctl(self.fd, 0x40045564, e)
        for k in (LEFT, RIGHT, 0x112, SIDE, *range(1, 112)):
            fcntl.ioctl(self.fd, 0x40045565, k)
        for r in (0, 1, WHEEL, HWHEEL, WHEEL_HI, HWHEEL_HI):
            fcntl.ioctl(self.fd, 0x40045566, r)
        fcntl.ioctl(self.fd, 0x405C5503, struct.pack("<HHHH80sI", 3, 0x1209, 0x7468, 1, self.NAME.encode(), 0))
        fcntl.ioctl(self.fd, 0x5501)
        threading.Thread(target=self.flat, daemon=True).start()

    def flat(self):
        """The stick has its own speed curve; pointer acceleration on top feels slippery."""
        time.sleep(1.5)
        try:
            base = "/org/kde/KWin/InputDevice"
            q = lambda *a: subprocess.run(["qdbus6", "org.kde.KWin", *a], capture_output=True, text=True,
                                          timeout=5).stdout.strip()
            for e in os.listdir("/sys/class/input"):
                if e.startswith("event") and open(f"/sys/class/input/{e}/device/name").read().strip() == self.NAME:
                    q(f"{base}/{e}", "org.freedesktop.DBus.Properties.Set", "org.kde.KWin.InputDevice",
                      "pointerAccelerationProfileFlat", "true")
        except Exception:
            pass

    def send(self, *events):
        if self.log:
            self.log.write("out " + " ".join(f"{t}:{c}:{v}" for t, c, v in events) + "\n")
            return
        try:
            os.write(self.fd, b"".join(EVENT.pack(0, 0, *e) for e in (*events, (EV_SYN, 0, 0))))
        except OSError:
            pass

    def key(self, code, on):
        if on == (code in self.down):
            return
        (self.down.add if on else self.down.discard)(code)
        self.send((EV_KEY, code, int(on)))

    def tap(self, *codes):
        for c in codes:
            self.key(c, True)
        for c in reversed(codes):
            self.key(c, False)

    def release(self):
        for c in list(self.down):
            self.key(c, False)


def curve(x, y, dead=.16, power=2.0):
    m = min(1.0, (x * x + y * y) ** .5)
    if m <= dead:
        return 0.0, 0.0
    k = ((m - dead) / (1 - dead)) ** power / m
    return x * k, y * k


class Pads(threading.Thread):
    def __init__(self, on):
        super().__init__(daemon=True)
        self.on = on              # called with "tasks", "quick", "cursor:1", "cursor:0"
        self.game = False         # a game is in front: leave its buttons alone
        self.cursor = False
        self.tiles = False        # the home page is showing: the right stick steps through tiles
        self.tabs = None          # keys for the tab view while a browser is in front
        self.pulled = {}          # triggers held down: when, or 0 once the pointer moved
        self.swap = False
        self.strength = 60
        self.devs = []
        self.mouse = None
        self.used = 0.0           # when a pad was last touched
        self.buzzed = {}          # when each side last did something
        self.rim = (0, 0)         # screen edge the pointer is at, from shell.js
        self.travel = 0.0
        self.wheel = 0
        self.hold = 0.0           # Select went down at this time, during a game
        self.rest = [0.0] * 4     # fractions of pixels / wheel steps still to send
        self.lock = threading.Lock()

    # --- from the shell

    def configure(self, strength, swap):
        self.swap = swap
        with self.lock:
            self.strength = max(0, min(100, strength))

    def buzz(self, kind):
        now = time.monotonic()
        if kind not in RUMBLE or not self.strength or now - self.used > (60 if kind == "note" else 1.5):
            return
        side = "right" if RUMBLE[kind][1] else "left"
        if kind not in ("press", "release") and now - self.buzzed.get(side, 0) < (.07 if kind in FINE else .03):
            return
        self.buzzed[side] = now
        with self.lock:
            for d in self.devs:
                d.play(kind, self.strength)

    def at_rim(self, x, y):
        """The pointer reached or left an edge of the screen."""
        hit = (x and x != self.rim[0]) or (y and y != self.rim[1])
        self.rim = (x, y)
        if hit and self.cursor:
            self.buzz("rim")

    # --- devices

    def wanted(self):
        if "TILE_HOME_PAD" in os.environ:
            return [None]
        if os.environ.get("TILE_HOME_FILES"):
            return []
        found = []
        for e in os.listdir("/sys/class/input"):
            if not e.startswith("event"):
                continue
            p = f"/sys/class/input/{e}/device/"
            try:
                words = open(p + "capabilities/key").read().split()
                bits = sum(int(w, 16) << (64 * i) for i, w in enumerate(reversed(words)))
                if bits >> A & 1 and bits >> L3 & 1:
                    found.append(("/dev/input/" + e, open(p + "id/vendor").read().strip() + ":" + open(p + "id/product").read().strip()))
            except (OSError, ValueError):
                pass
        # Steam mirrors every pad as a virtual one; following both would do everything twice.
        real = [n for n, i in found if i != STEAM_VIRTUAL]
        return real or [n for n, _ in found]

    def scan(self):
        want = self.wanted()
        for d in [d for d in self.devs if d.node not in want]:
            self.drop(d)
        for n in want:
            if all(d.node != n for d in self.devs):
                try:
                    d = Device(n)
                except OSError:
                    continue
                with self.lock:
                    self.devs.append(d)
        if self.devs and not self.mouse:
            try:
                self.mouse = Mouse(self.devs[0].log if self.devs[0].fake else None)
            except OSError:
                pass

    def drop(self, d):
        with self.lock:
            self.devs.remove(d)
        os.close(d.fd)
        if self.mouse:
            self.mouse.release()
        if not self.devs and self.cursor:
            self.set_cursor(False)

    # --- behaviour

    def set_cursor(self, on):
        if on and not self.mouse:
            return
        self.cursor = on
        self.rest = [0.0] * 4
        self.travel, self.wheel, self.rim = 0.0, 0, (0, 0)
        self.pulled = {}
        if self.mouse:
            self.mouse.release()
        self.on(f"cursor:{int(on)}")
        self.buzz("mode")

    def front(self, cls):
        cls = cls.lower()
        self.tabs = next((k for n, k in TABS.items() if n in cls), None)

    def ready_keys(self):
        """The virtual keyboard has to exist a moment before its first key. Never a real one in tests."""
        if not self.mouse and not os.environ.get("TILE_HOME_FILES"):
            try:
                self.mouse = Mouse()
            except OSError:
                pass

    def keys(self, code, ctrl, shift):
        self.ready_keys()
        if self.mouse:
            self.mouse.tap(*[CTRL] * ctrl, *[SHIFT] * shift, code)

    def type(self, code, shift, ctrl):
        """A key of the on-screen keyboard."""
        if self.mouse and 0 < code < 112:
            self.mouse.tap(*[CTRL] * ctrl, *[SHIFT] * shift, code)
            self.buzz("press")

    def pull(self, d, code):
        """Triggers in a browser: RT opens a tab, a short pull of LT shows all of them.
        Holding LT while moving still slows the pointer down."""
        v = d.trigger(code)
        if v > .5 and code not in self.pulled:
            self.pulled[code] = time.monotonic()
            if code == RT and self.tabs:
                self.mouse.tap(CTRL, 20)
                self.buzz("ok")
        elif v < .3 and code in self.pulled:
            since = self.pulled.pop(code)
            if code == LT and self.tabs and time.monotonic() - since < .35:
                self.mouse.tap(*self.tabs)
                self.buzz("ok")

    def key(self, code, down):
        if code == SHARE:
            if down:
                self.on("shot")
                self.buzz("ok")
        elif code == SELECT:
            if down and self.game:
                self.hold = time.monotonic()
            elif down:
                self.on("tasks")
                self.buzz("ok")
            else:
                self.hold = 0.0
        elif code == L3:
            if down and not self.game:
                self.set_cursor(not self.cursor)
        elif self.cursor and code == GUIDE:
            if down:
                self.set_cursor(False)
                self.on("guide")
        elif self.cursor and code == R3:
            if down:
                self.on("osk")
                self.buzz("ok")
        elif self.cursor and self.mouse:
            click, back = (B, A) if self.swap else (A, B)
            held = {click: LEFT, X: RIGHT, back: SIDE, Y: ESC}
            if code in held:
                self.mouse.key(held[code], down)
            elif down and code in (LB, RB):
                self.mouse.tap(CTRL, PGUP if code == LB else PGDN)
                self.buzz("push<" if code == LB else "push>")
            elif down and code == START:
                self.on("quick")
                self.buzz("ok")
            if code in held:
                self.buzz("press" if down else "release")   # both halves, like a trackpad

    def hat(self, code, v):
        neg, pos = (KLEFT, KRIGHT) if code == HATX else (UP, DOWN)
        self.mouse.key(neg, v < 0)
        self.mouse.key(pos, v > 0)
        if v:
            self.buzz("push<")

    def glide(self, dt):
        """Left stick moves, right stick scrolls, left trigger slows down."""
        moving = False
        for d in self.devs:
            x, y = curve(d.stick(LX), d.stick(LY))
            sx, sy = curve(d.stick(RX), d.stick(RY), .2)
            if not (x or y or sx or sy):
                continue
            moving = True
            self.used = time.monotonic()
            if (x or y) and LT in self.pulled:
                self.pulled[LT] = 0.0
            speed = 2600
            if self.tiles:                 # slower, and only the way the stick is mostly pushed
                speed *= .3
                sx, sy = (sx, 0) if abs(sx) > abs(sy) else (0, sy)
            k = 1700 * dt * (1 - .7 * d.trigger(LT))
            for i, v in enumerate((x * k, y * k, sx * speed * dt, -sy * speed * dt)):
                self.rest[i] += v
            step = [int(v) for v in self.rest]
            self.rest = [v - s for v, s in zip(self.rest, step)]
            out = [(EV_REL, c, s) for c, s in zip((0, 1, HWHEEL_HI, WHEEL_HI), step) if s]
            if out:
                self.mouse.send(*out)
            # Pushing against the edge of the screen moves nothing, so it does not tick either.
            dx, dy = (0 if v * r > 0 else v for v, r in zip(step, self.rim))
            self.travel += (dx * dx + dy * dy) ** .5
            self.wheel += abs(step[2]) + abs(step[3])
            if self.travel >= TICK:
                self.travel = 0.0
                self.buzz("tick")
            if self.wheel >= NOTCH:
                self.wheel = 0
                self.buzz("scroll")
        return moving

    def run(self):
        next_scan, last, moving = 0.0, time.monotonic(), False
        while True:
            now = time.monotonic()
            if now >= next_scan:
                self.scan()
                next_scan = now + 2
            wait = .008 if moving else .1 if self.hold or self.cursor else 1.0
            try:
                ready = select.select([d.fd for d in self.devs], [], [], wait)[0]
            except (OSError, ValueError):
                ready = []
                next_scan = 0
            for d in [d for d in self.devs if d.fd in ready]:
                try:
                    for t, c, v in d.read():
                        if t == EV_KEY and v < 2:
                            (d.keys.add if v else d.keys.discard)(c)
                            self.used = time.monotonic()
                            self.key(c, v == 1)
                        elif t == EV_ABS:
                            d.axes[c] = v
                            if c in (HATX, HATY):
                                self.used = time.monotonic()
                                if self.cursor and self.mouse:
                                    self.hat(c, v)
                            elif c in (LT, RT):
                                self.used = time.monotonic()
                                if self.cursor and self.mouse:
                                    self.pull(d, c)
                            elif abs(d.stick(c)) > .4:
                                self.used = time.monotonic()
                except OSError:
                    self.drop(d)
                    next_scan = 0
            if self.cursor and self.game:
                self.set_cursor(False)
            for d in self.devs:
                # Only switch while nothing is pressed, or others would see a button stuck.
                if d.grabbed != self.cursor and d.neutral():
                    d.grab(self.cursor)
            if self.hold and time.monotonic() - self.hold > .8:
                self.hold = 0.0
                self.on("tasks")
                self.buzz("mode")
            now = time.monotonic()
            # After a pause the first step must not cover the time spent waiting.
            moving = self.cursor and self.mouse is not None and self.glide(min(now - last, .016))
            last = now
