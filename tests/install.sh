# An app is installed and removed while Tile Home runs, on the home page, in the app list and with a menu open.
v key+125 key-125 wait:1.5 key+106 key-106 key+106 key-106 wait:.4; s i1
app aaa-new 0000新しいアプリ kwrite; sleep 9; s i2
v key+103 key-103 key+105 key-105 key+105 key-105 wait:.3; s i2b; v key+108 key-108 wait:.3 key+28 key-28 wait:2; s i3; v key+125 key-125 wait:2 key+125 key-125 wait:1.5
rm $X/applications/aaa-new.desktop; sleep 9; s i4
# A menu is open while something is installed: the list waits, then follows.
v key+45 key-45 wait:.6; app bbb-new 0000別のアプリ kwrite; sleep 9; s i5; v key+1 key-1 wait:2; s i6
rm -r "$X"
