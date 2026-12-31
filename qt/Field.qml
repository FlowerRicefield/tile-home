import QtQuick

// A box to type in: one line, or several with `many`.
Item {
    id: f
    objectName: "field"
    property var m
    property string kind: "field"
    property bool many: false
    property bool dead: false
    property bool focusable: true
    property string hint
    property var submitted: null
    property var changed: null
    property var nb: ({})
    property var info: ({})
    readonly property Item box: many ? area : line
    readonly property bool foc: m.focusItem === f
    property alias text: hold.text
    QtObject { id: hold; property string text; onTextChanged: if (f.box.text !== text) f.box.text = text }
    function typed() { if (hold.text === box.text) return; hold.text = box.text; if (changed) changed(); }
    function take() { box.forceActiveFocus(); }
    function all() { box.selectAll(); }
    function end() { box.cursorPosition = box.length; }
    function mark(n) { box.select(0, n); }
    Rectangle { anchors.fill: parent; radius: 18; color: m.col.card; border.width: 4; border.color: f.foc ? m.col.accent : m.col.line }
    component Look_: QtObject {}
    Words { visible: !f.box.text && !f.box.preeditText; box: [24, 0, f.width - 48, f.height]; text: f.hint; color: m.col.sub; size: 28 }
    TextInput {
        id: line
        visible: !f.many; x: 24; width: parent.width - 48; height: parent.height; verticalAlignment: TextInput.AlignVCenter; clip: true
        color: m.col.text; font.family: regFont.family; font.pixelSize: 28; font.hintingPreference: Font.PreferNoHinting
        selectByMouse: true; selectionColor: "#808080"; selectedTextColor: "white"
        cursorDelegate: Rectangle { width: 1; color: m.col.accent; visible: line.activeFocus }
        onTextChanged: f.typed()
        onAccepted: if (f.submitted) f.submitted()
        onActiveFocusChanged: if (activeFocus) m.grab(f)
    }
    Flickable {
        id: flick
        visible: f.many; x: 20; y: 20; width: parent.width - 40; height: parent.height - 40; clip: true; contentHeight: area.height; interactive: false; boundsBehavior: Flickable.StopAtBounds
        TextEdit {
            id: area
            width: flick.width; height: Math.max(flick.height, implicitHeight); wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
            color: m.col.text; font.family: regFont.family; font.pixelSize: 26; font.hintingPreference: Font.PreferNoHinting
            selectByMouse: true; selectionColor: "#808080"; selectedTextColor: "white"
            cursorDelegate: Rectangle { width: 1; color: m.col.accent; visible: area.activeFocus }
            onTextChanged: f.typed()
            onActiveFocusChanged: if (activeFocus) m.grab(f)
            onCursorRectangleChanged: { const r = cursorRectangle; if (r.y < flick.contentY) flick.contentY = r.y; else if (r.y + r.height > flick.contentY + flick.height) flick.contentY = r.y + r.height - flick.height; }
        }
    }
}
