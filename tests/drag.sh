# Files into a pocket with the mouse: from the files page, and out of another app onto the bar.
D=$H/ダウンロード
in_it(){ TILE_HOME_FILES=$H /usr/bin/python3 -c 'import sys; sys.path.insert(0,"backend"); import files as F; print(len(F.listing(F.POCKETS+"p1")["entries"]))'; }
pg(){ grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1 | cut -c6-; }
# One call from press to release: when a call ends, its button is let go.
hold(){ v move:534,360 wait:.2 press wait:.1 move:545,380 move:560,430 move:500,600 wait:.7 "$@" wait:.3; }      # the second file
v key+125 key+18 key-18 key-125 wait:2.5; N=$(ls $D | wc -l); B=$(in_it)
hold move:240,920 wait:.3 shot:$T/g1.png release wait:1.5; s g2; is "dropped on the pocket" "$(in_it)" $((B + 1)); is "nothing moved" "$(ls $D | wc -l)" $N
v key+29 key+44 key-44 key-29 wait:1.5; is "Ctrl+Z takes it out again" "$(in_it)" $B
hold release wait:.8; is "let go elsewhere: nothing" "$(in_it) $(pg)" "$B files"
hold key+1 key-1 wait:.3 move:240,920 wait:.2 release wait:.8; s g3; is "Esc: nothing" "$(in_it) $(pg)" "$B files"
v move:396,232 wait:.2 press move:450,300 move:900,420 move:1190,500 wait:.3 release wait:.4; hold move:240,920 wait:.3 shot:$T/g4.png release wait:1.5; is "three at once" "$(in_it)" $((B + 3))
v key+29 key+44 key-44 key-29 wait:1.5; is "and back" "$(in_it)" $B
hold move:520,920 wait:.3 release wait:1.2; s g5; v key+1 key-1 wait:.5
# From Dolphin.
dolphin "$D" >/dev/null 2>&1 & sleep 7
out(){ v move:536,100 wait:.4 press wait:.3 move:542,110 move:560,150 move:600,260 move:640,400 wait:.2 move:900,1000 move:905,1042 wait:.5 release wait:2; }
out; s g6; dlg 3 0 .8; s g7; sleep 1; is "from an app into the pocket" "$(in_it)" $((B + 1)); is "and back to the app" "$(pg)" stage; is "still where it was" "$(ls $D | wc -l)" $N
out; v key+1 key-1 wait:1.5; is "Esc: back to the app, nothing put" "$(in_it) $(pg)" "$((B + 1)) stage"; s g8
v move:900,1040 wait:1.5 key+56 key+15 key-15 wait:.6 key-56 wait:1.5; is "Alt+Tab to the files still works, pointer on the bar" "$(pg)" files
