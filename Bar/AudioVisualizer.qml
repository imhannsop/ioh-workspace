import QtQuick
import "."

// Nine thin bars driven by AudioSpectrum (CAVA raw output). Shown only while audio plays
// and `allowed` is true; fades and scales in/out on the given Bézier curve.
Item {
    id: viz

    property bool allowed: true
    property var curve: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]
    property real barWidth: 2
    property real barSpacing: 2
    property real minBarHeight: 2
    property real maxBarHeight: 14
    property color barColor: Qt.rgba(1, 1, 1, 0.82)

    readonly property bool shown: allowed && AudioSpectrum.playing

    implicitWidth: AudioSpectrum.barCount * barWidth + (AudioSpectrum.barCount - 1) * barSpacing
    implicitHeight: maxBarHeight

    opacity: shown ? 1 : 0
    scale: shown ? 1 : 0.6
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: viz.shown ? 320 : 380; easing.type: Easing.BezierSpline; easing.bezierCurve: viz.curve } }
    Behavior on scale { NumberAnimation { duration: viz.shown ? 320 : 380; easing.type: Easing.BezierSpline; easing.bezierCurve: viz.curve } }

    Row {
        anchors.centerIn: parent
        spacing: viz.barSpacing

        Repeater {
            model: AudioSpectrum.barCount

            Rectangle {
                required property int index
                anchors.verticalCenter: parent.verticalCenter
                width: viz.barWidth
                radius: width / 2
                color: viz.barColor
                height: viz.minBarHeight + (viz.maxBarHeight - viz.minBarHeight)
                        * (viz.visible ? AudioSpectrum.values[index] : 0)
            }
        }
    }
}
