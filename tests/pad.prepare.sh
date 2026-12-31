. $R/tests/files.prepare.sh
mkfifo $T/pad.ui; exec 8<>$T/pad.ui
mkdir -p $H/.config/tile-home; echo '{"pins":["org.kde.kwrite.desktop","org.kde.kcalc.desktop","org.kde.konsole.desktop"]}' > $H/.config/tile-home/config.json
