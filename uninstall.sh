#!/bin/sh
# Remove Tile Home (settings in ~/.config/tile-home are kept).
pkill -u "$(id -u)" -x tile-home.bin
rm -rf "$HOME/.local/share/tile-home" "$HOME/.cache/tile-home"
rm -f "$HOME/.local/bin/tile-home" "$HOME/.local/share/applications/tile-home.desktop" "$HOME/.config/autostart/tile-home.desktop"
