# "Copy" on the files page and in the gallery reaches the real clipboard and its history.
L(){ /usr/bin/python3 backend/clips.py list | /usr/bin/python3 -c 'import json,sys; print([c["what"]+":"+c["name"] for c in json.load(sys.stdin)["clips"]])'; }
v key+125 key+18 key-18 key-125 wait:2.5 move:534,360 wait:.2 rclick wait:.6; s y1; dlg 6 1; s y2; L
v key+125 key+25 key-25 key-125 wait:3 move:250,360 wait:.2 rclick wait:.6; s y3; dlg 5 1; L
grep -a "gnome\|uri" $T/home/.clips/*/mimes.json | head -2
[ "$(L | grep -o "files:" | wc -l)" = 2 ] && echo "ok   both copies are in the history" || echo "FAIL copies in the history: $(L)"
