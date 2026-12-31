# The main pages in one look:  THEME=soft ACCENT=blue DARK=true bash tests/sandbox.sh tests/look.sh
sup(){ v key+125 key+$1 key-$1 key-125 wait:${2:-1.5}; }
s l1; sup 18 2.5; s l2; v move:534,360 wait:.2 rclick wait:.8; s l3; v key+1 key-1 wait:.4
sup 23 1.6; for i in 1 2 3; do v key+108 key-108 wait:.4; done; v key+108 key-108 wait:.8; s l4
v key+106 key-106 wait:.4 key+108 key-108 wait:.3 key+108 key-108 wait:.3 key+108 key-108 wait:.3 key+28 key-28 wait:1; s l5; v key+108 key-108 wait:.3 key+108 key-108 wait:.3 key+28 key-28 wait:4; s l6
sup 31 1.6; s l7; v key+1 key-1 wait:.5; sup 33 1; v key+37 key-37 key+17 key-17 wait:1; s l8; v key+1 key-1 wait:.4
kwrite >/dev/null 2>&1 & K=$!; sleep 5; v key+56 key+15 key-15 wait:.7 shot:$T/l9.png key-56 wait:.5; kill $K; sleep 1
grep -o '"accent": *"[a-z]*"' $H/.config/tile-home/config.json; cat $TILE_HOME_CACHE/look.ini | paste -sd' '
kwrite >/dev/null 2>&1 & K=$!; sleep 5
busctl --user call org.tilehome.Shell /NotificationWatcher org.kde.NotificationWatcher Notify ususssasa\{sv\}i 7 test 0 "" "A notification" "Its text" 2 open Open 0 5000 >/dev/null; sleep 1.2; s l10
v move:1500,400 wait:.3 move:1905,12 wait:.2 move:1908,10 wait:1.2; s l11; kill $K
for x in shell osd quick super; do printf "$x=%s " $(qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.isScriptLoaded tile-home-$x); done; echo
