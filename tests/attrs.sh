# Attributes of any name: hidden until asked for, then on a file, in its properties and as a pocket.
D=$H/ダウンロード
k(){ for c in "$@"; do v key+$c key-$c wait:.3; done; }
word(){ k 46 38 23 18 49 20; v key+42 key+39 key-39 key-42 wait:.1; k 30 46 50 18; }      # client:acme
more(){ /usr/bin/getfattr -R --only-values -n user.tile-home.more $D 2>/dev/null; }
menu(){ v move:534,360 wait:.2 rclick wait:.6; dlg 6 5 .8; dlg 6 $1 1.2; }      # the second file, "more", entry
v key+125 key+18 key-18 key-125 wait:2.5
menu 2; s a1; v move:1420,277 wait:.2 click wait:.8; s a2; word; k 28; v wait:1.2; is "written on the file" "$(more)" "client: acme"
menu 5; s a3; k 1; v wait:.4
menu 2; s a4; v move:900,590 wait:.2 click wait:.3; k 107 51 21; s a5; k 28; v wait:.5; s a6; k 1; v wait:.5; is "without a value: not taken" "$(more)" "client: acme"
k 16; v wait:1; k 28; v wait:.8; v move:500,522 wait:.2 click wait:.4; s a7; v move:1235,922 wait:.2 click wait:1.5; k 28; v wait:1.2; s a8
is "a pocket gathers it" "$(TILE_HOME_FILES=$H /usr/bin/python3 -c 'import sys; sys.path.insert(0,"backend"); import files as F; p=F.pockets()[0]; print(p["name"], p["rules"], len(F.listing(F.POCKETS+p["id"])["entries"]))')" "client: acme [['more', 'client: acme']] 1"
