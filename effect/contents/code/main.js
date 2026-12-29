"use strict";
// Loaded by shell.py while Tile Home runs. Apps grow out of the pressed tile, shrink back
// into it, and move visibly whenever they are given a new place.
//
// Tile Home says where the tile is through its window title: "Tile Home >x,y,w,h,ms,blur" while
// opening (where its own card is right now, and how long that still moves) and
// "Tile Home <x,y,w,h,ms,blur" while an app is showing (where to go back to). Positions are
// fractions of its window. Both sides use OutCubic: the rest of an OutCubic motion is
// itself OutCubic, so joining halfway stays in step.
const MOVE = 260, SWAP = 200;
const blurIn = effect.addFragmentShader(Effect.MapTexture, "motion.frag");
const blurOut = effect.addFragmentShader(Effect.MapTexture, "motion.frag");
let above = null;         // apps in front of Tile Home

function isHome(w) { return w.normalWindow && w.windowClass.indexOf("Tile Home") >= 0; }
function isApp(w) { return w.managed && w.normalWindow && !w.popupWindow && !isHome(w); }
function homeWindow() { return effects.stackingOrder.filter(w => !w.deleted && isHome(w)).pop(); }

function clear(w, names) {
    for (const n of names) if (w[n]) { cancel(w[n]); delete w[n]; }
}

function told(sign) {
    const h = homeWindow(), m = h && / ([<>])([-\d.,]+)/.exec(h.caption);
    if (!m || m[1] !== sign) return null;
    const v = m[2].split(",").map(Number), g = h.geometry;
    return {x: g.x + v[0] * g.width, y: g.y + v[1] * g.height, width: v[2] * g.width, height: v[3] * g.height, ms: v[4], blur: v[5] || 0};
}

function inset(g, k) {
    return {x: g.x + g.width * (1 - k) / 2, y: g.y + g.height * (1 - k) / 2, width: g.width * k, height: g.height * k};
}

function travel(w, from, to, ms) {
    const g = w.geometry;
    const at = r => ({value1: r.x + r.width / 2 - g.x - g.width / 2, value2: r.y + r.height / 2 - g.y - g.height / 2});
    return animate({window: w, duration: animationTime(ms), curve: QEasingCurve.OutCubic, animations: [
        {type: Effect.Size, from: {value1: from.width, value2: from.height}, to: {value1: to.width, value2: to.height}},
        {type: Effect.Translation, from: at(from), to: at(to)}]});
}

function smear(w, shader, small, amount, ms) {
    // Motion blur between a small place and the window's own. OutCubic slows down as OutQuad.
    if (!shader || !(amount > 0)) return null;
    const g = w.geometry, e = w.expandedGeometry;
    const still = (a, as, b, bs) => Math.abs(as - bs) < 1 ? a + as / 2 : a + as * (b - a) / (as - bs);
    const x = still(g.x, g.width, small.x, small.width), y = still(g.y, g.height, small.y, small.height);
    effect.setUniform(shader, "focus", [(x - e.x) / e.width, 1 - (y - e.y) / e.height]);
    return animate({window: w, duration: animationTime(ms), animations: [
        {type: Effect.ShaderUniform, fragmentShader: shader, uniform: "amount", from: amount, to: 0, curve: QEasingCurve.OutQuad}]});
}

function fade(w, from, to, ms, curve) {
    return animate({window: w, duration: animationTime(ms), animations: [
        {type: Effect.Opacity, from: from, to: to, curve: curve === undefined ? QEasingCurve.Linear : curve}]});
}

// --- an app comes to the front or goes behind Tile Home

function enter(w) {
    if (w.thOut && Date.now() - w.thLeft < 40) {   // only restacked
        landed(w);
        return;
    }
    landed(w);
    clear(w, ["thMove", "thFade", "thIn", "thShow", "thBlur"]);
    const t = told(">"), g = w.geometry, cx = t ? t.x + t.width / 2 : 0;
    const r = t && cx > g.x && cx < g.x + g.width ? t : null;      // of a pair, only one is meant
    if (r) {
        const ms = Math.max(160, r.ms);
        w.thIn = travel(w, r, w.geometry, ms);
        w.thShow = fade(w, 0, 1, ms * 0.6);
        w.thBlur = smear(w, blurIn, r, r.blur, ms);
    } else {
        w.thIn = travel(w, inset(w.geometry, 0.97), w.geometry, SWAP);
        w.thShow = fade(w, 0, 1, SWAP * 0.7);
    }
}

function leave(w, swapped, alone) {
    // Back to its tile, or, when another app took over, fade in place on top of that one.
    w.thLeft = Date.now();
    effects.setElevatedWindow(w, true);
    clear(w, ["thOut", "thGone", "thBlur"]);
    const r = swapped || !alone ? null : told("<"), ms = r ? r.ms : SWAP;
    w.thOut = travel(w, w.geometry, swapped ? w.geometry : r || inset(w.geometry, 0.94), ms);
    if (r) w.thBlur = smear(w, blurOut, r, r.blur, ms);
    w.thOutEnd = Date.now() + animationTime(ms);
    w.thGone = set({window: w, duration: animationTime(ms * (swapped ? 1 : 0.6)), animations: [
        {type: Effect.Opacity, from: 1, to: 0, curve: QEasingCurve.Linear}]});
}

function landed(w) {
    if (!w.thOut && !w.thGone) return;
    effects.setElevatedWindow(w, false);
    clear(w, ["thOut", "thGone", "thBlur"]);
}

function restack() {
    const order = effects.stackingOrder.filter(w => !w.deleted), h = homeWindow();
    if (!h || h.minimized) { above = null; return; }
    const now = order.slice(order.indexOf(h) + 1).filter(w => isApp(w) && !w.minimized);
    const was = above;
    above = now;
    if (!was || effects.hasActiveFullScreenEffect) return;
    for (const w of was)
        if (now.indexOf(w) < 0 && order.indexOf(w) >= 0 && !w.minimized && !w.fullScreen && w.visible)
            leave(w, now.length > 0, w === was[was.length - 1]);     // the front one goes to the tile
    for (const w of now) {
        if (was.indexOf(w) >= 0 || w.fullScreen || !w.visible || w.thHide || Date.now() - w.thSince < 500) continue;
        const gone = order.filter(o => o !== w && o.thOut && Date.now() - o.thLeft < 40);
        if (was.length || gone.length) landed(w);      // the other app fades away on top of this one
        else enter(w);
        for (const o of gone) leave(o, true);
    }
}

// --- a new app: keep it unseen until it has its place, then let it appear

function placed(w) {
    // Many apps first show up in the size they were last closed with, over our bar.
    const h = homeWindow(), g = w.geometry;
    return !h || (g.height > h.geometry.height * 0.85 && g.y + g.height < h.geometry.y + h.geometry.height * 0.95);
}

function added(w) {
    manage(w, Date.now());
    const h = homeWindow();
    if (!h || h.minimized || !isApp(w) || w.fullScreen || !w.visible) return;
    effect.grab(w, Effect.WindowAddedGrabRole);
    w.thHide = fade(w, 0, 0, 600);
    w.thHideEnd = Date.now() + animationTime(600);
    if (placed(w)) reveal(w);
    else w.windowDamaged.connect(drawn);
}

function drawn(w) {
    // KWin gives a window its new size before the app has drawn anything in it.
    if (w.thHide && placed(w)) reveal(w);
}

function reveal(w) {
    clear(w, ["thHide"]);
    try { w.windowDamaged.disconnect(drawn); } catch (e) {}
    w.thSince = 0;
    w.thIn = travel(w, inset(w.geometry, 0.97), w.geometry, MOVE);
    w.thShow = fade(w, 0, 1, MOVE, QEasingCurve.InOutQuad);
}

function closed(w) {
    if (!above || above.indexOf(w) < 0 || w.fullScreen || !w.visible || w.thHide) return;
    effect.grab(w, Effect.WindowClosedGrabRole);
    clear(w, ["thMove", "thFade", "thIn", "thShow", "thOut", "thGone", "thBlur"]);
    effects.setElevatedWindow(w, true);
    const r = above.length > 1 ? null : told("<"), ms = r ? r.ms : SWAP;
    w.thOut = travel(w, w.geometry, r || inset(w.geometry, 0.94), ms);
    if (r) smear(w, blurOut, r, r.blur, ms);
    w.thOutEnd = Date.now() + animationTime(ms);
    fade(w, 1, 0, ms, QEasingCurve.OutQuad);
}

// --- an app on stage gets another place

function changed(w, old) {
    if (w.thHide) return;             // drawn() decides
    if (!w.visible || !isApp(w) || w.move || w.resize || w.fullScreen || w.thOut || Date.now() - w.thSince < 500) return;
    const now = w.geometry;
    const jump = Math.abs(now.width - old.width) + Math.abs(now.height - old.height) + Math.abs(now.x - old.x) + Math.abs(now.y - old.y);
    if (jump < 60 || homeWindow()?.caption.indexOf(" |") > 0) return;     // clients rounding their size, or the user dragging
    clear(w, ["thMove", "thFade", "thIn"]);
    w.thFade = animate({window: w, duration: animationTime(MOVE), animations: [
        {type: Effect.CrossFadePrevious, from: 0.0, to: 1.0, curve: QEasingCurve.OutCubic}]});
    w.thMove = travel(w, old, now, MOVE);
}

function ended(w) {
    // KWin does not say which animation ended, so go by the time. Leaving anything behind here
    // would keep a closed app's window in memory.
    const now = Date.now() + 60;
    if (w.thHide && now >= w.thHideEnd) reveal(w);
    if (w.thOut && now >= w.thOutEnd) landed(w);
}

function manage(w, since) {
    w.thSince = since;
    w.windowFrameGeometryChanged.connect(changed);
}

effect.animationEnded.connect(ended);
effects.windowAdded.connect(added);
effects.windowClosed.connect(closed);
effects.stackingOrderChanged.connect(restack);
for (const w of effects.stackingOrder) manage(w, 0);
restack();
