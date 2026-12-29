#!/bin/sh
# Remove Tile Home (settings in ~/.config/tile-home are kept).
pkill -u "$(id -u)" -x tile-home.bin
rm -rf "$HOME/.local/share/tile-home" "$HOME/.cache/tile-home"
rm -f "$HOME/.local/bin/tile-home" "$HOME/.local/share/applications/tile-home.desktop" "$HOME/.config/autostart/tile-home.desktop"
rm -rf "$HOME/.local/share/kwin/tabbox/tile_home" "$HOME/.local/share/kwin/effects/tile_home_motion"
kwriteconfig6 --file kwinrc --group TabBox --key LayoutName --delete
qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure
