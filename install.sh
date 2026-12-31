#!/bin/sh
# Build and install Tile Home for the current user (no root needed).
set -e
cd "$(dirname "$0")"
D="$HOME/.local/share/tile-home"; A="$HOME/.local/share/applications"
mkdir -p build "$D" "$A" "$HOME/.local/bin"
G="${GODOT:-$HOME/.local/bin/godot}"
"$G" --headless --path . --import
"$G" --headless --path . --export-pack Linux build/tile-home.pck
test -s build/tile-home.pck
install -m644 build/tile-home.pck "$D/tile-home.pck.new" && mv "$D/tile-home.pck.new" "$D/tile-home.pck"
ln -sfn "$(readlink -f "$G")" "$D/tile-home.bin"
install -m644 backend/th.py backend/wm.py backend/shell.py backend/shell.js backend/keys.js backend/float.qml backend/quick.qml backend/find.py backend/find.qml backend/tray.py backend/tray.qml backend/files.py backend/previews.py backend/pad.py backend/ring.py backend/clip.py backend/clips.py backend/osk.qml backend/notes.py backend/supers.py backend/super.js backend/osd.qml icon.svg "$D/"
install -m755 bin/tile-home "$HOME/.local/bin/tile-home"
cat > "$A/tile-home.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Tile Home
Comment=大きなタイルのホーム画面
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
# Alt+Tab look (KWin keeps handling the keys)
# A running KWin keeps using a layout it has loaded, so each version gets its own name.
L="tile_home_$(cat tabbox/metadata.json tabbox/contents/ui/main.qml | md5sum | cut -c1-8)"
T="$HOME/.local/share/kwin/tabbox"; B="$T/$L"
rm -rf "$T"/tile_home* && mkdir -p "$B" && cp -r tabbox/. "$B/"
sed -i "s/\"Id\": \"tile_home\"/\"Id\": \"$L\"/" "$B/metadata.json"
E="$HOME/.local/share/kwin/effects/tile_home_motion"
rm -rf "$E" && mkdir -p "$E" && cp -r effect/. "$E/"
kwriteconfig6 --file kwinrc --group TabBox --key LayoutName "$L"
qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure || true
echo installed
