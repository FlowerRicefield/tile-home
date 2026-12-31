# The film in the README:  DO=tests/clean/video.sh APPS="..." bash tests/clean/run.sh
# Everything it needs is started once before, so that nothing on film waits for a disk.
k(){ v key+$1 key-$1 wait:${2:-.45}; }
sup(){ v key+125 key+$1 key-$1 key-125 wait:${2:-1.5}; }
say(){ echo "$(date +%s.%N) $*" >> $T/marks; }
kate "$H/Downloads/Plan for the week.md" >/dev/null 2>&1 & sleep 6; pkill -x kate; sleep 1; dolphin >/dev/null 2>&1 & sleep 5; pkill -x dolphin; sleep 2
sup 18 6; k 1 1; v key+125 key-125 wait:1.5
v key+125 key-125 wait:1.5; k 1 1; k 102 1; for i in 1 2 3 4 5 6; do k 105 .15; done; sleep 1
say start; SHOT_CURSOR= /usr/bin/python3 tests/film.py $T/film.mkv > $T/film.txt 2>&1 & sleep 1.5
say tiles;  for i in 1 2 3; do k 106 .32; done; for i in 1 2; do k 105 .32; done; sleep .5
say open;   k 28 4
say home;   v key+125 key-125 wait:1.8
say again;  v key+125 key-125 wait:1.8
say search; sup 33 .8; for c in 32 24 38; do k $c .22; done; sleep .9; k 28 3.2
say split;  sup 17 1.6; k 28 3
say files;  sup 18 2.2; for i in 1 2 3; do k 106 .3; done; k 108 .4; sleep .6
say tasks;  sup 15 1.8; k 1 .8
say end;    v key+125 key-125 wait:1.6; say stop
touch $T/film.mkv.stop; wait $! 2>/dev/null; sleep 4; cat $T/film.txt
