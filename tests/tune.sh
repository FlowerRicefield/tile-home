# Settings changed from outside, as an assistant does it: tile-home settings
t(){ TILE_HOME_DIR=$R/backend sh $R/bin/tile-home settings "$@"; }
now(){ t | /usr/bin/python3 -c 'import json,sys; print(next((s["now"] for s in json.load(sys.stdin)["settings"] if s["name"]==sys.argv[1]), "-"))' $1; }
cfg(){ /usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2]))' $H/.config/tile-home/config.json $1; }
t > $T/list.json; cat $T/list.json | tr -d '\n' | cut -c1-900; echo
is "starts as it is" "$(now dark) $(now text-size) $(now volume) $(now brightness)" "off 100 40 50"
t set dark=on accent=none >/dev/null; sleep .8; s t1; is "two at once, saved" "$(now dark) $(cfg accent)" "on none"
v move:1540,335 wait:.3; s t2
t undo >/dev/null; sleep .6; is "undo takes both back" "$(now dark) $(cfg accent)" "off blue"
t set volume=30 >/dev/null; t set brightness=70 >/dev/null; is "volume, brightness" "$(now volume) $(now brightness)" "30 70"
t undo >/dev/null; t undo >/dev/null; is "one after another back" "$(now volume) $(now brightness)" "40 50"
t set text-size=125 >/dev/null; sleep 2; s t3; is "text size" "$(now text-size)" 125; t undo >/dev/null; sleep 1.5; is "and back" "$(now text-size)" 100
for x in power=off wifi=off resolution=1 volume=500 volume=-5 theme=../x "dark=on;reboot" pins=x superkey=off night=25:00-06:00; do t set "$x" >/dev/null && echo "FAIL took $x"; done
is "nothing of that arrived" "$(now volume) $(now dark) $(cfg superkey) $(cfg night)" "40 off True "
t set night=00:00-23:59 >/dev/null; is "night, and it is night" "$(now night) $(now dark)" "00:00-23:59 on"
t undo >/dev/null; is "night undone, light again" "$(now night) $(now dark)" "off off"
H0=$(date -d '+2 hours' +%H:00); H1=$(date -d '+3 hours' +%H:00); t set night=$H0-$H1 >/dev/null; is "night, but not now" "$(now dark)" off; t set dark=on >/dev/null; sleep 6; is "by hand in between: left alone" "$(now dark)" on; t undo >/dev/null; t undo >/dev/null
# With an app in front, by its button.
kwrite >/dev/null 2>&1 & K=$!; sleep 5; t set dark=on >/dev/null; sleep 1; s t4
v move:1528,260 wait:.3 click wait:1.2; s t5; is "the button on the card" "$(now dark)" off
t set text-size=150 >/dev/null; sleep 2.5; s t6; t undo >/dev/null; sleep 1.5; s t7; is "nothing left to undo" "$(t undo >/dev/null || echo no)" no
kill $K
