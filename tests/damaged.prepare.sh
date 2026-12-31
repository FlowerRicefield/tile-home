. $R/tests/health.prepare.sh
# Every file of ours is damaged in some way; the copies of the last good start are there.
C=$H/.config/tile-home; cp $C/config.json $C/config.json.bak; printf '{"dark":true,"pi' > $C/config.json
echo '["not what is expected"]' > $C/labels.json; echo '[{' > $C/pockets.json
mkdir -p $H/.clips; TILE_HOME_FILES=$H /usr/bin/python3 -c 'import sys; sys.path.insert(0,"backend"); import clips as c; print(c.command("save", {"id":0,"text":"template","title":"t","reading":""})); c.sound()'
head -c 3000 /dev/urandom > $H/.clips/clips.sqlite
