export TILE_HOME_CLIPS=$T/clips
ffmpeg -v error -f lavfi -i testsrc2=s=640x400 -frames:v 1 $T/p.png
C="/usr/bin/python3 backend/clips.py"
$C save '{"title":"いつもの挨拶","reading":"あいさつ","text":"お世話になっております。\n田中です。"}' >/dev/null
echo > $H/memo.txt
