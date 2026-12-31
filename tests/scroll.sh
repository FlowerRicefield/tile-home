# Films the row of tiles and a list while they scroll. Then, outside:  python3 tests/scroll.py SANDBOX
film(){ N=$1; /usr/bin/python3 $R/tests/film.py $T/$N.mkv & P=$!; sleep 1.2; shift; v "$@"; touch $T/$N.mkv.stop; wait $P; }
K=""; for i in 1 2 3 4 5 6 7 8; do K="$K key+106 key-106 wait:.35"; done; for i in 1 2 3 4 5 6 7 8; do K="$K key+105 key-105 wait:.35"; done
film row $K wait:.5
v key+125 key+18 key-18 key-125 wait:3
film list key+108 key-108 wait:.4 key+108 key-108 wait:.4 key+108 key-108 wait:.4 key+103 key-103 wait:.4 key+103 key-103 wait:.4 key+103 key-103 wait:.6
