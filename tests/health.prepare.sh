. $R/tests/files.prepare.sh
export TILE_HOME_HEALTH=8
# As installed: bin/tile-home, which opens it again after a crash.
D=$T/app; mkdir -p $D; cp -r backend/. $D/; cp -r lang look $D/; ~/.local/bin/godot --headless --path . --export-pack Linux $D/tile-home.pck >/dev/null 2>&1
ln -s "$(readlink -f ~/.local/bin/godot)" $D/tile-home.bin
mkdir -p $H/.config/tile-home $D/qml; cp build/qt/tile-home-qt $D/tile-home.bin-qt; cp -r qt/*.qml qt/qmldir qt/shaders $D/qml/; cp -r fonts icons.gd $D/; echo ${UI:-godot} > $H/.config/tile-home/ui
 echo '{"dark":true,"blur":25,"pins":["org.kde.kwrite.desktop"]}' > $H/.config/tile-home/config.json
export TILE_HOME_DIR=$D GODOT=$T/run.sh; printf '#!/bin/sh\nexec %s/bin/tile-home\n' $R > $T/run.sh; chmod +x $T/run.sh
