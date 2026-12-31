# Make a pocket, look into a folder in it, put a download in, take it out again.
k(){ for c in "$@"; do v key+$c key-$c wait:.4; done; }
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
D=$H/ダウンロード
attr(){ /usr/bin/getfattr --only-values -n user.tile-home.project "$1" 2>/dev/null | tr '\n' '/'; }
in_it(){ TILE_HOME_FILES=$H /usr/bin/python3 -c 'import sys; sys.path.insert(0,"backend"); import files as F; print(len(F.listing(F.POCKETS+F.pockets()[0]["id"])["entries"]))'; }
v key+125 key+18 key-18 key-125 wait:2.5; k 16; v wait:.8; s p1
k 28; v wait:.6 move:440,318 wait:.2 click wait:.5; s p2; v move:1235,922 wait:.2 click wait:1.5; s p3; is "gathered" "$(in_it)" 2
k 28; v wait:.8; s p4; k 1; v wait:1; s p5
k 18; v wait:1.2; k 106; v wait:.3; k 45; v wait:.6; s p6; v move:695,575 wait:.2 click wait:1; s p7; k 28; v wait:1.2; s p8
F=$(/usr/bin/getfattr -R -n user.tile-home.project $D 2>/dev/null | sed -n 's/^# file: //p' | head -1); echo "put in: $F"
is "one download put in" "$(in_it)" 3; is "it stays where it was" "$(ls $D | wc -l)" 17
k 16; v wait:1; s p9; k 28; v wait:1.2; s q1; k 106 106; k 45; v wait:.6; s q2; v move:695,471 wait:.2 click wait:1.5; s q3
is "taken out" "$(in_it)" 2; is "the file is still there" "$(ls $D/メモ.txt)" "$D/メモ.txt"; is "its attribute is gone" "$(attr $D/メモ.txt)" ""
# "Move" in a folder and "Put in here" in the pocket: recorded, not moved.
k 18; v wait:1.2; k 45; v wait:.6 move:1225,367 wait:.2 click wait:.8; k 16; v wait:1; k 28; v wait:1.2; k 45; v wait:.6; s q4
v move:1225,679 wait:.2 click wait:1.5; s q5; is "put in by moving" "$(in_it)" 3; is "nothing moved" "$(ls $D | wc -l)" 17
