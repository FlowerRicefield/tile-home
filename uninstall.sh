#!/bin/sh
# Remove Tile Home (settings in ~/.config/tile-home are kept).
pkill -u "$(id -u)" -x tile-home.bin; sleep 3
# Give the Super key back to KDE, in case Tile Home did not get to it
/usr/bin/python3 "$HOME/.local/share/tile-home/supers.py" || true
/usr/bin/python3 "$HOME/.local/share/tile-home/ring.py" || true
rm -rf "$HOME/.local/share/icons/TileHomeRing" "$HOME/.local/share/tile-home" "$HOME/.cache/tile-home"
rm -f "$HOME/.local/share/fcitx5/addon/tilehomesuggest.conf" "$HOME/.local/bin/tile-home" "$HOME/.local/share/applications/tile-home.desktop" "$HOME/.config/autostart/tile-home.desktop"
rm -rf "$HOME/.hermes/desktop-plugins/tile-home-ask"
rm -rf "$HOME"/.local/share/kwin/tabbox/tile_home* "$HOME/.local/share/kwin/effects/tile_home_motion"
kwriteconfig6 --file kwinrc --group TabBox --key LayoutName --delete
qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure
