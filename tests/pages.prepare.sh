. $R/tests/files.prepare.sh
mkdir -p $H/.config/tile-home; [ -z "$THEME$DARK" ] || echo "{\"theme\":\"${THEME:-standard}\",\"dark\":${DARK:-false}}" > $H/.config/tile-home/config.json      # e.g. THEME=soft DARK=true in front
