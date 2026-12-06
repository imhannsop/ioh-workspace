import QtQuick
import QtQuick.Effects
import Quickshell
import "."

// Third page of the expanded notch: a notification centre in one full-width card.
// It only displays the bar's existing notification model (fed by the single
// NotificationServer in TopBar); dismissing goes back through TopBar's helpers.
// Same 4×4 grid maths as the other pages, so all three have identical dimensions.
Item {
    id: root

    property real gap: 4
    property int tileSize: 26

    property var notifications: null      // TopBar's notificationModel
    property var now: new Date()          // TopBar's 1 s clock, drives relative times

    signal notificationDismissed(int index)
    signal clearAllRequested()

    readonly property real cell: ((width > 0 ? width : tileSize * 4 + gap * 3) - 3 * gap) / 4
    readonly property real corner: Math.round(cell * 0.30)
    readonly property real cardPad: 22      // matches the calendar card on page 2
    readonly property real rowInset: 10     // row hover background reaches 12 px past the text

    readonly property int captionSize: Math.round(cell * 0.13)
    readonly property int labelSize: Math.round(cell * 0.15)
    readonly property int headlineSize: Math.round(cell * 0.21)

    readonly property int count: notifications ? notifications.count : 0

    implicitWidth: tileSize * 4 + gap * 3
    implicitHeight: cell * 4 + gap * 3

    // Notification to flash once (set when the island is clicked)
    property var highlightSource: null

    // Back to the newest notification (called when the notch closes)
    function reset() {
        highlightSource = null
        list.positionViewAtBeginning()
    }

    function highlight(index) {
        if (!notifications || index < 0 || index >= notifications.count) return
        highlightSource = null
        list.positionViewAtIndex(index, ListView.Contain)
        highlightSource = notifications.get(index).source
    }

    function relativeTime(stamp) {
        var t = stamp ? new Date(stamp).getTime() : NaN
        if (isNaN(t)) return ""
        var secs = Math.max(0, Math.floor((root.now.getTime() - t) / 1000))
        if (secs < 60) return "now"
        if (secs < 3600) return Math.floor(secs / 60) + "m"
        if (secs < 86400) return Math.floor(secs / 3600) + "h"
        var d = new Date(t)
        var today = new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate())
        if (today.getTime() - t < 86400000) return "Yesterday"
        return Qt.formatDate(d, "MMM d")
    }

    QtObject {
        id: pal
        readonly property color card: "#1c1c1e"
        readonly property color chip: "#2c2c2e"
        readonly property color faint: "#8e8e93"
        readonly property color secondary: "#98989f"
        readonly property color control: "#c7c7cc"
        readonly property color primary: "#ffffff"
        readonly property color accent: "#0a84ff"
        readonly property color hover: "#2c2c2e"
        readonly property color pressed: "#38383a"
        readonly property color accentHover: "#409cff"
        readonly property color accentPressed: "#5eb0ff"
        readonly property color scroll: "#5c5c63"
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: root.corner
        color: pal.card

        // ── Header ──────────────────────────────────────────────────────
        Text {
            id: heading
            anchors.left: parent.left
            anchors.leftMargin: root.cardPad
            anchors.top: parent.top
            anchors.topMargin: root.cardPad - 2
            text: "Notifications"
            font.family: Theme.fontFamily
            font.styleName: Theme.styleName(Theme.weightBold)
            font.italic: false
            font.weight: Theme.weightBold
            font.pixelSize: root.headlineSize
            color: pal.primary
        }

        Text {
            anchors.left: heading.right
            anchors.leftMargin: 7
            anchors.baseline: heading.baseline
            visible: root.count > 0
            text: root.count
            font.family: Theme.fontFamily
            font.styleName: Theme.styleName(Theme.weightMedium)
            font.italic: false
            font.weight: Theme.weightMedium
            font.pixelSize: root.labelSize
            font.features: Theme.tabularFigures
            color: pal.secondary
        }

        // "Clear All": text button with a pill hover background
        Rectangle {
            id: clearAll
            anchors.right: parent.right
            anchors.rightMargin: root.cardPad - 8
            anchors.verticalCenter: heading.verticalCenter
            width: clearLabel.implicitWidth + 16
            height: clearLabel.implicitHeight + 8
            radius: height / 2
            visible: opacity > 0
            opacity: root.count > 0 ? 1 : 0
            color: clearMouse.pressed ? pal.pressed : clearMouse.containsMouse ? pal.hover : "transparent"
            Behavior on opacity { NumberAnimation { duration: 150 } }
            Behavior on color { ColorAnimation { duration: 150 } }

            Text {
                id: clearLabel
                anchors.centerIn: parent
                text: "Clear All"
                font.family: Theme.fontFamily
                font.styleName: Theme.styleName(Theme.weightMedium)
                font.italic: false
                font.weight: Theme.weightMedium
                font.pixelSize: root.captionSize
                color: clearMouse.pressed ? pal.accentPressed : clearMouse.containsMouse ? pal.accentHover : pal.accent
                Behavior on color { ColorAnimation { duration: 150 } }
            }

            MouseArea {
                id: clearMouse
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                enabled: root.count > 0
                cursorShape: Qt.PointingHandCursor
                onClicked: root.clearAllRequested()
            }
        }

        // ── List ────────────────────────────────────────────────────────
        Item {
            id: listArea
            anchors.top: heading.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.cardPad - 12
            anchors.rightMargin: root.cardPad - 12
            anchors.bottomMargin: root.rowInset
            clip: true

            // While the list can scroll, vertical wheel input over it belongs to the
            // list (even at its ends) instead of turning the page. Horizontal swipes
            // and short lists still reach the pager.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => {
                    var vertical = Math.abs(wheel.angleDelta.y) + Math.abs(wheel.pixelDelta.y)
                                 >= Math.abs(wheel.angleDelta.x) + Math.abs(wheel.pixelDelta.x)
                    wheel.accepted = vertical && list.contentHeight > list.height + 1
                }
            }

            ListView {
                id: list
                anchors.fill: parent
                model: root.notifications
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                maximumFlickVelocity: 2600
                flickDeceleration: 2400
                interactive: contentHeight > height

                add: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 220; easing.type: Easing.OutCubic }
                }
                remove: Transition {
                    NumberAnimation { property: "opacity"; to: 0; duration: 180; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "x"; to: 40; duration: 180; easing.type: Easing.OutCubic }
                }
                displaced: Transition {
                    NumberAnimation { properties: "x,y"; duration: 240; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "opacity"; to: 1; duration: 120 }
                    NumberAnimation { property: "scale"; to: 1; duration: 120 }
                }

                delegate: Item {
                    id: row
                    required property int index
                    required property string title
                    required property string message
                    required property string app
                    required property string icon
                    required property var timestamp
                    required property var source

                    // Live text while the notification exists (apps update notifications in
                    // place without a new arrival); the stored copy once it's gone
                    readonly property bool live: source !== null && source !== undefined && source.summaryChanged !== undefined
                    readonly property string liveTitle: live ? (source.summary || source.appName || title) : title
                    readonly property string liveMessage: live ? (source.body || "") : message

                    readonly property bool highlighted: root.highlightSource !== null && source === root.highlightSource
                    onHighlightedChanged: if (highlighted) flash.restart()
                    Component.onCompleted: if (highlighted) flash.restart()

                    width: ListView.view.width
                    height: Math.max(iconBox.height, textColumn.implicitHeight) + 20

                    HoverHandler { id: rowHover }

                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: rowHover.hovered ? pal.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    // Brief accent wash on the notification that was clicked in the island:
                    // waits for the notch morph, glows, then fades out
                    Rectangle {
                        id: flashFill
                        anchors.fill: parent
                        radius: 12
                        color: pal.accent
                        opacity: 0

                        SequentialAnimation {
                            id: flash
                            PauseAnimation { duration: 260 }
                            NumberAnimation { target: flashFill; property: "opacity"; to: 0.22; duration: 220; easing.type: Easing.OutCubic }
                            PauseAnimation { duration: 700 }
                            NumberAnimation { target: flashFill; property: "opacity"; to: 0; duration: 700; easing.type: Easing.InOutSine }
                            ScriptAction { script: if (row.highlighted) root.highlightSource = null }
                        }
                    }

                    // App icon, rounded like the peek chip, with a letter fallback
                    Rectangle {
                        id: iconBox
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        width: 32
                        height: 32
                        radius: 8
                        color: iconImage.status === Image.Ready ? "transparent" : pal.chip

                        Image {
                            id: iconImage
                            anchors.fill: parent
                            source: row.icon
                            sourceSize: Qt.size(64, 64)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                            layer.enabled: visible
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: iconMask
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1.0
                            }
                        }

                        Item {
                            id: iconMask
                            anchors.fill: parent
                            visible: false
                            layer.enabled: true
                            Rectangle { anchors.fill: parent; radius: 8; color: "#000000" }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: iconImage.status === Image.Null || iconImage.status === Image.Error
                            text: (row.app || row.title || "?").charAt(0).toUpperCase()
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightBold)
                            font.italic: false
                            font.weight: Theme.weightBold
                            font.pixelSize: 15
                            color: "#a4a4ad"
                        }
                    }

                    Column {
                        id: textColumn
                        anchors.left: iconBox.right
                        anchors.leftMargin: 12
                        anchors.right: trailing.left
                        anchors.rightMargin: 10
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        spacing: 2

                        Text {
                            width: parent.width
                            text: row.liveTitle
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightMedium)
                            font.italic: false
                            font.weight: Theme.weightMedium
                            font.pixelSize: root.labelSize
                            color: pal.primary
                        }

                        Text {
                            width: parent.width
                            visible: text.length > 0
                            text: row.liveMessage.replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()
                            wrapMode: Text.Wrap
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            textFormat: Text.PlainText
                            lineHeight: 1.1
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightRegular)
                            font.italic: false
                            font.weight: Theme.weightRegular
                            font.pixelSize: root.captionSize
                            color: pal.secondary
                        }
                    }

                    // Timestamp at rest; a dismiss button replaces it on hover
                    Item {
                        id: trailing
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        width: Math.max(22, timeLabel.implicitWidth)
                        height: 22

                        Text {
                            id: timeLabel
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: rowHover.hovered ? 0 : 1
                            text: root.relativeTime(row.timestamp)
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightMedium)
                            font.italic: false
                            font.weight: Theme.weightMedium
                            font.pixelSize: root.captionSize - 1
                            font.features: Theme.tabularFigures
                            color: pal.faint
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            radius: 11
                            opacity: rowHover.hovered ? 1 : 0
                            visible: opacity > 0
                            color: dismissMouse.pressed ? "#48484a" : dismissMouse.containsMouse ? pal.pressed : "transparent"
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                            Behavior on color { ColorAnimation { duration: 150 } }

                            Text {
                                anchors.centerIn: parent
                                text: ""
                                font.family: Theme.fontAwesomeFont
                                font.weight: Font.Black
                                font.pixelSize: 11
                                color: dismissMouse.containsMouse ? pal.primary : pal.control
                            }

                            MouseArea {
                                id: dismissMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.notificationDismissed(row.index)
                            }
                        }
                    }
                }
            }

            // Soft fade where rows continue past the bottom edge
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 18
                opacity: list.interactive && !list.atYEnd ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(0.11, 0.11, 0.118, 0) }
                    GradientStop { position: 1; color: pal.card }
                }
            }

            // Thin scroll indicator, shown only while the list is moving
            Rectangle {
                x: parent.width - width - 1
                y: list.visibleArea.yPosition * list.height
                width: 3
                height: list.visibleArea.heightRatio * list.height
                radius: 1.5
                color: pal.scroll
                visible: list.interactive
                opacity: list.moving ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: list.moving ? 120 : 600 } }
            }
        }

        // ── Empty state ────────────────────────────────────────────────
        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 6
            spacing: 10
            opacity: root.count === 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: ""
                font.family: Theme.fontAwesomeFont
                font.weight: Font.Black
                font.pixelSize: Math.round(root.headlineSize * 1.5)
                color: "#48484a"
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "No Notifications"
                font.family: Theme.fontFamily
                font.styleName: Theme.styleName(Theme.weightMedium)
                font.italic: false
                font.weight: Theme.weightMedium
                font.pixelSize: root.labelSize
                color: pal.faint
            }
        }
    }
}
