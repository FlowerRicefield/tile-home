# Damaged settings: it starts, with what was there before, and nothing is lost for good.
is(){ [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1: $2, not $3"; }
C=$H/.config/tile-home; s i1
is "settings from the copy" "$(/usr/bin/python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["dark"], d["pins"], int(d["blur"]))' $C/config.json)" "True ['org.kde.kwrite.desktop'] 25"
is "damaged one kept" "$(cat $C/config.json.broken)" '{"dark":true,"pi'
v key+125 key+47 key-47 key-125 wait:2 key+16 key-16 wait:1; s i2
is "templates from the copy" "$(TILE_HOME_FILES=$H /usr/bin/python3 backend/clips.py list | grep -o '"title": "t"')" '"title": "t"'
v key+125 key+18 key-18 key-125 wait:2.5; s i3; ls $C | paste -sd' '
