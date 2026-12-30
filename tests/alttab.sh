# The files page in Alt+Tab, like an app.
sup(){ v key+125 ${1:+key+$1 key-$1} key-125 wait:${2:-1.2}; }
tab(){ v key+56 key+15 key-15 wait:.7 ${1:+shot:$T/$1.png} key-56 wait:1.6; }
is(){ g=$(grep -a '^PAGE' $T/app.log | tail -1 | cut -c6-); [ "$g" = "$2" ] && echo "ok   $1" || echo "FAIL $1: $g, not $2"; }
sup 18 2.5; v move:250,360 wait:.2 click wait:1.5; is "files open" files
kwrite $H/a.txt >/dev/null 2>&1 & sleep 5; is "an app in front" stage
tab a1; is "alt+tab goes back to files" files; s a2
tab a3; is "alt+tab goes to the app" stage
v key+56 key+15 key-15 key-56 wait:1.8; is "a quick tap" files; v key+56 key+15 key-15 key-56 wait:1.8; is "and back" stage
v move:1100,1040 wait:.2 click wait:1; is "a click on the bar changes nothing" stage
v key+29 key+24 key-24 key-29 wait:2 key+1 key-1 wait:1.2; is "closing a dialog changes nothing" stage
kcalc >/dev/null 2>&1 & sleep 4; tab a4; is "two apps: the other app first" stage
sup "" 1.5; is "super" home; s a5; tab a6; is "from home" stage
sup 18 2; is "super+e" files; v key+1 key-1 wait:.8 key+1 key-1 wait:1.2; is "left with back" home
tab; tab a7; is "closed files are not offered" stage
