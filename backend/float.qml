import QtQuick
import QtQuick.Window
import QtQml
import org.kde.kwin as KWin

// Loaded by shell.py only while an app covers the whole screen. Moving the mouse to
// the top right corner brings up the same three buttons for every app.
Item {
    id: root
    readonly property rect area: KWin.Workspace.activeScreen.geometry
    readonly property real k: Math.min(area.width / 1920, area.height / 1080)
    property bool shown: false

    function look() {
        const p = KWin.Workspace.cursorPos;
        const dx = area.x + area.width - p.x, dy = p.y - area.y;
        if (dx < 0 || dy < 0) { shown = false; return; }
        shown = shown ? (dx < 330 * k && dy < 130 * k) : (dx < 90 * k && dy < 40 * k);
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
        x: root.area.x + root.area.width - width
        y: root.area.y

        Rectangle {
            id: pill
            anchors.fill: parent
            anchors.margins: 12 * root.k
            radius: height / 2
            color: "#f226262a"
            border.color: "#5b5b64"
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
                    model: ["min", "max", "closecur"]
                    delegate: Rectangle {
                        id: button
                        required property string modelData
                        width: 68 * root.k
                        height: 52 * root.k
                        radius: height / 2
                        color: !mouse.containsMouse ? "transparent" : modelData === "closecur" ? "#d9303e" : "#4f9dff"
                        Canvas {
                            anchors.centerIn: parent
                            width: 24 * root.k
                            height: width
                            onPaint: {
                                const c = getContext("2d"), s = width / 24;
                                c.reset();
                                c.scale(s, s);
                                c.strokeStyle = "#ffffff";
                                c.lineWidth = 2.4;
                                c.lineCap = "round";
                                c.lineJoin = "round";
                                c.beginPath();
                                if (button.modelData === "min") { c.moveTo(4, 13); c.lineTo(20, 13); }
                                else if (button.modelData === "max") {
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
                            }
                        }
                    }
                }
            }
        }
    }
    }
}
