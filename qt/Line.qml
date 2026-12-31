import QtQuick

// One of the line icons of icons.gd in a colour.
Image {
    property string name
    property color tint
    mipmap: true
    source: name ? "image://line/" + String(tint).slice(-6) + "/" + name : ""
}
