# Super (once and twice), Super+Tab and the pad's home button.
sup(){ v key+125 ${1:+key+$1 key-$1} key-125 wait:${2:-1.2}; }
two(){ v key+125 key-125 wait:${1:-.12} key+125 key-125 wait:1.8; }
is(){ g=$(grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1 | cut -c6-); [ "${g:-home}" = "$2" ] && echo "ok   $1" || echo "FAIL $1: $g, not $2"; }
front(){ g=$(/usr/bin/python3 backend/wm.py list 2>/dev/null); }
sup; is "nothing open: all apps" apps; sup; is "home again" home
two; is "twice at home" apps; two; is "twice in all apps" apps; sup; is "once from there" home
sup 18; is "super+e" files; sup; is "super from files" home; sup; is "back to files" files; two; is "twice in files" apps
v key+1 key-1 wait:1; sup 15; is "super+tab at home" tasks; sup 15; is "super+tab again" home
kwrite >/dev/null 2>&1 & sleep 4; is "app open" stage; sup 15 1.5; is "super+tab in app" tasks; sup 15 2; is "back in app" stage
sup "" 1.8; is "super in app" home; sup "" 1.8; is "super at home: the app again" stage
two; is "twice in an app" apps; s k1; sup "" 1.5; is "home" home
for d in .05 .12 .2; do two $d; is "twice at home with an app open ($d)" apps; sleep 1; is "and it stays" apps; sup "" 1.5; done
kcalc >/dev/null 2>&1 & sleep 4; sup "" 1.8; sup "" 1.8; is "two apps" stage; grep -a '"ev":"stage"' $T/app.log | tail -1 | grep -o '"title":"[^"]*"'
sup 18 2; sup "" 1.8; sup "" 1.8; is "files used last" files; sup "" 1.8
press(){ echo "k $1 1" >&9; sleep .08; echo "k $1 0" >&9; sleep ${2:-1.8}; }
press 317; press 316; is "pad home" files; press 317 .02; press 316 .02; press 317 .02; press 316; is "pad home twice" apps
