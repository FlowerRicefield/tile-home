#!/bin/sh
# Build and install Tile Home for the current user (no root needed).
set -e
cd "$(dirname "$0")"
if [ "$(id -u)" = 0 ]; then echo "Run this as yourself, not as root."; exit 1; fi

# --- what has to be there. Package names are those of Arch and CachyOS.
need=""; nice=""
have() { command -v "$1" >/dev/null 2>&1; }
want() { need="$need $1"; }
G="${GODOT:-}"
[ -n "$G" ] || G=$(command -v godot || command -v godot4 || true)
[ -n "$G" ] || { [ -x "$HOME/.local/bin/godot" ] && G="$HOME/.local/bin/godot"; } || want godot
have kwin_wayland || want plasma-desktop
have kwriteconfig6 || want kconfig
have qdbus6 || want qt6-tools
[ -x /usr/bin/python3 ] || want python
/usr/bin/python3 -c "import dbus" 2>/dev/null || want python-dbus
/usr/bin/python3 -c "import gi; gi.require_version('GdkPixbuf', '2.0')" 2>/dev/null || want "python-gobject gdk-pixbuf2"
/usr/bin/python3 -c "import cairo" 2>/dev/null || want python-cairo
[ -x /usr/lib/qt6/bin/qml ] || [ -x /usr/lib64/qt6/bin/qml ] || have qml6 || want qt6-declarative
ls -d /usr/lib*/qt6/qml/org/kde/layershell >/dev/null 2>&1 || want layer-shell-qt
ls -d /usr/lib*/qt6/qml/org/kde/plasma/workspace/dbus >/dev/null 2>&1 || want plasma-workspace
have ffmpeg || want ffmpeg
have pactl || want libpulse
have wpctl || want wireplumber
if [ -n "$need" ]; then
	echo "Tile Home needs these first:$need"
	echo "On Arch or CachyOS:  sudo pacman -S --needed$need"
	exit 1
fi
case "$("$G" --version 2>/dev/null)" in
	4.[7-9]*|4.[1-9][0-9]*) ;;
	*) echo "Godot 4.7 or newer is needed; $G says: $("$G" --version 2>/dev/null)"; exit 1 ;;
esac
have fd || have fdfind || nice="$nice fd"
have nmcli || nice="$nice networkmanager"
have bluetoothctl || nice="$nice bluez-utils"
have kdeconnect-cli || nice="$nice kdeconnect"
have spectacle || nice="$nice spectacle"
have pdftoppm || nice="$nice poppler"

D="$HOME/.local/share/tile-home"; rm -f "$D/tray.qml"; A="$HOME/.local/share/applications"
mkdir -p build "$D" "$A" "$HOME/.local/bin"
"$G" --headless --path . --import
"$G" --headless --path . --export-pack Linux build/tile-home.pck
test -s build/tile-home.pck
install -m644 build/tile-home.pck "$D/tile-home.pck.new" && mv "$D/tile-home.pck.new" "$D/tile-home.pck"
ln -sfn "$(readlink -f "$G")" "$D/tile-home.bin"
# The version drawn with Qt, next to it:  tile-home use qt  (and back: tile-home use godot)
rm -f "$A/tile-home-qt.desktop" "$A/tile-home-godot.desktop"
if pkg-config --exists Qt6Quick Qt6OpenGL sdl3 librsvg-2.0 2>/dev/null && command -v g++ >/dev/null && sh qt/build.sh; then
	install -m755 build/qt/tile-home-qt "$D/tile-home.bin-qt.new" && mv "$D/tile-home.bin-qt.new" "$D/tile-home.bin-qt"
	rm -rf "$D/qml" && mkdir -p "$D/qml/shaders" "$D/fonts"
	install -m644 qt/*.qml qt/qmldir "$D/qml/"; install -m644 qt/shaders/*.qsb "$D/qml/shaders/"
	install -m644 fonts/*.ttf "$D/fonts/"; install -m644 icons.gd "$D/"
	for v in qt:Qt godot:Godot; do
		printf '[Desktop Entry]\nType=Application\nName=Tile Home (%s version)\nName[ja]=Tile Home（%s版）\nExec=%s use %s\nIcon=%s\nCategories=Utility;\nStartupNotify=false\n' ${v#*:} ${v#*:} "$HOME/.local/bin/tile-home" ${v%:*} "$D/icon.svg" > "$A/tile-home-${v%:*}.desktop"
	done
	ls /usr/lib*/libassimp.so* >/dev/null 2>&1 || nice="$nice assimp"
else
	rm -f "$D/tile-home.bin-qt"
	echo "the Qt version was not built (it needs gcc, qt6-declarative, qt6-svg, librsvg and sdl3)"
fi
install -m644 backend/th.py backend/wm.py backend/shell.py backend/shell.js backend/keys.js backend/float.qml backend/quick.qml backend/find.py backend/find.qml backend/lang.py backend/health.py backend/status.py backend/fetch.py backend/drives.py backend/tune.py backend/standin.py backend/look.py backend/tray.py backend/files.py backend/previews.py backend/pad.py backend/ring.py backend/clip.py backend/clips.py backend/osk.qml backend/notes.py backend/supers.py backend/super.js backend/osd.qml icon.svg "$D/"
mkdir -p "$D/lang" && install -m644 lang/en.json "$D/lang/"
mkdir -p "$D/look" && install -m644 look/look.json "$D/look/"
install -m755 bin/tile-home "$HOME/.local/bin/tile-home"
install -m644 session/session.sh "$D/session.sh"        # used once register.sh has offered it on the login screen
cat > "$A/tile-home.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Tile Home
Comment=A home screen with big tiles
Comment[ja]=大きなタイルのホーム画面
Exec=$HOME/.local/bin/tile-home
Icon=$D/icon.svg
Categories=Utility;
StartupNotify=false
X-KDE-Shortcuts=Meta+H
EOF
# Apps opened from Tile Home live in its service: restarting it must not close them.
U="$HOME/.config/systemd/user/app-tile\\x2dhome@autostart.service.d"
mkdir -p "$U"
printf '# Stopping Tile Home must not close the apps that were opened from it.\n[Service]\nKillMode=process\n' > "$U/keep-apps.conf"
systemctl --user daemon-reload || true
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
# Suggestions while typing: an add-on for fcitx5, used from its next start. Build again after a big fcitx5 update.
if pkg-config --exists Fcitx5Core 2>/dev/null && command -v g++ >/dev/null; then
	if g++ -std=c++20 -O2 -shared -fPIC fcitx/suggest.cpp -o build/tilehomesuggest.so $(pkg-config --cflags --libs Fcitx5Core); then
		mkdir -p "$HOME/.local/share/fcitx5/addon"
		# Replaced, not overwritten: a running fcitx5 has the old one open.
		install -m755 build/tilehomesuggest.so "$D/tilehomesuggest.so.new" && mv "$D/tilehomesuggest.so.new" "$D/tilehomesuggest.so"
		sed "s|@LIB@|$D/tilehomesuggest|" fcitx/suggest.conf > "$HOME/.local/share/fcitx5/addon/tilehomesuggest.conf"
	else
		echo "suggestions while typing were not built"
	fi
fi
# Questions from the search bar: a plugin for the Hermes desktop app, if that is used here.
if [ -d "$HOME/.hermes/desktop-plugins" ]; then
	mkdir -p "$HOME/.hermes/desktop-plugins/tile-home-ask"
	install -m644 hermes/plugin.js "$HOME/.hermes/desktop-plugins/tile-home-ask/plugin.js"
fi
# And how to change settings when asked to in words (tile-home settings).
if [ -d "$HOME/.hermes/skills" ]; then
	mkdir -p "$HOME/.hermes/skills/tile-home-settings"
	install -m644 hermes/SKILL.md "$HOME/.hermes/skills/tile-home-settings/SKILL.md"
fi
# Alt+Tab look (KWin keeps handling the keys)
# A running KWin keeps using a layout it has loaded, so each version gets its own name.
L="tile_home_$(cat tabbox/metadata.json tabbox/contents/ui/main.qml | md5sum | cut -c1-8)"
T="$HOME/.local/share/kwin/tabbox"; B="$T/$L"
rm -rf "$T"/tile_home* && mkdir -p "$B" && cp -r tabbox/. "$B/"
sed -i "s/\"Id\": \"tile_home\"/\"Id\": \"$L\"/" "$B/metadata.json"
E="$HOME/.local/share/kwin/effects/tile_home_motion"
rm -rf "$E" && mkdir -p "$E" && cp -r effect/. "$E/"
# What was chosen before, for uninstall.sh.
mkdir -p "$HOME/.config/tile-home"
OLD=$(kreadconfig6 --file kwinrc --group TabBox --key LayoutName)
case "$OLD" in tile_home*) ;; *) printf '%s' "$OLD" > "$HOME/.config/tile-home/tabbox-before" ;; esac
kwriteconfig6 --file kwinrc --group TabBox --key LayoutName "$L"
qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure || true
[ -z "$nice" ] || echo "Not installed, some features are missing without them (quick file search, network, Bluetooth, phone, screenshots, PDF covers, pictures of 3D files):$nice"
if [ ! -w /dev/uinput ]; then
	echo "Pasting from the clipboard page and the pad's pointer mode need /dev/uinput. To allow it for whoever sits at the computer:"
	echo "  echo 'KERNEL==\"uinput\", SUBSYSTEM==\"misc\", OPTIONS+=\"static_node=uinput\", TAG+=\"uaccess\"' | sudo tee /etc/udev/rules.d/60-tile-home-uinput.rules"
	echo "  echo uinput | sudo tee /etc/modules-load.d/uinput.conf"
	echo "  and restart the computer"
fi
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "Start it from the KDE menu (Tile Home), or with ~/.local/bin/tile-home" ;; esac
echo installed
