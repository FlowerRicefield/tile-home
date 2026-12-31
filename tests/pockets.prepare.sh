. $R/tests/files.prepare.sh
/usr/bin/setfattr -n user.tile-home.project -v 旅行 $H/画像/旅行 $H/ビデオ/*
mkdir -p $H/.config/tile-home $H/ドキュメント; echo '{"tags":["大事"],"projects":["旅行","仕事"],"files":[]}' > $H/.config/tile-home/labels.json
echo x > $H/画像/旅行/地図.txt
