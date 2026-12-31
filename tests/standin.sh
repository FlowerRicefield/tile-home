# Notifications and the volume display without plasmashell, and handing them back when it appears.
N=org.freedesktop.Notifications; P=/org/freedesktop/Notifications
busctl --user --json=short --match "type='signal',interface='$N'" monitor > $T/signals 2>/dev/null & M=$!
# APP TITLE ACTIONS... -- HINTS (a python dict) TIMEOUT REPLACES
send(){ /usr/bin/python3 - "$@" <<'E'
import sys, dbus
title, actions, hints, timeout, replaces = sys.argv[1], eval(sys.argv[2]), eval(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
n = dbus.Interface(dbus.SessionBus().get_object("org.freedesktop.Notifications", "/org/freedesktop/Notifications"), "org.freedesktop.Notifications")
print(int(n.Notify("test", dbus.UInt32(replaces), "", title, "<b>body</b> &amp; more", dbus.Array(actions, "s"), dbus.Dictionary(hints, "sv"), timeout)))
E
}
sig(){ grep -a "\"member\":\"$1\"" $T/signals | grep -c "\"data\":\[$2"; }
osd(){ busctl --user call org.kde.plasmashell /org/kde/osdService org.kde.osdService "$@" >/dev/null 2>&1; sleep .8; }
sleep 1; is "the service is here" "$(busctl --user call $N $P $N GetServerInformation | cut -d'"' -f2)" "Tile Home"
a=$(send Hello '["default","", "yes","Yes"]' '{}' -1 0); sleep 1; s t1; is "a number for it" "$([ "$a" -gt 0 ] && echo yes)" yes
b=$(send Again '["default","", "yes","Yes"]' '{}' -1 $a); is "replaced, same number" "$b" "$a"; sleep 1
v move:1504,292 wait:.3; s t2; v click wait:1; is "its button reaches the app, then it is closed" "$(sig ActionInvoked "$a,\"yes\"") $(sig NotificationClosed "$a,2")" "1 1"
c=$(send Third '[]' '{}' -1 0); sleep .5; busctl --user call $N $P $N CloseNotification u $c >/dev/null; sleep .5; is "closed by the app" "$(sig NotificationClosed "$c,3")" 1
d=$(send Short '[]' '{}' 1000 0); e=$(send Passing '[]' '{"transient": True}' -1 0); sleep 9.5; is "over by themselves" "$(sig NotificationClosed "$d,1") $(sig NotificationClosed "$e,1")" "1 1"
osd volumeChanged ii 35 100; s t3; osd volumeChanged ii 0 100; s t4; osd screenBrightnessChanged 'issi(iiii)' 60 Monitor Name 0 0 0 1920 1080; s t5; osd touchpadEnabledChanged b false; s t6
for i in $(seq 25); do send "No $i" '[]' '{}' -1 0; done > $T/many; sleep 2; is "only the last 20 are kept" "$(sig NotificationClosed "$(head -1 $T/many),1")" 1
# Plasma's shell comes: it must get its name and the notifications, and lose nothing when it goes.
/usr/bin/python3 - <<'E' > $T/plasma 2>&1 &
import time, dbus
b = dbus.SessionBus()
print("own name", b.request_name("org.kde.plasmashell", dbus.bus.NAME_FLAG_DO_NOT_QUEUE), flush=True)
time.sleep(1)
print("notifications", b.request_name("org.freedesktop.Notifications", dbus.bus.NAME_FLAG_DO_NOT_QUEUE), flush=True)
time.sleep(5)
E
sleep 4; is "plasmashell gets both names" "$(paste -sd' ' $T/plasma)" "own name 1 notifications 1"; is "nobody listens meanwhile" "$(for p in $(pgrep -f "interface='org.kde.osdService'"); do tr '\0' '\n' < /proc/$p/environ 2>/dev/null | grep -x "XDG_RUNTIME_DIR=$T/run"; done | wc -l)" ${OTHERS:-0}
sleep 6; is "and here again after it" "$(busctl --user call $N $P $N GetServerInformation | cut -d'"' -f2)" "Tile Home"
kill $M; grep -aE "standin|Traceback" -A6 $TILE_HOME_CACHE/shell.log
