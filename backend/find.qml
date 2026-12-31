import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.kde.plasma.workspace.dbus as DBus

// The search bar (Super+F), over whatever is in use. Its own small process, kept by shell.py: windows made
// inside KWin, like quick.qml, get no Japanese input. shell.py finds and opens things, this only shows them.
Window {
    id: win
    property bool open: false
    property bool dark: true
    property var rows: []
    property int cur: 0
    property int asked: 0
    property string shownFor: ""      // what the rows belong to
    property bool eager: false        // Enter was faster than the search
    readonly property real k: Math.min(width / 1920, height / 1080)
    readonly property color bg: dark ? "#fa26262a" : "#faebebee"
    readonly property color card: dark ? "#3a3a40" : "#ffffff"
    readonly property color ink: dark ? "#f4f4f6" : "#2c2c30"
    readonly property color sub: dark ? "#a9a9b2" : "#74747c"
    readonly property color accent: dark ? "#4f9dff" : "#2f6bff"
    readonly property color letter: dark ? "#ffffff" : "#ffffff"     // written on the accent
    readonly property color rail: dark ? "#5b5b64" : "#cfcfd6"
    readonly property var art: ({
        web: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c5 5 5 12 0 17M12 3.5c-5 5-5 12 0 17"/>',
        find: '<circle cx="10.5" cy="10.5" r="6"/><path d="M15 15l5 5"/>',
        apps: '<rect x="4" y="4" width="16" height="16" rx="4"/>',
        files: '<path d="M6 3.500h8l4 4v13H6z"/>',
        ai: '<path d="M4 6.500a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-7l-4 3.500v-3.500H6a2 2 0 0 1-2-2z"/>'})
    function line(name, color) {
        return "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="'
            + String(color) + '" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' + (art[name] || art.files) + '</svg>');
    }

    visible: false
    color: "transparent"
    title: "Tile Home さがす"
    // Not the overlay layer: the list of conversions would be hidden below it.
    LayerShell.Window.scope: "tile-home-find"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1

    function call(member, args, done) {
        DBus.SessionBus.asyncCall({service: "org.tilehome.Shell", path: "/Shell", iface: "org.tilehome.Shell", member: member,
            arguments: args, signature: "(" + "s".repeat(args.length) + ")"}, r => { if (done) done(r); }, () => {});
    }
    DBus.SignalWatcher {
        busType: DBus.BusType.Session
        service: "org.tilehome.Shell"
        path: "/Shell"
        iface: "org.tilehome.Shell"
        function dbusFindOpen(s) { win.toggle(JSON.parse(String(s))); }
    }
    Component.onCompleted: call("FindReady", [])

    function toggle(e) {
        if (open || e.close) { open = false; return; }
        dark = e.dark;
        // A full-screen video or game covers the usual layer.
        LayerShell.Window.layer = e.full ? LayerShell.Window.LayerOverlay : LayerShell.Window.LayerTop;
        gone.stop();
        input.clear();
        rows = [];
        shownFor = "";
        eager = false;
        cur = 0;
        visible = true;
        open = true;
        input.forceActiveFocus();
    }
    onOpenChanged: { call("FindState", [open ? "1" : "0"]); if (!open) gone.restart(); }
    Timer { id: gone; interval: 130; onTriggered: win.visible = false }

    readonly property string words: (input.text.slice(0, input.cursorPosition) + input.preeditText + input.text.slice(input.cursorPosition)).trim()
    onWordsChanged: { eager = false; soon.restart(); }
    Timer { id: soon; interval: 45; onTriggered: win.look() }
    function look() {
        const n = ++asked, q = words;
        if (!q) { rows = []; shownFor = ""; return; }
        call("Find", [q], r => {
            if (n !== win.asked) return;
            win.rows = JSON.parse(r.value.value);
            win.cur = 0;
            win.shownFor = q;
            if (win.eager) win.choose(0, "");
        });
    }
    function choose(i, how) {
        if (!open) return;
        if (how === "ai") {
            if (!words) return;
            call("FindDo", [JSON.stringify({what: "ai", text: words})]);
            open = false;
            return;
        }
        if (shownFor !== words) { eager = true; return; }
        const r = rows[i];
        if (!r) return;
        call("FindDo", [JSON.stringify(Object.assign({text: words, where: how === "where"}, r))]);
        open = false;
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: win.open ? 0.4 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: win.open = false }

    Rectangle {
        id: panel
        width: 960 * win.k
        height: col.height
        x: (win.width - width) / 2
        y: 120 * win.k
        radius: 36 * win.k
        color: win.bg
        border.width: 1
        border.color: win.rail
        opacity: win.open ? 1 : 0
        scale: win.open ? 1 : 0.95
        transformOrigin: Item.Top
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        Column {
            id: col
            width: parent.width
            Item {
                width: parent.width
                height: 96 * win.k
                Image {
                    x: 32 * win.k
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42 * win.k
                    height: width
                    sourceSize: Qt.size(84, 84)
                    source: win.line("find", win.sub)
                }
                TextInput {
                    id: input
                    anchors.fill: parent
                    anchors.leftMargin: 94 * win.k
                    anchors.rightMargin: 36 * win.k
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    focus: true
                    color: win.ink
                    selectionColor: win.accent
                    font.family: "LINE Seed JP"
                    font.pixelSize: 34 * win.k
                    maximumLength: 2000
                    Keys.onPressed: e => {
                        const enter = e.key === Qt.Key_Return || e.key === Qt.Key_Enter;
                        e.accepted = true;
                        if (e.key === Qt.Key_Escape) win.open = false;
                        else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) win.cur = Math.min(win.rows.length - 1, win.cur + 1);
                        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) win.cur = Math.max(0, win.cur - 1);
                        else if (enter && !e.isAutoRepeat) win.choose(win.cur, e.modifiers & Qt.ControlModifier ? "ai" : e.modifiers & Qt.ShiftModifier ? "where" : "");
                        else e.accepted = enter;
                    }
                }
                Text {
                    anchors.fill: input
                    verticalAlignment: Text.AlignVCenter
                    visible: win.words === ""
                    text: "アプリ、ファイル、ウェブをさがす"
                    color: win.sub
                    font: input.font
                }
            }
            Repeater {
                model: win.rows
                delegate: Item {
                    id: row
                    required property int index
                    required property var modelData
                    readonly property bool on: index === win.cur
                    width: col.width
                    height: 66 * win.k
                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 16 * win.k
                        anchors.rightMargin: 16 * win.k
                        anchors.bottomMargin: 4 * win.k
                        radius: 18 * win.k
                        color: row.on ? win.accent : "transparent"
                    }
                    Image {
                        id: pic
                        x: 32 * win.k
                        y: 9 * win.k
                        width: 44 * win.k
                        height: width
                        asynchronous: true
                        sourceSize: Qt.size(96, 96)
                        fillMode: Image.PreserveAspectFit
                        source: row.modelData.pic ? "file://" + row.modelData.pic.split("/").map(encodeURIComponent).join("/") : win.line(row.modelData.icon, row.on ? win.letter : win.ink)
                    }
                    Text {
                        id: name
                        x: 94 * win.k
                        height: 62 * win.k
                        width: Math.min(implicitWidth, row.width - x - 56 * win.k - Math.min(where.implicitWidth, 330 * win.k))
                        verticalAlignment: Text.AlignVCenter
                        text: row.modelData.title
                        textFormat: Text.PlainText
                        elide: row.modelData.what === "file" ? Text.ElideMiddle : Text.ElideRight
                        color: row.on ? win.letter : win.ink
                        font.family: "LINE Seed JP"
                        font.bold: true
                        font.pixelSize: 25 * win.k
                    }
                    Text {
                        id: where
                        anchors.right: parent.right
                        anchors.rightMargin: 36 * win.k
                        height: 62 * win.k
                        width: Math.min(implicitWidth, 330 * win.k)
                        verticalAlignment: Text.AlignVCenter
                        text: row.modelData.sub
                        textFormat: Text.PlainText
                        elide: Text.ElideLeft
                        color: row.on ? win.letter : win.sub
                        font.family: "LINE Seed JP"
                        font.pixelSize: 20 * win.k
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        property point from: Qt.point(-1, -1)
                        // The list growing below a resting pointer must not choose for the user.
                        onPositionChanged: m => {
                            const p = mapToItem(null, m.x, m.y);
                            if (from.x >= 0 && (p.x !== from.x || p.y !== from.y)) win.cur = row.index;
                            from = p;
                        }
                        onClicked: win.choose(row.index, "")
                    }
                }
            }
            Text {
                width: parent.width
                height: 52 * win.k
                visible: win.rows.length > 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: ["Enter 開く"].concat(win.rows.some(r => r.what === "file") ? "Shift+Enter 入っているフォルダー" : [], win.rows.some(r => r.what === "ai") ? "Ctrl+Enter Hermesに聞く" : []).join("　　")
                color: win.sub
                font.family: "LINE Seed JP"
                font.pixelSize: 18 * win.k
            }
        }
    }
}
