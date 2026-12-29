import QtQuick
import QtQuick.Window
import QtQml
import org.kde.kwin as KWin

// The tray: a panel over whatever is in use. Super+T, or the arrow beside the clock.
// Menus open inside the panel instead of as separate windows.
Item {
    id: root
    readonly property rect area: KWin.Workspace.activeScreen.geometry
    readonly property real k: Math.min(area.width / 1920, area.height / 1080)
    property bool open: false
    property bool live: false
    property bool dark: true
    property bool ready: false
    property int cur: -1
    property string key: ""          // icon whose menu is showing
    property var trail: []           // [{id, label}] of the menus above the current one
    property string title: "タスクトレイ"
    readonly property color bg: dark ? "#fa26262a" : "#faebebee"
    readonly property color card: dark ? "#3a3a40" : "#ffffff"
    readonly property color ink: dark ? "#f4f4f6" : "#2c2c30"
    readonly property color sub: dark ? "#a9a9b2" : "#74747c"
    readonly property color rail: dark ? "#5b5b64" : "#cfcfd6"
    readonly property color accent: dark ? "#4f9dff" : "#2f6bff"

    onOpenChanged: {
        if (open) { ready = false; live = true; home(); }
        else gone.restart();
    }
    Timer { id: gone; interval: 220; onTriggered: if (!root.open) root.live = false }

    KWin.ShortcutHandler {
        name: "TileHomeTray"
        text: "Tile Home: タスクトレイ"
        sequence: ""
        onActivated: root.open = !root.open
    }
    KWin.DBusCall {
        id: call
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Tray"
        onFinished: v => root.apply(JSON.parse(v[0]))
    }
    function ask(what, k, i) { call.arguments = [what, k, i]; call.call(); }
    function home() { key = ""; trail = []; cur = -1; ask("list", "", 0); }

    ListModel { id: rows }
    function apply(d) {
        if (d.dark !== undefined) dark = d.dark;
        if (d.close) { open = false; return; }
        if (!d.rows) return;
        if (d.key !== undefined) key = d.key;
        title = d.title || "タスクトレイ";
        rows.clear();
        for (const r of d.rows)
            rows.append(Object.assign({type: "item", key: "", id: 0, label: "", note: "", pic: "", own: false, enabled: true, sub: false, check: false, menu: false}, r));
        cur = -1;
        ready = true;
    }
    function press(i) {
        const r = rows.get(i);
        if (!r || r.type !== "item" && r.type !== "app" || !r.enabled) return;
        if (r.type === "app") ask("press", r.key, 0);
        else if (r.sub) { trail = trail.concat([{id: r.id, label: r.label}]); ask("menu:" + r.label, key, r.id); }
        else ask("choose", key, r.id);
    }
    function menu(i) {
        const r = rows.get(i);
        if (r && r.type === "app" && r.menu) { trail = []; ask("menu:" + r.label, r.key, 0); }
    }
    function back() {
        if (key === "") { open = false; return; }
        if (!trail.length) { home(); return; }
        const t = trail.slice(0, -1);
        trail = t;
        if (t.length) ask("menu:" + t[t.length - 1].label, key, t[t.length - 1].id);
        else ask("menu:", key, 0);
    }
    function step(d) {
        let i = cur;
        do i += d; while (i >= 0 && i < rows.count && (rows.get(i).type === "sep" || rows.get(i).type === "none" || !rows.get(i).enabled));
        if (i >= 0 && i < rows.count) cur = i;
    }

    Instantiator {
        active: root.live
        delegate: Window {
            id: win
            Component.onCompleted: keysItem.forceActiveFocus()
            visible: true
            flags: Qt.Popup | Qt.FramelessWindowHint
            color: "transparent"
            x: root.area.x; y: root.area.y
            width: root.area.width; height: root.area.height

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.open = false }
            Item {
                id: keysItem
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => {
                    e.accepted = true;
                    if (e.key === Qt.Key_Escape || e.key === Qt.Key_Left || e.key === Qt.Key_Backspace) root.back();
                    else if (e.key === Qt.Key_Down) root.step(1);
                    else if (e.key === Qt.Key_Up) root.step(-1);
                    else if (e.key === Qt.Key_Right || e.key === Qt.Key_Menu) root.key === "" ? root.menu(root.cur) : root.press(root.cur);
                    else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key) && !e.isAutoRepeat) root.press(root.cur);
                }
            }

            Rectangle {
                id: panel
                readonly property real pad: 20 * root.k
                width: 480 * root.k
                height: Math.min(head.height + col.height + 2 * pad + 10 * root.k, win.height - 120 * root.k)
                x: win.width - width - 16 * root.k
                y: win.height - height - 96 * root.k
                radius: 32 * root.k
                color: root.bg
                border.width: 1
                border.color: root.rail
                transformOrigin: Item.BottomRight
                readonly property bool on: root.open && root.ready
                opacity: on ? 1 : 0
                scale: on ? 1 : 0.88
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Item {
                    id: head
                    x: panel.pad; y: panel.pad
                    width: parent.width - 2 * panel.pad
                    height: 52 * root.k
                    Text {
                        x: 14 * root.k
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 28 * root.k
                        text: (root.key !== "" ? "‹  " : "") + root.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: backArea.containsMouse && root.key !== "" ? root.accent : root.ink
                        font { family: "LINE Seed JP"; bold: true; pixelSize: 24 * root.k }
                    }
                    MouseArea { id: backArea; anchors.fill: parent; hoverEnabled: true; enabled: root.key !== ""; onClicked: root.back() }
                }
                Flickable {
                    id: flick
                    x: panel.pad
                    y: panel.pad + head.height + 10 * root.k
                    width: parent.width - 2 * panel.pad
                    height: parent.height - y - panel.pad
                    contentHeight: col.height
                    clip: contentHeight > height
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: col
                        width: flick.width
                        spacing: 6 * root.k
                        Repeater { model: rows; delegate: rowView }
                    }
                }
            }
        }
    }

    Component {
        id: rowView
        Item {
            id: row
            required property int index
            required property string type
            required property string label
            required property string note
            required property string pic
            required property bool own
            required property bool enabled
            required property bool sub
            required property bool check
            required property bool menu
            readonly property real k: root.k
            readonly property bool chosen: root.cur === index
            width: parent ? parent.width : 0
            height: (type === "app" ? 76 : type === "sep" ? 13 : 56) * k

            Rectangle {      // separator
                visible: row.type === "sep"
                anchors.verticalCenter: parent.verticalCenter
                x: 14 * row.k; width: parent.width - 28 * row.k; height: 1
                color: root.rail
            }
            Rectangle {
                anchors.fill: parent
                visible: (row.type === "app" || row.type === "item") && row.enabled
                radius: 18 * row.k
                color: root.card
                border.width: row.chosen ? 4 * row.k : hot.containsMouse ? 2 * row.k : 0
                border.color: root.accent
            }
            MouseArea {
                id: hot
                anchors.fill: parent
                enabled: row.enabled && (row.type === "app" || row.type === "item")
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: m => m.button === Qt.RightButton && row.type === "app" ? root.menu(row.index) : root.press(row.index)
            }
            Rectangle {      // many tray icons are plain white or black: give them a plate both show up on
                id: plate
                visible: row.type === "app"
                x: 14 * row.k
                anchors.verticalCenter: parent.verticalCenter
                width: 52 * row.k; height: width; radius: 14 * row.k
                color: row.own ? "#7d7d88" : "transparent"
                Image {
                    id: art
                    anchors.fill: parent
                    anchors.margins: (row.own ? 9 : 3) * row.k
                    source: row.pic
                    sourceSize: Qt.size(96, 96)
                    fillMode: Image.PreserveAspectFit
                }
                Text {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: row.label.charAt(0)
                    color: "#ffffff"
                    font { family: "LINE Seed JP"; bold: true; pixelSize: 26 * row.k }
                }
            }
            Column {
                x: (row.type === "app" ? 82 : 22) * row.k
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - (row.menu ? 76 : 48) * row.k
                Text {
                    width: parent.width
                    text: row.label
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: row.enabled ? root.ink : root.sub
                    font { family: "LINE Seed JP"; pixelSize: 21 * row.k }
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: row.note.split("\n")[0]
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.sub
                    font { family: "LINE Seed JP"; pixelSize: 16 * row.k }
                }
            }
            Text {
                visible: row.sub || row.check
                anchors.right: parent.right
                anchors.rightMargin: 20 * row.k
                anchors.verticalCenter: parent.verticalCenter
                text: row.sub ? "›" : "✓"
                color: row.sub ? root.sub : root.accent
                font { bold: row.check; pixelSize: (row.sub ? 32 : 24) * row.k }
            }
            Rectangle {      // menu button
                visible: row.menu
                anchors.right: parent.right
                anchors.rightMargin: 12 * row.k
                anchors.verticalCenter: parent.verticalCenter
                width: 52 * row.k; height: width; radius: width / 2
                color: dots.containsMouse ? root.rail : "transparent"
                Row {
                    anchors.centerIn: parent
                    spacing: 5 * row.k
                    Repeater { model: 3; delegate: Rectangle { width: 5 * row.k; height: width; radius: width / 2; color: root.ink } }
                }
                MouseArea { id: dots; anchors.fill: parent; hoverEnabled: true; onClicked: root.menu(row.index) }
            }
        }
    }
}
