import QtQuick

// A picture that fills a rounded box, cut like rounded.gdshader does it. size() is only known once it is there.
Item {
    id: a
    property string path
    property bool keep: true                // icons and covers stay in memory, thumbnails do not
    property real radius: 28
    readonly property bool ready: im.status === Image.Ready
    readonly property real pw: im.implicitWidth
    readonly property real ph: im.implicitHeight
    Image { id: im; visible: false; mipmap: true; source: a.path ? "image://pic/" + (a.keep ? "k/" : "t/") + encodeURIComponent(a.path) : "" }
    ShaderEffect {
        visible: a.ready; anchors.fill: parent
        property var source: im
        property real radius: a.radius
        property vector2d rect_size: Qt.vector2d(width, height)
        property vector2d tex_size: Qt.vector2d(a.pw, a.ph)
        vertexShader: "shaders/plain.vert.qsb"; fragmentShader: "shaders/cover.frag.qsb"
    }
}
