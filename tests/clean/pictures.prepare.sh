mkdir -p $H/Downloads $H/Pictures/Wallpapers $H/Documents $H/Music $H/.config/tile-home
printf 'XDG_DOWNLOAD_DIR="$HOME/Downloads"\nXDG_PICTURES_DIR="$HOME/Pictures"\nXDG_DOCUMENTS_DIR="$HOME/Documents"\nXDG_MUSIC_DIR="$HOME/Music"\n' > $H/.config/user-dirs.dirs
n=0; for w in $(find /usr/share/wallpapers -path "*contents/images/*" \( -name "1920x1080.*" -o -name "2560x1440.*" -o -name "3840x2160.*" -o -name "5120x2880.*" \) | sort | awk -F/ '!s[$5]++' | head -14); do cp $w "$H/Pictures/$(echo $w | cut -d/ -f5).${w##*.}"; done
cp $(ls -d $H/Pictures/*.* | head -9) $H/Downloads/; mkdir $H/Downloads/Project $H/Downloads/Invoices; echo "# Plan" > "$H/Downloads/Plan for the week.md"; echo x > $H/Documents/Budget.csv; echo x > "$H/Documents/Kitchen plan.txt"
echo '{"dark":true,"pins":["firefox.desktop","org.kde.kate.desktop","org.kde.dolphin.desktop","org.kde.gwenview.desktop","org.kde.konsole.desktop","org.kde.elisa.desktop","org.kde.kcalc.desktop"]}' > $H/.config/tile-home/config.json
