# Pockets look on other drives too, without keeping anyone waiting; and what a drive cannot keep is said.
D=$H/ダウンロード; M=$TILE_HOME_MEDIA
tab(){ v move:$1,176 wait:.2 click wait:${2:-1}; }      # 220 downloads, 992 pockets, 1128 USB
busy(){ pgrep -f "$R/backend/th.py drives" >/dev/null && echo yes || echo no; }
drive(){ grep -aE '"ev": ?"drive"' $T/app.log; }
v key+125 key+18 key-18 key-125 wait:2.5; s v1
tab 992; v key+28 key-28 wait:2.5; s v2; is "still looking, but told already" "$(busy) $(drive | grep -c 海.png)" "yes 1"
tab 220; is "left: no more looking" "$(busy)" no
tab 992; v key+28 key-28 wait:3; s v3; sleep 8; s v4; is "looked through, and found" "$(busy) $(drive | tail -1 | grep -cE '"done": ?true') $(drive | grep -c 海.png)" "no 1 2"
tab 220; tab 992; v key+28 key-28 wait:1; s v5; is "there at once the next time" "$(busy) $(TILE_HOME_FILES=$H /usr/bin/python3 -c 'import sys; sys.path.insert(0,"backend"); import files as F; print(sum("海" in e["name"] for e in F.listing("pocket:p1")["entries"]))')" "yes 1"
# Moved to a drive that keeps no attributes, and back.
/usr/bin/setfattr -n user.xdg.tags -v 大事 $D/メモ.txt
tab 220 1.5; v move:534,360 wait:.2 rclick wait:.6; dlg 6 2 .8; tab 1128; v key+29 key+47 key-47 key-29 wait:1.5; s v6
is "moved, without its tag" "$(ls $M/USB) $(/usr/bin/getfattr --only-values -n user.xdg.tags $M/USB/メモ.txt 2>/dev/null)" "メモ.txt "
v key+29 key+44 key-44 key-29 wait:1.5; is "Ctrl+Z: back, with its tag" "$(ls $M/USB)$(/usr/bin/getfattr --only-values -n user.xdg.tags $D/メモ.txt 2>/dev/null)" 大事
