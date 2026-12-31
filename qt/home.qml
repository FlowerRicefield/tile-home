// The home page drawn with Qt instead of Godot. Every size, colour and movement is the one of home.gd, item.gd and
// main.gd (draw_top, draw_hints); tests/qt_same.sh compares the two pictures. Only this page; started by try.py,
// which hands over what is on it and does what is printed here ("DO launch ...").
import QtQuick
import QtQuick.Window

Window {
    id: win
    visible: true; width: 1920; height: 1080; title: "Qt - Tile Home"       // not beginning with "Tile Home": that is how the home window is known
    visibility: Window.FullScreen          // like the real one, or the sizes cannot be compared
    color: d.col.bg

    property var d: JSON.parse(Qt.application.arguments[Qt.application.arguments.length - 1])
    property int row: 0          // 0 tiles, 1 round buttons
    property int tile: 0
    property int nav: 0
    property real part: 0        // of a wheel notch
    property real turned: 0      // when the wheel last did
    property string note: ""
    readonly property real k: Math.min(width / 1920, height / 1080)
    readonly property bool first: d.tiles[0].now       // the app used last, set apart from the rest

    FontLoader { id: boldFile; source: d.fonts + "/LINESeedJP-Bold.ttf" }
    FontLoader { id: regFile; source: d.fonts + "/LINESeedJP-Regular.ttf" }
    onFrameSwapped: if (!said) { said = true; console.log("FIRST", Date.now()) }
    property bool said: false

    function tileX(i) { return i * 390 + (first && i > 0 ? 34 : 0) }
    function go(r, i, mouse) {
        if (r) i = (i + d.navs.length) % d.navs.length;
        else i = Math.max(0, Math.min(d.tiles.length - 1, i));
        if (r === row && i === (r ? nav : tile)) return;
        row = r;
        if (r) nav = i; else tile = i;
        halo.show(mouse === true);
        if (!r) {
            const left = strip.x + tileX(i);
            let by = 0;
            if (left < 120) by = 120 - left;
            else if (left + 360 > page.width - 120) by = page.width - 120 - left - 360;
            strip.scroll(by);
        }
        console.log("AT", r, i);
    }
    // Tiles that slide under a resting pointer are not pointed at.
    property point pointer: Qt.point(-1, -1)
    function points(r, i, p) {
        const first = pointer.x < 0, moved = Math.abs(p.x - pointer.x) + Math.abs(p.y - pointer.y) > 1;
        if (moved) pointer = Qt.point(p.x, p.y);
        if (moved && !first) go(r, i, true);
    }
    function press() {
        const run = row ? "" : d.tiles[tile].run;
        if (!run) { note = d.words.only; hush.restart(); return; }
        console.log("DO", run);
    }
    Timer { id: hush; interval: 3000; onTriggered: win.note = "" }

    component Words: Text {
        property bool strong: false
        property real base: 0                  // the line the letters stand on
        y: base - baselineOffset
        color: d.col.text
        font.family: strong ? boldFile.name : regFile.name
        font.weight: strong ? boldFile.font.weight : regFile.font.weight
        font.hintingPreference: Font.PreferNoHinting
        renderType: win.k === 1 ? Text.NativeRendering : Text.QtRendering
    }
    component Plate: ShaderEffect {            // give it the size of what it is: wide, tall
        property real wide
        property real tall
        property color fill: d.col.card
        property color under: d.col.card
        property real radius
        property real depth: 1
        readonly property real edge: 18
        readonly property real reach: Math.floor(11 * depth)
        readonly property real shift: 5 * depth
        readonly property vector2d extent: Qt.vector2d(width, height)
        readonly property vector2d half_size: Qt.vector2d(wide / 2, tall / 2)
        readonly property color low: d.soft ? d.col.low : "black"
        readonly property color high: d.soft ? d.col.high : "black"
        readonly property real low_a: d.soft ? 0.75 : 0
        readonly property real high_a: d.soft ? (d.dark ? 0.7 : 0.95) : 0
        x: -edge; y: -edge; width: wide + edge * 2; height: tall + edge * 2
        vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/plate.frag.qsb"
    }

    Item {
        id: page
        width: win.width / win.k; height: win.height / win.k
        scale: win.k; transformOrigin: Item.TopLeft
        focus: true
        Keys.onPressed: e => {
            const i = win.row ? win.nav : win.tile;
            if (e.key === Qt.Key_Left) win.go(win.row, i - 1);
            else if (e.key === Qt.Key_Right) win.go(win.row, i + 1);
            else if (e.key === Qt.Key_Down) win.go(1, win.nav);
            else if (e.key === Qt.Key_Up) win.go(0, win.tile);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.press();
            else if (e.key === Qt.Key_Escape) Qt.quit();
            else return;
            e.accepted = true;
        }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => {
                const by = -(e.angleDelta.y || e.angleDelta.x) / 120;
                if (by * win.part < 0 || Date.now() - win.turned > 400) win.part = 0;
                win.part += by; win.turned = Date.now();
                const n = Math.trunc(win.part);
                if (n) { win.part -= n; win.go(0, win.tile + n); }
            }
        }

        // ---- the top: who, and the state of things
        Rectangle { x: 118; y: 46; width: 76; height: 76; radius: 38; color: d.col.accent }
        Words { x: 156 - implicitWidth / 2; base: 97; strong: true; text: d.user.charAt(0).toUpperCase(); color: "white"; font.pixelSize: 36 }
        Words { x: 214; base: 94; text: d.user; font.pixelSize: 28 }
        Words { id: clock; x: page.width - 120 - implicitWidth; base: 98; strong: true; font.pixelSize: 40
            function tell() { const t = new Date(); text = t.getHours() + ":" + String(t.getMinutes()).padStart(2, "0"); }
            Component.onCompleted: tell()
            Timer { interval: 5000; repeat: true; running: true; triggeredOnStart: true; onTriggered: clock.tell() } }
        Words { id: date; x: clock.x - 24 - implicitWidth; base: 94; text: d.date; color: d.col.sub; font.pixelSize: 24 }
        Repeater {
            model: d.state
            Image { required property var modelData; required property int index
                x: date.x - 62 - 54 * index; y: 66; width: 38; height: 38; sourceSize: Qt.size(96, 96); mipmap: true; source: modelData }
        }

        // ---- the middle: tiles and round buttons, with the frame on them
        Item {
            id: scene
            width: parent.width; height: parent.height
            Item {
                id: strip
                x: 120; y: page.height * 0.29; z: 1
                function scroll(by) {
                    slide.stop(); slide.to = x + by; slide.start();
                    smearing.stop(); smear.amount = 0;
                    if (d.shutter > 0 && Math.abs(by) >= 20) { smearing.from = 2 * by / 0.18 * d.shutter / page.width; smearing.start(); }
                }
                NumberAnimation { id: slide; target: strip; property: "x"; duration: 180; easing.type: Easing.OutQuad }
                NumberAnimation { id: smearing; target: smear; property: "amount"; to: 0; duration: 180 }
                Repeater {
                    model: d.tiles
                    Item {
                        id: t
                        required property var modelData
                        required property int index
                        readonly property bool chosen: win.row === 0 && win.tile === index
                        property color tint: d.col.card
                        x: win.tileX(index); width: 360; height: 360; z: chosen ? 1 : 0
                        Plate { wide: 360; tall: 360; radius: 28; fill: t.tint }
                        // The colour of an icon tints its tile: the average, where strong colours count for more.
                        Canvas {
                            id: taste; x: -5000; width: 16; height: 16; renderStrategy: Canvas.Immediate
                            property string pic: t.modelData.icon
                            Component.onCompleted: if (pic) loadImage(pic)
                            onImageLoaded: requestPaint()
                            onPaint: {
                                if (!pic || !isImageLoaded(pic)) return;
                                const c = getContext("2d"); c.clearRect(0, 0, 16, 16); c.drawImage(pic, 0, 0, 16, 16);
                                const p = c.getImageData(0, 0, 16, 16).data; let s = [0, 0, 0], w = 0;
                                for (let i = 0; i < p.length; i += 4) {
                                    const hi = Math.max(p[i], p[i + 1], p[i + 2]), lo = Math.min(p[i], p[i + 1], p[i + 2]);
                                    const n = p[i + 3] / 255 * (0.05 + (hi ? (hi - lo) / hi : 0)); w += n;
                                    for (let j = 0; j < 3; j++) s[j] += p[i + j] / 255 * n;
                                }
                                if (!w) return;
                                const b = Qt.color(d.col.card), m = (a, v) => a + (v / w - a) * 0.22;
                                t.tint = Qt.rgba(m(b.r, s[0]), m(b.g, s[1]), m(b.b, s[2]), 1);
                            }
                        }
                        Image { visible: !t.modelData.line; anchors.centerIn: parent; width: 187.2; height: 187.2; fillMode: Image.PreserveAspectFit; mipmap: true
                            sourceSize: t.modelData.icon.endsWith(".svg") ? Qt.size(256, 256) : undefined; source: t.modelData.icon }
                        Image { anchors.centerIn: parent; width: 129.6; height: 129.6; sourceSize: Qt.size(96, 96); mipmap: true; source: t.modelData.line || "" }
                        Words { visible: !t.modelData.icon && !t.modelData.line && !t.modelData.cover; anchors.horizontalCenter: parent.horizontalCenter; y: (360 - height) / 2
                            strong: true; text: t.modelData.name.charAt(0); color: d.col.sub; font.pixelSize: 140 }
                        Image { id: art; visible: false; mipmap: true; source: t.modelData.cover || "" }
                        ShaderEffect { visible: art.status === Image.Ready; width: 360; height: 360; vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/cover.frag.qsb"
                            property var source: art
                            property real radius: 28
                            property vector2d rect_size: Qt.vector2d(360, 360)
                            property vector2d tex_size: Qt.vector2d(art.implicitWidth, art.implicitHeight) }
                        Image { visible: art.status === Image.Ready; anchors.centerIn: parent; width: 273.6; height: 273.6; fillMode: Image.PreserveAspectFit; mipmap: true; source: t.modelData.logo || "" }
                        Rectangle { visible: t.modelData.now; y: 294; width: 360; height: 66; color: d.col.accent; bottomLeftRadius: 28; bottomRightRadius: 28; antialiasing: true
                            Words { anchors.horizontalCenter: parent.horizontalCenter; y: (66 - height) / 2; strong: true; text: d.words.open; color: d.col.on; font.pixelSize: 26 } }
                        Rectangle { visible: t.modelData.running && !t.modelData.now; x: 148; y: 382; width: 64; height: 8; radius: 4; color: d.col.accent }
                        Words { visible: t.chosen; y: -54 - height / 2; width: Math.min(implicitWidth, 640); elide: Text.ElideRight
                            strong: true; text: t.modelData.name; color: d.col.accent; font.pixelSize: 32 }
                        HoverHandler { cursorShape: Qt.PointingHandCursor; onPointChanged: if (hovered) win.points(0, t.index, point.scenePosition) }
                        TapHandler { onTapped: { win.go(0, t.index, true); win.press(); } }
                    }
                }
                Rectangle { visible: win.first; x: 390; y: 80; width: 4; height: 200; color: d.col.line }
            }
            Item {
                id: round
                x: (page.width - 200 * d.navs.length) / 2; y: page.height * 0.735
                Repeater {
                    model: d.navs
                    Item {
                        id: b
                        required property var modelData
                        required property int index
                        readonly property bool chosen: win.row === 1 && win.nav === index
                        x: index * 200; width: 200; height: 156
                        Item { x: 48; width: 104; height: 104
                            Plate { wide: 104; tall: 104; radius: 52 }
                            Image { x: 27; y: 27; width: 50; height: 50; sourceSize: Qt.size(96, 96); mipmap: true; source: b.modelData.icon } }
                        Rectangle { visible: b.modelData.count > 0; x: 116; width: 40; height: 40; radius: 20; color: d.col.accent
                            Words { anchors.horizontalCenter: parent.horizontalCenter; y: (40 - height) / 2; strong: true; text: b.modelData.count; color: d.col.on; font.pixelSize: 22 } }
                        Words { x: 100 - width / 2; y: 135 - height / 2; width: Math.min(implicitWidth, 220); elide: Text.ElideRight
                            strong: b.chosen; text: b.modelData.name; color: b.chosen ? d.col.accent : d.col.text; font.pixelSize: 22 }
                        HoverHandler { cursorShape: Qt.PointingHandCursor; onPointChanged: if (hovered) win.points(1, b.index, point.scenePosition) }
                        TapHandler { onTapped: { win.go(1, b.index, true); win.press(); } }
                    }
                }
            }

            // The frame, step by step as in item.gd (show_halo to draw_halo). Boxes are [centre x, centre y, half width,
            // half height], measured from the item it belongs to, so that it moves along with the row.
            ShaderEffect {
                id: halo
                z: 2; vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/halo.frag.qsb"
                property vector2d origin
                property vector2d extent
                property vector4d a_box
                property vector4d b_box
                property real a_r
                property real b_r
                property real thick: 6
                property real rim: 0
                property color tint: d.col.accent
                property color rim_tint: d.col.card

                property var s: ({ at: [0, 0, 1, 1], r: 0, from: [0, 0], grown: 1, push: 0, big: [1, 1, 1], pop: false, still: true, pulse: 0 })
                property var home: [0, 0]      // where that item was at the last step
                function place() { return win.row ? [round.x + win.nav * 200, round.y] : [strip.x + win.tileX(win.tile), strip.y] }
                function goal() { return win.row ? [100, 52, 63, 63, 63] : [180, 180, 191, 191, 39] }
                function show(mouse) {
                    const p = place(), g = goal();
                    s.at[0] += home[0] - p[0]; s.at[1] += home[1] - p[1]; home = p;
                    s.from = [s.at[0], s.at[1]]; s.grown = Math.min(s.grown, 1); s.push = 0; s.pulse = 0; s.pop = mouse;
                    if (mouse) { s.grown = 0.9; popAt(g); }
                    draw(s.at, s.r);
                }
                function spring(dt) {
                    for (let i = 0; i < 4; i++) { s.push += ((1 - s.grown) * 1500 - s.push * 42) * dt / 4; s.grown += s.push * dt / 4; }
                    if (Math.abs(1 - s.grown) < 0.002 && Math.abs(s.push) < 0.1) { s.grown = 1; s.push = 0; }
                }
                function popAt(g) {
                    const off = (s.grown - 1) * 110;
                    s.big = [g[2], g[3], g[4]]; s.at = [g[0], g[1], g[2] + off, g[3] + off]; s.r = g[4] + off;
                }
                function roll(g, dt) {
                    let x = g[0] - s.at[0], y = g[1] - s.at[1];
                    const left = Math.hypot(x, y);
                    if (left > 1 && s.grown > 0) { s.grown = Math.max(0, s.grown - dt / 0.03); s.push = 0; }
                    else if (left > 1) {
                        s.big = [g[2], g[3], g[4]];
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
                    s.pulse += dt; home = place();
                    const g = goal();
                    if (s.still) { s.at = g.slice(0, 4); s.r = g[4]; s.big = g.slice(2); s.still = s.pulse < 0.1; draw(s.at, s.r); return; }
                    dt = Math.max(0.0001, Math.min(dt, 0.034));
                    let was = s.at.slice(), wasR = s.r;
                    if (s.pop) { spring(dt); popAt(g); was = s.at.slice(); wasR = s.r; } else roll(g, dt);
                    const far = Math.hypot(...was.map((v, i) => v - s.at[i]));
                    const open = far > 0.01 ? Math.min(d.shutter / dt, Math.min(Math.hypot(s.from[0] - s.at[0], s.from[1] - s.at[1]), 90) / far) : 0;
                    draw(s.at.map((v, i) => v + (was[i] - v) * open), s.r + (wasR - s.r) * open);
                }
                function draw(from, fromR) {
                    const a = from.slice(), b = s.at;
                    a[2] = Math.max(a[2], 1); a[3] = Math.max(a[3], 1);
                    const l = Math.min(a[0] - a[2], b[0] - b[2]) - 7, t = Math.min(a[1] - a[3], b[1] - b[3]) - 7;
                    const r = Math.max(a[0] + a[2], b[0] + b[2]) + 7, u = Math.max(a[1] + a[3], b[1] + b[3]) + 7;
                    x = home[0] + l; y = home[1] + t; width = r - l; height = u - t;
                    origin = Qt.vector2d(l, t); extent = Qt.vector2d(r - l, u - t);
                    a_box = Qt.vector4d(...a); b_box = Qt.vector4d(...b);
                    a_r = Math.max(0, Math.min(fromR, a[2], a[3])); b_r = s.r;
                    const lim = v => Math.max(0, Math.min(1, v)), solid = Math.min(b[2], b[3]) + 1;
                    rim = 4 * lim((1 - s.grown) * 1.6);
                    thick = solid + (6 - solid) * lim(s.grown * 2.2);           // the ball is solid
                    // It breathes between the accent and its lighter sister.
                    const c = Qt.color(d.col.accent), e = Qt.color(d.col.accent2), k = 0.5 + 0.5 * Math.sin(s.pulse * 4);
                    tint = Qt.rgba(c.r + (e.r - c.r) * k, c.g + (e.g - c.g) * k, c.b + (e.b - c.b) * k, 1);
                }
                Component.onCompleted: step(0)
                FrameAnimation { running: win.active; onTriggered: halo.step(frameTime) }
            }
        }
        // While the row scrolls, a blurred picture of it lies on top.
        ShaderEffect {
            id: smear
            property real amount: 0
            property var source: ShaderEffectSource { sourceItem: smear.visible ? scene : null; sourceRect: Qt.rect(0, smear.y, smear.width, smear.height); live: true }
            visible: amount !== 0
            y: strip.y - 60; width: page.width; height: 520
            vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/smear.frag.qsb"
            Rectangle { z: -1; anchors.fill: parent; color: d.col.bg }
        }

        // ---- the bottom: what the keys do
        Rectangle { x: 80; y: page.height - 75; width: page.width - 160; height: 2; color: d.col.line }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 120; y: page.height - 74; spacing: 36
            Repeater {
                model: [["Enter", d.words.ok]].concat(!win.row && d.tiles[win.tile].id ? [["X", d.words.menu]].concat(d.windows ? [["Ctrl + Enter", d.words.beside]] : []) : [])
                Item {
                    id: h
                    required property var modelData
                    width: pill.width + 10 + label.implicitWidth; height: 74
                    Rectangle { id: pill; y: 20; width: Math.max(36, key.implicitWidth + 22); height: 36; radius: 18; color: d.col.text }
                    Words { id: key; x: (pill.width - implicitWidth) / 2; base: 45; strong: true; text: h.modelData[0]; color: d.col.bg; font.pixelSize: 20 }
                    Words { id: label; x: pill.width + 10; base: 47; text: h.modelData[1]; font.pixelSize: 24 }
                }
            }
        }

        Rectangle { visible: win.note !== ""; anchors.horizontalCenter: parent.horizontalCenter; y: page.height - 190; width: said.width + 72; height: 72; radius: 36; color: d.col.text
            Words { id: said; anchors.horizontalCenter: parent.horizontalCenter; y: (72 - height) / 2; strong: true; text: win.note; color: d.col.bg; font.pixelSize: 26 } }
    }
}
