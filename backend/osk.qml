import QtQuick
import QtQuick.Window
import QtQml
import org.kde.kwin as KWin

// On-screen keyboard for cursor mode. It types through the virtual device of pad.py, so
// Fcitx/Mozc work as with a real keyboard. Loaded only while it is open.
Item {
    id: root
    readonly property rect area: KWin.Workspace.activeScreen.geometry
    readonly property real k: Math.min(area.width / 1920, area.height / 1080)
    readonly property bool dark: true
    readonly property color bg: dark ? "#fa26262a" : "#fa26262a"
    readonly property color card: dark ? "#3a3a40" : "#3a3a40"
    readonly property color ink: dark ? "#f4f4f6" : "#f4f4f6"
    readonly property color rail: dark ? "#5b5b64" : "#5b5b64"
    readonly property color accent: dark ? "#4f9dff" : "#4f9dff"
    readonly property color letter: dark ? "#ffffff" : "#ffffff"
    property bool shift: false
    property bool ctrl: false
    property bool raised: false
    // [label, with shift, key code, width]; words as codes are commands
    readonly property var keys: [
        [["Esc","",1,1],["1","!",2,1],["2","@",3,1],["3","#",4,1],["4","$",5,1],["5","%",6,1],["6","^",7,1],["7","&",8,1],["8","*",9,1],["9","(",10,1],["0",")",11,1],["-","_",12,1],["=","+",13,1],["⌫","",14,1.5]],
        [["Tab","",15,1.5],["q","Q",16,1],["w","W",17,1],["e","E",18,1],["r","R",19,1],["t","T",20,1],["y","Y",21,1],["u","U",22,1],["i","I",23,1],["o","O",24,1],["p","P",25,1],["[","{",26,1],["]","}",27,1],["\\","|",43,1]],
        [["あ/A","","ime",1.75],["a","A",30,1],["s","S",31,1],["d","D",32,1],["f","F",33,1],["g","G",34,1],["h","H",35,1],["j","J",36,1],["k","K",37,1],["l","L",38,1],[";",":",39,1],["'","\"",40,1],["Enter","",28,1.75]],
        [["Shift","","shift",2.25],["z","Z",44,1],["x","X",45,1],["c","C",46,1],["v","V",47,1],["b","B",48,1],["n","N",49,1],["m","M",50,1],[",","<",51,1],[".",">",52,1],["/","?",53,1],["`","~",41,1],["Del","",111,1.25]],
        [["Ctrl","","ctrl",1.5],["上へ","下へ","side",1.5],["スペース","",57,5.5],["←","",105,1],["↓","",108,1],["↑","",103,1],["→","",106,1],["閉じる","","close",2]]
    ]
    KWin.DBusCall {
        id: call
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Send"
    }
    function send(s) { call.arguments = [s]; call.call(); }
    function press(code) {
        if (code === "shift") shift = !shift;
        else if (code === "ctrl") ctrl = !ctrl;
        else if (code === "side") raised = !raised;
        else if (code === "close") send("osk:0");
        else if (code === "ime") send("ime");
        else {
            send("type:" + code + ":" + (shift ? 1 : 0) + ":" + (ctrl ? 1 : 0));
            shift = false;
            ctrl = false;
        }
    }

    Instantiator {
        active: true
        delegate: Window {
            visible: true
            flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
            color: "transparent"
            width: 1360 * root.k
            height: 470 * root.k
            x: root.area.x + (root.area.width - width) / 2
            y: root.area.y + (root.raised ? 16 * root.k : root.area.height - height - 96 * root.k)
            Rectangle {
                anchors.fill: parent
                radius: 32 * root.k
                color: root.bg
                border.width: 1
                border.color: root.rail
                Column {
                    anchors.centerIn: parent
                    spacing: 8 * root.k
                    Repeater {
                        model: root.keys
                        delegate: Row {
                            id: line
                            required property var modelData
                            readonly property real units: modelData.reduce((a, b) => a + b[3], 0)
                            readonly property real unit: (1312 * root.k - (modelData.length - 1) * spacing) / units
                            spacing: 8 * root.k
                            Repeater {
                                model: line.modelData
                                delegate: Rectangle {
                                    id: cap
                                    required property var modelData
                                    readonly property var code: modelData[2]
                                    readonly property bool lit: code === "shift" && root.shift || code === "ctrl" && root.ctrl
                                    width: line.unit * modelData[3]
                                    height: 78 * root.k
                                    radius: 16 * root.k
                                    color: hit.pressed || lit ? root.accent : hit.containsMouse ? root.rail : root.card
                                    scale: hit.pressed ? 0.93 : 1
                                    Behavior on scale { NumberAnimation { duration: 60 } }
                                    Text {
                                        anchors.centerIn: parent
                                        text: (cap.code === "side" ? root.raised : root.shift) && cap.modelData[1] !== "" ? cap.modelData[1] : cap.modelData[0]
                                        textFormat: Text.PlainText
                                        color: hit.pressed || cap.lit ? root.letter : root.ink
                                        font { family: "LINE Seed JP"; bold: true; pixelSize: (text.length > 1 ? 21 : 29) * root.k }
                                    }
                                    MouseArea {
                                        id: hit
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onPressed: {
                                            root.press(cap.code);
                                            if ([14, 57, 103, 105, 106, 108, 111].includes(cap.code)) { again.interval = 420; again.start(); }
                                        }
                                        onReleased: again.stop()
                                        onCanceled: again.stop()
                                    }
                                    Timer { id: again; repeat: true; onTriggered: { interval = 55; root.press(cap.code); } }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
