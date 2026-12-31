import QtQuick
import QtQuick.Window
import QtQml
import org.kde.kwin as KWin

// Loaded by shell.py while an app is showing. Resting the mouse in the top right corner of
// the app brings up the same three buttons for every app: home, larger or back, close.
Item {
    id: root
    readonly property rect area: KWin.Workspace.activeScreen.geometry
    readonly property real k: Math.min(area.width / 1920, area.height / 1080)
    readonly property bool dark: true     // over whatever app: always the dark side of the theme
    readonly property color bg: dark ? "#f226262a" : "#f226262a"
    readonly property color rail: dark ? "#5b5b64" : "#5b5b64"
    readonly property color accent: dark ? "#4f9dff" : "#4f9dff"
    readonly property color letter: dark ? "#ffffff" : "#ffffff"
    property bool shown: false
    property rect at: area           // the app the buttons belong to
    property bool big: false         // it covers the whole screen

    function look() {
        const w = KWin.Workspace.activeWindow, p = KWin.Workspace.cursorPos;
        if (!w || !w.normalWindow || w.transient || w.fullScreen || w.move || w.resize || String(w.resourceClass) === "Tile Home") { shown = false; rest.stop(); return; }
        const g = w.frameGeometry, dx = g.x + g.width - p.x, dy = p.y - g.y;
        if (shown) {
            if (dx < -14 * k || dy < -14 * k || dx > 330 * k || dy > 130 * k) shown = false;
            return;
        }
        // The gap around the app counts too, so that pushing into the corner of the screen works.
        const near = dx >= -14 * k && dy >= -14 * k && dx < 70 * k && dy < 40 * k;
        if (!near) rest.stop();
        else if (!rest.running) rest.start();
    }
    // Passing through on the way to the app's own buttons must not cover them.
    Timer {
        id: rest
        interval: 130
        onTriggered: {
            const w = KWin.Workspace.activeWindow;
            if (!w) return;
            root.at = w.frameGeometry;
            root.big = w.frameGeometry.height > root.area.height * 0.97;
            root.shown = true;
        }
    }
    Connections {
        target: KWin.Workspace
        function onCursorPosChanged() { root.look(); }
    }
    KWin.DBusCall {
        id: call
        service: "org.tilehome.Shell"
        path: "/Shell"
        dbusInterface: "org.tilehome.Shell"
        method: "Send"
    }

    onShownChanged: if (shown) live = true; else fade.restart()
    property bool live: false
    Timer { id: fade; interval: 200; onTriggered: if (!root.shown) root.live = false }

    // Created on demand: a Window declared inside an Item waits for a parent window forever.
    Instantiator {
        active: root.live
        delegate: Window {
        id: win
        property bool ready: false
        Component.onCompleted: ready = true
        visible: true
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.X11BypassWindowManagerHint | Qt.WindowDoesNotAcceptFocus
        color: "transparent"
        width: 268 * root.k
        height: 92 * root.k
        x: root.at.x + root.at.width - width
        y: root.at.y

        Rectangle {
            id: pill
            anchors.fill: parent
            anchors.margins: 12 * root.k
            radius: height / 2
            color: root.bg
            border.color: root.rail
            border.width: 1
            opacity: root.shown && win.ready ? 1 : 0
            scale: root.shown && win.ready ? 1 : 0.8
            transformOrigin: Item.TopRight
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Row {
                anchors.centerIn: parent
                spacing: 8 * root.k
                Repeater {
                    model: ["min", "enlarge", "closecur"]
                    delegate: Rectangle {
                        id: button
                        required property string modelData
                        width: 68 * root.k
                        height: 52 * root.k
                        radius: height / 2
                        color: !mouse.containsMouse ? "transparent" : modelData === "closecur" ? "#d9303e" : root.accent
                        Canvas {
                            readonly property bool lit: mouse.containsMouse
                            onLitChanged: requestPaint()
                            anchors.centerIn: parent
                            width: 24 * root.k
                            height: width
                            onPaint: {
                                const c = getContext("2d"), s = width / 24;
                                c.reset();
                                c.scale(s, s);
                                c.strokeStyle = mouse.containsMouse && button.modelData !== "closecur" ? root.letter : "#ffffff";
                                c.lineWidth = 2.4;
                                c.lineCap = "round";
                                c.lineJoin = "round";
                                c.beginPath();
                                if (button.modelData === "min") { c.moveTo(4, 13); c.lineTo(20, 13); }
                                else if (button.modelData === "enlarge" && !root.big) {
                                    // arrows pointing outwards: larger
                                    c.moveTo(14, 10); c.lineTo(20, 4); c.moveTo(15, 4); c.lineTo(20, 4); c.lineTo(20, 9);
                                    c.moveTo(10, 14); c.lineTo(4, 20); c.moveTo(4, 15); c.lineTo(4, 20); c.lineTo(9, 20);
                                } else if (button.modelData === "enlarge") {
                                    // arrows pointing inwards: back into the frame
                                    c.moveTo(20, 4); c.lineTo(14, 10); c.moveTo(14, 5); c.lineTo(14, 10); c.lineTo(19, 10);
                                    c.moveTo(4, 20); c.lineTo(10, 14); c.moveTo(10, 19); c.lineTo(10, 14); c.lineTo(5, 14);
                                } else { c.moveTo(5, 5); c.lineTo(19, 19); c.moveTo(19, 5); c.lineTo(5, 19); }
                                c.stroke();
                            }
                        }
                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                call.arguments = [button.modelData];
                                call.call();
                                root.shown = false;
                            }
                        }
                    }
                }
            }
        }
    }
    }
}
