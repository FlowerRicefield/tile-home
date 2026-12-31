import QtQuick

// One element of the interface, the same as Item in item.gd. `kind` selects how it is drawn.
Item {
    id: it
    objectName: "thing"
    property var m
    property bool mouse: true
    property bool focusable: true
    property bool dead: false
    property string kind: "row"        // tile nav cell cat row button tab task file card dock toast viewer
    property string title
    property string sub
    property string icon               // one of icons.gd
    property string tex                // path of an app icon
    property string coverPath          // fills the tile
    property bool coverKeep: true
    property string logo
    property color tint: "white"
    property string control            // row: "" toggle slider radio value link choice
    property var value: ""
    property bool selected: false
    property var swatch: null
    property bool danger: false
    property bool running: false
    property bool openNow: false       // tile: the first one, with a band that says it is open
    property real band: 1
    property bool lit: false
    property int badge: 0
    property bool early: false       // act on press; used where focus jumps back to an app
    property bool closable: false
    property var info: ({})
    property string thumb
    property bool video: false
    property bool dragging: false
    property var nb: ({})              // neighbours that are not left to geometry: left right top bottom
    property var pressed: null
    property var options: null
    property var adjusted: null
    property var closed: null
    property var moved: null
    readonly property bool foc: m.focusItem === it
    readonly property bool hover: m.hovered === it && (kind === "dock" || early)
    readonly property Item art: draw.item && draw.item.art ? draw.item.art : null
    readonly property color face: tex ? m.mix(m.col.card, tint, 0.22) : m.col.card
    z: foc ? 1 : 0
    onTexChanged: if (tex && (kind === "tile" || kind === "card")) tint = Host.taste(tex)

    function frame() {
        switch (kind) {
        case "tile": case "task": return [0, 0, width, height, 28];
        case "cell": case "file": return [0, 0, width, height, 24];
        case "button": case "row": return [0, 0, width, height, 20];
        case "cat": return [6, 6, width - 12, height - 12, 14];
        case "tab": return [5, 5, width - 10, height - 10, height / 2 - 5];
        case "nav": return [(width - 104) / 2, 0, 104, 104, 52];
        }
        return null;
    }
    // ---- the mouse
    function local(e) { return mapFromItem(m, e.x, e.y); }
    function drag(e) { setValue(Math.round((local(e).x - (width - 560)) / 420 * 100)); }
    function setValue(v) {
        v = Math.max(0, Math.min(100, v));
        if (v !== Math.trunc(value)) { value = v; if (adjusted) adjusted(v); }
    }
    function mMove(e) {
        if (focusable && !foc && kind !== "viewer") { m.byPointer = true; m.grab(it); m.byPointer = false; }
        if (dragging) drag(e);
    }
    function mDown(e) {
        const p = local(e);
        if (kind === "viewer") {
            if (e.button === 2) options();
            else if (e.button === 1) {
                if (p.y < 110 && p.x > width - 130) moved(0);
                else if (p.x < width * 0.25) moved(-1);
                else if (p.x > width * 0.75) moved(1);
            }
        } else if (e.button === 2) { if (options) options(); }
        else if (e.button !== 1) return;
        else if (control === "slider" && kind === "row") { dragging = true; drag(e); }
        else if (kind === "dock" || early) {
            // Focus moves back to the app before the release arrives.
            if (closable && p.x > width - 48) closed();
            else press(e);
        }
    }
    function mUp(e) {
        if (e.button !== 1 || kind === "viewer" || kind === "dock" || early) return;
        if (dragging) { dragging = false; return; }
        const p = local(e);
        if (kind === "task" && p.x >= width - 68 && p.x < width - 8 && p.y >= 8 && p.y < 68) closed();
        else if (!m.banding && p.x >= 0 && p.y >= 0 && p.x < width && p.y < height) press(e);
    }
    function press(e) {
        // Ctrl means "open next to the app I was using".
        m.ctrl = m.ctrlNext || !!(e && e.ctrl);
        m.ctrlNext = false;
        m.shift = !!(e && e.shift);
        m.sound("ok");
        if (pressed) pressed();
    }

    Loader {
        id: draw
        anchors.fill: parent
        sourceComponent: ({ tile: tileC, nav: navC, cell: cellC, card: cardC, dock: dockC, file: fileC, toast: toastC, viewer: viewerC, task: taskC, cat: catC, tab: tabC, button: buttonC, row: rowC })[it.kind]
    }

    Component { id: tileC; Item {
        property Item art: cover
        Plate { m: it.m; radius: 28; fill: it.coverPath ? m.col.card : it.face; visible: !it.coverPath || m.col.soft }
        Art { id: cover; anchors.fill: parent; path: it.coverPath; keep: it.coverKeep }
        Pic { visible: !it.coverPath && it.tex; anchors.centerIn: parent; width: it.width * 0.52; height: width; path: it.tex }
        Line { visible: !it.coverPath && !it.tex && it.icon; anchors.centerIn: parent; width: it.width * 0.36; height: width; name: it.icon; tint: m.col.sub }
        Words { visible: !it.coverPath && !it.tex && !it.icon; box: [0, 0, it.width, it.height]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 140; text: it.title.charAt(0); color: m.col.sub }
        Pic { visible: it.coverPath && it.logo; anchors.centerIn: parent; width: it.width * 0.76; height: width; path: it.logo }
        Rectangle { visible: it.openNow && it.band > 0; opacity: it.band; y: it.height - 66; width: it.width; height: 66; color: m.col.accent; bottomLeftRadius: 28; bottomRightRadius: 28
            Words { box: [0, 0, it.width, 66]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 26; text: L.t("開いています"); color: m.col.on } }
        Rectangle { visible: it.running && !it.openNow; x: it.width / 2 - 32; y: it.height + 22; width: 64; height: 8; radius: 4; color: m.col.accent }
        Words { visible: it.foc; box: [0, -76, 640, 44]; strong: true; size: 32; text: it.title; color: m.col.accent }
    } }
    Component { id: navC; Item {
        Item { x: (it.width - 104) / 2; width: 104; height: 104
            Plate { m: it.m; radius: 52 }
            Line { x: 27; y: 27; width: 50; height: 50; name: it.icon; tint: it.danger ? m.col.danger : m.col.text }
            Rectangle { visible: it.badge > 0; x: 68; width: 40; height: 40; radius: 20; color: m.col.accent
                Words { box: [0, 0, 40, 40]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 22; text: it.badge; color: m.col.on } } }
        Words { box: [-10, 118, it.width + 20, 34]; horizontalAlignment: Text.AlignHCenter; strong: it.foc; size: 22; text: it.title; color: it.foc ? m.col.accent : m.col.text }
    } }
    Component { id: cellC; Item {
        Plate { m: it.m; radius: 24 }
        Pic { visible: it.tex; x: (it.width - 104) / 2; y: 30; width: 104; height: 104; path: it.tex }
        Rectangle { visible: !it.tex; x: (it.width - 104) / 2; y: 30; width: 104; height: 104; radius: 24; color: m.col.line
            Words { box: [0, 0, 104, 104]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 52; text: it.title.charAt(0); color: m.col.sub } }
        Words { box: [12, 150, it.width - 24, 36]; horizontalAlignment: Text.AlignHCenter; size: 21; text: it.title; color: m.col.text }
        Rectangle { visible: it.selected; x: it.width - 35; y: 17; width: 18; height: 18; radius: 9; color: m.col.accent }
        Rectangle { visible: it.hover && !it.foc; x: -11; y: -11; width: it.width + 22; height: it.height + 22; radius: 35; color: "transparent"; border.width: 6; border.color: m.col.accent }
    } }
    Component { id: cardC; Item {                   // stands in for an app while it opens or closes
        property Item art: wideCover
        readonly property real rad: 28 - 12 * Math.max(0, Math.min(1, (it.width - 360) / 1200))
        readonly property real s: Math.max(80, Math.min(200, it.height * 0.52))
        Rectangle { visible: !it.coverPath || !wideCover.ready; anchors.fill: parent; radius: parent.rad; color: it.face }
        Pic { visible: !it.coverPath && it.tex; anchors.centerIn: parent; width: parent.s; height: width; path: it.tex }
        Words { visible: !it.coverPath && !it.tex; box: [0, 0, it.width, it.height]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 140; text: it.title.charAt(0); color: m.col.sub }
        Art { id: wideCover; anchors.fill: parent; path: it.coverPath; keep: it.coverKeep }
        Pic { visible: it.coverPath && it.logo; anchors.centerIn: parent; width: it.width * 0.4; height: it.height * 0.4; path: it.logo }
        Rectangle { visible: it.sub !== "" && it.width > 900; x: it.width / 2 - 220; y: it.height - 120; width: 440; height: 64; radius: 32; color: m.col.bg
            Words { box: [0, 0, 440, 64]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 26; text: it.sub; color: m.col.text } }
    } }
    Component { id: dockC; Item {
        Rectangle { visible: it.lit; anchors.fill: parent; radius: 18; color: m.col.accent }
        Plate { m: it.m; visible: !it.lit && (it.selected || it.running); radius: 18; depth: 0.6 }
        Rectangle { visible: it.selected; x: it.width / 2 - 22; y: it.height - 5; width: 44; height: 5; radius: 2; color: m.col.accent }
        Rectangle { visible: !it.selected && it.hover && !it.running && !it.lit; anchors.fill: parent; radius: 18; color: m.col.line }
        Pic { visible: it.tex; x: 12; y: 10; width: 44; height: 44; path: it.tex }
        Line { visible: !it.tex && it.icon; x: 15; y: 13; width: 38; height: 38; name: it.icon; tint: it.lit ? m.col.on : m.col.text }
        Rectangle { visible: !it.tex && !it.icon; x: 12; y: 10; width: 44; height: 44; radius: 10; color: m.col.line
            Words { box: [0, 0, 44, 44]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 24; text: it.sub.charAt(0); color: m.col.sub } }
        Words { visible: it.title !== ""; box: [68, 0, it.width - (it.closable ? 118 : 80), it.height]; elide: contentWidth > width + 1 ? Text.ElideRight : Text.ElideNone; strong: true; size: 24; text: it.title; color: m.col.text }
        Stroke { visible: it.closable; points: [[it.width - 33, it.height / 2 - 7], [it.width - 19, it.height / 2 + 7]]; tint: m.col.sub; thick: 3 }
        Stroke { visible: it.closable; points: [[it.width - 19, it.height / 2 - 7], [it.width - 33, it.height / 2 + 7]]; tint: m.col.sub; thick: 3 }
    } }
    Component { id: fileC; Item {
        id: fi
        property Item art: pic
        readonly property real room: it.height - (it.title === "" ? 0 : 60)
        readonly property var words: it.info.projects || it.info.tags || it.info.more ? tags() : []
        function tags() {
            // Project first, then tags, as far as they fit. Tags carry a # and the rest a name.
            const pr = it.info.projects || [], ta = it.info.tags || [], res = [];
            let x = 12, i = 0;
            for (const t of [...pr, ...ta, ...(it.info.more || [])]) {
                const s = m.cut((i >= pr.length && i < pr.length + ta.length ? "#" : "") + t, 130, 17), w = Host.width(true, s, 17) + 20;
                if (x + w > it.width - 12) break;
                res.push({ s, x, w, first: i < pr.length });
                x += w + 6; i++;
            }
            return res;
        }
        Plate { m: it.m; radius: 24 }
        Text { visible: !it.thumb && (it.info.what === "text" || it.info.what === "other"); x: 22; y: 44 - baselineOffset; width: it.width - 44; wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideNone; clip: true
            textFormat: Text.PlainText; text: it.info.what === "text" ? it.info.text : L.t("このアプリだけで使えるデータ"); color: m.col.text; font.family: regFont.family; font.pixelSize: 22; font.hintingPreference: Font.PreferNoHinting
            renderType: win.k === 1 ? Text.NativeRendering : Text.QtRendering }
        Pic { visible: !it.thumb && it.info.what !== "text" && it.info.what !== "other" && it.tex; x: it.width / 2 - 60; y: fi.room / 2 - 56; width: 120; height: 120; path: it.tex }
        Line { visible: !it.thumb && it.info.what !== "text" && it.info.what !== "other" && !it.tex; x: it.width / 2 - 32; y: fi.room / 2 - 32; width: 64; height: 64; name: "photo"; tint: m.col.line }
        Words { visible: it.title !== ""; box: [16, it.height - 56, it.width - 32, 50]; horizontalAlignment: Text.AlignHCenter; strong: it.foc; size: 21; text: it.title; color: m.col.text }
        Art { id: pic; width: it.width; height: fi.room; radius: 24; path: it.thumb; keep: false }
        Rectangle { visible: it.video && pic.ready; x: it.width / 2 - 36; y: fi.room / 2 - 36; width: 72; height: 72; radius: 36; color: "#99000000"
            Canvas { anchors.fill: parent; onPaint: { const c = getContext("2d"); c.fillStyle = "white"; c.beginPath(); c.moveTo(25, 19); c.lineTo(55, 36); c.lineTo(25, 53); c.fill(); } } }
        Rectangle { visible: it.selected; anchors.fill: parent; radius: 24; color: Qt.alpha(m.col.accent, 0.28); border.width: 5; border.color: m.col.accent
            Rectangle { x: it.width - 51; y: 13; width: 38; height: 38; radius: 19; color: m.col.accent }
            Stroke { points: [[it.width - 40, 32], [it.width - 34, 39], [it.width - 23, 25]]; tint: m.col.on } }
        Repeater { model: fi.words
            Rectangle { required property var modelData
                x: modelData.x; y: it.height - (it.title === "" ? 40 : 94); width: modelData.w; height: 28; radius: 14; color: modelData.first ? m.col.accent : "#db1f1f24"
                Words { x: 10; base: 20; strong: true; size: 17; text: modelData.s; color: modelData.first ? m.col.on : "white" } } }
    } }
    Component { id: toastC; Item {
        readonly property real from: it.control === "busy" ? 34 : 84
        readonly property real more: it.sub !== "" ? it.value : 0
        Rectangle { anchors.fill: parent; radius: 36; color: m.col.text }
        Item { visible: it.control !== "busy"; x: 50; y: it.height / 2         // a mark for each sort of message, told apart by its shape
            Rectangle { x: -18; y: -18; width: 36; height: 36; radius: 18; color: m.col.bg }
            Stroke { visible: it.control === "done"; points: [[-8, 0], [-2, 7], [9, -6]]; tint: m.col.text }
            Stroke { visible: it.control === "error"; points: [[-7, -7], [7, 7]]; tint: m.col.text }
            Stroke { visible: it.control === "error"; points: [[7, -7], [-7, 7]]; tint: m.col.text }
            Stroke { visible: it.control === "note"; points: [[0, -9], [0, 3]]; tint: m.col.text }
            Rectangle { visible: it.control === "note"; x: -2.4; y: 6.6; width: 4.8; height: 4.8; radius: 2.4; color: m.col.text } }
        Words { box: [parent.from, 0, it.width - parent.from - 30 - parent.more + 2, it.height]; strong: true; size: 26; text: it.title; color: m.col.bg }
        Rectangle { visible: it.sub !== ""; x: it.width - parent.more - 8; y: 10; width: parent.more - 6; height: it.height - 20; radius: 26; color: m.col.bg
            Words { box: [0, 0, parent.width, parent.height]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 24; text: it.sub; color: m.col.text } }
    } }
    Component { id: viewerC; Item {
        Repeater { model: [-1, 1]
            Item { required property int modelData
                x: modelData < 0 ? 70 : it.width - 70; y: it.height / 2
                Rectangle { x: -38; y: -38; width: 76; height: 76; radius: 38; color: "#29ffffff" }
                Stroke { points: [[-6 * modelData, -14], [8 * modelData, 0], [-6 * modelData, 14]]; tint: "white"; thick: 5 } } }
        Item { x: it.width - 70; y: 60
            Rectangle { x: -32; y: -32; width: 64; height: 64; radius: 32; color: "#29ffffff" }
            Stroke { points: [[-10, -10], [10, 10]]; tint: "white" }
            Stroke { points: [[10, -10], [-10, 10]]; tint: "white" } }
        Words { box: [200, it.height - 78, it.width - 400, 50]; horizontalAlignment: Text.AlignHCenter; size: 24; text: it.title; color: "#d9ffffff" }
    } }
    Component { id: taskC; Item {
        Plate { m: it.m; radius: 28 }
        Pic { visible: it.tex; x: 32; y: (it.height - 112) / 2; width: 112; height: 112; path: it.tex }
        Rectangle { visible: !it.tex; x: 32; y: (it.height - 112) / 2; width: 112; height: 112; radius: 24; color: m.col.line
            Words { box: [0, 0, 112, 112]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 56; text: it.title.charAt(0); color: m.col.sub } }
        Words { box: [172, it.height / 2 - 48, it.width - 250, 44]; strong: true; size: 28; text: it.title; color: m.col.text }
        Words { box: [172, it.height / 2 + 4, it.width - 200, 34]; size: 20; text: it.sub; color: m.col.sub }
        Item { x: it.width - 38; y: 38
            Stroke { points: [[-9, -9], [9, 9]]; tint: m.col.sub }
            Stroke { points: [[9, -9], [-9, 9]]; tint: m.col.sub } }
    } }
    Component { id: catC; Item {
        readonly property color ink: it.selected ? m.col.accent : m.col.text
        Rectangle { visible: it.selected; y: 16; width: 6; height: it.height - 32; radius: 3; color: m.col.accent }
        Line { x: 28; y: it.height / 2 - 20; width: 40; height: 40; name: it.icon; tint: parent.ink }
        Words { box: [92, 0, it.width - 100, it.height]; strong: it.selected; size: 28; text: it.title; color: parent.ink }
    } }
    Component { id: tabC; Item {
        Rectangle { visible: it.selected && !it.icon; anchors.fill: parent; radius: height / 2; color: m.col.accent }
        Plate { m: it.m; visible: it.icon !== ""; radius: it.height / 2; depth: 0.7; fill: it.selected ? m.col.accent : m.col.card }
        Line { visible: it.icon !== ""; x: 24; y: it.height / 2 - 15; width: 30; height: 30; name: it.icon; tint: it.selected ? m.col.on : m.col.text }
        Words { box: it.icon ? [62, 0, it.width - 70, it.height] : [0, 0, it.width, it.height]; horizontalAlignment: it.icon ? Text.AlignLeft : Text.AlignHCenter
            strong: true; size: 24; text: it.title; color: it.selected ? m.col.on : it.icon ? m.col.text : m.col.sub }
    } }
    Component { id: buttonC; Item {
        Plate { m: it.m; radius: 20 }
        Words { box: [0, 0, it.width, it.height]; horizontalAlignment: Text.AlignHCenter; strong: true; size: 28; text: it.title; color: it.danger ? m.col.danger : m.col.text }
    } }
    Component { id: rowC; Item {
        id: ro
        readonly property real mid: it.height / 2
        readonly property real room: it.control === "toggle" || it.control === "radio" || it.control === "link" ? it.width - 202 : it.control === "slider" ? it.width - 620 : it.control === "value" || it.control === "choice" ? 330 : it.width - 72
        Plate { m: it.m; radius: 20 }
        Words { box: it.sub !== "" ? [36, 16, ro.room, 40] : [36, 0, ro.room, it.height]; size: 28; text: it.title; color: m.col.text }
        Words { visible: it.sub !== ""; box: [36, 55, ro.room, 30]; size: 20; text: it.sub; color: m.col.sub }
        Loader { anchors.fill: parent; sourceComponent: ({ toggle: toggleC, radio: radioC, choice: valueC, link: valueC, value: valueC, slider: sliderC })[it.control] ?? null }
        Component { id: toggleC; Item { x: it.width - 124; y: ro.mid - 24
            Rectangle { visible: it.value === true; width: 88; height: 48; radius: 24; color: m.col.accent }
            Groove { m: it.m; visible: it.value !== true; width: 88; height: 48; radius: 24; fill: m.col.line }
            Rectangle { x: it.value === true ? 46 : 6; y: 6; width: 36; height: 36; radius: 18; color: "white" } } }
        Component { id: radioC; Item {
            Item { visible: !!it.swatch; x: it.width - 130; y: ro.mid
                Rectangle { x: -21; y: -21; width: 42; height: 42; radius: 21; color: m.col.line }
                Rectangle { x: -18; y: -18; width: 36; height: 36; radius: 18; color: it.swatch ? it.swatch[m.col.dark ? "dark" : "light"][0] : "black" } }
            Stroke { visible: it.selected; points: [[it.width - 80, ro.mid], [it.width - 66, ro.mid + 14], [it.width - 40, ro.mid - 14]]; tint: m.col.accent; thick: 6 } } }
        Component { id: valueC; Item {
            Words { visible: it.control !== "link"; box: [380, 0, it.width - (it.control === "choice" ? 460 : 416), it.height]; horizontalAlignment: Text.AlignRight; size: 26; text: String(it.value); color: m.col.sub }
            Stroke { visible: it.control !== "value"; points: [[it.width - 54, ro.mid - 12], [it.width - 42, ro.mid], [it.width - 54, ro.mid + 12]]; tint: m.col.sub } } }
        Component { id: sliderC; Item {
            readonly property real at: 420 * Math.trunc(it.value) / 100
            Groove { m: it.m; x: it.width - 560 - (m.col.soft ? 3 : 0); y: ro.mid - 5 - (m.col.soft ? 3 : 0); width: m.col.soft ? 426 : 420; height: m.col.soft ? 16 : 10; radius: m.col.soft ? 8 : 5; fill: m.col.line }
            Rectangle { visible: parent.at >= 8; x: it.width - 560; y: ro.mid - 5; width: parent.at; height: 10; radius: 5; color: m.col.accent }
            Rectangle { x: it.width - 578 + parent.at; y: ro.mid - 18; width: 36; height: 36; radius: 18; color: m.col.accent }
            Words { box: [it.width - 120, 0, 90, it.height]; horizontalAlignment: Text.AlignRight; strong: true; size: 26; text: Math.trunc(it.value) + "%"; color: m.col.text } } }
    } }
}
