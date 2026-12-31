# A click beside a menu closes it.
ov(){ grep -ac '^OVERLAY' $T/app.log; }
v key+125 key+18 key-18 key-125 wait:2.5 move:534,360 wait:.2 rclick wait:.7; s o1; v move:100,900 click wait:.6; s o2
v move:534,360 wait:.2 rclick wait:.7 move:960,540 wait:.1; s o3; v move:100,300 rclick wait:.6; s o4
