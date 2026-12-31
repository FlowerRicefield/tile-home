# The search bar over home and over apps: apps, files, folders, the web, Hermes.
pg(){ grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1 | cut -c6-; }
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
k(){ a=; for c in "$@"; do a="$a key+$c key-$c"; done; v $a wait:.45; }
f(){ v key+125 key+33 key-33 key-125 wait:.6; }
top(){ grep -a '"ev":"stage"' $T/app.log | tail -1 | grep -oE '"title":"[^"]*"' | cut -d'"' -f4; }
f; s f0; k 37 17 19 23 20 18; s f1; k 28; sleep 4; is "app from home" "$(pg) $(top | grep -oi kwrite)" "stage KWrite"
f; k 46 30 38 46; s f2; k 1; sleep .4; s f3; is "esc leaves the app in front" "$(pg)" stage
k 30 48 46; s f4                                        # typing goes to the app again
f; k 25 38 30 49; k 28; sleep 4; is "a file" "$(pg) $(top | grep -o plan-kwrite)" "stage plan-kwrite"
f; k 25 38 30 49; v key+42 key+28 key-28 key-42 wait:2.5; is "its folder" "$(pg)" files; s f5
f; k 48 21 22 23 34; k 28; sleep 1; is "the web, over files" "$(tail -1 $T/opened)" "web https://www.google.com/search?q=byuig"
v key+1 key-1 wait:16                                    # that browser has no window
f; k 35 18 38 38 24; v key+29 key+28 key-28 key-29 wait:2.5; is "a question" "$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["text"])' $T/config/Hermes/plugin-files/data/tile-home-ask/ask.json) $(pg)" "hello stage"
stat -c '%a %n' $T/config/Hermes/plugin-files/data/tile-home-ask/* | sed "s|$T||"
sleep 14; printf 'import QtQuick\nimport QtQuick.Window\nWindow{visible:true;visibility:Window.FullScreen;color:"darkgreen";title:"Film"}' > $T/film.qml; /usr/lib/qt6/bin/qml $T/film.qml & sleep 4; is "full screen" "$(grep -a '"ev":"stage"' $T/app.log | tail -1 | grep -o '"full":[a-z]*')" '"full":true'; f; k 46 30 38 46; s f7; k 1; sleep .5; s f8
v key+125 key-125 wait:1.5; f; v move:100,900 wait:.1 click wait:.5; s f6
grep -a "find\|qml" $T/cache/tile-home/shell.log ~/.cache/tile-home/shell.log 2>/dev/null | tail -8
