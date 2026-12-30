# Clipboard page: list, template form, back to the app and paste (the key itself only goes to the fake pad's log).
sup(){ v key+125 ${1:+key+$1 key-$1} key-125 wait:${2:-1.2}; }
pg(){ echo "$1: $(grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1)"; }
s c0; kwrite $H/memo.txt >/dev/null 2>&1 & sleep 5
v move:900,500 click wait:.3 key+35 key-35 key+18 key-18 key+38 key-38 key+38 key-38 key+24 key-24 key+29 key+30 key-30 key+46 key-46 key-29 wait:.8
/usr/bin/python3 backend/clip.py $T/p.png >/dev/null & sleep 2
sup 47 2.5; pg "super+v in app"; s c1; sup 47 2; pg "super+v again"
: > $T/pad.log; sup 47 2.5; v key+106 key-106 wait:.3 key+28 key-28 wait:3; pg "chosen"; grep -a out $T/pad.log | tail -4; $C list | /usr/bin/python3 -c 'import json,sys; print([c["name"] for c in json.load(sys.stdin)["clips"]])'
sup "" 1.5; s c2; sup 47 2; pg "from home"; v key+16 key-16 wait:.8; s c3; v key+45 key-45 wait:.8; s c4
v key+1 key-1 wait:.5 move:1560,178 wait:.2 click wait:.8; s c5
v key+30 key-30 key+48 key-48 key+15 key-15 key+15 key-15 wait:.1 key+46 key-46 key+28 key-28 key+32 key-32 wait:.2; s c6
v move:1215,872 wait:.2 click wait:1.8; s c7; pg end; pgrep -fc "clips.py daemon"
