. $R/tests/files.prepare.sh
mkdir -p $H/.config/tile-home; echo "{\"theme\":\"${THEME:-soft}\",\"accent\":\"${ACCENT:-blue}\",\"dark\":${DARK:-false},\"pins\":[\"org.kde.kwrite.desktop\",\"org.kde.kcalc.desktop\",\"org.kde.dolphin.desktop\"]}" > $H/.config/tile-home/config.json
