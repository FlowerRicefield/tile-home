import QtQuick

// Something to press, as Look.raised and StyleBoxFlat draw it. Fills its parent unless told otherwise.
ShaderEffect {
    property var m
    property real wide: parent.width
    property real tall: parent.height
    property color fill: m.col.card
    readonly property color under: m.col.card
    property real radius: 20
    property real depth: 1
    readonly property real edge: m.col.soft ? 18 : 1
    readonly property real reach: Math.floor(11 * depth)
    readonly property real shift: 5 * depth
    readonly property vector2d extent: Qt.vector2d(width, height)
    readonly property vector2d half_size: Qt.vector2d(wide / 2, tall / 2)
    readonly property color low: m.col.low
    readonly property color high: m.col.high
    readonly property real low_a: m.col.soft ? 0.75 : 0
    readonly property real high_a: m.col.soft ? (m.col.dark ? 0.7 : 0.95) : 0
    x: -edge; y: -edge; width: wide + edge * 2; height: tall + edge * 2
    vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/plate.frag.qsb"
}
