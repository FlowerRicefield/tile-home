# The top bar hears of changes by itself, and nothing is started over and over to ask.
last(){ grep -aoE '"volume":[0-9.]+' $T/app.log | tail -1 | cut -d: -f2 | cut -d. -f1; }
is "volume at the start" "$(last)" 40
echo "Volume: 0.70 [MUTED]" > $T/volume; echo "Event 'change' on sink #1" >&8; sleep 1; is "heard of the change" "$(last)" 70; s v1
n=$(grep -ac '"ev":"status"' $T/app.log); for i in $(seq 30); do echo "Event 'change' on sink #1" >&8; done; sleep 1; is "nothing new, nothing said" "$(grep -ac '"ev":"status"' $T/app.log)" $n
kwrite >/dev/null 2>&1 & K=$!; sleep 4; is "a new window is known" "$(grep -a '"ev":"status"' $T/app.log | tail -1 | grep -c kwrite)" 1
v key+125 key-125 wait:1.5; seen=0; for i in $(seq 120); do pgrep -f "th.py status" -a | grep -q "$R" && seen=$((seen + 1)); sleep .1; done; is "no helper is started again and again" $seen 0
kill $K; sleep 2; v key+125 key+15 key-15 key-125 wait:1.5; s v2; is "the closed one is gone" "$(grep -a '"ev":"status"' $T/app.log | grep -a windows | tail -1 | grep -c kwrite)" 0
grep status: $TILE_HOME_CACHE/shell.log
