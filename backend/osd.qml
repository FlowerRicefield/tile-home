import QtQuick
import QtQuick.Window
import QtQml
import org.kde.kwin as KWin

// Volume, notifications and short messages on top of everything, in the Tile Home look.
Item {
    id: root
    readonly property rect area: KWin.Workspace.activeScreen.geometry
    readonly property real k: Math.min(area.width / 1920, area.height / 1080)
    property bool dark: true
    readonly property color bg: dark ? "#fa26262a" : "#faffffff"
    readonly property color ink: dark ? "#f4f4f6" : "#2c2c30"
    readonly property color sub: dark ? "#a9a9b2" : "#74747c"
    readonly property color rail: dark ? "#5b5b64" : "#cfcfd6"
    readonly property color accent: dark ? "#4f9dff" : "#2f6bff"
    readonly property color letter: dark ? "#ffffff" : "#ffffff"     // written on the accent
    readonly property color warn: dark ? "#ff6b74" : "#d9303e"

    // --- events, one per answered call
    KWin.DBusCall {
        id: next
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Show"
        onFinished: v => { if (v[0]) root.take(JSON.parse(v[0])); Qt.callLater(next.call); }
        onFailed: again.start()
    }
    Timer { id: again; interval: 1000; onTriggered: next.call() }
    Component.onCompleted: next.call()
    KWin.DBusCall {
        id: act
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Do"
    }
    function run(what, arg) { act.arguments = [what, arg]; act.call(); }

    function take(e) {
        if (e.dark !== undefined) dark = e.dark;
        if (e.t === "osd") {
            const i = e.icon;
            pillIcon = /muted/.test(i) ? (/mic/.test(i) ? "micoff" : "mute") : /mic/.test(i) ? "mic" : /audio/.test(i) ? "sound"
                     : /bright|display/.test(i) ? "sun" : "info";
            pillValue = e.value;
            pillTop = Math.max(100, e.top);
            pillText = e.value < 0 ? e.text : pillIcon === "mute" ? "消音" : e.value + "%";
            pillKeys = [];
            pill(e.ms || 1600);
        } else if (e.t === "cursor") {
            pillIcon = "pointer";
            pillValue = -1;
            pillText = e.on ? "カーソル操作" : "カーソル操作を終わりました";
            pillKeys = e.on ? [[e.swap ? "B" : "A", "クリック"], [e.swap ? "A" : "B", "もどる"], ["X", "右クリック"], ["Y", "Esc"], ["R3", "キーボード"], ["HOME", "ホーム"], ["L3", "おわる"]] : [];
            pill(e.on ? 5000 : 1600);
        } else if (e.t === "shot") {
            pillIcon = e.ok ? "camera" : "info";
            pillValue = -1;
            pillText = e.ok ? (e.copied ? "スクリーンショットを保存して、コピーしました" : "スクリーンショットを保存しました") : "スクリーンショットを撮れませんでした";
            pillKeys = [];
            pill(2200);
        } else if (e.t === "note") {
            drop(e.id);
            cards.insert(0, {nid: e.id, app: e.app, title: e.title, body: e.body, pic: e.pic, urgent: e.urgent,
                             acts: JSON.stringify(e.actions), age: 0, leaving: false});
            while (cards.count > 3) cards.remove(3);
        } else if (e.t === "line") {
            line = e.on;
            if (e.on) { gapL = e.rects[0][0] + e.rects[0][2]; gapR = e.rects[1][0]; gapY = e.rects[0][1]; gapH = e.rects[0][3]; whole = [e.rects[0][0], e.rects[1][0] + e.rects[1][2]]; }
            else held = false;
        } else if (e.t === "clear") {
            cards.clear();
        } else if (e.t === "gone") {
            leave(e.id);
        }
    }

    // --- one pill at the top centre
    property string pillIcon: ""
    property string pillText: ""
    property int pillValue: -1
    property int pillTop: 100
    property var pillKeys: []
    property bool pillOn: false
    property bool pillLive: false
    function pill(ms) { pillLive = true; pillOn = true; hide.interval = ms; hide.restart(); gone.stop(); }
    Timer { id: hide; onTriggered: { root.pillOn = false; gone.restart(); } }
    Timer { id: gone; interval: 250; onTriggered: root.pillLive = false }

    Instantiator {
        active: root.pillLive
        delegate: Window {
            id: pw
            property bool ready: false
            Component.onCompleted: ready = true
            visible: true
            flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
            color: "transparent"
            width: 1500 * root.k
            height: 130 * root.k
            x: root.area.x + (root.area.width - width) / 2
            y: root.area.y
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: (root.pillOn && pw.ready ? 28 : -80) * root.k
                Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                width: line.width + 56 * root.k
                height: 76 * root.k
                radius: height / 2
                color: root.bg
                border.width: 1
                border.color: root.rail
                Row {
                    id: line
                    anchors.centerIn: parent
                    spacing: 18 * root.k
                    Glyph { name: root.pillIcon; ink: root.ink; width: 40 * root.k; height: width; anchors.verticalCenter: parent.verticalCenter }
                    Item {
                        visible: root.pillValue >= 0
                        width: 320 * root.k; height: 10 * root.k
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle { anchors.fill: parent; radius: height / 2; color: root.rail }
                        Rectangle {
                            height: parent.height; radius: height / 2
                            width: Math.max(0, Math.min(1, root.pillValue / root.pillTop)) * parent.width
                            color: root.pillIcon === "mute" ? root.sub : root.accent
                            Behavior on width { NumberAnimation { duration: 90 } }
                        }
                    }
                    Text {
                        text: root.pillText
                        textFormat: Text.PlainText
                        width: root.pillValue >= 0 ? 76 * root.k : Math.min(implicitWidth, 900 * root.k)
                        elide: Text.ElideRight
                        color: root.ink
                        anchors.verticalCenter: parent.verticalCenter
                        font { family: "LINE Seed JP"; bold: true; pixelSize: 25 * root.k }
                    }
                    Repeater {
                        model: root.pillKeys
                        delegate: Row {
                            required property var modelData
                            spacing: 8 * root.k
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                            Rectangle {
                                width: Math.max(height, cap.implicitWidth + 18 * root.k); height: 34 * root.k; radius: height / 2
                                color: root.ink
                                Text { id: cap; anchors.centerIn: parent; text: modelData[0]; color: root.dark ? "#26262a" : "#ffffff"; font { family: "LINE Seed JP"; bold: true; pixelSize: 18 * root.k } }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[1]; color: root.ink; font { family: "LINE Seed JP"; pixelSize: 20 * root.k } }
                        }
                    }
                }
            }
        }
    }

    // --- the line between two apps. It has to be here, on top: many apps have an invisible
    // resize border around their window that would catch the mouse in the gap.
    property bool line: false
    property bool held: false
    property real gapL: 0
    property real gapR: 0
    property real gapY: 0
    property real gapH: 0
    property var whole: [0, 1]
    property real wish: 0.5
    KWin.DBusCall {
        id: tell
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Send"
    }
    function divide(end) { tell.arguments = ["ratio:" + wish.toFixed(4) + (end ? ",1" : ",0")]; tell.call(); }
    function aim() {
        const gap = gapR - gapL, x = (KWin.Workspace.cursorPos.x - area.x) / k;
        wish = Math.max(0.2, Math.min(0.8, (x - whole[0] - gap / 2) / (whole[1] - whole[0] - gap)));
        for (const s of [1 / 3, 0.5, 2 / 3]) if (Math.abs(wish - s) < 0.012) wish = s;
    }
    Timer { id: pace; interval: 30; onTriggered: if (root.held) root.divide(false) }
    Instantiator {
        active: root.line
        delegate: Window {
            visible: true
            flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
            color: "transparent"
            x: root.area.x + root.gapL * root.k
            y: root.area.y + root.gapY * root.k
            width: Math.max(8, (root.gapR - root.gapL) * root.k)
            height: root.gapH * root.k
            Rectangle {
                anchors.centerIn: parent
                width: 6 * root.k
                height: (root.held || grip.containsMouse ? 130 : 90) * root.k
                radius: width / 2
                color: root.held || grip.containsMouse ? root.accent : root.sub
                Behavior on height { NumberAnimation { duration: 120 } }
            }
            MouseArea {
                id: grip
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.SplitHCursor
                onPressed: root.held = true
                onPositionChanged: if (root.held) { root.aim(); if (!pace.running) pace.start(); }
                onReleased: if (root.held) { root.held = false; root.aim(); root.divide(true); }
                onDoubleClicked: { root.held = false; root.wish = 0.5; root.divide(true); }
            }
        }
    }

    // --- notification cards, top right, below the clock of the home screen
    ListModel { id: cards }
    property bool over: false
    function at(id) { for (let i = 0; i < cards.count; i++) if (cards.get(i).nid === id) return i; return -1; }
    function drop(id) { const i = at(id); if (i >= 0) cards.remove(i); }
    function leave(id) { const i = at(id); if (i >= 0) cards.setProperty(i, "leaving", true); }
    Timer {
        interval: 250; repeat: true; running: cards.count > 0
        onTriggered: {
            for (let i = cards.count - 1; i >= 0; i--) {
                const c = cards.get(i);
                if (c.leaving) { if (c.age < 0) cards.remove(i); else cards.setProperty(i, "age", -1); }
                else if (!root.over && !c.urgent) {
                    cards.setProperty(i, "age", c.age + 250);
                    if (c.age + 250 >= 7000) cards.setProperty(i, "leaving", true);
                }
            }
        }
    }
    Instantiator {
        active: cards.count > 0
        onActiveChanged: root.over = false
        delegate: Window {
            visible: true
            flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
            color: "transparent"
            width: 520 * root.k
            height: Math.max(1, stack.height)
            x: root.area.x + root.area.width - width - 24 * root.k
            y: root.area.y + 150 * root.k
            HoverHandler { onHoveredChanged: root.over = hovered }
            Column {
                id: stack
                width: parent.width
                spacing: 12 * root.k
                move: Transition { NumberAnimation { properties: "y"; duration: 180; easing.type: Easing.OutCubic } }
                Repeater { model: cards; delegate: noteView }
            }
        }
    }

    Component {
        id: noteView
        Item {
            id: note
            required property int nid
            required property string app
            required property string title
            required property string body
            required property string pic
            required property bool urgent
            required property string acts
            required property bool leaving
            readonly property var buttons: JSON.parse(acts)
            readonly property real k: root.k
            property bool ready: false
            Component.onCompleted: ready = true
            width: parent ? parent.width : 0
            height: card.height
            Rectangle {
                id: card
                width: parent.width
                height: words.height + 36 * note.k
                x: note.ready && !note.leaving ? 0 : 80 * note.k
                opacity: note.ready && !note.leaving ? 1 : 0
                Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 160 } }
                radius: 24 * note.k
                color: root.bg
                border.width: note.urgent ? 3 * note.k : hot.containsMouse ? 3 * note.k : 1
                border.color: note.urgent ? root.warn : hot.containsMouse ? root.accent : root.rail
                MouseArea {
                    id: hot
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: { root.run("note:" + note.nid, ""); root.leave(note.nid); }
                }
                Image {
                    id: face
                    x: 20 * note.k; y: 20 * note.k
                    width: 60 * note.k; height: width
                    source: note.pic
                    sourceSize: Qt.size(120, 120)
                    fillMode: Image.PreserveAspectFit
                    visible: status === Image.Ready
                }
                Glyph { anchors.fill: face; anchors.margins: 8 * note.k; visible: !face.visible; name: "info"; ink: root.sub }
                Column {
                    id: words
                    x: 98 * note.k; y: 18 * note.k
                    width: parent.width - x - 60 * note.k
                    spacing: 4 * note.k
                    Text { width: parent.width; text: note.app; visible: text !== "" && text !== note.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: root.sub; font { family: "LINE Seed JP"; pixelSize: 17 * note.k } }
                    Text { width: parent.width; text: note.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: root.ink; font { family: "LINE Seed JP"; bold: true; pixelSize: 22 * note.k } }
                    Text { width: parent.width; text: note.body; visible: text !== ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; color: root.ink; font { family: "LINE Seed JP"; pixelSize: 19 * note.k } }
                    Row {
                        visible: note.buttons.length > 0
                        topPadding: 8 * note.k
                        spacing: 10 * note.k
                        Repeater {
                            model: note.buttons
                            delegate: Rectangle {
                                required property var modelData
                                width: Math.min(170 * note.k, word.implicitWidth + 36 * note.k); height: 42 * note.k; radius: height / 2
                                color: press.containsMouse ? root.accent : root.rail
                                Text { id: word; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 24 * note.k); elide: Text.ElideRight; text: modelData.label; textFormat: Text.PlainText; color: press.containsMouse ? root.letter : root.ink; font { family: "LINE Seed JP"; bold: true; pixelSize: 18 * note.k } }
                                MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; onClicked: { root.run("note:" + note.nid, modelData.key); root.leave(note.nid); } }
                            }
                        }
                    }
                }
                Glyph { name: "close"; ink: shut.containsMouse ? root.accent : root.sub; width: 26 * note.k; height: width; x: parent.width - width - 18 * note.k; y: 18 * note.k }
                MouseArea { id: shut; hoverEnabled: true; width: 60 * note.k; height: width; x: parent.width - width; onClicked: { root.run("noteclose:" + note.nid, ""); root.leave(note.nid); } }
            }
        }
    }

    component Glyph: Canvas {
        property string name
        property color ink
        onNameChanged: requestPaint()
        onInkChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.scale(width / 24, width / 24);
            c.strokeStyle = ink;
            c.lineWidth = 1.9;
            c.lineCap = "round";
            c.lineJoin = "round";
            const mic = "M12 3.5a2.7 2.7 0 0 1 2.7 2.7v5a2.7 2.7 0 0 1-5.4 0v-5a2.7 2.7 0 0 1 2.7-2.7M6 11.5a6 6 0 0 0 12 0M12 17.5v3";
            const paths = {
                sound: "M4 9.5v5h3.5l4.5 4v-13l-4.5 4zM15.5 9c1.5 1.8 1.5 4.2 0 6M18 6.5c3 3.2 3 7.8 0 11",
                mute: "M4 9.5v5h3.5l4.5 4v-13l-4.5 4zM16 9.5l5 5M21 9.5l-5 5",
                sun: "M12 8a4 4 0 1 0 .01 0M12 3v1.5M12 19.5v1.5M3 12h1.5M19.5 12h1.5M5.6 5.6l1 1M17.4 17.4l1 1M5.6 18.4l1-1M17.4 6.6l1-1",
                mic: mic, micoff: mic + "M4 4l16 16",
                pointer: "M6 3.5l12.500 8.500l-5.500 1l3 6l-2.500 1.200l-3-6l-4.500 3.800z",
                camera: "M4 8h3.500l1.500-2.500h6l1.500 2.500h3.500v11h-16zM12 10a3.300 3.300 0 1 0 .01 0",
                info: "M12 3.500a8.500 8.500 0 1 0 .01 0M12 11v5.500M12 7.500v.1",
                close: "M6 6l12 12M18 6L6 18",
            };
            if (!paths[name]) return;
            c.beginPath();
            c.path = paths[name];
            c.stroke();
        }
    }
}
