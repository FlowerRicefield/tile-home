import QtQuick
import QtQuick.Shapes

// A line through points [[x, y], ...], with round corners off, as draw_polyline does it.
Shape {
    id: s
    property var points: []
    property color tint
    property real thick: 4
    preferredRendererType: Shape.CurveRenderer
    ShapePath { strokeColor: s.tint; strokeWidth: s.thick; fillColor: "transparent"; capStyle: ShapePath.FlatCap; joinStyle: ShapePath.MiterJoin
        PathPolyline { path: s.points.map(p => Qt.point(p[0], p[1])) } }
}
