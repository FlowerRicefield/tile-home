# Sourced by typing.sh: Japanese in the search bar.   bash tests/typing.sh find
kwrite >/dev/null 2>&1 & sleep 3
mkdir -p $T/home/音楽; echo x > $T/home/音楽一覧.txt; echo x > "$T/home/会議メモ.md"
/usr/bin/python3 - > $T/did 2>&1 <<'P' &
import json, os, sys
sys.path.insert(0, "backend")
import dbus, dbus.service, dbus.mainloop.glib
from gi.repository import GLib
import find
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
class S(dbus.service.Object):
    @dbus.service.signal("org.tilehome.Shell", signature="s")
    def FindOpen(self, s): pass
    @dbus.service.method("org.tilehome.Shell")
    def FindReady(self): self.Open()
    @dbus.service.method("org.tilehome.Shell")
    def Open(self): self.FindOpen(json.dumps({"dark": True, "full": False}))
    @dbus.service.method("org.tilehome.Shell", in_signature="s", out_signature="s")
    def Find(self, q): return json.dumps(find.find(str(q)))
    @dbus.service.method("org.tilehome.Shell", in_signature="s")
    def FindDo(self, s): e = json.loads(s); print(e["what"], e.get("title", ""), "|", e["text"], flush=True)
b = dbus.SessionBus()
s = S(dbus.service.BusName("org.tilehome.Shell", b), "/Shell")
GLib.MainLoop().run()
P
sleep 1; /usr/lib/qt6/bin/qml backend/find.qml & sleep 3
open(){ qdbus6 org.tilehome.Shell /Shell org.tilehome.Shell.Open >/dev/null; sleep .5; }
ctl 57; k 24 49 34 30 37 22; $V shot:$T/j1.png; k 57; $V shot:$T/j2.png; k 28; $V wait:.3 shot:$T/j3.png; k 28; is "converted, then opened" "$(tail -1 $T/did)" "app ミュージック | 音楽"
open; k 37 30 23 22 18 23 57 28; $V key+29 key+28 key-28 key-29 wait:.4; is "a question in Japanese" "$(tail -1 $T/did | cut -d' ' -f1)" "ai"; tail -1 $T/did
