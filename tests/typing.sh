#!/bin/bash
# Clipboard history and the suggestions while typing, with the real fcitx5 and Mozc in a private
# virtual KWin (own dictionary, own clipboard):  bash tests/typing.sh
# In Electron apps (Obsidian, Hermes):  bash tests/typing.sh electron
# In the search bar:  bash tests/typing.sh find
cd "$(dirname "$0")/.."; R=$PWD
if [ -z "$INNER" ]; then
	T=$(mktemp -d "${TMPDIR:-$HOME/.cache}/typing.XXXX"); mkdir -p $T/run $T/data/fcitx5/addon $T/config/fcitx5 $T/cache $T/home; chmod 700 $T/run
	g++ -std=c++20 -O2 -shared -fPIC fcitx/suggest.cpp -o $T/tilehomesuggest.so $(pkg-config --cflags --libs Fcitx5Core) || exit 1
	sed "s|@LIB@|$T/tilehomesuggest|" fcitx/suggest.conf > $T/data/fcitx5/addon/tilehomesuggest.conf
	printf '[Groups/0]\nName=d\nDefault Layout=us\nDefaultIM=mozc\n[Groups/0/Items/0]\nName=keyboard-us\n[Groups/0/Items/1]\nName=mozc\n[GroupOrder]\n0=d\n' > $T/config/fcitx5/profile
	printf '[Wayland]\nInputMethod[$e]=/usr/share/applications/org.fcitx.Fcitx5.desktop\n' > $T/config/kwinrc
	env HOME=$T/home INNER=${1:-kwrite} T=$T TILE_HOME_CLIPS=$T/clips XDG_RUNTIME_DIR=$T/run XDG_DATA_HOME=$T/data XDG_CONFIG_HOME=$T/config XDG_CACHE_HOME=$T/cache QT_IM_MODULE= \
	KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 timeout 220 dbus-run-session -- kwin_wayland --virtual --width 1920 --height 1080 \
	--xwayland --no-lockscreen --socket wayland-typing --exit-with-session "env WAYLAND_DISPLAY=wayland-typing bash $R/tests/typing.sh" > $T/kwin.log 2>&1
	cat $T/result; echo "logs: $T"
	for p in $(pgrep -u "$(id -u)" 'fcitx5|mozc_server|kwrite|python3|electron|qml'); do   # Mozc's server outlives its session
		tr '\0' '\n' < /proc/$p/environ 2>/dev/null | grep -qx "XDG_RUNTIME_DIR=$T/run" && kill $p; done 2>/dev/null
	exit
fi
exec > $T/result 2>&1
C="/usr/bin/python3 backend/clips.py"; V="/usr/bin/python3 tests/vinput.py"
# What shell.py does with "paste": Ctrl+V, with Shift in terminals.
$C daemon 2>$T/clips.log | while read -r what shift; do sleep .05; [ "$what" = paste ] && if [ "$shift" = 1 ]; then $V key+29 key+42 key+47 key-47 key-42 key-29; else $V key+29 key+47 key-47 key-29; fi; done & sleep 2
is(){ [ "$2" = "$3" ] && echo "ok   $1" || printf 'FAIL %s\n  got:  %q\n  want: %q\n' "$1" "$2" "$3"; }
names(){ $C list | /usr/bin/python3 -c 'import json,sys; print("|".join(c["what"]+":"+c["name"][:12] for c in json.load(sys.stdin)["clips"]))'; }
memo(){ sed -n "${1:-1}p" $T/home/memo.md; }
k(){ a=; for c in "$@"; do a="$a key+$c key-$c"; done; $V $a wait:.5; }
alt(){ $V key+56 key+$1 key-$1 key-56 wait:.8; }
ctl(){ $V key+29 key+$1 key-$1 key-29 wait:.6; }
save(){ ctl 31; }
new(){ ctl 30; k 14; }              # select all, delete
[ $INNER = find ] && { . tests/find_typing.sh; exit; }
[ $INNER = electron ] && { . tests/typing_electron.sh; exit; }
echo > $T/home/memo.md; kwrite $T/home/memo.md >/dev/null 2>&1 & sleep 5; $V move:900,500 click wait:.4; new

# history
k 35 18 38 38 24; ctl 30; ctl 46; is "copied text is kept" "$(names)" "text:hello"
ffmpeg -v error -f lavfi -i testsrc=s=80x60 -frames:v 1 $T/p.png; /usr/bin/python3 backend/clip.py $T/p.png >/dev/null & sleep 1.5
is "picture is kept" "$(names | sed 's/画像.*|/画像|/')" "image:画像|text:hello"
I=$($C list | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["clips"][1]["id"])')
$C copy "{\"id\":$I}" >/dev/null; new; ctl 47; save; is "old text comes back" "$(memo)" "hello"
is "using it again makes no copy" "$(names | sed 's/画像.*/画像/')" "text:hello|image:画像"
$C set '{"name":"history","on":false}' >/dev/null; new; k 48 30 49 30 49 30; ctl 30; ctl 46; is "history off" "$(names | grep -c banana)" 0
$C set '{"name":"history","on":true}' >/dev/null

own(){ /usr/bin/python3 - "$@" <<'P' & sleep 1.5; }
import sys, threading, time
sys.path.insert(0, "backend"); import clips
clips.OURS = sys.argv[1]                      # an ordinary app, so without our own mark
b = clips.Board(); b.own({sys.argv[2]: sys.argv[3].encode()})
threading.Timer(4, __import__("os")._exit, [0]).start(); b.run(lambda d: None)
P
own x-kde-passwordManagerHint text/plain topsecret; is "marked secrets are not kept" "$(names | grep -c topsecret; grep -rlc topsecret $T/clips | wc -l)" "0
0"
own x-none text/uri-list "file://$T/home/memo.md"; is "copied files are kept" "$(names | cut -d'|' -f1)" "files:memo.md"

# templates while typing
$C save '{"title":"いつもの挨拶","reading":"あいさつ","text":"お世話になっております。"}' >/dev/null
$C save '{"title":"議事録","reading":"ぎじろく","text":"## 議事録\n\n- 日時:\n- 参加者:"}' >/dev/null
$C save '{"title":"signature","reading":"","text":"FlowerRicefield"}' >/dev/null
new; k 31 23 34; $V shot:$T/t1.png; alt 4; save; is "latin: a number without a suggestion does nothing" "$(memo)" "sig"   # key 4 is "3"
new; k 31 23 34; alt 2; save; is "latin: Alt+1 replaces what was typed" "$(memo)" "FlowerRicefield"
new; ctl 57; k 30 23 31 30; $V shot:$T/t2.png; alt 2; save; is "kana being converted" "$(memo)" "お世話になっております。"
new; k 34 23 44 23 19 24; $V shot:$T/t3.png; alt 2; save; is "several lines through the clipboard" "$(tr '\n' '/' < $T/home/memo.md | sed 's|/.*||')" "## 議事録"
new; k 21 30 48 23; $V shot:$T/t4.png; k 28; save; is "other words are left alone" "$(memo)" "やび"
# Files by their sort, in Japanese and in Latin letters. Pasted into KWrite they show as their address.
cp $T/p.png "$T/home/設計図 A.pdf"; cp $T/p.png $T/home/theme.mp3; cp $T/p.png $T/home/pack.zip
for f in "設計図 A.pdf" theme.mp3 pack.zip; do $C files "{\"paths\":[\"$T/home/$f\"]}" >/dev/null; sleep .3; done
sort_(){ n=$1 want=$2; shift 2; new; k "$@"; $V "shot:$T/$n.png"; alt 2; save; is "$n" "$(memo | grep -o "$want" | head -1)" "$want"; new; k 28 28; new; }
ctl 57; sort_ "pdf typed latin" "A.pdf" 25 32 33; sort_ "zip typed latin" pack.zip 44 23 25; sort_ "mp3 typed latin" theme.mp3 50 25 4
ctl 57; sort_ "pdf in japanese mode" "A.pdf" 25 32 33; sort_ "zip in japanese mode" pack.zip 44 23 25; sort_ ongaku theme.mp3 24 49 34 30 37 22
sort_ "ongaku converted" theme.mp3 24 49 34 30 37 22 57
new; k 32 24 22; alt 2; k 28; save; is "dou: nothing" "$(memo)" "どう"; new
mv $T/home/pack.zip $T/home/gone; $C set '{"name":"suggest","on":true}' >/dev/null; new; k 44 23 25; $V shot:$T/gone.png; alt 2; k 28; save; is "a file that is gone" "$(memo | grep -c pack.zip)" 0; new
is "nothing doubled" "$(names | tr '|' '\n' | grep -c '^files:theme')" 1

# With Caps Lock (58) and Num Lock (69) on.
for l in 58 69; do
	k $l; new; ctl 57; k 31 23 34; alt 2; save; is "latin, lock key $l" "$(memo)" "FlowerRicefield"
	new; ctl 57; k 30 23 31 30; $V shot:$T/lock$l.png; alt 2; save; is "japanese, lock key $l" "$(memo)" "お世話になっております。"
	new; k 28 28; new; k $l
done
ctl 57
# Restarting fcitx5 so that it loads a new add-on. KWin does not bring it back when it just ends.
fc(){ pgrep -P $(pgrep -f "socket wayland-typing" | tr '\n' ',' | sed 's/,$//') -x fcitx5; }
again(){ $V move:900,520 click wait:.5; new; k 31 23 34; alt 2; save; is "suggestions after a restart ($1)" "$(memo)" "FlowerRicefield"; }
F=$(fc); bash fcitx/restart.sh; echo "fcitx5: $F -> $(fc)"; again restart.sh
cat $T/clips.log; stat -c '%a %n' $T/clips $T/clips/suggest.tsv $T/clips/clips.sqlite | sed "s|$T||"
