# A folder that already has a tag: opening the form and confirming gives it to everything inside.
D=$H/ダウンロード/資料
v key+125 key+18 key-18 key-125 wait:2.5 move:250,360 wait:.2 rclick wait:.6; s d1
v move:1225,419 wait:.2 click wait:1; s d2; v key+28 key-28 wait:1.5; s d3
echo "tagged: $(/usr/bin/getfattr -R -n user.xdg.tags $D 2>/dev/null | grep -c 'user.xdg.tags') of $(find $D | wc -l)"
