import QtQuick

// An app icon inside a box, as large as fits.
Image {
    property string path
    fillMode: Image.PreserveAspectFit; mipmap: true
    source: path ? "image://pic/k/" + encodeURIComponent(path) : ""
}
