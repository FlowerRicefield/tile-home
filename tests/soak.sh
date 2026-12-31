# Hours of use, with the memory of each part noted:  MINUTES=180 LIMIT=11400 bash tests/sandbox.sh tests/soak.sh
L=$TILE_HOME_CACHE/shell.log
sup(){ v key+125 ${1:+key+$1 key-$1} key-125 wait:${2:-1}; }
mem(){ awk '/^Pss:/{print int($2/1024)}' /proc/$1/smaps_rollup 2>/dev/null; }
note(){ S=$(grep -o 'pid [0-9]*' $L | tail -1 | cut -c5-); U=$(pgrep -f "^$T/app/tile-home.bin")
	echo "$(( ($(date +%s) - B) / 60 )) min  rounds $n  window $(mem $U)  shell $(mem $S)  clips $(mem $(pgrep -P $S -f clips.py))  search $(mem $(pgrep -P $S -f find.qml))  kwin $(mem $(pgrep -f -n 'kwin_wayland --virtual.*sandbox.sh'))  fds $(ls /proc/$U/fd | wc -l)/$(ls /proc/$S/fd | wc -l)  threads $(ls /proc/$U/task | wc -l)/$(ls /proc/$S/task | wc -l)"; }
B=$(date +%s); n=0; note; next=$((B + 300))
while [ $(( ($(date +%s) - B) / 60 )) -lt ${MINUTES:-180} ]; do
	n=$((n + 1))
	kwrite >/dev/null 2>&1 & A=$!; sleep 3; kcalc >/dev/null 2>&1 & C=$!; sleep 3
	sup 17 1.2; v move:1100,200 click wait:1.5; sup 57; sup 57; sup; sup; sup 33 .6; v key+46 key-46 key+30 key-30 wait:.6 key+1 key-1 wait:.4
	sup 18 1.5; v key+16 key-16 wait:1 key+18 key-18 wait:1 key+106 key-106 key+108 key-108 wait:.4; sup 25 1.5; sup 47 1.2; sup 31 1; v key+1 key-1 wait:.4; sup 23 1; v key+108 key-108 key+108 key-108 wait:.6
	busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications Notify susssasa\{sv\}i test 0 "" "Round $n" body 0 0 2000 >/dev/null 2>&1
	v key+56 key+15 key-15 wait:.4 key-56 wait:.8; sup "" 1; kill $A $C 2>/dev/null; wait $A $C 2>/dev/null; sleep 1
	[ $(date +%s) -lt $next ] || { note; next=$((next + 300)); }
	[ -n "$(pgrep -f "^$T/app/tile-home.bin")" ] || { echo "THE WINDOW IS GONE in round $n"; break; }
done
note; v wait:1; s end
echo "crashes: $(cat $TILE_HOME_CACHE/crashes.log 2>/dev/null | wc -l)  shell starts: $(grep -c started $L)"; grep -vE "started" $L | sort | uniq -c | sort -rn | head -12
grep -aE "ERROR" $T/app.log | sort | uniq -c | sort -rn | head -8
