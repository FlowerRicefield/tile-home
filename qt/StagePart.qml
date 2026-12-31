import QtQuick

// The same as stage.gd: where the window of an app sits inside Tile Home, alone or with a second one, and the bar below it.
QtObject {
    id: s
    property var m
    readonly property real fly_: 0.32       // seconds a tile takes to become an app, and back
    // GAP and BAR must match backend/shell.js.
    readonly property real gap: 12
    readonly property real bar: 84
    property var card: null
    property bool choosing: false           // the second app is already picked and on its way
    property bool wantSplit: false
    property var pillDrag: null             // [window id, start x] while an app name in the bar is dragged
    property var split: null                // last "layout" event while two apps are side by side
    property var pair: [null, null]         // stand-in cards behind the two apps
    property Item picker: null
    property int pickerSide: 0
    property Item mark: null                // highlight around the selected app
    property var markMove: null
    property Item dock: null
    property var dockItems: []
    property var app: ({})
    property string id_                     // window on stage; "" while an app is still opening
    property string title_
    property var flight: null
    property int n: 0
    property bool dividing: false
    property bool full: false

    property Component dockC: Component { Item {
        property bool dead: false
        property string clock
        property string hint
        width: s.m.width; height: s.m.height; z: 1
        Words { x: s.m.width - 32 - width; base: s.m.height - 31; strong: true; size: 30; text: parent.clock; color: s.m.col.text }
        Words { visible: parent.hint !== ""; x: s.m.width - 742; base: s.m.height - 34; size: 20; text: parent.hint; color: s.m.col.sub }
    } }
    property Component markC: Component { Rectangle {
        property bool dead: false
        property var r: ({ x: 0, y: 0, w: 0, h: 0 })
        visible: false; z: 2; x: r.x - 7; y: r.y - 7; width: r.w + 14; height: r.h + 14; radius: 14; color: "transparent"; border.width: 6; border.color: s.m.col.accent
    } }
    // A card lies in a layer of its own, which is smeared while it flies.
    property Component airC: Component { Item {
        id: air
        property bool dead: false
        property real amount: 0
        property vector2d middle
        width: s.m.width; height: s.m.height; z: 0
        layer.enabled: amount > 0
        layer.effect: ShaderEffect { property real amount: air.amount; property vector2d middle: air.middle; vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/motion.frag.qsb" }
    } }
    property Component boxC: Component { Item { property bool dead: false; z: 3 } }

    function area() { return { x: gap, y: gap, w: m.width - 2 * gap, h: m.height - gap - bar }; }
    function build() {
        dock = dockC.createObject(m.pages.stage);
        mark = markC.createObject(m.pages.stage);
        redrawDock();
    }
    function redrawDock() {
        const d = new Date();
        dock.clock = d.getHours() + ":" + String(d.getMinutes()).padStart(2, "0");
        dock.hint = split && !split.pending ? (split.zoom ? L.t("Super+Space で2つに戻す") : L.t("Super+Space で拡大")) : "";
    }
    function makeCard(a, title) {
        const c = m.thing(airC.createObject(m.pages.stage), "card", a.name ?? title, "", { focusable: false, mouse: false, info: { app: a } });
        if (a.id !== undefined) m.setIcon(c, a);
        return c;
    }
    function drop(c) { if (m.alive(c)) m.free(c.parent); }
    function setCard(a, title) { drop(card); app = a; card = makeCard(a, title); }
    function setPair(i, c) { const p = pair.slice(); p[i] = c; pair = p; }
    function place(c, r) { c.x = r.x; c.y = r.y; c.width = r.w; c.height = r.h; }
    function show(c, on) { c.parent.visible = on; }
    function caption(t) {
        // The part after # is what Alt+Tab calls this window (tabbox/); on other pages it is home.
        const n = { files: "files:" + L.t("ファイル"), photos: "photos:" + L.t("ギャラリー") }[m.opened] ?? "";
        Host.setTitle("Tile Home" + t + (n && (m.page === "stage" || m.page === m.opened) ? " #" + n : ""));
    }
    function tell(sign, r, sec) {
        // The KWin effect reads this to move the app's window along with our card (effect/).
        caption(" " + sign + [r.x / m.width, r.y / m.height, r.w / m.width, r.h / m.height].map(v => v.toFixed(4)).join(",") + "," + Math.trunc(sec * 1000) + "," + (shutter() * 1000).toFixed(3));
    }
    function tileOf(a) { return m.home.pinned().find(t => (t.info.id ?? "") === (a.id ?? "-")) ?? null; }
    function homeRect(t) {
        // Where the tile will be once the row has finished scrolling.
        if (!t) return middleRect();
        return { x: Math.max(m.margin, Math.min(m.width - m.margin - 360, m.home.row.x + t.x)), y: m.home.row.y, w: 360, h: 360 };
    }
    function middleRect() { return { x: m.width / 2 - 180, y: m.height / 2 - 180, w: 360, h: 360 }; }
    function nowRect() { return { x: m.margin, y: m.home.row.y, w: 360, h: 360 }; }       // where an app that stays open goes
    function shutter() { return m.cfg.blur / 100 * 0.033; }        // how long the "camera" stays open: motion blur is speed times this
    function smear(c, a, b, time) {
        // Motion blur while a card flies. It has its own movement, so it always ends sharp.
        const amount = shutter() * 7.5, air = c.parent;
        if (amount <= 0 || air.amount > 0) return;
        const still = (p, w, q, v) => Math.abs(w - v) < 1 ? p + w / 2 : p + w * (q - p) / (w - v);
        air.middle = Qt.vector2d(still(a.x, a.w, b.x, b.w) / m.width, still(a.y, a.h, b.y, b.h) / m.height);
        air.amount = amount;
        m.tween(time, m.quad, k => { if (m.alive(air)) air.amount = amount * (1 - k); });
    }
    function lerp(a, b, k) { return { x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k, w: a.w + (b.w - a.w) * k, h: a.h + (b.h - a.h) * k }; }
    function fly(c, a, b, time) {
        place(c, a);
        smear(c, a, b, time);
        flight.push(m.tween(time, m.cubic, k => { if (m.alive(c)) place(c, lerp(a, b, k)); }));       // the card may be replaced on the way
    }
    function fade(o, a, b, time, done) { o.opacity = a; flight.push(m.tween(time, m.cubic, k => { if (m.alive(o) || o.dead === undefined) o.opacity = a + (b - a) * k; }, done)); }
    function killFlight() { for (const t of flight) t.kill(); flight = null; }
    function arr(a) { return { x: a[0], y: a[1], w: a[2], h: a[3] }; }
    function slotRect(i) { return arr(split.zoom && split.sel === i ? split.full : split.rects[i]); }
    function freeSide() { return split.ids[0] === "" ? 0 : 1; }
    function dropPair() {
        choosing = false;
        for (const c of pair) drop(c);
        pair = [null, null];
        closePicker();
        if (mark) mark.visible = false;
    }
    function syncSplit(was) {
        show(card, !split);
        if (!split) { dropPair(); return; }
        for (let i = 0; i < 2; i++) {
            if (split.ids[i] === "") continue;
            const a = m.appFor(split.cls[i]);
            if (pair[i] && (pair[i].info.app !== a || a.id === undefined)) { drop(pair[i]); setPair(i, null); }
            if (!pair[i]) setPair(i, makeCard(a, split.titles[i]));
            const c = pair[i];
            c.sub = ""; show(c, true); c.opacity = 1;
            place(c, arr(split.rects[i]));
        }
        if (split.pending) {
            mark.visible = false;
            if (picker && pickerSide !== freeSide()) {
                closePicker();
                for (let i = 0; i < 2; i++) if (pair[i] && split.ids[i] === "") { drop(pair[i]); setPair(i, null); }
            }
            if (!picker && !choosing) openPicker();
            return;
        }
        closePicker();
        choosing = false;
        const to = slotRect(split.sel);
        if (markMove) { markMove.kill(); markMove = null; }
        if (mark.visible && was && !dividing) {
            // Keep pace with the window, which grows or shrinks over the same time.
            const from = mark.r;
            markMove = m.tween(was.zoom !== split.zoom ? 0.26 : 0.12, m.cubic, k => mark.r = lerp(from, to, k));
        } else { mark.r = to; mark.visible = true; }
    }
    function closePicker() { if (picker) { m.free(picker); picker = null; } }
    function openPicker() {
        const r = arr(split.rects[freeSide()]);
        pickerSide = freeSide();
        const p = boxC.createObject(m.pages.stage, { x: r.x, y: r.y, width: r.w, height: r.h, opacity: 0 });
        picker = p;
        m.words(p, L.t("となりに並べるアプリを選んでください"), null, 28, true, { x: 16, base: 47 });
        const choices = m.windows.filter(w => !split.ids.includes(w.id)).map(w => [w.app, m.nameOf(w), w.id]);
        for (const id of m.cfg.pins) if (m.byId[id] && !m.windowsOf(id).length) choices.push([m.byId[id], m.byId[id].name, ""]);
        const cols = Math.max(1, Math.trunc((r.w + 4) / 230));
        choices.slice(0, cols * 4).forEach((c, i) => {
            const o = m.thing(p, "cell", c[1], "", { early: true, focusable: false, selected: c[2] !== "", x: 12 + i % cols * 230, y: 84 + Math.floor(i / cols) * 220, width: 214, height: 204 });
            o.pressed = () => pick(o, c[0], c[1], c[2]);
            if (c[0].id !== undefined) m.setIcon(o, c[0]);
        });
        m.tween(0.25, m.line, k => { if (m.alive(p)) p.opacity = k; });
    }
    function pick(it, a, title, id) {
        const from = m.rect(it), side = freeSide();
        picker.visible = false;             // stays allocated so that it is not opened again
        setPair(side, makeCard(a, title));
        const c = pair[side], keep = flight;
        flight = [];
        fly(c, from, arr(split.rects[side]), 0.24);
        flight = keep;
        bringSecond(c, a, id);
    }
    function bringSecond(c, a, id) {
        const mine = ++n;
        if (id) { m.after(0.24, () => m.link.cmd("activate:" + id)); return; }
        if (a.kind === "steam") m.api(["launch-steam", a.appid]); else m.api(["launch", a.path]);
        m.after(1.2, () => { if (m.alive(c) && split && split.pending) c.sub = L.t("開いています…"); });
        m.after(1.2 + (a.kind === "steam" ? 60 : 15), () => { if (mine === n && split && split.pending) m.link.cmd("unsplit"); });
    }
    function pressedRect() {
        const f = m.focusItem;
        return m.alive(f) && ["tile", "cell", "task", "file"].includes(f.kind) ? m.rect(f) : middleRect();
    }
    function fadeDockIn() { fade(dock, 0, 1, 0.24); for (const i of dockItems) fade(i, 0, 1, 0.24); }
    function openBeside(a, title, id) {
        // From home: the app used last goes left, the pressed tile grows into the right half.
        m.ctrl = false;
        let left = null;
        for (const r of m.recent.concat(m.windows.map(w => w.id))) if (!left && r !== id) left = m.windows.find(w => w.id === r) ?? null;
        if (!left) {
            // Nothing to pair with yet: open it, then offer the choice for the other side.
            wantSplit = true;
            if (id) m.switchTo(id); else m.launch(a);
            return;
        }
        const from = pressedRect(), old = m.pages[m.page];
        dropPair();
        split = null; id_ = "";
        setCard(left.app, left.title);
        show(card, false);
        m.go("stage");
        fillDock();
        mark.visible = false;
        choosing = true;
        const f = area(), w = (f.w - 16) / 2;
        pair = [makeCard(left.app, left.title), makeCard(a, title)];
        place(pair[0], { x: f.x, y: f.y, w: w, h: f.h });
        old.visible = true; old.locked = true;
        flight = [];
        fly(pair[1], from, { x: f.x + w + 16, y: f.y, w: w, h: f.h }, 0.24);
        fade(pair[0], 0, 1, 0.2);
        fade(old, 1, 0, 0.18);
        fadeDockIn();
        const second = pair[1];
        m.after(0.26, () => {
            old.locked = false; old.opacity = 1;
            if (m.page !== "stage") return;
            old.visible = false;
            m.link.cmd("beside:" + left.id);
            bringSecond(second, a, id);
        });
    }
    function open(a, title, id) {
        // The pressed tile grows into the place where the app will appear.
        id = id ?? "";
        const f = m.focusItem, now = m.home.now;
        let from = pressedRect();
        if (m.page === "home" && id && id === m.home.nowId && now && !(m.alive(f) && f.kind === "tile" && f.info === a)) from = m.rect(now);      // called back with Super, whatever is selected
        const old = m.pages[m.page];
        n++;
        id_ = ""; title_ = title;
        setCard(a, title);
        m.go("stage");
        fillDock();
        old.visible = true; old.locked = true;
        mark.visible = false;
        let to = area();
        const slot = id && split ? split.ids.indexOf(id) : -1;
        pair.forEach((c, i) => { if (c) show(c, slot >= 0 && i !== slot); });
        if (slot >= 0) to = arr(split.rects[slot]);
        flight = [];
        fly(card, from, to, fly_);
        const other = slot >= 0 ? pair[1 - slot] : null;
        if (other) { place(other, arr(split.rects[1 - slot])); fade(other, 0, 1, 0.24); }
        fade(old, 1, 0, 0.18);
        fadeDockIn();
        // go() may end the flight, so the page is made usable again independently.
        m.after(fly_ + 0.05, () => { old.locked = false; if (m.page === "stage") old.visible = false; old.opacity = 1; });
    }
    function leave(returning) {
        // Each app on stage shrinks into the first tile; one that was closed into its own, if it has one.
        n++;
        wantSplit = false;
        const leaving = [];                 // [card, rect]
        if (!split || split.pending) {
            leaving.push([card, split ? arr(split.rects[1 - freeSide()]) : m.bigs[id_] ? { x: 0, y: 0, w: m.width, h: m.height } : area()]);
            show(card, true);
            for (const c of pair) if (c) show(c, false);
        } else {
            show(card, false);
            for (const i of [1 - split.sel, split.sel]) if (pair[i]) {
                const on = !split.zoom || i === split.sel;
                show(pair[i], on);
                if (on) leaving.push([pair[i], slotRect(i)]);
            }
        }
        closePicker();
        mark.visible = false;
        const dest = returning && m.cameFrom ? m.cameFrom : "home";
        m.cameFrom = "";
        if (returning && id_) {
            // Closed, though the list of windows may not say so yet.
            m.recent = m.recent.filter(r => r !== id_);
            m.windows = m.windows.filter(w => w.id !== id_);
            m.home.markRunning();
            id_ = "";
        }
        m.pages[dest].locked = false;
        m.go(dest);
        caption("");
        id_ = "";
        const st = m.pages.stage;
        st.visible = true;
        flight = [];
        for (const [c, from] of leaving) {
            const now = m.home.now;
            const target = dest === "home" ? (returning || !now ? tileOf(c.info.app) : now) : null;
            if (target) { m.quiet = true; m.grab(target); }
            if (target && target === now) {
                // Its band comes once the card, which has none, has landed.
                target.band = 0;
                m.tween(0.16, m.line, k => { if (m.alive(target)) target.band = k; }, null, fly_);
            }
            c.sub = ""; c.opacity = 1;
            fly(c, from, homeRect(target), fly_);
            if (!target) fade(c, 1, 0, fly_);
        }
        fade(dock, 1, 0, 0.15);
        for (const i of dockItems) fade(i, 1, 0, 0.15);
        flight.push(m.tween(fly_, m.line, () => {}, () => { flight = null; st.visible = m.page === "stage"; dock.opacity = 1; }));
    }
    function fillDock() {
        for (const i of dockItems) m.free(i);
        const made = [], on = m.page === "stage", y = m.height - bar + 10;
        if (on) dock.opacity = 1;           // otherwise it is fading away
        const add = (x, title, icon, w, press) => {
            const i = m.thing(m.pages.stage, "dock", title, icon, { focusable: false, x: x, y: y, width: w, height: 64, opacity: on ? 1 : 0 });
            i.z = 4;
            i.pressed = press;
            made.push(i);
            return i;
        };
        add(20, L.t("ホーム"), "home", 160, () => { m.cameFrom = ""; if (!id_) leave(true); else m.link.cmd("home"); });
        let x = 210;
        const two = !!split, right = m.width - (two ? 718 : 518) - (m.cursorOn ? 78 : 0);
        let order = m.windows;
        if (two) {
            // The pair comes first, left app on the left.
            order = m.windows.filter(w => split.ids.includes(w.id)).sort((p, q) => split.ids.indexOf(p.id) - split.ids.indexOf(q.id)).concat(m.windows.filter(w => !split.ids.includes(w.id)));
        }
        for (const w of order) {
            const sel = w.id === id_, wide_ = sel || two && split.ids.includes(w.id), name = m.nameOf(w);
            const wide = wide_ ? Math.min(300, 92 + Host.width(true, name, 24)) : 68;
            if (x + wide > right) break;
            const i = add(x, wide_ ? name : "", "", wide, () => {
                if (wide_ && two) pillDrag = [w.id, m.pointer.x];
                if (w.id === id_) return;
                m.cameFrom = "";
                if (m.ctrl && !two && id_) { choosing = true; m.link.cmd("split"); }
                m.link.cmd("activate:" + w.id);
            });
            i.selected = sel; i.running = wide_; i.sub = name;
            if (w.app.id !== undefined) m.setIcon(i, w.app);
            x += wide + 10;
        }
        if (two) add(m.width - 418, L.t("1つに戻す"), "single", 210, () => m.link.cmd("unsplit"));
        else if (id_) {
            add(m.width - 498, L.t("2つ並べる"), "split", 210, () => m.link.cmd("split"));
            add(m.width - 278, "", "max", 68, () => m.link.cmd("max"));
        }
        if (m.cursorOn) add(m.width - (two ? 792 : 592), "", "gamepad", 68, () => m.link.cmd("cursor")).lit = true;
        add(m.width - 200, "", m.stat.muted ? "mute" : "sound", 68, () => m.link.cmd("quick"));
        dockItems = made;
        redrawDock();
    }
}
