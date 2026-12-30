# The way from a chosen suggestion to the key press: clips.py -> shell.py -> virtual keyboard (here the fake pad's log).
sleep 2; : > $T/pad.log
for a in 0 1; do /usr/bin/python3 -c "import sys; sys.path.insert(0,'backend'); import clips; print(clips.tell('paste $a'))"; sleep .6; done
grep -a out $T/pad.log
