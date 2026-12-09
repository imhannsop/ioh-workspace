import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "."

// Remote Pairing modal for linux-remote. The backend pushes the active code
// (or null once it is used, expired or cancelled) over the remote socket in
// shell.qml; the backend stays the authority on whether a code is valid.
Scope {
    id: root

    property string code: ""
    property string requestId: ""
    property string host: ""
    property string screenName: ""
    property real deadline: 0
    property int remaining: 0          // seconds left, display only
    property bool open: false

    // Cancel was pressed: shell.qml tells the backend to invalidate the code
    signal cancelled(string requestId)

    readonly property var curve: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]

    // Backend state: a pairing object shows the dialog, null closes it
    function update(pairing, screen: string): void {
        if (!pairing || !pairing.code) {
            root.open = false
            return
        }
        root.code = String(pairing.code)
        root.requestId = String(pairing.requestId || "")
        root.host = String(pairing.host || "")
        root.deadline = Date.now() + Number(pairing.expiresIn || 0)
        root.screenName = screen || ""
        root.tick()
        root.open = root.remaining > 0
    }

    // Okay: hide the dialog, the code stays valid until it expires
    function dismiss(): void { root.open = false }

    // Cancel / Escape: hide and invalidate the code
    function cancel(): void {
        if (!root.open) return
        root.open = false
        root.cancelled(root.requestId)
    }

    function tick(): void {
        root.remaining = Math.max(0, Math.ceil((root.deadline - Date.now()) / 1000))
        if (root.remaining === 0) root.open = false
    }

    readonly property string countdown: Math.floor(remaining / 60) + ":" + String(remaining % 60).padStart(2, "0")

    readonly property var targetScreen: {
        var list = Quickshell.screens
        for (var i = 0; i < list.length; i++)
            if (list[i].name === root.screenName) return list[i]
        return list.length > 0 ? list[0] : null
    }

    // 0 = hidden, 1 = shown; drives fade + scale and keeps the window alive
    // until the closing animation ends
    property real shown: open ? 1 : 0
    Behavior on shown {
        NumberAnimation { duration: root.open ? 320 : 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curve }
    }

    Timer {
        interval: 250
        repeat: true
        running: root.open
        onTriggered: root.tick()
    }

    component DialogButton: Rectangle {
        id: button

        property string label
        property color base
        property color hoverColor
        property color pressedColor
        property color textColor

        signal clicked()

        height: 40
        radius: 12
        color: area.pressed ? pressedColor : area.containsMouse ? hoverColor : base
        scale: area.pressed ? 0.97 : 1

        Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0] } }
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0] } }

        Text {
            anchors.centerIn: parent
            text: button.label
            font.family: Theme.fontFamily
            font.styleName: Theme.styleName(Theme.weightMedium)
            font.weight: Theme.weightMedium
            font.italic: false
            font.pixelSize: 14
            color: button.textColor
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    LazyLoader {
        active: root.open || root.shown > 0

        PanelWindow {
            screen: root.targetScreen

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: "transparent"
            exclusiveZone: -1
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-pairing"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // Let input through while the closing animation runs
            mask: root.open ? null : emptyRegion
            Region { id: emptyRegion }

            Rectangle {
                id: backdrop
                anchors.fill: parent
                color: "#000000"
                opacity: 0.35 * root.shown

                // Modal: swallow clicks outside the card
                MouseArea { anchors.fill: parent }
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.cancel()
                Keys.onReturnPressed: root.dismiss()
                Keys.onEnterPressed: root.dismiss()
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 340
                height: content.implicitHeight + 48
                radius: 24
                color: "#1c1c1e"
                border.width: 1
                border.color: "#2c2c2e"
                opacity: root.shown
                scale: 0.95 + 0.05 * root.shown

                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: 0.45
                    shadowBlur: 1.0
                    shadowVerticalOffset: 10
                }

                MouseArea { anchors.fill: parent }

                Column {
                    id: content
                    x: 24
                    y: 24
                    width: card.width - 48
                    spacing: 0

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 56
                        height: 56
                        radius: 16
                        color: "#2c2c2e"

                        Text {
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: ""
                            font.family: Theme.fontAwesomeFont
                            font.weight: Font.Black
                            font.italic: false
                            font.pixelSize: 26
                            color: "#e6e6ea"
                        }
                    }

                    Item { width: 1; height: 16 }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: "Remote Pairing"
                        font.family: Theme.fontFamily
                        font.styleName: Theme.styleName(Theme.weightMedium)
                        font.weight: Theme.weightMedium
                        font.italic: false
                        font.pixelSize: 18
                        color: "#ffffff"
                    }

                    Item { width: 1; height: 6 }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: "Enter the following code on your phone to connect to " + (root.host || "this computer") + "."
                        font.family: Theme.fontFamily
                        font.styleName: Theme.styleName(Theme.weightRegular)
                        font.weight: Theme.weightRegular
                        font.italic: false
                        font.pixelSize: 13
                        lineHeight: 1.15
                        color: "#8b8b94"
                    }

                    Item { width: 1; height: 20 }

                    Rectangle {
                        width: parent.width
                        height: 68
                        radius: 16
                        color: "#111113"

                        Row {
                            anchors.centerIn: parent

                            Repeater {
                                model: root.code.split("")

                                Text {
                                    required property string modelData
                                    width: 38
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    font.family: Theme.fontFamily
                                    font.styleName: Theme.styleName(Theme.weightBold)
                                    font.weight: Theme.weightBold
                                    font.italic: false
                                    font.pixelSize: 34
                                    font.features: Theme.tabularFigures
                                    color: "#ffffff"
                                }
                            }
                        }
                    }

                    Item { width: 1; height: 12 }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: ""
                            font.family: Theme.fontAwesomeFont
                            font.italic: false
                            font.pixelSize: 12
                            color: "#8b8b94"
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Expires in " + root.countdown
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightRegular)
                            font.weight: Theme.weightRegular
                            font.italic: false
                            font.pixelSize: 12
                            font.features: Theme.tabularFigures
                            color: "#8b8b94"
                        }
                    }

                    Item { width: 1; height: 24 }

                    Row {
                        width: parent.width
                        spacing: 10

                        DialogButton {
                            width: (parent.width - parent.spacing) / 2
                            label: "Cancel"
                            base: "#2c2c2e"
                            hoverColor: "#38383a"
                            pressedColor: "#444446"
                            textColor: "#ffffff"
                            onClicked: root.cancel()
                        }

                        DialogButton {
                            width: (parent.width - parent.spacing) / 2
                            label: "Okay"
                            base: "#f2f2f7"
                            hoverColor: "#ffffff"
                            pressedColor: "#d8d8de"
                            textColor: "#17171a"
                            onClicked: root.dismiss()
                        }
                    }
                }
            }
        }
    }
}
