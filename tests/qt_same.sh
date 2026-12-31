# The home page of Godot and of Qt in the same states; tests/qt_same.py then measures how far the pictures differ.
v move:1900,1070 wait:.2
go(){ v wait:.6; s $1-1; v key+106 key-106 wait:.4 key+106 key-106 wait:.8; s $1-2; v key+108 key-108 wait:.4 key+106 key-106 wait:.8; s $1-3; v key+103 key-103 wait:.3
	for i in 1 2 3 4 5; do v key+106 key-106 wait:.25; done; v wait:.8; s $1-4; }
go g; kill $G; sleep 3
/usr/bin/python3 $R/qt/try.py > $T/qt.log 2>&1 & Q=$!; sleep 5; v move:1899,1069 wait:.2
go q; grep -avE "AT |FIRST|DO " $T/qt.log | head -8; kill $Q
