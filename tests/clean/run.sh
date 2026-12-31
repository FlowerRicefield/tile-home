#!/bin/bash
# Install, use and remove Tile Home on a bare Arch Linux, in Docker:  bash tests/clean/run.sh
# Takes the last commit. The pictures end up in the folder it names.
cd "$(dirname "$0")/../.."; OUT=$(mktemp -d "${TMPDIR:-/tmp}/clean.XXXX"); chmod 777 $OUT
git archive HEAD | gzip > $OUT/src.tgz
# KWin needs a graphics device. NVIDIA's libraries have to match the driver outside, so they are lent.
DEV=$(for d in /dev/dri/renderD* /dev/dri/card* /dev/nvidiactl /dev/nvidia0 /dev/nvidia-modeset /dev/nvidia-uvm; do [ -e $d ] && echo --device $d; done)
N=$(pacman -Qq 2>/dev/null | grep -E '^nvidia.*utils$|^egl-(gbm|wayland)' | grep -v lib32)
[ -z "$N" ] || pacman -Qlq $N | grep -E '^/usr/(lib|share)/.*[^/]$' | tar czf $OUT/driver.tgz -T - 2>/dev/null
docker run --rm -e DO=${DO:-tests/pages.sh} -e APPS="$APPS" --cap-add SYS_NICE $DEV -v $OUT:/out archlinux:latest bash -c '
pacman -Syu --noconfirm --needed sudo diffutils >/dev/null 2>&1; useradd -m u; echo "u ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/u
mkdir /home/u/tile-home; tar xzf /out/src.tgz -C /home/u/tile-home; chown -R u: /home/u; cat > /home/u/go.sh <<"E"
cd ~/tile-home; export LANG=C.UTF-8 PATH=$PATH:$HOME/.local/bin
echo "== first try"; ./install.sh; L=$(./install.sh | grep -o "sudo pacman.*")
echo "== packages"; $L --noconfirm > /out/pacman.log 2>&1 || tail -5 /out/pacman.log
echo "== again"; before=$(cd; find . -path ./tile-home -prune -o -type f -print | sort); ./install.sh > /out/install.log 2>&1 || echo "install failed"; tail -8 /out/install.log
echo "== use"; [ ! -f /out/driver.tgz ] || SUDO_ASKPASS="$__hermes_sudo_dir/a" sudo "${__hermes_sudo_o[@]}" tar xzf /out/driver.tgz -C / --skip-old-files; SUDO_ASKPASS="$__hermes_sudo_dir/a" sudo "${__hermes_sudo_o[@]}" chmod a+rw /dev/dri/* /dev/nvidia* 2>/dev/null; sudo pacman -S --noconfirm --needed kwrite kcalc $APPS mesa ttf-dejavu >> /out/pacman.log 2>&1; export TMPDIR=/out GODOT=$(command -v godot); LIMIT=240 bash tests/sandbox.sh $DO
echo "== remove"; ./uninstall.sh --all; after=$(cd; find . -path ./tile-home -prune -o -type f -print | sort); echo "left in the home folder:"; diff <(echo "$before") <(echo "$after") | grep "^>"
E
sudo -E -u u HOME=/home/u bash /home/u/go.sh; chmod -R a+rwX /out' 2>&1
echo "pictures: $OUT"
