// Tile Home shell, running inside KWin while Tile Home is open.
// It keeps application windows inside the Tile Home frame so that switching
// between home and an app feels like one continuous place.
const GAP = 12;      // canvas px around an app; must match main.gd
const BAR = 84;      // canvas px of the bottom bar; must match main.gd
let home = true;     // home is showing (otherwise an app is)
let paused = false;  // the plain KDE desktop is showing
let cur = null, curId = "", prevId = "", curSince = 0;
const saved = {};    // window id -> look before Tile Home changed it
const tracked = {};
const lifted = {};   // dialogs kept in front

function id(w) { return String(w.internalId); }
function isHome(w) { return w && w.normalWindow && w.resourceClass === "Tile Home"; }
function isApp(w) { return w && w.managed && w.pid > 0 && !w.popupWindow && w.normalWindow && !w.skipTaskbar && !w.transient && !isHome(w); }
function homeWindow() { return workspace.windowList().find(isHome); }
function emit(o) { callDBus("org.tilehome.Shell", "/Shell", "org.tilehome.Shell", "Event", JSON.stringify(o)); }

function frame() {
    const h = homeWindow();
    const g = (h ? h.output : workspace.activeScreen).geometry;
    const k = Math.min(g.width / 1920, g.height / 1080);
    return {x: g.x + Math.round(GAP * k), y: g.y + Math.round(GAP * k),
            width: g.width - Math.round(2 * GAP * k), height: g.height - Math.round((GAP + BAR) * k)};
}

function embed(w) {
    if (paused || w.fullScreen || w.move || w.resize) return;
    const g = w.frameGeometry, k = id(w);
    if (!saved[k]) saved[k] = {border: w.noBorder, above: w.keepAbove, max: w.maximizeMode, x: g.x, y: g.y, width: g.width, height: g.height};
    if (!w.noBorder) w.noBorder = true;
    w.keepAbove = true;
    if (w.maximizeMode) w.setMaximize(false, false);
    const f = frame();
    let width = f.width, height = f.height;
    if (!w.resizeable) { width = g.width; height = g.height; }
    if (w.maxSize.width > 0) width = Math.min(width, w.maxSize.width);
    if (w.maxSize.height > 0) height = Math.min(height, w.maxSize.height);
    const x = f.x + Math.max(0, Math.round((f.width - width) / 2));
    const y = f.y + Math.max(0, Math.round((f.height - height) / 2));
    if (g.x !== x || g.y !== y || g.width !== width || g.height !== height)
        w.frameGeometry = Object.assign({}, g, {x: x, y: y, width: width, height: height});
}

function restoreAll() {
    for (const w of workspace.windowList()) {
        if (lifted[id(w)]) { delete lifted[id(w)]; w.keepAbove = false; }
        const s = saved[id(w)];
        if (!s) continue;
        delete saved[id(w)];
        if (w.fullScreen) { w.keepAbove = s.above; continue; }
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
    if (h) { h.keepAbove = on; h.skipSwitcher = on && !home; }
}

function stage(w) {
    emit({ev: "stage", id: id(w), cls: String(w.desktopFileName || w.resourceClass), title: w.caption, full: w.fullScreen});
}

function enter(w) {
    if (id(w) === curId && !home && cur) return;   // focus came back after a click on the bar
    prevId = curId;
    curSince = Date.now();
    if (home) {
        home = false;
        cover(true);
    }
    cur = w;
    curId = id(w);
    embed(w);
    workspace.raiseWindow(w);
    stage(w);
}

function goHome() {
    paused = false;
    home = true;
    cur = null;
    cover(true);
    const h = homeWindow();
    if (h) {
        h.minimized = false;
        workspace.raiseWindow(h);
        workspace.activeWindow = h;
    }
    emit({ev: "home"});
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
    w.fullScreenChanged.connect(() => {
        if (w.fullScreen) fillScreen(w);
        if (!paused && id(w) === curId && !home) { embed(w); stage(w); } });
    w.maximizedChanged.connect(() => { if (!paused && saved[id(w)]) embed(w); });
    w.interactiveMoveResizeFinished.connect(() => { if (!paused && saved[id(w)]) embed(w); });
    w.minimizedChanged.connect(() => { if (!paused && !home && w.minimized && id(w) === curId) goHome(); });
}

function added(w) {
    if (isHome(w)) { goHome(); return; }
    if (!isApp(w)) {
        // Dialogs must stay in front of the app they belong to.
        if (!paused && (w.dialog || w.transient) && w.managed && w.pid > 0 && !w.popupWindow && !w.keepAbove) {
            w.keepAbove = true;
            lifted[id(w)] = true;
        }
        return;
    }
    track(w);
    if (!paused) { embed(w); workspace.activeWindow = w; }
    emit({ev: "list"});
}

function activated(w) {
    if (paused || !w) return;
    if (isHome(w)) {
        // A click on the bottom bar: hand focus straight back to the app.
        if (!home && cur) { workspace.raiseWindow(cur); workspace.activeWindow = cur; }
        else if (!home) goHome();
    } else if (isApp(w)) {
        track(w);
        enter(w);
    }
}

function removed(w) {
    const k = id(w);
    delete saved[k];
    delete tracked[k];
    delete lifted[k];
    if (isHome(w) || !w.normalWindow) return;
    // KWin may already have activated some other window; closing an app returns home.
    if (!paused && !home && (k === curId || (k === prevId && Date.now() - curSince < 250))) goHome();
    emit({ev: "list"});
}

function find(k) { return workspace.windowList().find(w => id(w) === k); }

function command(c) {
    const i = c.indexOf(":"), name = i < 0 ? c : c.slice(0, i), arg = i < 0 ? "" : c.slice(i + 1);
    if (name === "home") goHome();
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
    } else if (name === "desktop") {
        paused = true;
        home = false;
        cur = null;
        restoreAll();
        cover(false);
        for (const w of workspace.windowList()) if (w.minimizable) w.minimized = true;
        emit({ev: "desktop"});
    } else if (name === "quit") {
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

workspace.windowAdded.connect(added);
workspace.windowRemoved.connect(removed);
workspace.windowActivated.connect(activated);
for (const w of workspace.windowList()) if (isApp(w)) track(w);
if (homeWindow()) goHome();
pump();
