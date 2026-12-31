import QtQuick
import QtQuick.Window

// Tile Home with Qt. host.cpp shows this window full screen, and passes every key and click to input() first.
Window {
    id: win
    readonly property real k: Math.min(width / 1920, height / 1080)
    width: 1920; height: 1080; title: "Tile Home"; color: shell.col.bg
    onActiveChanged: shell.activeChanged_(active)

    function begin() { shell.begin(); }
    function input(e) {
        if (e.x !== undefined) { e.wx = e.x; e.wy = e.y; e.x /= k; e.y /= k; }
        return shell.input(e) === true;
    }
    FontMetrics { font.family: boldFont.family }       // both fonts are loaded before the first page is
    Shell { id: shell; width: win.width / win.k; height: win.height / win.k; scale: win.k; transformOrigin: Item.TopLeft }
}
