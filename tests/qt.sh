# The home page drawn with Qt (qt/try.py): keys, wheel, mouse, opening an app.
kill $G; sleep 3
/usr/bin/python3 $R/qt/try.py > $T/qt.log 2>&1 & Q=$!; sleep 5
at(){ grep -a "AT " $T/qt.log | tail -1 | grep -oE "[01] [0-9]+$"; }
v key+125 key-125 wait:.1; s q1
v key+106 key-106 wait:.4 key+106 key-106 wait:.5; is "right twice" "$(at)" "0 2"; s q2
v key+108 key-108 wait:.5; is "down" "$(at | cut -c1)" 1; s q3; v key+103 key-103 wait:.4; is "and back up" "$(at)" "0 2"
for i in 1 2 3 4 5 6; do v key+106 key-106 wait:.2; done; v wait:.4; is "to the end of the row" "$(at)" "0 7"; s q4
for i in 1 2 3 4 5 6 7 8; do v key+105 key-105 wait:.15; done; is "stops at the start" "$(at)" "0 0"
v move:700,500 wait:.5; is "the mouse picks" "$(at | cut -c1)" 0; s q5
for i in 1 2 3 4 5 6 7; do v key+105 key-105 wait:.1; done; v key+28 key-28 wait:5; is "opens the app" "$(pgrep -f "^(/usr/bin/)?kwrite" | wc -l | sed 's/[1-9][0-9]*/yes/')" yes
grep -avE "AT |FIRST|DO " $T/qt.log | head -8; kill $Q
