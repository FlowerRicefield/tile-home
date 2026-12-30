# Super, Super+Tab and the pad's home button in cursor mode.
sup(){ v key+125 ${1:+key+$1 key-$1} key-125 wait:${2:-1.2}; }
pg(){ echo "$1: page $(/usr/bin/python3 - <<E
E
grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1)"; }
pg start; sup; pg "super at home"; sup; pg "super again"; sup 18; pg "super+e"; sup; pg "super from files"
sup 15; pg "super+tab at home"; sup 15; pg "super+tab again"
kwrite >/dev/null 2>&1 & sleep 4; pg "app open"; sup 15 1.5; pg "super+tab in app"; s k1; sup 15 2; pg "back in app"; sup "" 1.5; pg "super in app"
press(){ echo "k $1 1" >&9; sleep .1; echo "k $1 0" >&9; sleep 1.2; }
press 317; press 316; pg "pad home at home (cursor)"; press 317; press 316; pg "pad home again"
qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.shortcutNames | grep -c TileHomeTasks
grep -E "^Walk Through Windows(=| \(R)|TileHomeTasks" $T/config/kglobalshortcutsrc
v key+56 key+15 key-15 wait:.6; s k2; v key-56 wait:1
