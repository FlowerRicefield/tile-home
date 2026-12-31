import QtQuick

// The same as glide.gd: a list that glides to where it is sent. Every new push only moves the goal.
Item {
    id: g
    objectName: "glide"
    clip: true
    property var m
    property real goal: 0
    property real at: 0
    property int scroll: 0
    property bool wheeling: false       // moved by the wheel: the pointer must not pull it back
    property real long_: 0              // height of what is inside, with its margins of 24
    property var more: null             // called when it moves
    readonly property bool barred: long_ > height + 0.5
    readonly property real most: Math.max(0, long_ - height)
    readonly property alias inner: inner
    readonly property real room: width - 48 - (barred ? 8 : 0)
    readonly property bool moving: at !== goal
    onScrollChanged: if (more) more()
    onMostChanged: if (scroll > most) jump(most)

    function jump(to) { at = goal = scroll = Math.round(to); wheeling = false; veil.amount = 0; }
    function send(to) { goal = Math.max(0, Math.min(most, to)); wheeling = false; if (moving) m.wake(); }
    function wheel(by) { send(goal + by); wheeling = true; }
    function step(dt) {
        if (!moving) { wheeling = false; veil.amount = 0; return; }
        const was = at;
        at = goal + (at - goal) * Math.exp(-14 * Math.min(dt, 0.034));
        if (Math.abs(goal - at) < 0.5) at = goal;
        scroll = Math.round(at);
        const far = Math.min(Math.abs((at - was) / Math.max(0.0001, Math.min(dt, 0.034))) * m.stage.shutter(), height / 5);
        veil.amount = far >= 1 ? far / height : 0;
    }

    Item { id: inner; x: 24; y: 24 - g.scroll; width: g.room; height: g.long_ - 48 }
    Rectangle {
        id: bar
        objectName: "thing"
        property bool mouse: true
        property bool held: false
        property real from: 0
        visible: g.barred; x: g.width - 8; width: 8; height: g.height; radius: 4; color: "#991a1a1a"
        function mDown(e) { const y = mapFromItem(m, 0, e.y).y; held = true; if (y < grip.y || y > grip.y + grip.height) g.jump(Math.max(0, Math.min(g.most, (y - grip.height / 2) / height * g.long_))); from = y - grip.y; }
        function mMove(e) { if (held) g.jump(Math.max(0, Math.min(g.most, (mapFromItem(m, 0, e.y).y - from) / height * g.long_))); }
        function mUp() { held = false; }
        Rectangle { id: grip; width: 8; radius: 4; height: Math.max(8, g.height * g.height / Math.max(1, g.long_)); y: g.scroll / Math.max(1, g.long_) * g.height
            color: bar.held ? "#bfbfbfbf" : m.hovered === bar ? "#bfffffff" : "#66ffffff" }
    }
    // Motion blur: a smeared copy on top, on the colour of the page.
    Item {
        id: veil
        property real amount: 0
        visible: amount > 0; z: 2; width: g.width - (g.barred ? 8 : 0); height: g.height
        Rectangle { anchors.fill: parent; color: m.col.bg }
        ShaderEffect {
            anchors.fill: parent
            property real amount: veil.amount
            property var source: ShaderEffectSource { sourceItem: veil.visible ? inner : null; sourceRect: Qt.rect(-24, g.scroll - 24, veil.width, veil.height) }
            vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/glide.frag.qsb"
        }
    }
}
