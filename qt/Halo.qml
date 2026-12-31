import QtQuick

// The frame around the selected item, step by step as in item.gd (show_halo to draw_halo). It is moved into the item
// that has the focus. Boxes are [centre x, centre y, half width, half height] in the coordinates of that item.
ShaderEffect {
    id: halo
    property var m
    z: 3; vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/halo.frag.qsb"
    property vector2d origin
    property vector2d extent
    property vector4d a_box
    property vector4d b_box
    property real a_r
    property real b_r
    property real thick: 6
    property real rim: 0
    property color tint
    property color rim_tint: m.col.card
    property Item on: null
    property var s: ({ at: [0, 0, 1, 1], r: 0, from: [0, 0, 1, 1], grown: 1, push: 0, big: [1, 1, 1], pop: false, still: true, pulse: 0 })
    property var last: null            // where it was last seen, in the coordinates of the page

    function goal() {
        const [x, y, w, h, r] = on.frame();
        return [x + w / 2, y + h / 2, w / 2 + 11, h / 2 + 11, r + 11];
    }
    function leave() { on = null; visible = false; parent = m; }
    function show(item, still) {
        on = item; parent = item;
        visible = !!item.frame();
        s.pulse = 0;
        if (!visible) return;
        const g = goal();
        s.still = still || !m.active || !last || last.page !== m.page || last.overlay !== m.overlay || Date.now() - last.time > 250;
        s.at = g.slice(0, 4); s.r = g[4]; s.big = g.slice(2); s.grown = 1; s.push = 0;
        if (!s.still) {
            const p = item.mapFromItem(m, last.at[0], last.at[1]);
            s.at = [p.x, p.y, last.at[2], last.at[3]]; s.r = last.r;
            s.grown = Math.min(last.grown, 1); s.big = last.big;
        }
        s.from = s.at.slice();
        s.pop = m.byPointer && !s.still;
        if (s.pop) { s.grown = 0.9; popAt(g); }
        draw(s.at, s.r);
    }
    function spring(dt) {
        for (let i = 0; i < 4; i++) { s.push += ((1 - s.grown) * 1500 - s.push * 42) * dt / 4; s.grown += s.push * dt / 4; }
        if (Math.abs(1 - s.grown) < 0.002 && Math.abs(s.push) < 0.1) { s.grown = 1; s.push = 0; }
    }
    function popAt(g) {
        const off = (s.grown - 1) * 110;
        s.big = g.slice(2); s.at = [g[0], g[1], g[2] + off, g[3] + off]; s.r = g[4] + off;
    }
    function roll(g, dt) {
        let x = g[0] - s.at[0], y = g[1] - s.at[1];
        const left = Math.hypot(x, y);
        if (left > 1 && s.grown > 0) { s.grown = Math.max(0, s.grown - dt / 0.03); s.push = 0; }
        else if (left > 1) {
            s.big = g.slice(2);
            const way = Math.hypot(g[0] - s.from[0], g[1] - s.from[1]);
            const f = Math.max(0, 1 - Math.max(way / 0.06, 3000) * dt / left); x *= f; y *= f;
        } else {
            x = y = 0;
            const f = 1 - Math.exp(-30 * dt);
            s.big = s.big.map((v, i) => v + (g[i + 2] - v) * f);
            spring(dt);
        }
        const n = Math.min(s.grown, 1), over = Math.max(s.grown - 1, 0) * 90, mix = v => 15 + (v - 15) * n + over;
        s.at = [g[0] - x, g[1] - y, mix(s.big[0]), mix(s.big[1])]; s.r = mix(s.big[2]);
    }
    function step(dt) {
        if (!on || !visible) return;
        s.pulse += dt;
        const g = goal();
        if (s.still) { s.at = g.slice(0, 4); s.r = g[4]; s.big = g.slice(2); s.still = s.pulse < 0.1; draw(s.at, s.r); }
        else {
            dt = Math.max(0.0001, Math.min(dt, 0.034));
            let was = s.at.slice(), wasR = s.r;
            if (s.pop) { spring(dt); popAt(g); was = s.at.slice(); wasR = s.r; } else roll(g, dt);
            const far = Math.hypot(...was.map((v, i) => v - s.at[i]));
            const open = far > 0.01 ? Math.min(m.stage.shutter() / dt, Math.min(Math.hypot(...s.from.map((v, i) => v - s.at[i])), 90) / far) : 0;
            draw(s.at.map((v, i) => v + (was[i] - v) * open), s.r + (wasR - s.r) * open);
        }
        const p = on.mapToItem(m, s.at[0], s.at[1]);
        last = { at: [p.x, p.y, s.at[2], s.at[3]], r: s.r, grown: s.grown, big: s.big, page: m.page, overlay: m.overlay, time: Date.now() };
    }
    function draw(from, fromR) {
        const a = from.slice(), b = s.at;
        a[2] = Math.max(a[2], 1); a[3] = Math.max(a[3], 1);
        const l = Math.min(a[0] - a[2], b[0] - b[2]) - 7, t = Math.min(a[1] - a[3], b[1] - b[3]) - 7;
        const r = Math.max(a[0] + a[2], b[0] + b[2]) + 7, u = Math.max(a[1] + a[3], b[1] + b[3]) + 7;
        x = l; y = t; width = r - l; height = u - t;
        origin = Qt.vector2d(l, t); extent = Qt.vector2d(r - l, u - t);
        a_box = Qt.vector4d(...a); b_box = Qt.vector4d(...b);
        a_r = Math.max(0, Math.min(fromR, a[2], a[3])); b_r = s.r;
        const lim = v => Math.max(0, Math.min(1, v)), solid = Math.min(b[2], b[3]) + 1;
        rim = 4 * lim((1 - s.grown) * 1.6);
        thick = solid + (6 - solid) * lim(s.grown * 2.2);           // the ball is solid
        tint = m.mix(m.col.accent, m.col.accent2, 0.5 + 0.5 * Math.sin(s.pulse * 4));     // it breathes
    }
}
