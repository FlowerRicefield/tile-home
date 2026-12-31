# Stops one part after the other. Each has to come back by itself, with the app in use still in front.
L=$TILE_HOME_CACHE/shell.log
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
pg(){ grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1 | cut -c6-; }
sc(){ qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.$1 tile-home-$2; }
sp(){ grep -o 'pid [0-9]*' $L | tail -1 | cut -c5-; }
ui(){ pgrep -f "^$T/app/tile-home.bin"; }
until_(){ for i in $(seq $1); do eval "$2" && return 0; sleep 1; done; return 1; }
N=0
wins(){ N=$(date +%s%N); echo "for (const w of workspace.stackingOrder) if (w.normalWindow) print('ST$N', String(w.resourceClass).replace(/^org\\.(kde|gnome)\\./, '') + (w.active ? '*' : ''), [w.x, w.y, w.width, w.height].map(Math.round).join(',') + (w.noBorder ? '' : ' framed'));" > $T/st.js
	qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript $T/st.js st$N >/dev/null; qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.start; sleep .4
	grep -a "ST$N " $T/kwin.log | sed "s/.*ST$N //" | paste -sd'|'; }
front(){ wins | tr '|' '\n' | grep '\*' | cut -d' ' -f1; }
kwrite >/dev/null 2>&1 & sleep 5; is "app in front" "$(pg) $(front)" "stage kwrite*"; W=$(wins)
for s in shell osd quick tray keys super; do
	sc unloadScript $s >/dev/null; until_ 40 "[ \$(sc isScriptLoaded $s) = true ]" && echo "ok   $s back after $i s" || echo "FAIL $s stays away"
done; sleep 2
is "still in front, same place" "$(pg) $(wins)" "stage $W"
A=$(sp); kill -9 $A; sleep 5; is "shell.py ended: the app stays" "$([ $(sp) != $A ] && echo new) $(pg) $(front)" "new stage kwrite*"
A=$(sp); kill -STOP $A; until_ 50 '[ $(sp) != $A ]' && echo "ok   shell.py hung: new after $i s" || echo "FAIL shell.py hangs on"; sleep 4; is "  and the app stays" "$(pg) $(front)" "stage kwrite*"
pkill -9 -f "$T/app/clips.py daemon"; until_ 10 '[ "$(TILE_HOME_FILES=$H /usr/bin/python3 -c "import sys; sys.path.insert(0,\"backend\"); import clips; print(clips.tell(\"ping\"))")" = True ]' && echo "ok   clipboard back" || echo "FAIL clipboard"
F=$(pgrep -P $(sp) -f find.qml); kill -9 $F; until_ 20 '[ -n "$(pgrep -P $(sp) -f find.qml)" ]' && echo "ok   search bar back after $i s" || echo "FAIL search bar"
F=$(pgrep -P $(sp) -f find.qml); sleep 2; kill -STOP $F; v key+125 key+33 key-33 key-125 wait:6; s h1; is "search bar hung: a new one opens" "$([ "$(pgrep -P $(sp) -f find.qml)" != $F ] && echo new)" new; v key+1 key-1 wait:.5
# Somebody takes the Super key away.
TILE_HOME_FILES= /usr/bin/python3 - <<'P'
import sys; sys.path.insert(0, "backend")
import dbus, supers
s = supers.Supers(dbus.SessionBus())
for a, k in list(s.actions()):
    if a[1] == "TileHomeSuper": s.put(a, [])
P
until_ 30 'grep -aq "mended super" $L' && echo "ok   Super key taken back" || echo "FAIL Super key"
v key+125 key-125 wait:1.8; is "Super works" "$(pg)" home; v key+125 key-125 wait:1.8; is "and back" "$(pg)" stage
# The window itself.
kcalc >/dev/null 2>&1 & sleep 4; v key+125 key+17 key-17 key-125 wait:1.5 move:1100,200 click wait:3; s h2; W=$(wins)
U=$(ui); kill -9 $U; sleep 13; is "window crashed: opened again" "$([ -n "$(ui)" ] && [ "$(ui)" != "$U" ] && echo new)" new; s h3; is "  the pair is back" "$(wins)" "$W"
U=$(ui); kill -STOP $U; v key+125 key-125; sleep 22; is "window hung: Super gets a new one" "$([ -n "$(ui)" ] && [ "$(ui)" != "$U" ] && echo new)" new; s h4
sleep 5; v key+125 key+23 key-23 key-125 wait:1.5; for n in 1 2 3 4 5; do v key+108 key-108 wait:.4; done; v key+106 key-106 wait:.5 key+28 key-28 wait:5; s h5
cat $TILE_HOME_CACHE/mended | cut -d' ' -f2 | sort | uniq -c | paste -sd' '
v key+1 key-1 wait:.5; pkill -TERM -f "^/bin/sh $R/bin/tile-home$"; sleep 5; is "asked to end: it does" "$(ui)" ""; wins; grep -vE "health:|started" $L | tail
