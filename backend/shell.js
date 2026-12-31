// Tile Home shell, running inside KWin while Tile Home is open.
// It keeps application windows inside the Tile Home frame so that switching
// between home and an app feels like one continuous place.
const GAP = 12;      // canvas px around an app; must match main.gd
const BAR = 84;      // canvas px of the bottom bar; must match main.gd
const RESUME = null;  // what remember() noted, when shell.py has to start this script again
let home = true;     // home is showing (otherwise an app is)
let paused = false;  // the plain KDE desktop is showing
let cur = null, curId = "", prevId = "", curSince = 0;
// Two apps side by side. slots[1] is null while the user is still choosing.
const SPLIT_GAP = 16;
let ratio = 0.5;      // share of the left app
let dividing = false; // the line between the two is being dragged
let split = false, zoom = false, sel = 0, slots = [null, null];
const big = RESUME ? RESUME.big : {};      // apps the user maximized: they cover the whole screen, bar included
const bornAt = {};
let osk = false;      // the on-screen keyboard is open
let floatOn = false;
let hoverSlot = -1, hoverFrom = {x: 0, y: 0};
let inside = "";     // Tile Home's own page (files, photos) that Alt+Tab offers like an app
let goneAt = 0;
const saved = RESUME ? RESUME.saved : {};    // window id -> look before Tile Home changed it
const tracked = {};
const lifted = {};   // dialogs kept in front

// KWin's own "drag to a screen edge" tiling would fight with the frame.
const edges = RESUME ? RESUME.edges : {tile: options.electricBorderTiling, max: options.electricBorderMaximize};
options.electricBorderTiling = false;
options.electricBorderMaximize = false;

function id(w) { return String(w.internalId); }
function isHome(w) { return w && w.normalWindow && w.resourceClass === "Tile Home"; }
function isApp(w) { return w && w.managed && w.pid > 0 && !w.popupWindow && w.normalWindow && !w.skipTaskbar && !w.transient && !isHome(w); }
function homeWindow() { return workspace.windowList().find(isHome); }
function emit(o) { callDBus("org.tilehome.Shell", "/Shell", "org.tilehome.Shell", "Event", JSON.stringify(o)); }

// Noted outside after every change, so that a restart goes unseen: the same app in front, the same
// pair, and every window still gets back the look it had before Tile Home.
let noted = "", noting = false;
function remember() {
    if (noting) return;
    noting = true;
    later(80, () => {
        noting = false;
        const s = JSON.stringify({ev: "keep", front: home || paused ? "" : curId, paused: paused, ratio: ratio, sel: sel, zoom: zoom,
                                  slots: split && !pending() ? slots.map(id) : [], big: big, saved: saved, edges: edges});
        if (s === noted) return;
        noted = s;
        callDBus("org.tilehome.Shell", "/Shell", "org.tilehome.Shell", "Event", s);
    });
}

function comeBack() {
    if (!RESUME) return false;
    for (const k in saved) if (!find(k)) delete saved[k];
    for (const k in big) if (!find(k)) delete big[k];
    if (RESUME.paused) { paused = true; home = false; cover(false); emit({ev: "desktop"}); return true; }
    const w = find(RESUME.front);
    if (!w || !isApp(w) || w.minimized) return false;
    const two = RESUME.slots.map(find);
    if (two.length === 2 && two[0] && two[1]) { split = true; slots = two; ratio = RESUME.ratio; }
    home = false;
    enter(w, true);
    if (split && RESUME.zoom) toggleZoom();
    workspace.activeWindow = w;
    return true;
}

function screen() {
    const h = homeWindow();
    return (h ? h.output : workspace.activeScreen).geometry;
}
function scale() { return Math.min(screen().width / 1920, screen().height / 1080); }

function frame() {
    const g = screen(), k = scale();
    return {x: g.x + Math.round(GAP * k), y: g.y + Math.round(GAP * k),
            width: g.width - Math.round(2 * GAP * k), height: g.height - Math.round((GAP + BAR) * k)};
}

function slotOf(w) { return split && w ? slots.findIndex(s => s && id(s) === id(w)) : -1; }
function pending() { return split && (!slots[0] || !slots[1]); }

function half(i) {
    const f = frame(), gap = Math.round(SPLIT_GAP * scale()), total = f.width - gap;
    const min = slots.map(w => w && !w.deleted ? w.minSize.width : 0);
    let left = Math.max(Math.round(total * ratio), min[0]);   // unless an app needs more
    if (total - left < min[1]) left = Math.max(min[0], total - min[1]);
    return i === 0 ? {x: f.x, y: f.y, width: left, height: f.height}
                   : {x: f.x + left + gap, y: f.y, width: total - left, height: f.height};
}

function frameFor(w) {
    if (big[id(w)]) { const g = screen(); return {x: g.x, y: g.y, width: g.width, height: g.height}; }
    const i = slotOf(w);
    return i < 0 || (zoom && i === sel) ? frame() : half(i);
}

function floating() {
    // Buttons that appear in the top right corner of the app in use.
    const on = !home && !paused && !!cur && !cur.fullScreen && !pending();
    if (on !== floatOn) { floatOn = on; emit({ev: "float", on: on}); }
}

function setBig(w, on) {
    remember();
    if (on) big[id(w)] = true; else delete big[id(w)];
    if ((w.maximizeMode === 3) !== on) w.setMaximize(on, on);
    workspace.raiseWindow(w);
    embed(w);
    if (id(w) === curId) { floating(); stage(w); }
    if (split) layout();
}

function swap() {
    slots = [slots[1], slots[0]];
    sel = 1 - sel;
    ratio = 1 - ratio;            // each app keeps its width
    hoverSlot = -1;
    noteCursor();
}

function layout() {
    floating();
    remember();
    if (!split) { emit({ev: "layout", ids: []}); return; }
    const g = screen(), k = scale();
    const c = r => [(r.x - g.x) / k, (r.y - g.y) / k, r.width / k, r.height / k];
    emit({ev: "layout", ids: slots.map(w => w ? id(w) : ""), sel: sel, zoom: zoom, pending: pending(), dividing: dividing,
          line: !home && !paused && !zoom && !pending() && !slots.some(w => w.fullScreen || big[id(w)]),
          cls: slots.map(w => w ? String(w.desktopFileName || w.resourceClass) : ""),
          titles: slots.map(w => w ? w.caption : ""), rects: [c(half(0)), c(half(1))], full: c(frame())});
}

function endSplit() {
    if (!split) return;
    split = false;
    dividing = false;
    ratio = 0.5;
    zoom = false;
    sel = 0;
    slots = [null, null];
    layout();
}

// A file dragged from an app onto the bar brings Tile Home forward too, already while it hovers.
// Scripts cannot see the button, but the pointer has only just come to the bar then.
let pointerAt = 0;
workspace.cursorPosChanged.connect(() => { pointerAt = Date.now(); });
function draggedHere() {
    if (Date.now() - pointerAt > 1200) return false;
    const p = workspace.cursorPos;
    return ![cur, split ? slots[1 - sel] : null].some(w => {
        if (!w) return false;
        const g = w.frameGeometry;
        return p.x >= g.x && p.x < g.x + g.width && p.y >= g.y && p.y < g.y + g.height;
    });
}

function raiseStage() {
    // Home goes in front of every app that is not on stage, then the stage on top.
    const h = homeWindow();
    if (h) workspace.raiseWindow(h);
    if (split && slots[1 - sel]) workspace.raiseWindow(slots[1 - sel]);
    if (cur) workspace.raiseWindow(cur);
}

function startSplit(side) {
    // The current app takes one side; the user picks the other one next.
    delete big[curId];
    floating();
    split = true;
    zoom = false;
    sel = side;
    slots = side === 0 ? [cur, null] : [null, cur];
    raiseStage();
    embed(cur);
    layout();
}

// Dragging the only app on stage sideways puts it on that side.
let dragFrom = 0, dragSide = -1;

function dragTo(side) {
    // The freed side shows the choices right away; dragging back takes it all back.
    if (side === dragSide) return;
    dragSide = side;
    if (side < 0) endSplit();
    else if (!split) startSplit(side);
    else {
        swap();
        layout();
    }
}

function toggleZoom() {
    if (!split || pending() || home || paused) return;
    if (big[id(slots[sel])]) { setBig(slots[sel], false); return; }
    zoom = !zoom;
    workspace.raiseWindow(slots[sel]);
    embed(slots[sel]);
    if (workspace.activeWindow !== slots[sel]) workspace.activeWindow = slots[sel];
    noteCursor();
    layout();
}

function noteCursor() { hoverFrom = {x: workspace.cursorPos.x, y: workspace.cursorPos.y}; }

function hover() {
    if (!split || osk || dividing || zoom || home || paused || pending() || big[curId] || slots.some(w => w.move || w.resize)) return;
    const p = workspace.cursorPos;
    const i = slots.findIndex(w => { const g = w.frameGeometry; return p.x >= g.x && p.x < g.x + g.width && p.y >= g.y && p.y < g.y + g.height; });
    const entered = i !== hoverSlot;
    hoverSlot = i;
    if (i < 0 || i === sel) return;
    // After Alt+Tab a nudge of the mouse must not undo the choice.
    if (!entered && Math.abs(p.x - hoverFrom.x) + Math.abs(p.y - hoverFrom.y) < 60) return;
    // Leave dialogs, open menus and full-screen video alone (our own overlays have no class).
    if (slotOf(workspace.activeWindow) < 0 || slots.some(w => w.fullScreen)) return;
    if (workspace.stackingOrder.some(w => w.popupWindow && !w.deleted && String(w.resourceClass) !== "")) return;
    workspace.activeWindow = slots[i];
}

function embed(w) {
    if (paused || w.move || w.resize) return;
    remember();
    const g = w.frameGeometry, k = id(w);
    if (w.fullScreen) {
        // Only the one in use is in front by itself: with the search bar open, home would cover it.
        if (!saved[k]) saved[k] = {border: w.noBorder, above: w.keepAbove, max: 0, x: g.x, y: g.y, width: g.width, height: g.height};
        w.keepAbove = true;
        return;
    }
    if (!saved[k]) saved[k] = {border: w.noBorder, above: w.keepAbove, max: w.maximizeMode, x: g.x, y: g.y, width: g.width, height: g.height};
    if (!w.noBorder) w.noBorder = true;
    w.keepAbove = true;
    if (w.tile) w.tile = null;
    if (w.maximizeMode && !big[k]) w.setMaximize(false, false);
    const f = frameFor(w);
    let width = f.width, height = f.height;
    if (!w.resizeable) { width = g.width; height = g.height; }
    if (w.maxSize.width > 0) width = Math.min(width, w.maxSize.width);
    if (w.maxSize.height > 0) height = Math.min(height, w.maxSize.height);
    const x = f.x + Math.max(0, Math.round((f.width - width) / 2));
    const y = f.y + Math.max(0, Math.round((f.height - height) / 2));
    if (g.x !== x || g.y !== y || g.width !== width || g.height !== height)
        w.frameGeometry = Object.assign({}, g, {x: x, y: y, width: width, height: height});
}

const refused = {};   // how often an app took itself out of the front layer
function hold(w) {
    // X11 apps (Electron ones above all) reset "keep above" while they open, which would leave
    // them behind home for good: focused, but unseen.
    const k = id(w);
    if (paused || w.deleted || w.keepAbove || !(saved[k] || lifted[k]) || (refused[k] || 0) > 20) return;
    refused[k] = (refused[k] || 0) + 1;
    w.keepAbove = true;
    if (home) { const h = homeWindow(); if (h) workspace.raiseWindow(h); return; }
    raiseStage();
    if (lifted[k]) workspace.raiseWindow(w);
}

function holdOn(w) {
    w.keepAboveChanged.connect(() => { if (!w.keepAbove) later(0, () => hold(w)); });
    for (const ms of [300, 1500]) later(ms, () => hold(w));
}

function restoreAll() {
    for (const w of workspace.windowList()) {
        if (lifted[id(w)]) { delete lifted[id(w)]; w.keepAbove = false; }
        const s = saved[id(w)];
        if (!s) continue;
        delete saved[id(w)];
        if (w.fullScreen) { w.keepAbove = s.above; continue; }
        if (big[id(w)]) { delete big[id(w)]; w.setMaximize(false, false); }
        w.noBorder = s.border;
        w.keepAbove = s.above;
        w.frameGeometry = Object.assign({}, w.frameGeometry, {x: s.x, y: s.y, width: s.width, height: s.height});
        if (s.max) w.setMaximize((s.max & 1) !== 0, (s.max & 2) !== 0);
    }
}

function cover(on) {
    // KDE panels sit in the "above" layer. Tile Home joins that layer and is raised
    // over them; the panels themselves and their settings are left alone.
    const h = homeWindow();
    if (h) { h.keepAbove = on; h.skipSwitcher = on && !home && !inside; }
}

function stage(w) {
    emit({ev: "stage", id: id(w), cls: String(w.desktopFileName || w.resourceClass), title: w.caption, full: w.fullScreen, big: !!big[id(w)]});
}

function enter(w, force) {
    if (!force && id(w) === curId && !home && cur) return;   // focus came back after a click on the bar
    const wasHome = home;
    if (split) {
        let i = slotOf(w);
        if (i < 0 && wasHome) endSplit();          // another app was chosen from home
        else {
            if (i < 0) {                           // a third app takes the place beside the current one
                i = pending() ? (slots[0] ? 1 : 0) : 1 - sel;
                slots[i] = w;
            }
            sel = i;
        }
    }
    if (id(w) !== curId) { prevId = curId; curSince = Date.now(); }
    cur = w;
    curId = id(w);
    if (home) {
        home = false;
        cover(true);
    }
    if (split) for (const m of slots) if (m) embed(m);
    embed(w);
    raiseStage();
    noteCursor();
    layout();
    floating();
    stage(w);
}

function leaveSlot(i) {
    // One of the pair is gone: the other gets the whole frame.
    const other = slots[1 - i];
    endSplit();
    if (home) return;
    if (other && !other.deleted) {
        enter(other, true);
        workspace.activeWindow = other;
    } else goHome(true);
}

function goHome(closed) {
    remember();
    if (pending()) endSplit();
    paused = false;
    home = true;
    cur = null;
    floating();
    cover(true);
    const h = homeWindow();
    if (h) {
        h.minimized = false;
        workspace.raiseWindow(h);
        workspace.activeWindow = h;
    }
    emit({ev: "home", closed: closed === true});
    if (split) { zoom = false; layout(); }
}

function later(ms, fn) {
    const t = new QTimer();
    t.singleShot = true;
    t.interval = ms;
    t.timeout.connect(fn);
    t.start();
}

function fillScreen(w) {
    // An app that asks for full screen while opening can end up with the frame size
    // requested by embed(); once things settle, give it the whole screen.
    later(150, () => {
        if (!w || !w.managed || !w.fullScreen) return;
        const o = w.output.geometry, g = w.frameGeometry;
        if (g.width !== o.width || g.height !== o.height)
            w.frameGeometry = Object.assign({}, g, {x: o.x, y: o.y, width: o.width, height: o.height});
    });
}

function track(w) {
    if (tracked[id(w)]) return;
    tracked[id(w)] = true;
    holdOn(w);
    w.fullScreenChanged.connect(() => {
        floating();
        if (paused) { if (w.active) front(w); return; }
        if (w.fullScreen) fillScreen(w);
        if (!paused && !home && (id(w) === curId || slotOf(w) >= 0)) { embed(w); if (id(w) === curId) stage(w); if (split) layout(); } });
    w.maximizedChanged.connect(() => {
        if (paused || !saved[id(w)]) return;
        const k = id(w);
        // Apps that remember being maximized ask for it while opening; that is not the user.
        const byUser = Date.now() - (bornAt[k] || 0) > 1500 && !home && (k === curId || slotOf(w) >= 0);
        if (w.maximizeMode === 3 && !big[k] && byUser) {
            if (k !== curId) workspace.activeWindow = w;
            setBig(w, true);
        } else if (w.maximizeMode !== 3 && big[k]) setBig(w, false);
        else embed(w);
    });
    w.interactiveMoveResizeStarted.connect(() => { dragFrom = workspace.cursorPos.x; dragSide = -1; });
    w.interactiveMoveResizeStepped.connect(() => {
        if (!paused && !home && w.move && id(w) === curId && (!split || dragSide >= 0)) {
            const dx = workspace.cursorPos.x - dragFrom, far = 120 * scale();
            dragTo(dx < -far ? 0 : dx > far ? 1 : -1);
            return;
        }
        // Dragging an app over to the other side makes the two trade places.
        if (paused || home || zoom || !split || pending() || !w.move) return;
        const i = slotOf(w);
        if (i < 0) return;
        const other = half(1 - i), x = workspace.cursorPos.x;
        if (x >= other.x && x < other.x + other.width) {
            swap();
            embed(slots[i]);
            layout();
        }
    });
    w.interactiveMoveResizeFinished.connect(() => {
        dragSide = -1;
        if (paused || !saved[id(w)]) return;
        embed(w);
        later(60, () => { if (!paused && saved[id(w)]) embed(w); });   // after KWin's edge snapping
    });
    w.minimizedChanged.connect(() => {
        if (paused || home || !w.minimized || (id(w) !== curId && slotOf(w) < 0)) return;
        goHome();
        w.minimized = false;    // it waits behind home, like every other app
    });
}

function guardHome(h) {
    // Home is the floor everything stands on; only the "desktop" button puts it away.
    if (tracked[id(h)]) return;
    tracked[id(h)] = true;
    // While something is dragged over the bar KWin raises home by itself, again and again.
    h.stackingOrderChanged.connect(() => {
        if (home || paused || !cur || cur.deleted || h.stackingOrder < cur.stackingOrder) return;
        later(20, () => { if (!home && !paused && cur && !cur.deleted && h.stackingOrder > cur.stackingOrder) raiseStage(); });
    });
    h.minimizedChanged.connect(() => { if (!paused && h.minimized) { h.minimized = false; if (home) goHome(); else raiseStage(); } });
}

function hush(w) {
    // Tile Home shows volume and notifications itself; KDE's own ones stay unseen.
    if (!w || !/plasmashell$/.test(w.resourceClass) || !(w.onScreenDisplay || w.notification || w.criticalNotification)) return false;
    // Plasma rearranges its popups now and then: an unseen one must never sit where people click.
    const away = () => {
        if (!paused && !w.deleted && !w.onScreenDisplay && w.x > -3000)
            w.frameGeometry = Object.assign({}, w.frameGeometry, {x: -4000, y: -4000});
    };
    w.opacity = paused ? 1 : 0;
    away();
    if (!tracked[id(w)]) {
        tracked[id(w)] = true;
        w.frameGeometryChanged.connect(away);
    }
    return true;
}

function front(w) {
    if (w && w.normalWindow) emit({ev: "front", id: id(w), cls: String(w.desktopFileName || w.resourceClass), full: w.fullScreen});
}

function added(w) {
    if (hush(w)) return;
    if (isHome(w)) { guardHome(w); goHome(); return; }
    if (!isApp(w)) {
        // Dialogs must stay in front of the app they belong to.
        if (!paused && (w.dialog || w.transient) && w.managed && w.pid > 0 && !w.popupWindow && !w.keepAbove) {
            w.keepAbove = true;
            lifted[id(w)] = true;
            holdOn(w);
        }
        return;
    }
    bornAt[id(w)] = Date.now();
    track(w);
    if (!paused) { if (!split) embed(w); workspace.activeWindow = w; }
    emit({ev: "list"});
}

function activated(w) {
    if (paused) front(w);
    if (paused || !w) return;
    // When an app is closed or minimized KWin brings up the next window (or home) by
    // itself. removed() and minimizedChanged decide what to show instead.
    if (!home && cur && id(w) !== curId && (cur.deleted || cur.minimized)) return;
    if (isHome(w)) {
        // A click on the bottom bar: hand focus straight back to the app.
        // Alt+Tab to an open page looks the same from here, so Tile Home is asked which it was.
        if (!home && cur) {
            raiseStage();
            workspace.activeWindow = cur;
            // Not when KWin only brought it up because a window, such as a dialog, has closed.
            if (inside && !draggedHere()) later(80, () => { if (Date.now() - goneAt > 250) emit({ev: "chosen"}); });
        }
        else if (!home) goHome();
    } else if (isApp(w)) {
        track(w);
        enter(w);
    }
}

function removed(w) {
    const k = id(w);
    if (saved[k]) remember();
    if (w.pid > 0 && !w.popupWindow) goneAt = Date.now();
    delete saved[k];
    delete big[k];
    delete bornAt[k];
    delete tracked[k];
    delete lifted[k];
    delete refused[k];
    if (isHome(w) || !w.normalWindow) return;
    if (slotOf(w) >= 0) { leaveSlot(slotOf(w)); emit({ev: "list"}); return; }
    // KWin may already have activated some other window; closing an app returns home.
    if (!paused && !home && (k === curId || (k === prevId && Date.now() - curSince < 250))) goHome(true);
    emit({ev: "list"});
}

function find(k) { return workspace.windowList().find(w => id(w) === k); }

// While the gamepad drives the pointer: tell it when the pointer reaches an edge of the screen.
let rimOn = false, rimX = 0, rimY = 0;
function rim() {
    const p = workspace.cursorPos, s = workspace.virtualScreenSize;
    const side = (v, size) => v <= 1 ? -1 : v >= size - 2 ? 1 : 0;
    const x = side(p.x, s.width), y = side(p.y, s.height);
    if (x === rimX && y === rimY) return;
    rimX = x;
    rimY = y;
    emit({ev: "rim", x: x, y: y});
}

function setRatio(r) {
    if (!split || pending() || zoom || home || !(r > 0 && r < 1)) return;
    ratio = Math.max(0.2, Math.min(0.8, r));
    slots.forEach(w => embed(w));
    layout();
}

let closedAt = 0;
function command(c) {
    const i = c.indexOf(":"), name = i < 0 ? c : c.slice(0, i), arg = i < 0 ? "" : c.slice(i + 1);
    if (name === "home") goHome();
    else if (name === "open") { inside = arg; if (!paused) cover(true); }
    else if (name === "osk") osk = arg === "1";
    else if (name === "rim") {
        if ((arg === "1") === rimOn) return;
        rimOn = !rimOn;
        rimX = rimY = 0;
        if (rimOn) { workspace.cursorPosChanged.connect(rim); rim(); } else workspace.cursorPosChanged.disconnect(rim);
    }
    else if (name === "toggle") {
        if (!paused && home && isHome(workspace.activeWindow)) emit({ev: "again"});
        else goHome();
    } else if (name === "activate") {
        const w = find(arg);
        if (w) {
            paused = false;
            w.minimized = false;
            if (workspace.activeWindow === w) enter(w); else workspace.activeWindow = w;
            workspace.raiseWindow(w);
        }
    } else if (name === "close") {
        const w = find(arg);
        if (w) w.closeWindow();
    } else if (name === "max") {
        if (cur && !home && !cur.fullScreen) setBig(cur, !big[curId]);
    } else if (name === "down") {
        if (cur && !home && !cur.fullScreen && big[curId]) setBig(cur, false); else goHome();
    } else if (name === "pair") {
        if (!home) command(split ? "unsplit" : "split");
    } else if (name === "ratio") {
        const [value, end] = arg.split(",");
        dividing = end !== "1";
        setRatio(Number(value));
    } else if (name === "nudge") {
        setRatio(Math.round((ratio + Number(arg) * 0.05) * 20) / 20);
    } else if (name === "side") {
        const side = Number(arg);
        if (!cur || home || cur.fullScreen) return;
        if (!split) startSplit(side);
        else if (!zoom && sel !== side) { swap(); slots.forEach(w => w && embed(w)); layout(); }
    } else if (name === "min") {
        goHome();
    } else if (name === "closecur") {
        // A held key must not go on to close the app that takes over.
        const held = Date.now() - closedAt < 700;
        closedAt = Date.now();
        if (cur && !held) cur.closeWindow();
    } else if (name === "enlarge") {
        if (split) toggleZoom(); else command("max");
    } else if (name === "swap") {
        if (split && !pending() && !home) {
            swap();
            slots.forEach(embed);
            layout();
        }
    } else if (name === "beside") {
        // From home: show this app on the left and keep the right side for the next one.
        const w = find(arg);
        if (w) {
            delete big[arg];
            split = true;
            zoom = false;
            sel = 0;
            slots = [w, null];
            if (home) {
                home = false;
                cover(true);
            }
            cur = w;
            curId = arg;
            embed(w);
            raiseStage();
            layout();
            stage(w);
            workspace.activeWindow = w;
        }
    } else if (name === "split") {
        if (cur && !home && !split && !cur.fullScreen) {
            startSplit(0);
        }
    } else if (name === "unsplit") {
        if (split) {
            const keep = zoom || pending() ? slots[sel] : slots[0];
            endSplit();
            if (!home) { enter(keep, true); workspace.activeWindow = keep; }
        }
    } else if (name === "zoom") {
        toggleZoom();
    } else if (name === "desktop") {
        endSplit();
        for (const k in big) delete big[k];
        paused = true;
        home = false;
        cur = null;
        restoreAll();
        cover(false);
        remember();
        for (const w of workspace.windowList()) if (w.minimizable) w.minimized = true;
        emit({ev: "desktop"});
    } else if (name === "quit") {
        options.electricBorderTiling = edges.tile;
        options.electricBorderMaximize = edges.max;
        paused = true;
        restoreAll();
        cover(false);
        emit({ev: "bye"});
    }
}

function pump() {
    callDBus("org.tilehome.Shell", "/Shell", "org.tilehome.Shell", "Next", c => {
        if (c) { try { command(String(c)); } catch (e) { print("tile-home: " + e); } }
        if (c !== "quit") pump();
    });
}

for (const w of workspace.windowList()) hush(w);
workspace.windowAdded.connect(added);
workspace.windowRemoved.connect(removed);
workspace.windowActivated.connect(activated);
workspace.cursorPosChanged.connect(hover);
// Another resolution, turn or size of text: every app gets its place anew. KWin moves windows itself first.
let resized = 0;
workspace.virtualScreenSizeChanged.connect(() => {
    const n = ++resized;
    for (const ms of [50, 400]) later(ms, () => {
        if (paused || n !== resized) return;
        for (const w of workspace.windowList()) if (isApp(w) && saved[id(w)] && !w.minimized) embed(w);
        if (!home && cur) raiseStage();
        layout();
    });
});
for (const w of workspace.windowList()) if (isApp(w)) track(w); else if (isHome(w)) guardHome(w);
if (homeWindow() && !comeBack()) goHome();
pump();
