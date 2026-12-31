#!/bin/sh
# Offer "Tile Home" on the login screen. Needs root, once:  sudo sh session/register.sh
# Take it back:                                            sudo sh session/register.sh remove
# "Plasma" and every other session stay as they are.
set -e
[ "$(id -u)" = 0 ] || { echo "This needs root: sudo sh $0"; exit 1; }
B=/usr/local/bin/tile-home-session; F=/usr/share/wayland-sessions/tile-home.desktop
if [ "$1" = remove ]; then
	rm -f "$B" "$F"
	echo "Tile Home is no longer offered on the login screen."
	exit
fi
[ -x /usr/bin/startplasma-wayland ] || { echo "Plasma is needed (plasma-workspace)."; exit 1; }
mkdir -p /usr/local/bin /usr/share/wayland-sessions
cat > "$B.new" <<'E'
#!/bin/sh
# Runs as the user who logs in. Without Tile Home in the home folder this is an ordinary Plasma session.
S="$HOME/.local/share/tile-home/session.sh"
[ -r "$S" ] && exec /bin/sh "$S"
exec /usr/bin/startplasma-wayland
E
chmod 755 "$B.new"; mv "$B.new" "$B"
W=/usr/lib/plasma-dbus-run-session-if-needed; [ -x "$W" ] && W="$W " || W=""
cat > "$F" <<E
[Desktop Entry]
Type=Application
Name=Tile Home
Comment=A home screen with big tiles, on KDE's foundations
Comment[ja]=大きなタイルのホーム画面
Exec=$W$B
TryExec=$B
DesktopNames=KDE
E
chmod 644 "$F"
echo "Done. Log out and choose \"Tile Home\" on the login screen. \"Plasma\" is still there."
