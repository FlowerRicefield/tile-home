#!/bin/bash
# Does Tile Home bring shell.py back after it dies? Runs in a private virtual KWin:
#   bash tests/recover.sh
# Only the process that wrote its own number into the sandbox's shell.log is ended.
cd "$(dirname "$0")/.."; R=$PWD
unset TILE_HOME_BACKEND TILE_HOME_GUARD TILE_HOME_DIR        # set in shells opened from Tile Home: it means the installed copy
if [ -z "$INNER" ]; then
	T=$(mktemp -d "${TMPDIR:-$HOME/.cache}/recover.XXXX")
	mkdir -p $T/run $T/data/kwin/effects $T/config $T/cache $T/home; chmod 700 $T/run
	cp -r effect $T/data/kwin/effects/tile_home_motion
	INNER=1 T=$T XDG_RUNTIME_DIR=$T/run XDG_DATA_HOME=$T/data XDG_CONFIG_HOME=$T/config XDG_CACHE_HOME=$T/cache \
	TILE_HOME_FILES=$T/home TILE_HOME_CACHE=$T/cache/tile-home TILE_HOME_PAD=$T/pad KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 \
	timeout 120 dbus-run-session -- kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen \
	--socket wayland-recover --exit-with-session "bash $R/tests/recover.sh" > $T/kwin.log 2>&1
	cat $T/result; echo "logs: $T"; exit
fi
mkfifo $T/pad; exec 9<>$T/pad
exec > $T/result 2>&1
export WAYLAND_DISPLAY=wayland-recover; unset DISPLAY
LOG=$TILE_HOME_CACHE/shell.log
if [ "$UI" = qt ]; then TILE_HOME_QML=$R/qt TILE_HOME_BACKEND=$R/backend/th.py TILE_HOME_LOG=1 $R/build/qt/tile-home-qt > $T/app.log 2>&1 & G=$!
else TILE_HOME_LOG=1 ${GODOT:-$HOME/.local/bin/godot} --path . --rendering-driver opengl3 > $T/app.log 2>&1 & G=$!; fi
now(){ grep -o 'pid [0-9]*' $LOG 2>/dev/null | tail -1 | cut -c5-; }
alive(){ [ -n "$1" ] && [ -d /proc/$1 ] && ! grep -q '^State:.Z' /proc/$1/status; }
scripts(){ for s in shell keys quick osd super; do printf "$s=%s " $(qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.isScriptLoaded tile-home-$s); done; echo; }
press(){ echo "k $1 1" >&9; sleep .1; echo "k $1 0" >&9; }

sleep 9; A=$(now); alive "$A" && echo "started" || echo "NOT STARTED"; scripts
press 317; sleep 3; alive "$A" && echo "cursor on: still running" || echo "cursor on: DIED"
press 317; sleep 3; alive "$(now)" && [ "$(now)" = "$A" ] && echo "cursor off: still running" || echo "cursor off: DIED"
for i in 1 2; do
	B=$(now); kill -9 "$B"; sleep 5; C=$(now)
	[ "$C" != "$B" ] && alive "$C" && echo "ended $i: back" || echo "ended $i: GONE"; scripts
done
: > $T/pad.log; press 314; sleep 1.5
echo "pad after recovery: $(grep -c buzz $T/pad.log) buzz, $(grep -c '"ev":"tasks"' $T/app.log) tasks event"
echo "zombies: $(ps --ppid $G -o stat= | grep -c Z)"
kill $G; sleep 2
grep -aE "SCRIPT ERROR|Parse Error" -A3 $T/app.log | head
echo "-- shell.log"; tail -15 $LOG
