import QtCore
import QtQuick
import QtQuick.Window
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami

// Alt+Tab in the Tile Home look: big live previews in one row.
KWin.TabBoxSwitcher {
    id: tabBox

    // KWin loads this one by itself, so the colours come from a file that shell.py writes.
    Settings {
        id: look
        location: StandardPaths.writableLocation(StandardPaths.GenericCacheLocation) + "/tile-home/look.ini"
        property string bg: "#26262a"
        property string card: "#3a3a40"
        property string ink: "#f4f4f6"
        property string sub: "#a9a9b2"
        property string accent: "#4f9dff"
    }

    Window {
        id: win
        readonly property real k: Math.min(tabBox.screenGeometry.width / 1920, tabBox.screenGeometry.height / 1080)
        readonly property bool ja: Qt.locale().name.startsWith("ja")
        readonly property int cell: 400 * k
        visible: tabBox.visible
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.X11BypassWindowManagerHint
        color: "transparent"
        width: Math.min(tabBox.screenGeometry.width - 120 * k, Math.max(1, list.count) * cell + 64 * k)
        height: 440 * k
        x: tabBox.screenGeometry.x + (tabBox.screenGeometry.width - width) / 2
        y: tabBox.screenGeometry.y + (tabBox.screenGeometry.height - height) / 2

        Rectangle {
            anchors.fill: parent
            radius: 36 * win.k
            color: "#f2" + look.bg.slice(1)
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: win.ja ? "開いているアプリはありません" : "No open apps"
            color: look.ink
            font.family: "LINE Seed JP"
            font.pixelSize: 28 * win.k
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 26 * win.k
            visible: list.count > 0
            text: win.ja ? "Q  アプリを閉じる" : "Q  Close app"
            color: look.sub
            font.family: "LINE Seed JP"
            font.pixelSize: 20 * win.k
        }
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 32 * win.k
            anchors.bottomMargin: 72 * win.k
            focus: true
            // Alt+Q: close the selected app and keep choosing (never Tile Home itself).
            Keys.onPressed: event => {
                if (event.key !== Qt.Key_Q || event.isAutoRepeat || !currentItem) return;
                event.accepted = true;
                if (!currentItem.isHome) tabBox.model.close(currentIndex);
            }
            orientation: ListView.Horizontal
            clip: true
            model: tabBox.model
            currentIndex: tabBox.currentIndex
            highlightMoveDuration: 120
            preferredHighlightBegin: 0
            preferredHighlightEnd: width
            highlightRangeMode: ListView.ApplyRange
            delegate: Item {
                id: tile
                required property int index
                required property var model
                readonly property bool on: ListView.isCurrentItem
                readonly property bool isHome: String(model.caption).startsWith("Tile Home")
                // Tile Home's own page that is open, and whether an app covers it right now (main.gd: caption).
                readonly property string page: isHome ? (/#(.+)$/.exec(String(model.caption)) || ["", ""])[1] : ""
                readonly property string pageIcon: page.startsWith("photos") ? "folder-pictures" : page ? "folder" : ""
                readonly property bool covered: page !== "" && / [<>|]/.test(String(model.caption))
                width: win.cell
                height: list.height
                Rectangle {
                    id: card
                    x: 14 * win.k
                    y: 14 * win.k
                    width: parent.width - 28 * win.k
                    height: 224 * win.k
                    radius: 24 * win.k
                    color: look.card
                    KWin.WindowThumbnail {
                        anchors.fill: parent
                        anchors.margins: 16 * win.k
                        wId: tile.model.windowId
                        visible: !tile.covered
                    }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 128 * win.k
                        height: width
                        source: tile.pageIcon
                        visible: tile.covered
                    }
                }
                Rectangle {
                    anchors.fill: card
                    anchors.margins: -9 * win.k
                    radius: 32 * win.k
                    color: "transparent"
                    border.width: 6 * win.k
                    border.color: look.accent
                    visible: tile.on
                }
                Kirigami.Icon {
                    id: icon
                    x: card.x
                    anchors.top: card.bottom
                    anchors.topMargin: 22 * win.k
                    width: 44 * win.k
                    height: width
                    source: tile.pageIcon || tile.model.icon
                }
                Text {
                    anchors.left: icon.right
                    anchors.leftMargin: 12 * win.k
                    anchors.right: card.right
                    anchors.verticalCenter: icon.verticalCenter
                    text: tile.isHome ? (tile.page.replace(/^\w+:/, "") || (win.ja ? "ホーム" : "Home")) : tile.model.caption
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: tile.on ? look.ink : look.sub
                    font.family: "LINE Seed JP"
                    font.bold: tile.on
                    font.pixelSize: 24 * win.k
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: tabBox.model.activate(tile.index)
                }
            }
        }
    }
}
