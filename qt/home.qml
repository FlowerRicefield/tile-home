// The home page drawn with Qt instead of Godot, to compare how it feels. Only this page; started by try.py,
// which hands over the tiles and colours and does what is printed here ("DO launch ...").
import QtQuick
import QtQuick.Window
import QtQuick.Effects

Window {
    id: win
    visible: true; width: 1600; height: 900; title: "Tile Home (Qt)"
    color: d.col.bg

    property var d: JSON.parse(Qt.application.arguments[Qt.application.arguments.length - 1])
    property int row: 0          // 0 tiles, 1 round buttons
    property int tile: 0
    property int nav: 0
    property real part: 0        // of a wheel notch
    property string note: ""
    readonly property real k: Math.min(width / 1920, height / 1080)

    FontLoader { id: bold; source: d.fonts + "/LINESeedJP-Bold.ttf" }
    FontLoader { id: reg; source: d.fonts + "/LINESeedJP-Regular.ttf" }
    onFrameSwapped: if (!said) { said = true; console.log("FIRST", Date.now()) }
    property bool said: false

    function go(r, i, mouse) {
        i = Math.max(0, Math.min((r ? d.navs : d.tiles).length - 1, i));
        if (r === row && i === (r ? nav : tile)) return;
        row = r;
        if (r) nav = i; else tile = i;
        // The row moves at once; the frame is told where its tile will be.
        if (!r) {
            const left = strip.goal + i * 390;
            if (left < 120) strip.goal += 120 - left;
            else if (left + 360 > page.width - 120) strip.goal -= left + 360 - (page.width - 120);
        }
        frame.travel(mouse);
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
        if (row) { note = d.words.only; hush.restart(); return; }
        frame.nudge();
        console.log("DO", d.tiles[tile].run);
    }

    Timer { id: hush; interval: 3000; onTriggered: win.note = "" }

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
            else return;
            e.accepted = true;
        }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => {
                const by = -(e.angleDelta.y || e.angleDelta.x) / 120;
                if (by * win.part < 0) win.part = 0;
                win.part += by;
                const n = Math.trunc(win.part);
                if (n) { win.part -= n; win.go(0, win.tile + n); }
            }
        }

        Rectangle { x: 120; y: 46; width: 76; height: 76; radius: 38; color: d.col.accent
            Text { anchors.centerIn: parent; text: d.user.charAt(0).toUpperCase(); color: "white"; font.family: bold.name; font.weight: bold.font.weight; font.pixelSize: 36 } }
        Text { x: 214; y: 66; text: d.user; color: d.col.text; font.family: reg.name; font.pixelSize: 28 }
        Text { id: clock; anchors.right: parent.right; anchors.rightMargin: 120; y: 60; color: d.col.text; font.family: bold.name; font.weight: bold.font.weight; font.pixelSize: 40
            function tell() { text = Qt.formatTime(new Date(), "h:mm") }
            Component.onCompleted: tell()
            Timer { interval: 5000; repeat: true; running: true; onTriggered: clock.tell() } }

        Text { x: strip.x + win.tile * 390; y: page.height * 0.5 - 300; visible: win.row === 0; text: d.tiles[win.tile].name
            color: d.col.accent; font.family: bold.name; font.weight: bold.font.weight; font.pixelSize: 32 }

        component Shade: MultiEffect {     // the soft theme: light from the upper left
            property real way: 1
            shadowEnabled: true; shadowBlur: 0.6; shadowHorizontalOffset: 8 * way; shadowVerticalOffset: 8 * way
            shadowColor: way > 0 ? d.col.low : d.col.high
        }

        Item {
            id: strip
            property real goal: 120
            x: goal; y: page.height * 0.5 - 230; width: d.tiles.length * 390; height: 360
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
            Repeater {
                model: d.tiles
                Item {
                    id: t
                    required property var modelData
                    required property int index
                    x: index * 390; width: 360; height: 360
                    Shade { visible: d.soft; source: card; anchors.fill: card; way: -1 }
                    Shade { visible: d.soft; source: card; anchors.fill: card }
                    Rectangle { id: card; anchors.fill: parent; radius: 28; color: d.col.card }
                    Image { anchors.centerIn: parent; width: 180; height: 180; sourceSize: Qt.size(360, 360); source: t.modelData.icon; asynchronous: true; mipmap: true }
                    HoverHandler { onPointChanged: if (hovered) win.points(0, t.index, point.scenePosition) }
                    TapHandler { onTapped: { win.go(0, t.index, true); win.press(); } }
                }
            }
        }

        Row {
            id: round
            anchors.horizontalCenter: parent.horizontalCenter; y: page.height - 290; spacing: 96
            Repeater {
                model: d.navs
                Item {
                    id: b
                    required property var modelData
                    required property int index
                    width: 104; height: 150
                    Shade { visible: d.soft; source: disc; anchors.fill: disc; way: -1 }
                    Shade { visible: d.soft; source: disc; anchors.fill: disc }
                    Rectangle { id: disc; width: 104; height: 104; radius: 52; color: d.col.card }
                    Image { anchors.centerIn: disc; width: 44; height: 44; sourceSize: Qt.size(88, 88); source: b.modelData.icon }
                    Text { anchors.horizontalCenter: disc.horizontalCenter; y: 118; text: b.modelData.name; color: d.col.text; font.family: reg.name; font.pixelSize: 22 }
                    HoverHandler { onPointChanged: if (hovered) win.points(1, b.index, point.scenePosition) }
                    TapHandler { onTapped: { win.go(1, b.index, true); win.press(); } }
                }
            }
        }

        // The frame: shrinks to a ball, crosses over, pops open. With the mouse it only pops, where the pointer is.
        Rectangle {
            id: frame
            property real cx: aimX
            property real cy: aimY
            property real open: 1            // 0 is the ball
            readonly property real aimX: win.row ? round.x + win.nav * 200 + 52 : strip.goal + win.tile * 390 + 180
            readonly property real aimY: win.row ? round.y + 52 : strip.y + 180
            readonly property real side: win.row ? 126 : 382
            property real big: 382
            width: 30 + (big - 30) * open; height: width
            x: cx - width / 2; y: cy - height / 2
            radius: Math.min(width / 2, win.row ? 63 : 39)
            color: open < 0.3 ? d.col.accent : "transparent"
            border.color: d.col.accent; border.width: 6
            function travel(mouse) {
                roll.stop(); pop.stop();
                if (mouse) { cx = aimX; cy = aimY; big = side; open = 0.9; pop.start(); }
                else { toX.to = aimX; toY.to = aimY; roll.start(); }
            }
            function nudge() { open = 0.94; pop.start(); }
            SequentialAnimation {
                id: roll
                NumberAnimation { target: frame; property: "open"; to: 0; duration: 30 }
                ParallelAnimation {
                    NumberAnimation { id: toX; target: frame; property: "cx"; duration: 60 }
                    NumberAnimation { id: toY; target: frame; property: "cy"; duration: 60 }
                }
                ScriptAction { script: { frame.big = frame.side; pop.start(); } }
            }
            SpringAnimation { id: pop; target: frame; property: "open"; to: 1; spring: 9; damping: 0.32; epsilon: 0.002 }
            Connections { target: page; function onWidthChanged() { if (!roll.running) { frame.cx = frame.aimX; frame.cy = frame.aimY; } }
                function onHeightChanged() { if (!roll.running) { frame.cx = frame.aimX; frame.cy = frame.aimY; } } }
        }

        Rectangle { visible: win.note !== ""; anchors.horizontalCenter: parent.horizontalCenter; y: page.height - 120; width: said.width + 72; height: 72; radius: 36; color: d.col.text
            Text { id: said; anchors.centerIn: parent; text: win.note; color: d.col.bg; font.family: bold.name; font.weight: bold.font.weight; font.pixelSize: 26 } }
    }
}
