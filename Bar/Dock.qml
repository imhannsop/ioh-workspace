import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "."

// Bottom-center auto-hiding dock: the top notch mirrored onto the bottom edge.
// Idle it is a 48×3 indicator; hovering the bottom edge morphs it into a black,
// edge-attached body whose shoulders curve outward into the screen edge.
//
// One value, `progress` (0 idle → 1 open), drives every geometry and reveal
// property, so reversing mid-transition just animates it back from where it is.
PanelWindow {
    id: dock
    required property var modelData
    screen: modelData

    // ── Geometry ────────────────────────────────────────────────────────────
    readonly property real cellSize: 44          // icon cell (hit area)
    readonly property real iconSize: 40          // standalone icon, no container
    readonly property real cellGap: 8
    readonly property real padX: 14
    readonly property real padTop: 12
    readonly property real padBottom: 20         // running dots + bottom indicator
    readonly property real fullHeight: padTop + cellSize + padBottom
    readonly property real shoulderRadius: 20    // same as the notch's shoulders
    readonly property real cornerRadius: 22
    readonly property real idleWidth: 48
    readonly property real idleHeight: 3
    readonly property real tooltipSpace: 44      // above the dock, never interactive
    readonly property real sideSpace: 90         // room for tooltips over the end icons
    readonly property real kappa: 0.5523         // cubic Bézier quarter-circle factor

    // ── Motion ──────────────────────────────────────────────────────────────
    // niri's own defaults (the config overrides no curves): window-open is
    // 150 ms ease-out-expo, window-close 150 ms ease-out-quad, both scaled by the
    // config's `slowdown 1.5`. BezierSpline takes [c1x, c1y, c2x, c2y, 1, 1].
    readonly property real niriSlowdown: 1.5
    readonly property var openCurve: [0.16, 1, 0.3, 1, 1, 1]          // ease-out-expo
    readonly property var closeCurve: [0.25, 0.46, 0.45, 0.94, 1, 1]  // ease-out-quad
    readonly property int openDuration: Math.round(150 * niriSlowdown)
    readonly property int closeDuration: Math.round(150 * niriSlowdown)
    // Small UI touches (hover, tooltip) use the open curve
    readonly property var motionCurve: openCurve
    readonly property int motionDuration: openDuration

    readonly property var apps: buildApps()
    readonly property int pinnedCount: {
        var n = 0
        for (var i = 0; i < apps.length; i++) if (apps[i].pinned) n++
        return n
    }
    readonly property bool hasDivider: pinnedCount > 0 && pinnedCount < apps.length
    readonly property real targetWidth: Math.max(idleWidth + 40,
        padX * 2 + apps.length * cellSize + Math.max(0, apps.length - 1) * cellGap
        + (hasDivider ? cellGap + 1 : 0))
    property real fullWidth: targetWidth
    Behavior on fullWidth { NumberAnimation { duration: dock.motionDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: dock.motionCurve } }

    // ── State ───────────────────────────────────────────────────────────────
    property bool open: false
    // Opened from the keyboard (Mod+E in niri / IPC): stays up regardless of hover
    // until Esc, another toggle, or launching an app
    property bool keyboardOpen: false
    property real progress: 0
    property int hoveredIndex: -1

    readonly property bool fullscreenActive: ToplevelManager.activeToplevel !== null
                                             && ToplevelManager.activeToplevel.fullscreen
    // The width leads; the height follows a beat behind, so it reads as
    // "expand sideways, then rise" in both directions
    readonly property real widthP: progress
    readonly property real heightP: clamp01((progress - 0.06) / 0.94)

    readonly property real bodyWidth: idleWidth + (fullWidth - idleWidth) * widthP
    readonly property real bodyHeight: idleHeight + (fullHeight - idleHeight) * heightP

    function clamp01(v) { return Math.max(0, Math.min(1, v)) }

    // ── Window ──────────────────────────────────────────────────────────────
    anchors.bottom: true
    implicitWidth: Math.ceil(fullWidth + shoulderRadius * 2 + sideSpace * 2)
    implicitHeight: Math.ceil(fullHeight + tooltipSpace)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    visible: !fullscreenActive

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell:dock"
    WlrLayershell.keyboardFocus: keyboardOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Pointer input only over the visible dock, or the thin activation strip
    mask: Region { item: hitArea }

    onFullscreenActiveChanged: if (fullscreenActive) {
        openDelay.stop()
        closeTimer.stop()
        openAnim.stop()
        closeAnim.stop()
        dock.open = false
        dock.keyboardOpen = false
        dock.progress = 0
    }

    // ── Apps ────────────────────────────────────────────────────────────────
    function lookupEntry(id) {
        if (!id) return null
        return DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id)
    }

    function buildApps() {
        var result = []
        var byKey = {}
        var pinned = BarSettings.pinnedApps
        for (var i = 0; i < pinned.length; i++) {
            var pe = lookupEntry(pinned[i])
            if (!pe || byKey[pe.id.toLowerCase()]) continue
            var pItem = { key: pe.id, entry: pe, name: pe.name, icon: pe.icon, pinned: true, windows: [] }
            byKey[pe.id.toLowerCase()] = pItem
            result.push(pItem)
        }
        var tops = ToplevelManager.toplevels.values
        for (var j = 0; j < tops.length; j++) {
            var t = tops[j]
            var appId = t.appId || ""
            if (!appId) continue
            var e = lookupEntry(appId)
            var key = (e ? e.id : appId).toLowerCase()
            var item = byKey[key]
            if (!item) {
                item = { key: e ? e.id : appId, entry: e, name: e ? e.name : (t.title || appId),
                         icon: e ? e.icon : appId, pinned: false, windows: [] }
                byKey[key] = item
                result.push(item)
            }
            item.windows.push(t)
        }
        return result
    }

    // Click: focus the app (cycling through its windows), or launch it
    function activateApp(app) {
        if (app.windows.length > 0) {
            var idx = app.windows.indexOf(ToplevelManager.activeToplevel)
            app.windows[(idx + 1) % app.windows.length].activate()
        } else if (app.entry) {
            app.entry.execute()
        }
        dock.releaseKeyboard()
    }

    // ── Keyboard toggle (Mod+E, bound in niri to `qs ipc call dock toggle <output>`)
    function toggle() {
        if (dock.fullscreenActive) return
        if (dock.open) {
            dock.dismiss()
        } else {
            openDelay.stop()
            closeTimer.stop()
            dock.keyboardOpen = true
            dock.setOpen(true)
        }
    }

    function dismiss() {
        openDelay.stop()
        closeTimer.stop()
        dock.keyboardOpen = false
        dock.setOpen(false)
    }

    // After a launch the dock goes back to following the pointer: it stays while
    // hovered and folds away on leave, as if it had been opened by hover
    function releaseKeyboard() {
        if (!dock.keyboardOpen) return
        dock.keyboardOpen = false
        if (!dockHover.hovered) dock.setOpen(false)
    }

    // ── Open / close ────────────────────────────────────────────────────────
    // Durations scale with the distance left, so a reversal keeps the same pace
    NumberAnimation {
        id: openAnim
        target: dock; property: "progress"; to: 1
        easing.type: Easing.BezierSpline
        easing.bezierCurve: dock.motionCurve
    }
    NumberAnimation {
        id: closeAnim
        target: dock; property: "progress"; to: 0
        easing.type: Easing.BezierSpline
        easing.bezierCurve: dock.closeCurve
    }

    function setOpen(value) {
        if (dock.open === value) return
        dock.open = value
        if (value) {
            closeAnim.stop()
            openAnim.duration = Math.max(80, dock.openDuration * (1 - dock.progress))
            openAnim.start()
        } else {
            openAnim.stop()
            dock.hoveredIndex = -1
            closeAnim.duration = Math.max(80, dock.closeDuration * dock.progress)
            closeAnim.start()
        }
    }

    // A short dwell, so brushing past the bottom edge doesn't pop the dock
    Timer {
        id: openDelay
        interval: 40
        onTriggered: dock.setOpen(true)
    }

    Timer {
        id: closeTimer
        interval: 400
        onTriggered: dock.setOpen(false)
    }

    // ── Content ─────────────────────────────────────────────────────────────
    Item {
        id: root
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: dock.dismiss()

        readonly property real bodyX: (width - dock.bodyWidth) / 2
        readonly property real bodyY: height - dock.bodyHeight
        readonly property real fullX: (width - dock.fullWidth) / 2

        // The mask is the only place the pointer can be, so "hovered" here means
        // "over the dock or its activation strip". While the dock is open or still
        // folding away it covers the full silhouette: no flicker on the shrinking
        // edge, and moving back in catches it mid-close.
        Item {
            id: hitArea
            readonly property bool engaged: dock.open || dock.progress > 0.001
            readonly property real stripWidth: Math.max(180, dock.fullWidth)
            x: engaged ? root.fullX - dock.shoulderRadius : (root.width - stripWidth) / 2
            y: engaged ? root.height - dock.fullHeight : root.height - 3
            width: engaged ? dock.fullWidth + dock.shoulderRadius * 2 : stripWidth
            height: engaged ? dock.fullHeight : 3
        }

        HoverHandler {
            id: dockHover
            onHoveredChanged: {
                if (hovered) {
                    closeTimer.stop()
                    // Coming back while it folds away reverses at once
                    if (dock.progress > 0.001) dock.setOpen(true)
                    else openDelay.restart()
                } else {
                    openDelay.stop()
                    if (dock.open && !dock.keyboardOpen) closeTimer.restart()
                }
            }
        }

        // Silhouette: the body plus two concave shoulders flowing into the edge
        Shape {
            id: silhouette
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            // Idle, only the light indicator shows; the black body fades in as it grows
            opacity: dock.clamp01(dock.progress * 6)

            readonly property real w: dock.bodyWidth
            readonly property real h: dock.bodyHeight
            readonly property real s: Math.min(dock.shoulderRadius * dock.progress, h / 2)
            readonly property real r: Math.min(1.5 + (dock.cornerRadius - 1.5) * dock.progress,
                                               Math.max(0, h - s), w / 2)
            readonly property real x0: root.bodyX
            readonly property real x1: root.bodyX + w
            readonly property real yTop: root.height - h
            readonly property real yBottom: root.height
            readonly property real k: dock.kappa

            ShapePath {
                fillColor: "#000000"
                strokeColor: "transparent"
                strokeWidth: 0

                startX: silhouette.x0 - silhouette.s; startY: silhouette.yBottom

                // Left shoulder: from the edge up into the body side
                PathCubic {
                    x: silhouette.x0; y: silhouette.yBottom - silhouette.s
                    control1X: silhouette.x0 - silhouette.s + silhouette.k * silhouette.s; control1Y: silhouette.yBottom
                    control2X: silhouette.x0; control2Y: silhouette.yBottom - silhouette.s + silhouette.k * silhouette.s
                }
                PathLine { x: silhouette.x0; y: silhouette.yTop + silhouette.r }
                // Top-left corner
                PathCubic {
                    x: silhouette.x0 + silhouette.r; y: silhouette.yTop
                    control1X: silhouette.x0; control1Y: silhouette.yTop + silhouette.r - silhouette.k * silhouette.r
                    control2X: silhouette.x0 + silhouette.r - silhouette.k * silhouette.r; control2Y: silhouette.yTop
                }
                PathLine { x: silhouette.x1 - silhouette.r; y: silhouette.yTop }
                // Top-right corner
                PathCubic {
                    x: silhouette.x1; y: silhouette.yTop + silhouette.r
                    control1X: silhouette.x1 - silhouette.r + silhouette.k * silhouette.r; control1Y: silhouette.yTop
                    control2X: silhouette.x1; control2Y: silhouette.yTop + silhouette.r - silhouette.k * silhouette.r
                }
                PathLine { x: silhouette.x1; y: silhouette.yBottom - silhouette.s }
                // Right shoulder: back down into the edge
                PathCubic {
                    x: silhouette.x1 + silhouette.s; y: silhouette.yBottom
                    control1X: silhouette.x1; control1Y: silhouette.yBottom - silhouette.s + silhouette.k * silhouette.s
                    control2X: silhouette.x1 + silhouette.s - silhouette.k * silhouette.s; control2Y: silhouette.yBottom
                }
                PathLine { x: silhouette.x0 - silhouette.s; y: silhouette.yBottom }
            }
        }

        // Icons, clipped to the growing body so they never spill past the silhouette
        Item {
            id: bodyClip
            x: root.bodyX
            y: root.bodyY
            width: dock.bodyWidth
            height: dock.bodyHeight
            clip: true

            Row {
                id: iconRow
                x: root.fullX + dock.padX - bodyClip.x
                y: root.height - dock.fullHeight + dock.padTop - bodyClip.y
                spacing: dock.cellGap

                Repeater {
                    model: dock.apps

                    Item {
                        id: cell
                        required property var modelData
                        required property int index

                        readonly property bool divided: dock.hasDivider && index === dock.pinnedCount
                        readonly property bool running: modelData.windows.length > 0
                        readonly property bool focused: running
                            && modelData.windows.indexOf(ToplevelManager.activeToplevel) >= 0

                        // Every icon reveals together in the back half of the travel
                        readonly property real reveal: dock.clamp01((dock.progress - 0.35) / 0.55)

                        width: dock.cellSize + (divided ? dock.cellGap + 1 : 0)
                        height: dock.cellSize

                        // Pinned | running divider
                        Rectangle {
                            visible: cell.divided
                            x: 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: 1
                            height: dock.cellSize * 0.6
                            color: Qt.rgba(1, 1, 1, 0.14)
                            opacity: cell.reveal
                        }

                        Item {
                            id: tile
                            x: cell.divided ? dock.cellGap + 1 : 0
                            width: dock.cellSize
                            height: dock.cellSize
                            opacity: cell.reveal
                            transform: Translate { y: (1 - cell.reveal) * 10 }
                            // Reveal scale follows progress directly (no Behavior, so it
                            // never lags the morph); hover/press scale lives on the icon
                            scale: 0.82 + 0.18 * cell.reveal

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: dock.iconSize
                                // Conflux first, global theme fallback; resolved once, cached
                                source: DockIcons.resolve(cell.modelData)
                                asynchronous: true
                                mipmap: true
                                scale: tapHandler.pressed ? 0.92 : (cellHover.hovered ? 1.06 : 1)
                                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.BezierSpline; easing.bezierCurve: dock.motionCurve } }
                            }

                            HoverHandler {
                                id: cellHover
                                cursorShape: Qt.PointingHandCursor
                                onHoveredChanged: {
                                    if (hovered) dock.hoveredIndex = cell.index
                                    else if (dock.hoveredIndex === cell.index) dock.hoveredIndex = -1
                                }
                            }

                            // Left: focus/launch · middle: new instance · right: pin/unpin
                            TapHandler {
                                id: tapHandler
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                enabled: cell.reveal > 0.5
                                onTapped: (eventPoint, button) => {
                                    var app = cell.modelData
                                    if (button === Qt.RightButton) {
                                        if (app.entry) BarSettings.togglePinned(app.entry.id)
                                    } else if (button === Qt.MiddleButton) {
                                        if (app.entry) app.entry.execute()
                                        dock.releaseKeyboard()
                                    } else {
                                        dock.activateApp(app)
                                    }
                                }
                            }
                        }

                        // Running indicator (wider with several windows)
                        Rectangle {
                            visible: cell.running
                            x: tile.x + (dock.cellSize - width) / 2
                            y: dock.cellSize + 4
                            width: cell.modelData.windows.length > 1 ? 10 : 4
                            height: 3
                            radius: 1.5
                            color: Qt.rgba(1, 1, 1, cell.focused ? 0.9 : 0.5)
                            opacity: cell.reveal
                        }
                    }
                }
            }
        }

        // Bottom-center indicator: only while the dock is fully collapsed. It fades
        // out on the same curve as soon as the dock starts opening (hover or Super)
        // and fades back in only once the collapse has finished. Fixed geometry, so
        // nothing shifts; the hover strip (hitArea) is separate and stays active.
        Rectangle {
            id: indicator
            readonly property bool collapsed: !dock.open && dock.progress <= 0.001
            width: dock.idleWidth
            height: dock.idleHeight
            radius: height / 2
            x: (root.width - width) / 2
            y: root.height - height - 1
            color: Qt.rgba(1, 1, 1, 0.5)
            opacity: collapsed ? 1 : 0
            visible: opacity > 0.001
            Behavior on opacity {
                NumberAnimation {
                    duration: indicator.collapsed ? 220 : 160
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: dock.motionCurve
                }
            }
        }

        // Tooltip: the hovered app's name, above the dock
        Rectangle {
            id: tooltip
            readonly property var app: dock.hoveredIndex >= 0 && dock.hoveredIndex < dock.apps.length
                                       ? dock.apps[dock.hoveredIndex] : null
            readonly property bool shown: app !== null && dock.open && dock.progress > 0.9
            property string label: ""
            property real centerX: 0

            onAppChanged: if (app) {
                label = app.name
                var cellX = root.fullX + dock.padX
                for (var i = 0; i < dock.hoveredIndex; i++) cellX += dock.cellSize + dock.cellGap
                if (dock.hasDivider && dock.hoveredIndex >= dock.pinnedCount) cellX += dock.cellGap + 1
                centerX = cellX + dock.cellSize / 2
            }

            width: tooltipText.implicitWidth + 20
            height: 26
            radius: 9
            x: Math.round(centerX - width / 2)
            y: root.height - dock.fullHeight - height - 8 + (shown ? 0 : 4)
            color: "#000000"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            opacity: shown ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.BezierSpline; easing.bezierCurve: dock.motionCurve } }
            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: dock.motionCurve } }
            Behavior on x { enabled: tooltip.shown; NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: dock.motionCurve } }

            Text {
                id: tooltipText
                anchors.centerIn: parent
                text: tooltip.label
                color: "#ffffff"
                font.pixelSize: 12
                font.family: Theme.fontFamily
                font.styleName: Theme.styleName(Theme.weightMedium)
                font.weight: Theme.weightMedium
            }
        }
    }
}
