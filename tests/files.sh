# Files page: rectangle selection, the menu and what it does.
D=$H/ダウンロード
m(){ dlg 6 $1 ${2:-1}; }      # phone, copy, move, pocket, trash, more
o(){ m 5 .8; dlg ${3:-5} $1 ${2:-1}; }      # more: for several rename, tags, convert, zip, properties; for one the app comes first
sel(){ v move:60,700 wait:.1 move:396,232 wait:.2 press move:450,300 move:900,420 move:1190,${1:-500} wait:.3 ${2:+shot:$T/$2.png} release wait:.4 move:534,360 wait:.2 rclick wait:.5; }
esc(){ v key+1 key-1 wait:.3; }
v key+125 key+18 key-18 key-125 wait:2.5
# The trash can: at once, and back again by key and by the button in the message.
n(){ ls $D | wc -l; }; N=$(n)
sel; m 4 1.5; s u1; is "three gone at once" "$(n)" $((N - 3))
v key+29 key+44 key-44 key-29 wait:2; s u2; is "Ctrl+Z brings them back" "$(n)" $N
v move:534,360 wait:.2 rclick wait:.5; m 4 1.5; is "one gone" "$(n)" $((N - 1)); s u3
v move:1130,936 wait:.2 click wait:2; s u4; is "the button brings it back" "$(n)" $N
v key+125 key-125 wait:1 key+125 key+18 key-18 key-125 wait:2
sel 500 f1; s f2; s f2b; o 0 .6; s f3; v key+48 key-48 key+28 key-28 wait:2; s f4; ls $D | paste -sd' '
sel; o 1 1; v key+30 key-30 key+48 key-48 key+15 key-15 wait:.1; s f5; v key+28 key-28 wait:1.5; s f6
esc; sel; o 4 1.5; s f7; esc; v move:534,360 wait:.1 rclick wait:.5; o 2 .6; s f8
v key+28 key-28 wait:2.5; is converted "$(ls $D/*.jpg | wc -l)" 3; s f8b
sel; o 3 2; s f9; ls $D/*.zip; unzip -l $D/*.zip | tail -4
sel; m 1 1; v move:250,360 wait:.2 click wait:1.5 key+45 key-45 wait:.5; s f10
esc; v key+29 key+30 key-30 key-29 wait:.4 move:396,232 wait:.1; s f11
# Held at the lower edge, the list moves on (31 files in 資料).
esc; v move:60,700 wait:.1 move:60,240 wait:.1 press move:200,300 move:1700,985 move:1705,990 wait:2.5 shot:$T/f12.png release wait:.3; esc

