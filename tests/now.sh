# The first tile of the home page: the app used last, as long as it is open.
sup(){ v key+125 ${1:+key+$1 key-$1} key-125 wait:${2:-1.2}; }
alt(){ v key+56 key+$1 key-$1 wait:.2 key-56 wait:${2:-1.5}; }
now(){ grep -a '^NOW' $T/app.log | tail -1 | cut -c5-; }
pg(){ grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1 | cut -c6-; }
s n0; is "nothing open, nothing there" "$(now)" ""
kwrite $T/a.txt >/dev/null 2>&1 & sleep 5
v key+125 key-125 wait:.08 shot:$T/n1.png; v wait:1; s n2; is "not on the home page, but here" "$(now)" KWrite
sup "" 1.5; is "Super goes back to it" "$(pg)" stage
kcalc >/dev/null 2>&1 & sleep 4; sup; s n3; is "the last one used" "$(now)" KCalc
v key+106 key-106 wait:.3 key+106 key-106 wait:.3 key+108 key-108 wait:.4; sup "" 1.5; is "Super, whatever is selected" "$(pg)" stage; sup
v move:260,480 wait:.3 click wait:1.5; is "a click opens it" "$(pg)" stage
sup 17 1.5; alt 15; s n4; sup "" 1.5; s n5; sup "" 1.5
alt 16 2; alt 16 2; is "both closed: gone again" "$(now) $(pg)" " home"; s n6
is "and not counted any more" "$(grep -a "^OPEN" $T/app.log | tail -1)" "OPEN 0"
