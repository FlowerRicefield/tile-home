# A file name full of shell characters: thumbnail, properties and a tag must work, nothing may run.
v key+125 key+18 key-18 key-125 wait:2.5 move:505,178 click wait:1.5 move:250,360 wait:.2 rclick wait:.6; s n1
v move:1225,523 wait:.2 click wait:1 key+30 key-30 key+28 key-28 wait:1.5; s n2
/usr/bin/getfattr -d "$H/ビデオ/"* 2>/dev/null | grep -a user; find $T $R -name HACKED | grep . && echo INJECTED || echo "no injection"
