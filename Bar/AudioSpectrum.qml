pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Shared CAVA feed for every screen's notch visualizer.
// One cava process, and only while some app has a PipeWire playback stream open;
// within that, cava itself sleeps on silence (sleep_timer in cava.conf).
Singleton {
    id: root

    readonly property int barCount: 9
    // Smoothed levels, 0..1
    property var values: zeros()
    // Real audio in the last holdMs; turns false only after the bars have settled
    property bool playing: false
    // Frames arriving right now (false once cava stops, sleeps or exits)
    property bool receiving: false

    readonly property real attack: 0.65   // share of a rise applied per frame
    readonly property real decay: 0.12    // share of a fall applied per frame
    readonly property real threshold: 0.02
    readonly property int holdMs: 900

    readonly property bool hasPlaybackStream: {
        var nodes = Pipewire.nodes.values
        for (var i = 0; i < nodes.length; i++)
            if (nodes[i].type === PwNodeType.AudioOutStream) return true
        return false
    }

    function zeros() {
        var a = []
        for (var i = 0; i < barCount; i++) a.push(0)
        return a
    }

    function push(raw) {
        var next = []
        var peak = 0
        var resting = true
        for (var i = 0; i < barCount; i++) {
            var target = raw[i]
            var cur = values[i]
            var v = cur + (target - cur) * (target > cur ? attack : decay)
            if (v < 0.002) v = 0
            next.push(v)
            if (target > peak) peak = target
            if (v > 0) resting = false
        }
        values = next
        if (peak > threshold) {
            playing = true
            holdTimer.restart()
        }
        return resting
    }

    Process {
        id: cava
        running: root.hasPlaybackStream
        command: ["cava", "-p", decodeURIComponent(Qt.resolvedUrl("cava.conf").toString().replace(/^file:\/\//, ""))]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                var parts = data.split(";")
                if (parts.length < root.barCount) return
                var raw = []
                for (var i = 0; i < root.barCount; i++)
                    raw.push(Math.min(1, Math.max(0, (parseInt(parts[i]) || 0) / 100)))
                root.receiving = true
                frameWatch.restart()
                root.push(raw)
            }
        }
    }

    // No more frames (stream closed, cava stopped or asleep): let the bars fall on their own
    Timer {
        id: settleTimer
        interval: 16
        repeat: true
        running: !root.receiving && root.values.some(v => v > 0)
        onTriggered: if (root.push(root.zeros())) stop()
    }

    Timer {
        id: frameWatch
        interval: 80
        onTriggered: root.receiving = false
    }

    Timer {
        id: holdTimer
        interval: root.holdMs
        onTriggered: root.playing = false
    }
}
