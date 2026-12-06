import QtQuick

// Hoverable menu-bar item: a padded Row with a subtle rounded highlight
Item {
    id: barButton
    default property alias content: buttonRow.data
    property alias spacing: buttonRow.spacing
    property color hoverColor: "transparent"
    property real horizontalPadding: 8
    signal clicked()

    implicitWidth: buttonRow.implicitWidth + horizontalPadding * 2
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: barButton.hoverColor
        opacity: buttonMouse.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    Row {
        id: buttonRow
        anchors.centerIn: parent
        spacing: 6
    }

    MouseArea {
        id: buttonMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: barButton.clicked()
    }
}
