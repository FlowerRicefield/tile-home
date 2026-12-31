# From one version to the other and back, with an app open; and back by itself when the Qt one keeps falling.
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
which_(){ pgrep -af "^$T/app/tile-home.bin" | grep -o 'bin-qt\|main-pack' | paste -sd' '; }
# What the window that is there now says, not the one before it.
use(){ L=$(wc -l < $T/app.log); TILE_HOME_DIR=$T/app sh $R/bin/tile-home use $1; sleep 8; }
pg(){ P=$(tail -n +$((${L:-0} + 1)) $T/app.log | grep -aoE 'PAGE [a-z]+' | tail -1 | cut -c6-); echo ${P:-home}; }
[ "$UI" = qt ] || use qt
kwrite >/dev/null 2>&1 & A=$!; sleep 4; is "starts with Qt" "$(which_) $(pg)" "bin-qt stage"; s w1
use godot; is "now Godot, the app still open" "$(which_) $(pg) $(kill -0 $A && echo open)" "main-pack home open"; s w2
use qt; is "and Qt again" "$(which_) $(pg) $(kill -0 $A && echo open)" "bin-qt home open"; s w3
v key+28 key-28 wait:1.5; is "Enter goes to the app" "$(pg)" stage; v key+125 key-125 wait:1; is "Super back home" "$(pg)" home; v key+125 key-125 wait:1.2; is "and to the app again" "$(pg)" stage
for i in 1 2 3 4; do pkill -9 -f "^$T/app/tile-home.bin"; sleep 7; done
is "it kept falling: Godot" "$(which_) $(kill -0 $A && echo open)" "main-pack open"
