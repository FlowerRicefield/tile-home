"""Put a picture on the clipboard: clip.py file.png

Wayland asks the owner for the data at every paste, so this stays until something else is copied.
Speaks the data-control protocol directly; that needs neither a window nor an extra package.
"""
import array
import os
import socket
import struct
import sys

NAMES = (b"ext_data_control_manager_v1", b"zwlr_data_control_manager_v1")
DISPLAY, REGISTRY, SYNC, MANAGER, SEAT, SOURCE, DEVICE = range(1, 8)


def text(b):
    return struct.pack("<I", len(b) + 1) + b + b"\0" * (4 - len(b) % 4)


class Wire:
    def __init__(self):
        self.s = socket.socket(socket.AF_UNIX)
        self.s.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ.get("WAYLAND_DISPLAY", "wayland-0")))
        self.buf, self.fds = b"", []

    def send(self, obj, op, data=b""):
        self.s.sendall(struct.pack("<IHH", obj, op, 8 + len(data)) + data)

    def events(self):
        while True:
            while len(self.buf) >= 8:
                obj, op, n = struct.unpack("<IHH", self.buf[:8])
                if len(self.buf) < n:
                    break
                data, self.buf = self.buf[8:n], self.buf[n:]
                yield obj, op, data
            got, extra, _f, _a = self.s.recvmsg(65536, socket.CMSG_SPACE(64))
            if not got:
                return
            self.buf += got
            for level, kind, d in extra:
                if level == socket.SOL_SOCKET and kind == socket.SCM_RIGHTS:
                    a = array.array("i")
                    a.frombytes(d[:len(d) - len(d) % a.itemsize])
                    self.fds += a


def main(path):
    picture = open(path, "rb").read()
    w = Wire()
    w.send(DISPLAY, 1, struct.pack("<I", REGISTRY))
    w.send(DISPLAY, 0, struct.pack("<I", SYNC))
    found = {}
    for obj, op, data in w.events():
        if obj == REGISTRY and op == 0:
            name, n = struct.unpack("<II", data[:8])
            found[data[8:8 + n - 1]] = name
        elif obj == SYNC:
            break
    kind = next((n for n in NAMES if n in found), None)
    if not kind or b"wl_seat" not in found:
        return 1
    for name, new in ((kind, MANAGER), (b"wl_seat", SEAT)):
        w.send(REGISTRY, 0, struct.pack("<I", found[name]) + text(name) + struct.pack("<II", 1, new))
    w.send(MANAGER, 0, struct.pack("<I", SOURCE))
    w.send(MANAGER, 1, struct.pack("<II", DEVICE, SEAT))
    w.send(SOURCE, 0, text(b"image/png"))
    w.send(DEVICE, 0, struct.pack("<I", SOURCE))
    print("ready", flush=True)
    for obj, op, _data in w.events():
        if obj == DISPLAY and op == 0:
            return 1
        if obj == SOURCE and op == 0 and w.fds:
            fd = w.fds.pop(0)
            if os.fork() == 0:          # a slow reader must not block the next one
                try:
                    with os.fdopen(fd, "wb") as f:
                        f.write(picture)
                finally:
                    os._exit(0)
            os.close(fd)
        elif obj == SOURCE and op == 1:
            return 0                    # something else was copied
    return 0


if __name__ == "__main__":
    import signal
    signal.signal(signal.SIGCHLD, signal.SIG_IGN)
    sys.exit(main(sys.argv[1]))
