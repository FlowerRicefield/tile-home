import QtQuick

// The same as home.gd: the row of tiles, the round buttons below it, and what is pinned.
QtObject {
    id: h
    property var m
    readonly property var usual: ["com.valvesoftware.Steam.desktop", "steam.desktop", "com.discordapp.Discord.desktop", "discord.desktop", "org.kde.dolphin.desktop", "org.kde.konsole.desktop", "org.kde.kate.desktop", "org.kde.kcalc.desktop", "org.gnome.Calculator.desktop"]
    readonly property real side: 360
    readonly property real apart: 34        // more room after the first tile, with a line in it
    property Item row: null
    property Item blur: null
    property var tiles: []
    property var navs: []
    property var now: null                  // the first tile: the app used last, while it is open; null when none is
    property string nowId                   // its window
    property Item line_: null
    property var lastTile: null
    property var lastNav: null
    property real part: 0                   // part of a wheel notch not used yet
    property real wheeled: 0
    property var slide: null
    property var smearing: null
    // It needs a size: from an item without one ShaderEffectSource takes an empty picture, and the tiles vanish while they scroll.
    property Component rowC: Component { Item { property bool dead: false; width: Math.max(1, h.tiles.length * (h.side + 30) + h.apart); height: h.side } }
    property Component lineC: Component { Rectangle { property bool dead: false; width: 4; height: 200; color: h.m.col.line } }
    property Component blurC: Component { Item {
        id: b
        property bool dead: false
        property Item from
        property real amount: 0
        visible: amount !== 0; z: 2; width: h.m.width; height: 520
        Rectangle { anchors.fill: parent; color: h.m.col.bg }
        ShaderEffect { anchors.fill: parent
            property real amount: b.amount
            property var source: ShaderEffectSource { sourceItem: b.visible ? b.from : null; sourceRect: Qt.rect(b.from ? -b.from.x : 0, -60, b.width, b.height) }
            vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/smear.frag.qsb" }
    } }

    function resetPins() {
        const p = m.apps.filter(a => a.kind === "steam").map(a => a.id);
        for (const i of [m.browser].concat(usual)) if (m.byId[i] && !p.includes(i)) p.push(i);
        m.cfg.pins = p;
        m.save();
    }
    function wheelTiles(by) {
        // One notch is one tile; touchpads and sticks send small parts that add up.
        if (Math.sign(by) !== Math.sign(part) || Date.now() - wheeled > 400) part = 0;
        part += by;
        wheeled = Date.now();
        const n = Math.trunc(part);
        if (!n) return;
        part -= n;
        m.grab(tiles[Math.max(0, Math.min(tiles.length - 1, tiles.indexOf(lastTile) + n))]);
    }
    function scrollRow(it) {
        const from = row.x, l = from + it.x;
        let x = from;
        if (l < m.margin) x += m.margin - l;
        else if (l + side > m.width - m.margin) x -= l + side - (m.width - m.margin);
        smear(x - from, 0.18);
        if (slide) slide.kill();
        slide = x === from ? null : m.tween(0.18, m.quad, k => row.x = from + (x - from) * k);
    }
    function smear(dist, time) {
        if (smearing) smearing.kill();
        blur.amount = 0;
        if (m.cfg.blur <= 0 || Math.abs(dist) < 20) return;
        // An ease-out (quad) move starts at twice its average speed and slows down evenly.
        const start = 2 * dist / time * m.stage.shutter() / m.width, b = blur;
        b.y = row.y - 60;
        b.amount = start;
        smearing = m.tween(time, m.line, k => { if (m.alive(b)) b.amount = start * (1 - k); });
    }
    function build() {
        const p = m.pages.home;
        m.clear(p);
        tiles = []; navs = []; now = null; nowId = ""; line_ = null; lastTile = null; slide = null;
        delete m.lastFocus.home;
        row = rowC.createObject(p, { x: m.margin });
        blur = blurC.createObject(p, { from: row });
        for (const id of m.cfg.pins) {
            const a = m.byId[id];
            if (!a) continue;
            const t = add(a.name, "");
            t.info = a;
            t.pressed = () => m.launch(a);
            t.options = () => tileMenu(a);
            m.setIcon(t, a);
        }
        add(L.t("すべてのアプリ"), "apps").pressed = () => m.go("apps");
        let round = [[L.t("すべてのアプリ"), "apps", () => m.go("apps")], [L.t("開いているアプリ"), "tasks", () => m.go("tasks")], [L.t("インターネット"), "web", m.web], [L.t("ファイル"), "files", () => m.go("files")], [L.t("ギャラリー"), "photo", () => m.go("photos")], [L.t("クリップボード"), "clip", () => m.go("clips")], [L.t("設定"), "settings", () => m.go("settings")], [L.t("デスクトップ"), "desktop", () => m.link.cmd("desktop")], [L.t("電源"), "power", m.powerMenu]];
        if (m.ownSession) round = round.filter(n => n[1] !== "desktop");        // there is none behind this one
        navs = round.map(n => { const i = m.thing(p, "nav", n[0], n[1], { danger: n[1] === "power", width: 200, height: 156 }); i.pressed = n[2]; return i; });
        navs.forEach((n, i) => { n.nb = { left: navs[(i + navs.length - 1) % navs.length], right: navs[(i + 1) % navs.length], bottom: n }; });
        for (const t of tiles) t.nb = { bottom: navs[0], top: t };
        lastTile = tiles[0];
        showNow();
        markRunning();
        layout();
    }
    function layout() {
        if (!row) return;
        row.y = m.height * 0.29;
        navs.forEach((n, i) => { n.x = (m.width - 200 * navs.length) / 2 + i * 200; n.y = m.height * 0.735; });
    }
    function add(title, icon) {
        const t = m.thing(row, "tile", title, icon, { width: side, height: side, x: tiles.length * (side + 30) });
        tiles = tiles.concat([t]);
        return t;
    }
    function pinned() { return tiles.filter(t => t !== now); }
    function lastWindow() {
        const st = m.stage;
        for (const r of m.recent) {
            const w = m.windows.find(w => w.id === r);
            if (w) return w;
            if (r === st.id_) return { id: r, title: st.title_, app: st.app };       // so new that it is not in the list yet
        }
        return m.windows[0] ?? null;
    }
    function showNow() {
        // Called when the home page is about to be seen, and on it when windows come and go.
        if (!row) return;
        const w = lastWindow(), name = w ? m.nameOf(w) : "";
        nowId = w ? w.id : "";
        if (now ? !!w && now.info === w.app && now.title === name : !w) return;
        const old = now, had = !!old && m.focusItem === old;
        if (old) {
            tiles = tiles.filter(t => t !== old);
            if (lastTile === old) lastTile = null;
            if (m.lastFocus.home === old) delete m.lastFocus.home;
            m.free(old);
            now = null;
        }
        if (w) {
            const t = m.thing(row, "tile", name, "", { openNow: true, info: w.app, width: side, height: side });
            now = t;
            t.pressed = () => m.switchTo(nowId);
            t.options = () => { if (t.info.id !== undefined) tileMenu(t.info, true); else m.dialog(t.title, [[L.t("アプリを閉じる"), () => m.closeWindows([nowId]), false], [L.t("やめる"), null, false]]); };
            tiles = [t].concat(tiles);
            t.nb = { top: t, bottom: m.alive(lastNav) ? lastNav : navs[0] };
            if (w.app.id !== undefined) m.setIcon(t, w.app);
        }
        if (!line_) line_ = lineC.createObject(row, { x: side + (30 + apart) / 2 - 2, y: (side - 200) / 2 });
        line_.visible = !!now;
        let x = 0;
        for (const t of tiles) { t.x = x; x += side + 30 + (t === now ? apart : 0); }
        if (!lastTile) lastTile = tiles[0];
        for (const n of navs) n.nb.top = lastTile;
        if (had && m.page === "home" && !m.overlay) { m.quiet = true; m.grab(tiles[0]); }
        m.log("NOW " + name);
    }
    function markRunning() {
        for (const t of tiles) t.running = t.info.id !== undefined && m.windowsOf(t.info.id).length > 0;
        const n = navs.find(n => n.icon === "tasks");
        if (n) { n.badge = m.windows.length; m.log("OPEN " + n.badge); }
    }
    function openTile(i) {
        // Super+1 to 9, from anywhere. The first tile does not count, or the numbers would change with every app.
        const t = pinned()[i];
        if (!t || !t.info.id) return;
        const a = t.info, ids = m.windowsOf(a.id);
        if (m.page === "stage" && ids.length) { if (!ids.includes(m.stage.id_)) m.link.cmd("activate:" + ids[0]); return; }
        const then = () => { if (m.page === "home" && m.alive(t)) { m.quiet = true; m.grab(t); m.launch(a); } };
        if (m.page === "home" && m.active) { then(); return; }
        m.link.cmd("home");
        if (m.page === "stage") m.stage.leave(false); else if (m.page !== "home") m.go("home");
        m.after(m.stage.fly_, then);
    }
    function tileMenu(a, first) {
        const i = m.cfg.pins.indexOf(a.id), b = [], ids = m.windowsOf(a.id);
        if (ids.length) {
            b.push([L.t("アプリを閉じる"), () => m.closeWindows(ids), false]);
            if (a.kind === "app") b.push([L.t("もう一つ開く"), () => m.launch(a, true), false]);
        }
        if (i < 0) b.push([L.t("ホームに追加"), () => { m.cfg.pins.push(a.id); pinsChanged(a.id); }, false]);
        else {
            if (m.page === "home" && !first) {
                if (i > 0) b.push([L.t("左へ動かす"), () => swapPin(i, i - 1), false]);
                if (i < m.cfg.pins.length - 1) b.push([L.t("右へ動かす"), () => swapPin(i, i + 1), false]);
            }
            b.push([L.t("ホームから外す"), () => { m.cfg.pins.splice(i, 1); pinsChanged(""); }, true]);
        }
        b.push([L.t("やめる"), null, false]);
        m.dialog(a.name, b);
    }
    function swapPin(i, j) { const p = m.cfg.pins, t = p[i]; p[i] = p[j]; p[j] = t; pinsChanged(t); }
    function pinsChanged(id) {
        m.save();
        build();
        for (const c of m.things(m.grid)) c.selected = m.cfg.pins.includes(c.info.id);
        if (m.page === "home") m.grab(pinned().find(t => t.info.id !== undefined && t.info.id === id) ?? tiles[0]);
    }
}
