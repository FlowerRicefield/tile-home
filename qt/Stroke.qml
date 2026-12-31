import QtQuick

// A line through two or three points [[x, y], ...], as draw_polyline does it. (Shape of Qt left grey bits elsewhere.)
Item {
    id: s
    property var points: []
    property color tint
    property real thick: 4
    readonly property var xs: points.map(p => p[0])
    readonly property var ys: points.map(p => p[1])
    ShaderEffect {
        readonly property real minX: Math.floor(Math.min(...s.xs) - s.thick)
        readonly property real minY: Math.floor(Math.min(...s.ys) - s.thick)
        function at(i) { const p = s.points[Math.min(i, s.points.length - 1)]; return Qt.vector2d(p[0] - minX, p[1] - minY); }
        visible: s.points.length > 1
        x: minX; y: minY; width: Math.ceil(Math.max(...s.xs) + s.thick) - minX; height: Math.ceil(Math.max(...s.ys) + s.thick) - minY
        readonly property real thick: s.thick
        readonly property color tint: s.tint
        readonly property vector2d extent: Qt.vector2d(width, height)
        readonly property vector2d a: at(0)
        readonly property vector2d b: at(1)
        readonly property vector2d c: at(2)
        vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/stroke.frag.qsb"
    }
}
