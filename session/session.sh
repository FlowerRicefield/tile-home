#!/bin/sh
# The session "Tile Home" of the login screen: Plasma as always, but with Tile Home in the place of plasmashell.
# Started by /usr/local/bin/tile-home-session (register.sh). Everything it sets up lies in the runtime folder and
# counts only while this script runs, so the session "Plasma" is never touched, not even after a crash.
D="$HOME/.local/share/tile-home"
RUN="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
MARK="$RUN/tile-home-session"; UNITS="$RUN/systemd/user"

case "$1" in
	active)          # is this session running? The number alone could belong to something else by now.
		read -r p < "$MARK" 2>/dev/null && grep -qz "tile-home/session.sh" "/proc/$p/cmdline" 2>/dev/null
		exit ;;
	ended)           # Tile Home has ended: by itself, or because somebody stops or restarts it?
		[ "$(systemctl --user show -p Job --value tile-home-shell.service)" = "" ] || exit 0
		sh "$0" active || exit 0
		rm -f "$MARK"
		exec systemctl --user start --no-block plasma-plasmashell.service ;;
	splash)          # plasmashell would close the splash screen; here it goes once Tile Home is up, or after 15 s
		for i in $(seq 60); do
			busctl --user --auto-start=no status org.tilehome.Shell >/dev/null 2>&1 && break
			sleep 0.25
		done
		sleep 0.5
		systemctl --user stop plasma-ksplash.service
		systemctl --user reset-failed plasma-ksplash.service 2>/dev/null
		pkill -u "$(id -u)" -x ksplashqml
		exit 0 ;;
esac

clean() {
	rm -f "$MARK" "$UNITS/tile-home-shell.service" "$UNITS/plasma-core.target.wants/tile-home-shell.service" "$UNITS/plasma-plasmashell.service.d/tile-home.conf"
	systemctl --user daemon-reload
}
if [ -x "$HOME/.local/bin/tile-home" ] && [ -e "$D/tile-home.pck" ]; then
	trap clean EXIT
	trap 'exit 1' TERM INT HUP
	mkdir -p "$UNITS/plasma-core.target.wants" "$UNITS/plasma-plasmashell.service.d"
	echo $$ > "$MARK"
	cat > "$UNITS/plasma-plasmashell.service.d/tile-home.conf" <<-E
		[Service]
		ExecCondition=/bin/sh -c '! sh "$D/session.sh" active'
	E
	cat > "$UNITS/tile-home-shell.service" <<-E
		[Unit]
		Description=Tile Home
		After=plasma-kwin_wayland.service plasma-ksmserver.service
		PartOf=graphical-session.target

		[Service]
		Environment=TILE_HOME_SESSION=1 TILE_HOME_ALONE=1
		ExecCondition=/bin/sh "$D/session.sh" active
		ExecStart=$HOME/.local/bin/tile-home
		ExecStartPost=-/bin/sh "$D/session.sh" splash
		ExecStopPost=-/bin/sh "$D/session.sh" ended
		KillMode=process
		Slice=session.slice
	E
	ln -sf ../tile-home-shell.service "$UNITS/plasma-core.target.wants/tile-home-shell.service"
	systemctl --user daemon-reload
fi
/usr/bin/startplasma-wayland &
P=$!
trap 'kill -TERM "$P" 2>/dev/null' TERM INT HUP
while kill -0 "$P" 2>/dev/null; do wait "$P"; code=$?; done
exit "${code:-0}"
