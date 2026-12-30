# Not below $T: th.py leaves out folders with "hermes" in their path.
X=$(mktemp -d "$(getent passwd "$(id -u)" | cut -d: -f6)/.cache/tile-home-test.XXXX")
export TILE_HOME_WATCH=1 XDG_DATA_DIRS=$X:/usr/local/share:/usr/share
mkdir -p $X/applications
app(){ printf '[Desktop Entry]\nType=Application\nName=%s\nExec=kwrite\nIcon=%s\nCategories=Office;\n' "$2" "$3" > $X/applications/$1.desktop; }
