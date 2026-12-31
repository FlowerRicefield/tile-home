D=$H/ダウンロード; mkdir -p $D/資料 $H/画像/旅行 $H/ビデオ $H/.config
# Into the fake home, never ~: that is the real one, also in here.
printf 'XDG_DOWNLOAD_DIR="$HOME/ダウンロード"\nXDG_PICTURES_DIR="$HOME/画像"\nXDG_VIDEOS_DIR="$HOME/ビデオ"\nXDG_DOCUMENTS_DIR="$HOME/ドキュメント"\nXDG_MUSIC_DIR="$HOME/音楽"\n' > $H/.config/user-dirs.dirs
for i in $(seq 1 14); do ffmpeg -v error -f lavfi -i "color=hsl($((i*25))\,0.6\,0.6):s=640x400" -frames:v 1 $D/IMG_$i.png 2>/dev/null || ffmpeg -v error -f lavfi -i "testsrc=s=640x400:d=20" -ss $i -frames:v 1 $D/IMG_$i.png; done
echo a > $D/メモ.txt; echo b > $D/資料/計画.md; ffmpeg -v error -f lavfi -i sine=d=2 $D/音.wav
for i in $(seq 1 30); do echo $i > $D/資料/ページ$i.txt; done
# A name the shell would trip over.
echo x > "$H/ビデオ/"'a"b $(touch HACKED) `touch HACKED` \n.txt'
touch -d '-1 minute' $H/ダウンロード/*.*; touch -d '-30 seconds' $H/ダウンロード/メモ.txt; touch $H/ダウンロード/資料        # which is the newest must not depend on the speed of this script
