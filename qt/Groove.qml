import QtQuick

// Something to slide in: a switch that is off, the rail of a slider (Look.sunken).
Item {
    id: g
    property var m
    property color fill
    property real radius
    readonly property color floor: m.col.soft ? m.mix(m.col.bg, fill, 0.45) : fill
    Rectangle { anchors.fill: parent; radius: g.radius; color: g.floor; visible: !m.col.soft }
    ShaderEffect {
        visible: m.col.soft; anchors.fill: parent
        property real radius: g.radius
        readonly property vector2d extent: Qt.vector2d(width, height)
        readonly property color floor_c: g.floor
        readonly property color shade: m.mix(g.floor, m.col.low, 0.75)
        readonly property color light: m.col.high
        vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/groove.frag.qsb"
    }
}
