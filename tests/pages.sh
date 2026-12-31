# A picture of every page and the main menus:  LC_ALL=en_US.UTF-8 bash tests/sandbox.sh tests/pages.sh
sup(){ v key+125 key+$1 key-$1 key-125 wait:${2:-1.5}; }
s 01home; v key+125 key-125 wait:1.5; s 02apps
sup 18 2.5; s 03files; v move:534,360 wait:.2 rclick wait:.8; s 04menu; v key+1 key-1 wait:.5
sup 25 3; s 05gallery; v key+31 key-31 wait:1; s 06search; v key+1 key-1 wait:.5
sup 47 2; s 07clips; sup 23 2; s 08set0
for i in 1 2 3 4 5 6 7 8; do v key+108 key-108 wait:2; s 08set$i; done
sup 31 1.5; s 09quick; v key+1 key-1 wait:.5; sup 33 1; v key+48 key-48 key+30 key-30 wait:1; s 10find; v key+1 key-1 wait:.5
kwrite >/dev/null 2>&1 & sleep 5; s 11app; kcalc >/dev/null 2>&1 & sleep 4; sup 17 1.5; s 12pick; v key+28 key-28 wait:3; s 13two
sup 15 2; s 14tasks; v key+56 key+15 key-15 wait:.7 shot:$T/15alttab.png key-56 wait:1
