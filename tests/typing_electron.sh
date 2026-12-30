# Sourced by typing.sh: pasting a picture and a long template with Alt+1 in Electron, under Wayland and X11.
ffmpeg -v error -f lavfi -i testsrc=s=80x60 -frames:v 1 $T/p.png; /usr/bin/python3 backend/clip.py $T/p.png >/dev/null & sleep 1.5
$C save '{"title":"議事録","reading":"ぎじろく","text":"## 議事録\n\n- 日時:"}' >/dev/null
E=${ELECTRON:-/usr/lib/electron43/electron}; X=$(ls $T/run/xauth_* 2>/dev/null | head -1)
last(){ sleep .6; grep -a '^TEXT' $T/$p.log | tail -1; }
for p in wayland x11; do
	env XAUTHORITY=$X DISPLAY=${DISPLAY:-:1} GTK_IM_MODULE=fcitx XMODIFIERS=@im=fcitx HOME=$T/home $E --no-sandbox --ozone-platform=$p --user-data-dir=$T/el-$p tests/electron > $T/$p.log 2>&1 & A=$!
	sleep 6; $V move:700,400 click wait:.6; echo "--- $p"
	$V key+29 key+57 key-57 key-29 wait:.8; : > $T/$p.log
	k 34 30 44 24 22; $V shot:$T/$p.png; alt 2; is "$p: picture" "$(last)" 'TEXT "<image>"'; grep -a "^KEY\|^PASTE" $T/$p.log | tail -8 | paste -sd' '
	new; : > $T/$p.log; k 34 23 44 23 19 24; alt 2; is "$p: several lines" "$(last | sed 's/\(\\n\)*- /|- /')" 'TEXT "## 議事録|- 日時:"'; grep -a "^KEY\|^PASTE" $T/$p.log | tail -8 | paste -sd' '
	new; k 34 30 44 24 22; k 28; k 28; : > $T/$p.log; k 34 30 44 24 22; k 28; $V key+56 key+2 key-2 wait:.4; echo "Alt still down: $(grep -ac PASTE $T/$p.log) pastes"; $V key-56 wait:.5
	k 28 28; new; k 58; : > $T/$p.log; k 34 30 44 24 22; alt 2; is "$p: picture with Caps Lock" "$(last | sed 's/\\n//g')" 'TEXT "<image>"'; grep -a "^KEY\|^PASTE" $T/$p.log | tail -3 | paste -sd' '; k 58
	cp $T/p.png $T/home/book.pdf; $C files "{\"paths\":[\"$T/home/book.pdf\"]}" >/dev/null; k 28 28; new; : > $T/$p.log; k 25 32 33; alt 2; is "$p: PDF file" "$(last | sed 's/\\\\n//g')" 'TEXT "<image>"'; grep -a "^PASTE" $T/$p.log | tail -1
	kill $A; sleep 2
done
cat $T/clips.log
