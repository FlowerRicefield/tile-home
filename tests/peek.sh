# Space: a look at a file and back. Ctrl+V: files copied in another app, into a pocket and into a folder.
k(){ for c in "$@"; do v key+$c key-$c wait:.5; done; }
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
D=$H/ダウンロード
in_it(){ TILE_HOME_FILES=$H /usr/bin/python3 -c 'import sys; sys.path.insert(0,"backend"); import files as F; print(len(F.listing(F.POCKETS+"p1")["entries"]))'; }
v key+125 key+18 key-18 key-125 wait:2.5; s k0; k 106 57; v wait:1; s k1; k 57; v wait:.8; s k2
k 107; for i in 1 2 3; do k 108; done; k 57; v wait:.8; k 106 106; v wait:1; s k3; k 106; v wait:1; s k4; k 1; v wait:.6
B=$(in_it); dolphin --select "$D/メモ.txt" >/dev/null 2>&1 & sleep 6; v key+29 key+46 key-46 key-29 wait:1; s k5
v key+125 key+18 key-18 key-125 wait:2
k 16; v wait:.8; k 28; v wait:1.2; v key+29 key+47 key-47 key-29 wait:1.5; s k6; is "Ctrl+V puts it in the pocket" "$(in_it)" $((B + 1)); is "and it stays where it was" "$(ls $D/メモ.txt)" "$D/メモ.txt"
