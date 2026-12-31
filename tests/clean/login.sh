#!/bin/bash
# The session "Tile Home" from login to logout, on a bare Arch Linux with its own systemd, in Docker:  bash tests/clean/login.sh
# Takes the last commit. Nothing here reaches the real login screen or session.
cd "$(dirname "$0")/../.."; OUT=$(mktemp -d "${TMPDIR:-/tmp}/login.XXXX"); chmod 777 $OUT
git archive HEAD | gzip > $OUT/src.tgz
DEV=$(for d in /dev/dri/renderD* /dev/nvidiactl /dev/nvidia0 /dev/nvidia-modeset /dev/nvidia-uvm; do [ -e $d ] && echo --device $d; done)
N=$(pacman -Qq 2>/dev/null | grep -E '^nvidia.*utils$|^egl-(gbm|wayland)' | grep -v lib32)
[ -z "$N" ] || pacman -Qlq $N | grep -E '^/usr/(lib|share)/.*[^/]$' | tar czf $OUT/driver.tgz -T - 2>/dev/null

cat > $OUT/setup.sh <<'E'
pacman -Syu --noconfirm --needed sudo diffutils > /out/pacman.log 2>&1; chmod 666 /out/pacman.log
useradd -m u; echo "u:u" | chpasswd; echo "u ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/u
mkdir /home/u/tile-home; tar xzf /out/src.tgz -C /home/u/tile-home; chown -R u: /home/u
cat > /home/u/go.sh <<"I"
cd ~/tile-home; export LANG=C.UTF-8 PATH=$PATH:$HOME/.local/bin
L=$(./install.sh | grep -o "sudo pacman.*"); $L --noconfirm >> /out/pacman.log 2>&1
sudo pacman -S --noconfirm --needed kwrite mesa ttf-dejavu plasma-workspace kscreenlocker powerdevil polkit-kde-agent xdg-desktop-portal-kde xorg-xwayland pipewire-pulse >> /out/pacman.log 2>&1 || tail -3 /out/pacman.log
./install.sh > /out/install.log 2>&1 || { echo "install failed"; tail -5 /out/install.log; }
sudo sh session/register.sh
I
sudo -u u HOME=/home/u bash /home/u/go.sh
[ ! -f /out/driver.tgz ] || tar xzf /out/driver.tgz -C / --skip-old-files; chmod a+rw /dev/dri/* /dev/nvidia* 2>/dev/null
# No screen here: KWin draws into memory.
mkdir -p /etc/systemd/user/plasma-kwin_wayland.service.d
printf '[Service]\nExecStart=\nExecStart=/usr/bin/kwin_wayland_wrapper --xwayland --virtual --width 1920 --height 1080\nEnvironment=KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1\n' > /etc/systemd/user/plasma-kwin_wayland.service.d/virtual.conf
E

cat > $OUT/as_u.sh <<'E'
# Helpers for what runs as the user, beside the session.
export XDG_RUNTIME_DIR=/run/user/$(id -u) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus 
export WAYLAND_DISPLAY=$(systemctl --user show-environment | sed -n 's/^WAYLAND_DISPLAY=//p')
cd ~/tile-home
v(){ /usr/bin/python3 tests/vinput.py "$@"; }
n(){ pgrep -u u -fc "$1"; }
server(){ busctl --user --auto-start=no call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications GetServerInformation 2>/dev/null | cut -d'"' -f2; }
own(){ busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus NameHasOwner s $1 2>/dev/null | grep -q true && echo yes || echo no; }
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
till(){ for i in $(seq $1); do eval "$2" && return; sleep 1; done; }
shells(){ echo "plasmashell $(n '^/usr/bin/plasmashell') tile-home $(n '^/home/u/.local/share/tile-home/tile-home.bin')"; }
E

D=$(docker run -d --cgroupns=private --cap-add SYS_ADMIN --cap-add SYS_NICE --security-opt apparmor=unconfined --security-opt seccomp=unconfined --tmpfs /run --tmpfs /tmp:exec $DEV -v $OUT:/out \
	archlinux:latest bash -c 'mount -o remount,rw /sys/fs/cgroup; rm -f /etc/systemd/system/getty.target.wants/*; exec /usr/lib/systemd/systemd --unit=multi-user.target')
trap 'docker rm -f $D >/dev/null' EXIT
sleep 5; docker exec $D bash /out/setup.sh; docker exec $D systemctl restart dbus-broker systemd-logind polkit 2>/dev/null
# As a login screen does it: a session of its own from PAM, running what the .desktop file says.
login(){ docker exec $D bash -c "E=\$(sed -n 's/^Exec=//p' /usr/share/wayland-sessions/$1.desktop); systemd-run --quiet --collect --unit=login-$2 --uid=u -p PAMName=login -p Environment='XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=KDE XDG_SESSION_DESKTOP=KDE LANG=C.UTF-8' -p WorkingDirectory=/home/u -p StandardOutput=file:/out/login-$2.log -p StandardError=file:/out/login-$2.log \$E"; }
u(){ docker exec -u u -e HOME=/home/u -e LANG=C.UTF-8 $D bash -c ". /out/as_u.sh; $1"; }
gone(){ for i in $(seq 40); do docker exec $D systemctl is-active -q login-$1 || return; sleep 1; done; echo "FAIL session $1 did not end"; }

echo "=== 1. Tile Home"; login tile-home 1; u 'till 60 "[ \$(own org.tilehome.Shell) = yes ]"; sleep 3; is "the splash screen goes with Tile Home there" "$(n ^/usr/bin/ksplashqml)" 0; . /out/as_u.sh; v shot:/out/1-first.png'; sleep 15
u 'is "Tile Home instead of plasmashell" "$(shells)" "plasmashell 0 tile-home 1"
is "it has the notifications" "$(server)" "Tile Home"; is "asks for passwords (polkit)" "$(own org.kde.polkit-kde-authentication-agent-1)" yes; is "no splash screen left" "$(n ^/usr/bin/ksplashqml)" 0
systemctl --user list-units --failed --plain --no-legend | sed "s/^/failed: /"; v shot:/out/1-home.png
kwrite >/dev/null 2>&1 & sleep 6; v shot:/out/1-app.png key+125 key-125 wait:1.5 shot:/out/1-now.png
loginctl list-sessions --no-legend; loginctl lock-session $(loginctl list-sessions --no-legend | awk "\$3==\"u\"{print \$1; exit}"); sleep 4; is "locks" "$(busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive)" "b true"; v shot:/out/1-lock.png key+22 key-22 wait:.3 key+28 key-28 wait:4; is "unlocks" "$(busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive)" "b false"
systemctl --user restart tile-home-shell.service; sleep 12; is "restarted on purpose: no plasmashell" "$(shells)" "plasmashell 0 tile-home 1"'
echo "=== 2. Tile Home keeps falling"
u 'for i in 1 2 3 4; do till 20 "[ \$(n ^/home/u/.local/share/tile-home/tile-home.bin) = 1 ]"; sleep 2; pkill -KILL -u u -f "^/home/u/.local/share/tile-home/tile-home.bin"; done; till 30 "[ \$(n ^/usr/bin/plasmashell) = 1 ]"; sleep 8
is "Plasma takes over" "$(shells)" "plasmashell 1 tile-home 0"; is "with the notifications" "$(server)" Plasma; is "the app is still open" "$(n ^kwrite)" 1; v shot:/out/2-plasma.png; cat ~/.cache/tile-home/crashes.log'
echo "=== 2b. asked for from the settings"; u 'busctl --user call org.kde.Shutdown /Shutdown org.kde.Shutdown logout >/dev/null'; gone 1; sleep 3; login tile-home 1; sleep 28
u 'v key+125 key+23 key-23 key-125 wait:1.6; for i in 1 2 3 4 5 6 7; do v key+108 key-108 wait:.4; done; v key+106 key-106 wait:.6 shot:/out/2b-settings.png; for i in $(seq 9); do v key+108 key-108 wait:.3; done; v shot:/out/2b-last.png key+28 key-28 wait:14 shot:/out/2b-plasma.png; is "Plasma instead" "$(shells)" "plasmashell 1 tile-home 0"'
echo "=== 3. log out"; u 'busctl --user call org.kde.Shutdown /Shutdown org.kde.Shutdown logout >/dev/null'; gone 1; sleep 3
docker exec $D bash -c 'ls /run/user/1000/tile-home-session /run/user/1000/systemd/user/tile-home-shell.service 2>/dev/null | sed "s/^/FAIL left: /"'
echo "=== 4. Plasma"; login plasma 2; sleep 30; u 'is "an ordinary Plasma" "$(shells)" "plasmashell 1 tile-home 0"; v shot:/out/4-plasma.png; busctl --user call org.kde.Shutdown /Shutdown org.kde.Shutdown logout >/dev/null'; gone 2; sleep 3
echo "=== 5. Tile Home, killed without a chance to tidy up, then Plasma"; login tile-home 3; sleep 25; u 'is "Tile Home again" "$(shells)" "plasmashell 0 tile-home 1"'
docker exec $D bash -c 'loginctl enable-linger u; systemctl kill -s KILL login-3; sleep 2; pkill -KILL -u u startplasma; sleep 1; runuser -u u -- env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user stop graphical-session.target plasma-kwin_wayland.service; sleep 5; ls /run/user/1000/tile-home-session'
login plasma 4; sleep 30; u 'is "Plasma has its shell all the same" "$(shells)" "plasmashell 1 tile-home 0"; busctl --user call org.kde.Shutdown /Shutdown org.kde.Shutdown logout >/dev/null'; gone 4; sleep 3
echo "=== 6. Tile Home removed, its session still offered"; u 'mv ~/.local/share/tile-home ~/away'; login tile-home 5; sleep 30; u 'is "an ordinary Plasma" "$(shells)" "plasmashell 1 tile-home 0"'
docker exec $D bash -c 'journalctl --no-pager -b > /out/journal.txt; sh /home/u/tile-home/session/register.sh remove; ls /usr/share/wayland-sessions; chmod -R a+rwX /out'
echo "logs: $OUT"
