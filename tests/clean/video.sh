# The film in the README:  DO=tests/clean/video.sh APPS="..." bash tests/clean/run.sh
# Everything it needs is started once before, so that nothing on film waits for a disk.
k(){ v key+$1 key-$1 wait:${2:-.45}; }
sup(){ v key+125 key+$1 key-$1 key-125 wait:${2:-1.5}; }
say(){ echo "$(date +%s.%N) $*" >> $T/marks; }
kate "$H/Downloads/Plan for the week.md" >/dev/null 2>&1 & sleep 7; gwenview "$H/Pictures/$(ls $H/Pictures | sed -n 3p)" >/dev/null 2>&1 & sleep 7
sup 18 6; k 1 1.5                                   # the thumbnails are made; home, with the last app's tile chosen
k 103 .6; for i in 1 2 3 4 5 6 7 8; do k 105 .25; done; v move:1915,700 wait:1
say start; /usr/bin/python3 tests/film.py $T/film.mkv > $T/film.txt 2>&1 & F=$!; sleep 1.5
say tiles;  for i in 1 2 3; do k 106 .36; done; for i in 1 2; do k 105 .36; done; sleep .6
say open;   k 28 2.2
say home;   v key+125 key-125 wait:1.6
say again;  v key+125 key-125 wait:1.8
say search; sup 33 .8; for c in 34 17 18 49; do k $c .2; done; sleep 1; k 28 2.4
say split;  sup 17 1.6; SHOT_CURSOR=1 v move:1084,192 wait:.5 click wait:2.4
say drag;   v move:960,500 wait:.4 press wait:.1 move:1000,500 move:1040,500 move:1080,500 move:1120,500 move:1160,500 move:1200,500 wait:.3 release wait:1.4
say files;  sup 18 1.8; for i in 1 2 3; do k 106 .32; done; k 108 .8
say tasks;  sup 15 1.8
say end;    v key+125 key-125 wait:2; say stop
touch $T/film.mkv.stop; wait $F; cat $T/film.txt
