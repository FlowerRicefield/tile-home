#!/bin/bash
# What works in a session of KWin, KDE's helpers and Tile Home, WITHOUT plasmashell:  bash tests/clean/session.sh
# On a bare Arch Linux in Docker, so nothing here reaches the real screen, power or settings. Takes the last commit.
cd "$(dirname "$0")/../.."; OUT=$(mktemp -d "${TMPDIR:-/tmp}/session.XXXX"); chmod 777 $OUT
git archive HEAD | gzip > $OUT/src.tgz
DEV=$(for d in /dev/dri/renderD* /dev/dri/card* /dev/nvidiactl /dev/nvidia0 /dev/nvidia-modeset /dev/nvidia-uvm; do [ -e $d ] && echo --device $d; done)
N=$(pacman -Qq 2>/dev/null | grep -E '^nvidia.*utils$|^egl-(gbm|wayland)' | grep -v lib32)
[ -z "$N" ] || pacman -Qlq $N | grep -E '^/usr/(lib|share)/.*[^/]$' | tar czf $OUT/driver.tgz -T - 2>/dev/null

cat > $OUT/session.sh <<'E'
# Runs inside KWin, as the session. Usage: session.sh SHELL   (none | plasma)
exec > /out/$1.txt 2>&1
cd ~/tile-home; S=$1; T=/out
v(){ /usr/bin/python3 tests/vinput.py "$@"; }
own(){ busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus NameHasOwner s $1 2>/dev/null | grep -q true && echo yes || echo no; }
mem(){ for p in $(pgrep -u u -x "$1"); do awk '/^Pss:/{s+=$2} END{printf "%d ", s/1024}' /proc/$p/smaps_rollup 2>/dev/null; done; }
echo "### $S"
dbus-update-activation-environment --all 2>/dev/null
kactivitymanagerd_=$(ls /usr/lib/kactivitymanagerd) && $kactivitymanagerd_ > $T/$S-kamd.log 2>&1 &
ksmserver > $T/$S-ksmserver.log 2>&1 &
kded6 > $T/$S-kded.log 2>&1 &
/usr/lib/org_kde_powerdevil > $T/$S-powerdevil.log 2>&1 &
/usr/lib/polkit-kde-authentication-agent-1 > $T/$S-polkit.log 2>&1 &
[ $S = plasma ] && { plasmashell --no-respawn > $T/$S-plasmashell.log 2>&1 & }
sleep 6
t0=$(date +%s%N); TILE_HOME_LOG=1 ~/.local/bin/tile-home > $T/$S-app.log 2>&1 &
for i in $(seq 200); do grep -qa "PAGE\|\"ev\"" $T/$S-app.log 2>/dev/null && break; sleep .05; done; echo "tile home up after $(( ($(date +%s%N) - t0) / 1000000 )) ms"
sleep 10; v shot:$T/$S-home.png
echo "--- services (is somebody there?)"
for n in org.kde.KWin org.kde.kglobalaccel org.kde.ksmserver org.kde.kded6 org.freedesktop.Notifications org.kde.StatusNotifierWatcher org.kde.plasmashell org.freedesktop.ScreenSaver org.kde.ScreenBrightness org.freedesktop.PowerManagement org.kde.polkit-kde-authentication-agent-1; do echo "$n $(own $n)"; done
echo "--- Super opens and leaves pages"
v key+125 key+18 key-18 key-125 wait:2.5; grep -aoE 'PAGE [a-z]+' $T/$S-app.log | tail -1
echo "--- an app in the frame"
kwrite > /dev/null 2>&1 & sleep 6; v shot:$T/$S-app.png; grep -aoE 'PAGE [a-z]+' $T/$S-app.log | tail -1
echo "--- a notification"
for i in $(seq 40); do [ $(own org.freedesktop.Notifications) = yes ] && break; sleep 1; done; echo "taken by: $(busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications GetServerInformation)"
timeout 8 busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications Notify 'susssasa{sv}i' test 0 "" "Hello" "from an app" 0 0 5000; echo "answer: $?"; sleep 1.5; v shot:$T/$S-note.png
echo "--- volume key"
vol(){ wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>&1 | head -1; }; echo "before: $(vol)"; v key+114 key-114 wait:1 shot:$T/$S-volume.png; echo "after volume down: $(vol)"
echo "--- file dialog through the portal"
timeout 10 busctl --user call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.FileChooser OpenFile 'ssa{sv}' "" "Open" 0; echo "answer: $?"; sleep 4; v shot:$T/$S-portal.png key+1 key-1 wait:1
echo "--- lock and unlock"
loginctl lock-session 2>&1 | head -1
busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver Lock & sleep 5
echo "locked: $(busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive)"; v shot:$T/$S-lock.png 2>&1 | tail -1
v key+22 key-22 wait:.3 key+28 key-28 wait:4
echo "locked after the password: $(busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive)"; v shot:$T/$S-after.png
echo "--- Tile Home killed: does the app live on?"
pkill -KILL -x tile-home.bin; sleep 9; echo "kwrite: $(pgrep -xc kwrite)  tile home back: $(pgrep -f 'tile-home/tile-home.bin' | wc -l)"
echo "--- memory, MB (PSS)"
for p in kwin_wayland plasmashell tile-home.bin kded6 ksmserver krunner; do echo "$p $(mem $p)"; done
echo "powerdevil $(mem org_kde_powerde) polkit $(mem polkit-kde-auth)"; echo "whole session: $(for p in $(pgrep -u u); do awk '/^Pss:/{print $2}' /proc/$p/smaps_rollup 2>/dev/null; done | awk '{s+=$1} END{print int(s/1024)}')"
echo "--- logout"
timeout 8 busctl --user call org.kde.Shutdown /Shutdown org.kde.Shutdown logout; echo "answer: $?"; sleep 8; echo "kwrite after logout: $(pgrep -xc kwrite)"
E

docker run --rm --cap-add SYS_NICE $DEV -v $OUT:/out archlinux:latest bash -c '
pacman -Syu --noconfirm --needed sudo diffutils > /out/pacman.log 2>&1; chmod 666 /out/pacman.log; useradd -m u; echo "u:u" | chpasswd; echo "u ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/u
mkdir /home/u/tile-home; tar xzf /out/src.tgz -C /home/u/tile-home; chown -R u: /home/u
cat > /home/u/go.sh <<"E"
cd ~/tile-home; export LANG=C.UTF-8 PATH=$PATH:$HOME/.local/bin
L=$(./install.sh | grep -o "sudo pacman.*"); $L --noconfirm >> /out/pacman.log 2>&1
sudo pacman -S --noconfirm --needed kwrite mesa ttf-dejavu plasma-workspace kscreenlocker powerdevil polkit-kde-agent xdg-desktop-portal-kde plasma-pa pipewire-pulse >> /out/pacman.log 2>&1 || tail -3 /out/pacman.log
./install.sh > /out/install.log 2>&1 || echo "install failed"
[ ! -f /out/driver.tgz ] || sudo tar xzf /out/driver.tgz -C / --skip-old-files; sudo chmod a+rw /dev/dri/* /dev/nvidia* 2>/dev/null
sudo mkdir -p /run/dbus; sudo dbus-daemon --system --fork; (sudo /usr/lib/polkit-1/polkitd --no-debug >/dev/null 2>&1 &)
for s in none plasma; do
	export XDG_RUNTIME_DIR=/tmp/run-$s; mkdir -m 700 $XDG_RUNTIME_DIR
	export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true KDE_SESSION_VERSION=6 KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1
	(pipewire & wireplumber & pipewire-pulse &) >/dev/null 2>&1
	timeout 170 dbus-run-session -- kwin_wayland --virtual --width 1920 --height 1080 --socket wayland-t --exit-with-session "bash /out/session.sh $s" > /out/$s-kwin.log 2>&1
	echo "session $s ended with $?"; pkill -u u -x "pipewire|wireplumber|pipewire-pulse"; sleep 2
done
E
sudo -E -u u HOME=/home/u bash /home/u/go.sh; pacman -Q kwin plasma-workspace | paste -sd" "; chmod -R a+rwX /out' 2>&1
cat $OUT/none.txt $OUT/plasma.txt
echo "logs: $OUT"
