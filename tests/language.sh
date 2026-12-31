# Settings, Tile Home, Language: Tile Home starts again in the other language and the open app stays.
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
kwrite >/dev/null 2>&1 & W=$!; sleep 4
v key+125 key+23 key-23 key-125 wait:1.5 key+108 key-108 key+108 key-108 key+108 key-108 key+108 key-108 key+108 key-108 key+108 key-108 key+108 key-108 wait:1 key+106 key-106 wait:.5
for i in 1 2 3 4; do v key+108 key-108 wait:.35; done; s g1
v key+28 key-28 wait:1.2; s g2; v key+108 key-108 key+108 key-108 wait:.4 key+28 key-28 wait:11; s g3
is "saved" "$(grep -o '"lang": *"[a-z]*"' $H/.config/tile-home/config.json | tr -d ' ')" '"lang":"en"'
kill -0 $W && echo "ok   the app is still open"
v key+125 key+18 key-18 key-125 wait:2.5; s g4
