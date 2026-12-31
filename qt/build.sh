#!/bin/sh
# Builds the Qt version into build/qt/tile-home-qt. Needs gcc, qt6-base, qt6-declarative, qt6-svg, librsvg and sdl3.
set -e
cd "$(dirname "$0")"; B=../build/qt; mkdir -p $B
/usr/lib/qt6/moc host.cpp -o $B/host.moc
g++ -std=c++20 -O2 -fPIC -I$B host.cpp -o $B/tile-home-qt.new $(pkg-config --cflags --libs Qt6Quick Qt6Qml Qt6OpenGL Qt6Gui sdl3 librsvg-2.0)
mv $B/tile-home-qt.new $B/tile-home-qt
