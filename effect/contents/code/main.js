"use strict";
// Loaded by shell.py while Tile Home runs. Whenever an app is given a new place,
// it visibly grows or shrinks from the old one.
const TIME = 260;

function stop(w) {
    if (w.thMove) { cancel(w.thMove); delete w.thMove; }
    if (w.thFade) { cancel(w.thFade); delete w.thFade; }
}

function usable(w) {
    return w.visible && w.managed && w.normalWindow && !w.move && !w.resize && !w.fullScreen
        && w.windowClass.indexOf("Tile Home") < 0 && Date.now() - w.thSince > 500;
}

function changed(w, old) {
    const now = w.geometry;
    if (!usable(w)) return;
    const jump = Math.abs(now.width - old.width) + Math.abs(now.height - old.height) + Math.abs(now.x - old.x) + Math.abs(now.y - old.y);
    if (jump < 60) return;            // clients rounding their size
    stop(w);
    w.thFade = animate({window: w, duration: animationTime(TIME), animations: [
        {type: Effect.CrossFadePrevious, from: 0.0, to: 1.0, curve: QEasingCurve.OutCubic}]});
    w.thMove = animate({window: w, duration: animationTime(TIME), animations: [
        {type: Effect.Size, curve: QEasingCurve.OutCubic,
         from: {value1: old.width, value2: old.height}, to: {value1: now.width, value2: now.height}},
        {type: Effect.Translation, curve: QEasingCurve.OutCubic, to: {value1: 0, value2: 0},
         from: {value1: old.x - now.x - (now.width - old.width) / 2, value2: old.y - now.y - (now.height - old.height) / 2}}]});
}

function manage(w, since) {
    w.thSince = since;
    w.windowFrameGeometryChanged.connect(changed);
}

effects.windowAdded.connect(w => manage(w, Date.now()));
for (const w of effects.stackingOrder) manage(w, 0);
