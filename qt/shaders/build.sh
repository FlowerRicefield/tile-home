#!/bin/sh
# After changing a .vert or .frag (needs qt6-shadertools); the .qsb files are kept in the repository.
cd "$(dirname "$0")" && for f in *.vert *.frag; do /usr/lib/qt6/bin/qsb --glsl "300 es,120,150" --hlsl 50 --msl 12 -o "$f.qsb" "$f" || exit 1; done
