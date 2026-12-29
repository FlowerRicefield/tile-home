import QtQuick
import QtQuick.Window
import QtQml
import org.kde.kwin as KWin

// Quick settings: a panel over whatever app is in use. Meta+S, or the speaker in the bar.
// It only talks to shell.py while it is open.
Item {
    id: root
    readonly property rect area: KWin.Workspace.activeScreen.geometry
    readonly property real k: Math.min(area.width / 1920, area.height / 1080)
    property bool open: false
    property bool live: false
    property bool dark: true
    property var last: ({})          // slow values are only fetched on opening
    property int cur: 0
    property bool keysUsed: false
    property string held: ""         // slider being dragged
    property var touched: ({})       // key -> time of the user's last change
    readonly property color bg: dark ? "#fa26262a" : "#faebebee"
    readonly property color card: dark ? "#3a3a40" : "#ffffff"
    readonly property color ink: dark ? "#f4f4f6" : "#2c2c30"
    readonly property color sub: dark ? "#a9a9b2" : "#74747c"
    readonly property color rail: dark ? "#5b5b64" : "#cfcfd6"
    readonly property color accent: dark ? "#4f9dff" : "#2f6bff"

    onOpenChanged: {
        if (open) { keysUsed = false; cur = 0; live = true; ask(true); }
        else gone.restart();
    }
    Timer { id: gone; interval: 220; onTriggered: if (!root.open) root.live = false }
    Timer { interval: 1200; repeat: true; running: root.open; onTriggered: root.ask(false) }

    KWin.ShortcutHandler {
        name: "TileHomeQuick"
        text: "Tile Home: クイック設定"
        sequence: "Meta+S"
        onActivated: root.open = !root.open
    }
    KWin.DBusCall {
        id: state
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Quick"
        onFinished: v => root.apply(JSON.parse(v[0]))
    }
    KWin.DBusCall {
        id: act
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Do"
    }
    KWin.DBusCall {
        id: send
        service: "org.tilehome.Shell"; path: "/Shell"; dbusInterface: "org.tilehome.Shell"; method: "Send"
    }
    function ask(full) { state.arguments = [full]; state.call(); }
    function run(what, arg) { act.arguments = [what, String(arg)]; act.call(); }

    // Slider moves are sent at most every 50 ms, always ending with the newest value.
    property var waiting: ({})
    Timer {
        id: flush
        interval: 50
        onTriggered: { const w = root.waiting; root.waiting = {}; for (const key in w) root.run(key, w[key]); }
    }

    ListModel { id: rows }
    Timer { id: soon; interval: 120; onTriggered: root.ask(false) }

    function apply(d) {
        if (d.error) return;
        if (d.brightness === undefined) { d.brightness = last.brightness; d.bluetooth = last.bluetooth; }
        last = d;
        dark = d.dark;
        const r = [];
        const add = (key, type, label, more) => r.push(Object.assign(
            {key: key, type: type, label: label, sub: "", icon: "", pic: "", value: 0, on: false}, more));
        add("volume", "slider", "全体の音量", {icon: d.muted ? "mute" : "sound", value: d.volume, on: !d.muted});
        add("h1", "head", "音の出力先", {});
        for (const s of d.sinks) add("sink:" + s.name, "radio", s.label, {icon: s.icon, on: s.on});
        add("h2", "head", "アプリごとの音量", {});
        for (const s of d.streams)
            add("stream:" + s.index, "slider", s.label, {sub: s.sub === s.label ? "" : s.sub, icon: s.muted ? "mute" : "sound",
                pic: s.icon ? "file://" + encodeURI(s.icon) : "", value: s.volume, on: !s.muted});
        if (!d.streams.length) add("none", "note", "いま音を出しているアプリはありません", {});
        if (d.notes.length) {
            add("h4", "head", "最近の通知", {});
            for (const n of d.notes)
                add("note:" + n.id, "link", n.title || n.app, {sub: n.body.replace(/\n/g, " "), icon: "bell", pic: n.pic, on: true});
            add("noteclear", "link", "通知をすべて消す", {icon: "bell"});
        }
        add("h3", "head", "そのほか", {});
        add("dnd", "toggle", "通知を出さない", {icon: "bell", on: d.dnd});
        if (d.brightness !== null && d.brightness !== undefined) add("brightness", "slider", "画面の明るさ", {icon: "sun", value: d.brightness, on: true});
        if (d.mic !== null) add("mic", "toggle", "マイク", {icon: "mic", on: d.mic});
        if (d.bluetooth !== null && d.bluetooth !== undefined) add("bluetooth", "toggle", "Bluetooth", {icon: "bluetooth", on: d.bluetooth});
        add("settings", "link", "すべての設定", {icon: "gear"});

        let same = r.length === rows.count;
        for (let i = 0; same && i < r.length; i++) same = rows.get(i).key === r[i].key;
        if (!same) {
            if (held) return;
            const key = cur < rows.count ? rows.get(cur).key : "";
            rows.clear();
            r.forEach(x => rows.append(x));
            cur = Math.max(0, r.findIndex(x => x.key === key));
            return;
        }
        for (let i = 0; i < r.length; i++) {
            if (Date.now() - (touched[r[i].key] || 0) < 1500 || held === r[i].key) continue;
            for (const f of ["label", "sub", "icon", "pic", "value", "on"])
                if (rows.get(i)[f] !== r[i][f]) rows.setProperty(i, f, r[i][f]);
        }
    }

    function setValue(i, v) {
        const row = rows.get(i);
        v = Math.max(0, Math.min(100, Math.round(v)));
        touched[row.key] = Date.now();
        if (row.value === v) return;
        rows.setProperty(i, "value", v);
        waiting[row.key] = v;
        if (!flush.running) flush.start();
    }
    function mute(i) {
        const row = rows.get(i);
        if (row.key === "brightness") return;
        touched[row.key] = Date.now();
        rows.setProperty(i, "on", !row.on);
        rows.setProperty(i, "icon", row.on ? "sound" : "mute");
        run(row.key === "volume" ? "mute" : row.key.replace("stream:", "streammute:"), "");
    }
    function press(i) {
        const row = rows.get(i);
        if (!row) return;
        touched[row.key] = Date.now();
        if (row.type === "slider") mute(i);
        else if (row.type === "radio") {
            for (let j = 0; j < rows.count; j++)
                if (rows.get(j).type === "radio") { touched[rows.get(j).key] = Date.now(); rows.setProperty(j, "on", j === i); }
            touched["volume"] = 0;
            run("sink", row.key.slice(5));
        } else if (row.type === "toggle") {
            const on = !row.on;
            rows.setProperty(i, "on", on);
            if (row.key === "bluetooth") last.bluetooth = on;
            run(row.key, on ? "on" : "off");
        } else if (row.key === "noteclear") {
            run("noteclear", "");
            soon.start();
        } else if (row.key.startsWith("note:")) {
            run(row.key, "");
            open = false;
        } else if (row.type === "link") {
            open = false;
            send.arguments = ["settings"];
            send.call();
        }
    }
    function step(d) {
        keysUsed = true;
        let i = cur;
        do i += d; while (i >= 0 && i < rows.count && ["head", "note"].includes(rows.get(i).type));
        if (i >= 0 && i < rows.count) cur = i;
    }

    Instantiator {
        active: root.live
        delegate: Window {
            id: win
            property bool ready: false
            Component.onCompleted: { ready = true; keysItem.forceActiveFocus(); }
            visible: true
            // KWin only hands key presses to its own windows when they are popups.
            flags: Qt.Popup | Qt.FramelessWindowHint
            color: "transparent"
            x: root.area.x
            y: root.area.y
            width: root.area.width
            height: root.area.height

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.open = false }

            Item {
                id: keysItem
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => {
                    e.accepted = true;
                    const row = rows.get(root.cur);
                    if (e.key === Qt.Key_Escape) root.open = false;
                    else if (e.key === Qt.Key_Down) root.step(1);
                    else if (e.key === Qt.Key_Up) root.step(-1);
                    else if (row && row.type === "slider" && (e.key === Qt.Key_Left || e.key === Qt.Key_Right)) {
                        root.keysUsed = true;
                        root.setValue(root.cur, row.value + (e.key === Qt.Key_Left ? -5 : 5));
                    } else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key) && !e.isAutoRepeat) root.press(root.cur);
                }
            }

            Rectangle {
                id: panel
                readonly property real pad: 24 * root.k
                width: 600 * root.k
                height: Math.min(col.height + 2 * pad, win.height - 120 * root.k)
                x: win.width - width - 16 * root.k
                y: win.height - height - 96 * root.k
                radius: 32 * root.k
                color: root.bg
                border.width: 1
                border.color: root.rail
                visible: rows.count > 0
                transformOrigin: Item.BottomRight
                opacity: root.open && win.ready ? 1 : 0
                scale: root.open && win.ready ? 1 : 0.88
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Flickable {
                    id: flick
                    anchors.fill: parent
                    anchors.margins: panel.pad
                    contentHeight: col.height
                    clip: contentHeight > height
                    interactive: contentHeight > height && root.held === ""
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: col
                        width: flick.width
                        spacing: 8 * root.k
                        Repeater { model: rows; delegate: rowView }
                    }
                }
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
            c.lineWidth = 1.8;
            c.lineCap = "round";
            c.lineJoin = "round";
            const paths = {
                sound: "M4 9.5v5h3.5l4.5 4v-13l-4.5 4zM15.5 9c1.5 1.8 1.5 4.2 0 6M18 6.5c3 3.2 3 7.8 0 11",
                mute: "M4 9.5v5h3.5l4.5 4v-13l-4.5 4zM16 9.5l5 5M21 9.5l-5 5",
                headphones: "M4 14v-2a8 8 0 0 1 16 0v2M4 14h3v6h-1.500a1.500 1.500 0 0 1-1.500-1.500zM20 14h-3v6h1.500a1.500 1.500 0 0 0 1.500-1.500z",
                monitor: "M3.500 5h17v11h-17zM12 16v3.500M8 19.500h8",
                speaker: "M6.500 3.500h11v17h-11zM12 7.500v.1M12 11a3 3 0 1 0 .01 0",
                sun: "M12 8a4 4 0 1 0 .01 0M12 3v1.500M12 19.500v1.500M3 12h1.500M19.500 12h1.500M5.600 5.600l1 1M17.400 17.400l1 1M5.600 18.400l1-1M17.400 6.600l1-1",
                mic: "M12 3.500a2.700 2.700 0 0 1 2.700 2.700v5a2.700 2.700 0 0 1-5.400 0v-5a2.700 2.700 0 0 1 2.700-2.700M6 11.500a6 6 0 0 0 12 0M12 17.500v3",
                bluetooth: "M7 7.500l10 9L12 21V3l5 4.500-10 9",
                bell: "M6 16.500v-5.500a6 6 0 0 1 12 0v5.500l1.500 1.500h-15zM10 20.500h4",
                gear: "M4 7h9M17 7h3M4 17h3M11 17h9M15 4.800a2.200 2.200 0 1 0 .01 0M9 14.800a2.200 2.200 0 1 0 .01 0",
            };
            if (!paths[name]) return;
            c.beginPath();
            c.path = paths[name];
            c.stroke();
        }
    }

    Component {
        id: rowView
        Item {
            id: row
            required property int index
            required property string key
            required property string type
            required property string label
            required property string sub
            required property string icon
            required property string pic
            required property int value
            required property bool on
            readonly property real k: root.k
            readonly property bool plain: type === "head" || type === "note"
            readonly property bool chosen: root.keysUsed && root.cur === index
            width: parent ? parent.width : 0
            height: (type === "head" ? 34 : type === "note" ? 44 : type === "slider" ? 86 : 60) * k

            Rectangle {
                anchors.fill: parent
                visible: !row.plain
                radius: 18 * row.k
                color: root.card
                border.width: row.chosen ? 4 * row.k : area.containsMouse && row.type !== "slider" ? 2 * row.k : 0
                border.color: root.accent
            }
            Text {
                visible: row.plain
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4 * row.k
                x: 8 * row.k
                text: row.label
                color: root.sub
                font { family: "LINE Seed JP"; bold: row.type === "head"; pixelSize: 19 * row.k }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                enabled: !row.plain && row.type !== "slider"
                hoverEnabled: true
                onClicked: root.press(row.index)
            }
            Item {
                id: mark
                visible: !row.plain
                x: 14 * row.k
                anchors.verticalCenter: parent.verticalCenter
                width: 44 * row.k
                height: width
                Glyph {
                    anchors.fill: parent
                    anchors.margins: 6 * row.k
                    visible: !art.visible
                    name: row.icon
                    ink: row.type === "slider" && !row.on ? root.sub : root.ink
                }
                Image {
                    id: art
                    anchors.fill: parent
                    anchors.margins: 2 * row.k
                    visible: row.pic !== "" && row.on && status === Image.Ready
                    source: row.pic
                    sourceSize: Qt.size(88, 88)
                }
                MouseArea { anchors.fill: parent; enabled: row.type === "slider"; onClicked: root.mute(row.index) }
            }
            Text {
                visible: !row.plain
                x: 72 * row.k
                y: row.type === "slider" ? 12 * row.k : (parent.height - height) / 2
                width: (row.type === "slider" ? parent.width - 160 * row.k : parent.width - 150 * row.k)
                text: row.sub ? row.label + "  –  " + row.sub : row.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.ink
                font { family: "LINE Seed JP"; pixelSize: 21 * row.k; bold: row.type === "radio" && row.on }
            }
            Text {
                visible: row.type === "slider"
                anchors.right: parent.right
                anchors.rightMargin: 20 * row.k
                y: 12 * row.k
                text: row.on ? row.value + "%" : "消音"
                color: root.sub
                font { family: "LINE Seed JP"; bold: true; pixelSize: 20 * row.k }
            }
            Item {
                id: slide
                visible: row.type === "slider"
                x: 72 * row.k
                y: 46 * row.k
                width: parent.width - x - 28 * row.k
                height: 32 * row.k
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8 * row.k; radius: height / 2; color: root.rail }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: knob.x + knob.width / 2; height: 8 * row.k; radius: height / 2; color: row.on ? root.accent : root.sub }
                Rectangle {
                    id: knob
                    width: 26 * row.k; height: width; radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: (parent.width - width) * row.value / 100
                    color: row.on ? root.accent : root.sub
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8 * row.k
                    preventStealing: true
                    function to(mx) { root.setValue(row.index, (mx - 8 * row.k - knob.width / 2) / (slide.width - knob.width) * 100); }
                    onPressed: m => { root.held = row.key; to(m.x); }
                    onPositionChanged: m => to(m.x)
                    onReleased: root.held = ""
                    onCanceled: root.held = ""
                    onWheel: w => root.setValue(row.index, row.value + (w.angleDelta.y > 0 ? 5 : -5))
                }
            }
            Canvas {   // check mark of the chosen output
                visible: row.type === "radio" && row.on
                anchors.right: parent.right
                anchors.rightMargin: 24 * row.k
                anchors.verticalCenter: parent.verticalCenter
                width: 28 * row.k; height: width
                onVisibleChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    c.scale(width / 24, width / 24);
                    c.strokeStyle = root.accent;
                    c.lineWidth = 3.4; c.lineCap = "round"; c.lineJoin = "round";
                    c.beginPath(); c.moveTo(4, 13); c.lineTo(10, 19); c.lineTo(20, 6); c.stroke();
                }
            }
            Rectangle {
                visible: row.type === "toggle"
                anchors.right: parent.right
                anchors.rightMargin: 20 * row.k
                anchors.verticalCenter: parent.verticalCenter
                width: 64 * row.k; height: 36 * row.k; radius: height / 2
                color: row.on ? root.accent : root.rail
                Rectangle {
                    width: 28 * row.k; height: width; radius: width / 2
                    y: 4 * row.k
                    x: row.on ? parent.width - width - 4 * row.k : 4 * row.k
                    color: "#ffffff"
                    Behavior on x { NumberAnimation { duration: 120 } }
                }
            }
            Text {
                visible: row.type === "link"
                anchors.right: parent.right
                anchors.rightMargin: 24 * row.k
                anchors.verticalCenter: parent.verticalCenter
                text: "›"
                color: root.sub
                font.pixelSize: 34 * row.k
            }
        }
    }
}
