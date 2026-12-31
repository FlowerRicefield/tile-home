import QtQuick

// Text in one of the two fonts. Either it stands on the line `base`, or it lies in the middle of `box` [x, y, width, height].
Text {
    property bool strong: false
    property bool dead: false           // so that Shell.clear() takes it away
    property real base: 0
    property var box: null
    property int size: 24
    property bool label: false          // made by Shell.words()
    // Godot rounds the place of a centred line up where Qt rounds it down.
    x: box ? box[0] + (horizontalAlignment === Text.AlignLeft || label ? 0 : 1) : 0
    y: box ? box[1] + (box[3] - height) / 2 : base - baselineOffset
    width: box ? box[2] : implicitWidth
    elide: box ? Text.ElideRight : Text.ElideNone
    maximumLineCount: 1
    textFormat: Text.PlainText
    font.family: strong ? boldFont.family : regFont.family
    font.weight: strong ? Font.Bold : Font.Normal
    font.pixelSize: size
    font.hintingPreference: Font.PreferNoHinting
    renderType: Screen.devicePixelRatio === 1 && win.k === 1 ? Text.NativeRendering : Text.QtRendering
}
