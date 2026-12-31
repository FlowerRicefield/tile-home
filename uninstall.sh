#!/bin/sh
# Remove Tile Home and give everything back to KDE.
#   ./uninstall.sh          keeps your settings, clipboard history and templates
#   ./uninstall.sh --all    removes those too
C="$HOME/.config/tile-home"
pkill -u "$(id -u)" -f "^$HOME/.local/share/tile-home/tile-home.bin" && sleep 3
# Give the Super key and the pointer back, in case Tile Home did not get to it
if [ -d "$HOME/.local/share/tile-home" ]; then
	/usr/bin/python3 "$HOME/.local/share/tile-home/supers.py" 2>/dev/null || true
	/usr/bin/python3 "$HOME/.local/share/tile-home/ring.py" 2>/dev/null || true
fi
rm -rf "$HOME/.local/share/icons/TileHomeRing" "$HOME/.local/share/tile-home" "$HOME/.cache/tile-home"
rm -f "$HOME/.local/share/fcitx5/addon/tilehomesuggest.conf" "$HOME/.local/bin/tile-home" "$HOME/.local/share/applications/tile-home.desktop" "$HOME/.local/share/applications/tile-home-qt.desktop" "$HOME/.local/share/applications/tile-home-godot.desktop" "$HOME/.config/autostart/tile-home.desktop"
rm -rf "$HOME/.hermes/desktop-plugins/tile-home-ask" "$HOME/.hermes/skills/tile-home-settings" "$HOME/.config/systemd/user/app-tile\\x2dhome@autostart.service.d"
rm -rf "$HOME"/.local/share/kwin/tabbox/tile_home* "$HOME/.local/share/kwin/effects/tile_home_motion"
if [ -s "$C/tabbox-before" ]; then
	kwriteconfig6 --file kwinrc --group TabBox --key LayoutName "$(cat "$C/tabbox-before")"
else
	kwriteconfig6 --file kwinrc --group TabBox --key LayoutName --delete
fi
rm -f "$C/tabbox-before"
qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null
systemctl --user daemon-reload 2>/dev/null
if [ "$1" = --all ]; then
	rm -rf "$C" "$HOME/.local/share/tile-home-clips"
else
	echo "Kept: ~/.config/tile-home (settings) and ~/.local/share/tile-home-clips (clipboard history). ./uninstall.sh --all removes them."
fi
[ ! -e /usr/share/wayland-sessions/tile-home.desktop ] || echo "Still offered on the login screen (it opens an ordinary Plasma now). To remove that:  sudo sh session/register.sh remove"
echo removed
