#!/bin/sh
# Restart fcitx5 under KWin, which owns it: take the input method out of KWin's settings and put it back.
K="kwriteconfig6 --file kwinrc --group Wayland --notify --key InputMethod"
M=$(kreadconfig6 --file kwinrc --group Wayland --key InputMethod)
[ -n "$M" ] || exit 1
$K ""; qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure; sleep 2
$K "$M"; qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure; sleep 3
