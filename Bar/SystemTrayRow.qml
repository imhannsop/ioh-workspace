import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray

// Apps running in the background (Vesktop, Steam, ...) via StatusNotifierItem.
// Left click: activate (or menu, for menu-only items) · right click: menu
// · middle click: secondary action · scroll: forwarded to the app.
Row {
    id: tray
    property var parentWindow
    property color hoverColor: "transparent"
    property real iconSize: 16
    // Tray ids the bar already covers elsewhere (bluetooth lives in the status button)
    property var hiddenIds: ["blueman", "nm-applet"]

    spacing: 0

    Repeater {
        id: trayRepeater
        model: SystemTray.items

        Item {
            id: trayItem
            required property SystemTrayItem modelData

            anchors.verticalCenter: parent.verticalCenter
            width: tray.iconSize + 12
            height: 24
            // Passive items ask to stay hidden
            visible: modelData.status !== Status.Passive
                     && tray.hiddenIds.indexOf(String(modelData.id).toLowerCase()) < 0

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: tray.hoverColor
                opacity: trayMouse.containsMouse || trayMenu.visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }

            IconImage {
                anchors.centerIn: parent
                implicitSize: tray.iconSize
                source: trayItem.modelData.icon
                asynchronous: true
            }

            QsMenuAnchor {
                id: trayMenu
                menu: trayItem.modelData.menu
                anchor.item: trayItem
                anchor.edges: Edges.Bottom
                anchor.gravity: Edges.Bottom
                anchor.margins.top: 6
            }

            MouseArea {
                id: trayMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                onClicked: mouse => {
                    var item = trayItem.modelData
                    if (mouse.button === Qt.MiddleButton) {
                        item.secondaryActivate()
                    } else if (mouse.button === Qt.RightButton || item.onlyMenu) {
                        if (item.hasMenu) trayMenu.open()
                        else item.activate()
                    } else {
                        item.activate()
                    }
                }
                onWheel: wheel => {
                    var horizontal = Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y)
                    trayItem.modelData.scroll(horizontal ? wheel.angleDelta.x : wheel.angleDelta.y, horizontal)
                }
            }
        }
    }
}
