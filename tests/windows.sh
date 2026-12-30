# Everything around windows: opening, split and its width, larger, tray, share, closing, and giving the Super key back.
sup(){ v key+125 ${1:+key+$1 key-$1} key-125 wait:${2:-1.2}; }
alt(){ v key+56 key+$1 key-$1 wait:.2 key-56 wait:${2:-1.2}; }
N=0
st(){ N=$((N+1)); echo "for (const w of workspace.stackingOrder) if (w.normalWindow) print('ST$N', String(w.resourceClass).replace(/^org\.(kde|gnome)\./, '') + (w.active ? '*' : ''), [w.x, w.y, w.width, w.height].map(Math.round).join(','));" > $T/st.js
	qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript $T/st.js st$N >/dev/null; qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.start; sleep .4
	echo "$1: $(grep -a "ST$N " $T/kwin.log | sed "s/.*ST$N //" | paste -sd'|')"; }
keys(){ grep -E "^(TileHomeSuper|Walk Through Windows|Overview|view_zoom_in)=" $T/config/kglobalshortcutsrc | cut -c1-90 | paste -sd'|'; }
keys; kwrite $T/a.txt >/dev/null 2>&1 & sleep 5; st "one app"
kcalc >/dev/null 2>&1 & sleep 4; st "two apps"
sup 17; st "split asked"; alt 15; st "split filled"; s w1
v key+125 key+42 key+106 key-106 key-42 key-125 wait:1; st "wider by key"
v key+125 key+42 key+105 key-105 key-42 key-125 wait:1; st "back by key"
v move:960,500 wait:.3 press move:900,500 move:760,500 move:640,500 wait:.2 release wait:1; st "dragged to a third"
v move:648,500 wait:.3 click wait:.08 click wait:1; st "double click: half"
sup 57; st "larger"; sup 57; st "back"
sup 20 1.5; s w2; v key+1 key-1 wait:.5
alt 17 1.5; st "alt+w: home"; s w3
sup 18 2.5; v move:534,360 wait:.2 rclick wait:.7; s w4; v key+1 key-1 wait:.4
sup "" 1.5; sup 15 1.5; s w5; alt 16 1; st "alt+q outside an app closes nothing"; v key+28 key-28 wait:2; st "back in the apps"
alt 16 1.8; st "alt+q closes one"; alt 16 1.8; st "alt+q closes the other"
echo "effect before quit: $(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded tile_home_motion)"
kill $G; sleep 5; echo "effect after quit: $(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded tile_home_motion)"
echo "after quit: $(keys)"; for x in shell keys quick osd tray super; do printf "$x=%s " $(qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.isScriptLoaded tile-home-$x); done; echo
