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
type prepare >/dev/null 2>&1; [ -f "${INNER%.sh}.prepare.sh" ] && . "${INNER%.sh}.prepare.sh"
[ -n "$WELCOME" ] || { mkdir -p $H/.config/tile-home; [ -f $H/.config/tile-home/config.json ] || echo "{}" > $H/.config/tile-home/config.json; }   # not the first start
TILE_HOME_LOG=1 ${GODOT:-$HOME/.local/bin/godot} --path . --rendering-driver opengl3 > $T/app.log 2>&1 & G=$!
sleep 9
. $INNER
kill $G 2>/dev/null; sleep 2
grep -aE "SCRIPT ERROR|Parse Error|USER ERROR" -A3 $T/app.log | head -40
