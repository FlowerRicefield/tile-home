#!/bin/bash
# Runs a scenario in a private virtual KWin with a fake home:  bash tests/sandbox.sh tests/files.sh
# The scenario is sourced once Tile Home is up. It has $T (its folder), $H (the fake home),
# v ... (tests/vinput.py) and s NAME (screenshot into $T).
cd "$(dirname "$0")/.."; R=$PWD
unset TILE_HOME_BACKEND TILE_HOME_GUARD TILE_HOME_DIR        # set in shells opened from Tile Home: it means the installed copy
if [ -z "$INNER" ]; then
	T=$(mktemp -d "${TMPDIR:-$HOME/.cache}/sandbox.XXXX"); H=$T/home
	mkdir -p $T/run $T/data/kwin/effects $T/config $T/cache $H; chmod 700 $T/run
	cp -r effect $T/data/kwin/effects/tile_home_motion
	mkdir -p $T/data/kwin/tabbox; cp -r tabbox $T/data/kwin/tabbox/tile_home; printf '[TabBox]\nLayoutName=tile_home\n' > $T/config/kwinrc
	INNER=$(realpath "$1") T=$T H=$H XDG_RUNTIME_DIR=$T/run XDG_DATA_HOME=$T/data XDG_CONFIG_HOME=$T/config XDG_CACHE_HOME=$T/cache \
	TILE_HOME_FILES=$H TILE_HOME_CACHE=$T/cache/tile-home TILE_HOME_PAD=$T/pad KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 \
	QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES='kwin_scripting.debug=true;js.debug=true' \
	timeout ${LIMIT:-150} dbus-run-session -- kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen \
	--socket wayland-sandbox --exit-with-session "bash $R/tests/sandbox.sh" > $T/kwin.log 2>&1
	cat $T/result; python3 tests/sweep.py $T; echo "logs: $T"; exit
fi
mkfifo $T/pad; exec 9<>$T/pad
exec > $T/result 2>&1
export WAYLAND_DISPLAY=wayland-sandbox; unset DISPLAY
v(){ /usr/bin/python3 $R/tests/vinput.py "$@"; }
s(){ v shot:$T/$1.png; }
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
# Click an entry of a menu: how many it has, which one from 0, and how long to wait. Up to 6 stand in one column.
dlg(){ if [ $1 -le 6 ]; then v move:960,$(( (1080 - 150 - $1 * 104) / 2 + 162 + $2 * 104 )) wait:.2 click wait:${3:-1}
	else v move:$((695 + $2 % 2 * 530)),$(( (1080 - 150 - ($1 + 1) / 2 * 104) / 2 + 162 + $2 / 2 * 104 )) wait:.2 click wait:${3:-1}; fi; }
REAL=$(cat ~/.config/user-dirs.dirs 2>/dev/null | md5sum)
type prepare >/dev/null 2>&1; [ -f "${INNER%.sh}.prepare.sh" ] && . "${INNER%.sh}.prepare.sh"
[ -n "$WELCOME" ] || { mkdir -p $H/.config/tile-home; [ -f $H/.config/tile-home/config.json ] || echo "{}" > $H/.config/tile-home/config.json; }   # not the first start
[ "$(cat ~/.config/user-dirs.dirs 2>/dev/null | md5sum)" = "$REAL" ] || { echo "FAIL the preparation wrote into the real home"; exit 1; }
# UI=qt runs the scenario with the Qt version (qt/build.sh first).
[ "$UI" != qt ] || export TILE_HOME_QML=$R/qt TILE_HOME_BACKEND=$R/backend/th.py
if [ "$UI" = qt ] && [ -z "$GODOT" ]; then TILE_HOME_LOG=1 $R/build/qt/tile-home-qt > $T/app.log 2>&1 & G=$!
else TILE_HOME_LOG=1 ${GODOT:-$HOME/.local/bin/godot} --path . --rendering-driver opengl3 > $T/app.log 2>&1 & G=$!; fi
sleep 9
# Without Tile Home in front the keys would reach whatever KDE opens for them, and that sees the real home.
if ! kill -0 $G 2>/dev/null; then echo "FAIL Tile Home did not start; nothing was tested"; head -20 $T/app.log; exit 1; fi
. $INNER
kill $G 2>/dev/null; sleep 2
grep -aE "SCRIPT ERROR|Parse Error|USER ERROR|\.qml:[0-9]+|is not installed|no GLSL" -A3 $T/app.log | head -40
