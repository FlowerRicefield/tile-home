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
install -m644 backend/th.py backend/wm.py icon.svg "$D/"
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
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
echo installed
