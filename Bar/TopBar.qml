import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "."

PanelWindow {
    id: window
    required property var modelData
    screen: modelData

    mask: Region {
        Region {
            item: menuBar
        }
        Region {
            item: barArea
        }
        Region {
            item: notchTopStrip
        }
        Region {
            item: (window.appSearchOpen || window.searchClosing) ? appSearch : null
        }
    }

    // Starts recording; launches OBS in the background first if needed. The helper
    // gives up after ~30 s, so a missing/broken OBS never leaves the toggle stuck.
    Process {
        id: obsStartProcess
        command: [
            "python3",
            decodeURIComponent(Qt.resolvedUrl("ObsRecordingMonitor.py").toString().replace(/^file:\/\//, "")),
            "--start"
        ]
        stderr: StdioCollector { id: obsStartErrors }
        onExited: (exitCode, exitStatus) => {
            window.obsStartPending = false
            if (exitCode !== 0 && !window.obsRecordingActive)
                window.obsRecordingFailed("Couldn't Start Recording", obsStartErrors.text)
        }
    }

    Process {
        id: obsStopProcess
        command: [
            "python3",
            decodeURIComponent(Qt.resolvedUrl("ObsRecordingMonitor.py").toString().replace(/^file:\/\//, "")),
            "--stop"
        ]
        stderr: StdioCollector { id: obsStopErrors }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) return
            window.obsStopPending = false
            if (window.obsRecordingActive)
                window.obsRecordingFailed("Couldn't Stop Recording", obsStopErrors.text)
        }
    }

    Process {
        id: obsPauseProcess
        command: [
            "python3",
            decodeURIComponent(Qt.resolvedUrl("ObsRecordingMonitor.py").toString().replace(/^file:\/\//, "")),
            "--pause"
        ]
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) window.obsPausePending = false
        }
    }

    Process {
        id: obsResumeProcess
        command: [
            "python3",
            decodeURIComponent(Qt.resolvedUrl("ObsRecordingMonitor.py").toString().replace(/^file:\/\//, "")),
            "--resume"
        ]
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) window.obsPausePending = false
        }
    }

    readonly property bool fullscreenActive: ToplevelManager.activeToplevel !== null
                                             && ToplevelManager.activeToplevel.fullscreen

    property bool debouncedFullscreen: false

    Timer {
        id: fullscreenDebounce
        interval: 60
        onTriggered: window.debouncedFullscreen = window.fullscreenActive
    }

    onFullscreenActiveChanged: {
        fullscreenDebounce.restart()
        if (window.fullscreenActive) {
            window.expanded = false
            window.peeking = false
            if (window.appSearchOpen) window.appSearchCloseRequested()
        }
    }

    onExpandedChanged: {
        if (window.expanded) {
            if (window.appSearchOpen) window.appSearchCloseRequested()
            window.peeking = false
            peekTimer.stop()
            Qt.callLater(() => barArea.forceActiveFocus())
        } else {
            window.obsRecordingError = ""
        }
    }

    onAppSearchOpenChanged: {
        if (window.appSearchOpen) {
            searchCloseTimer.stop()
            window.searchClosing = false
            window.searchLaunching = false
            window.expanded = false
            window.peeking = false
            peekTimer.stop()
            Qt.callLater(() => appSearch.focusSearch())
        } else {
            window.searchClosing = true
            appSearch.prepareClose()
            searchCloseTimer.restart()
        }
    }

    anchors.top: true
    anchors.left: true
    anchors.right: true
    margins.top: 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (expanded || appSearchOpen || (searchClosing && !searchLaunching)) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property bool expanded: false
    property bool appSearchOpen: false
    property bool searchClosing: false
    property bool searchLaunching: false
    signal appSearchCloseRequested()
    signal appSearchToggleRequested()

    property int expandDuration: 260
    property int collapseDuration: 300

    // Full-width menu bar; the black notch stays centred on top of it
    property real menuBarHeight: 32
    property real menuSidePadding: 10

    // Screen border (BarSettings): 0 = off, 1 = on, eased with the niri curve.
    // The menu bar insets itself by the border on top/left/right and the notch
    // drops under the border's inner edge, so its shoulders meet it seamlessly.
    property real borderProgress: BarSettings.screenBorder ? 1 : 0
    Behavior on borderProgress {
        NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: window.niriCurve }
    }
    readonly property real borderInset: BarSettings.screenBorderWidth * borderProgress
    // Side padding that keeps a BarButton's top corner clear of the border's
    // rounded inner corner (plus the usual breathing room), never less than normal
    readonly property real borderCornerPadding: {
        var r = BarSettings.screenBorderRadius
        var gap = Math.max(0, (menuBarHeight - 24) / 2)  // BarButton is 24 px tall
        var intrusion = gap < r ? r - Math.sqrt(r * r - (r - gap) * (r - gap)) : 0
        return Math.max(menuSidePadding, Math.ceil(intrusion) + 6)
    }
    readonly property real menuContentPadding: menuSidePadding
        + (borderCornerPadding - menuSidePadding) * borderProgress
    property real menuFontSize: Theme.menuTextSize
    property real menuIconSize: Theme.menuIconSize

    property real collapsedWidth: 180
    property real collapsedHeight: menuBarHeight
    property real collapsedNotchRadius: 20
    property real collapsedBottomRadius: 18

    property real expandedWidth: 430
    property real expandedHeaderHeight: expandedOuterPadding
    property real expandedHeight: expandedHeaderHeight + controlCenter.implicitHeight + expandedFooterHeight
    property real expandedNotchRadius: 30
    property real expandedOuterPadding: 24
    property real expandedPanelSidePadding: 20
    property real expandedFooterHeight: 30  // room for the page dots
    property real expandedGap: 16
    property real expandedBottomRadius: 36

    property real barWidth: collapsedWidth
    property real barHeight: collapsedHeight
    Behavior on barHeight {
        enabled: window.appSearchOpen || window.searchClosing
        NumberAnimation {
            duration: 220
            easing.type: Easing.BezierSpline
            easing.bezierCurve: window.niriCurve
        }
    }
    property real notchRadius: collapsedNotchRadius
    property real bottomRadius: collapsedBottomRadius

    property real expandedContentOpacity: 0.0
    property real expandedContentScale: 0.92
    readonly property real expansionOvershootMargin: 0.12

    property bool peeking: false
    // Focus mode, shared by all bars and persisted (BarSettings)
    readonly property bool doNotDisturb: BarSettings.doNotDisturb

    // Turning Focus on silences the island right away: a ringing bell or open
    // preview folds back to the idle notch and anything queued is dropped
    // (it's all in Page 3). Turning it off replays nothing.
    onDoNotDisturbChanged: {
        if (!doNotDisturb) return
        window.peekQueue = []
        if (window.peekRinging || (window.peeking && window.peekType !== "recording"))
            window.closePeekPopup()
    }
    property int peekDuration: 5000
    property real peekWidth: 520
    property real peekHeight: 92
    property real recordingPeekWidth: 420
    property real recordingPeekHeight: 72
    property real peekBottomRadius: 24
    property int peekOpenDuration: 400
    property int peekCloseDuration: 340
    property real peekContentOpacity: 0.0
    property real peekContentScale: 0.88
    property real peekBorderAlpha: 0.12
    property real peekChipScale: 0.5
    property real peekTextShift: 16
    property real searchWidth: 560
    property real searchContentOpacity: 0.0
    property real searchContentScale: 0.9
    readonly property var niriCurve: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]
    // Gentle spring for the notification reveal (~2 % overshoot, no bounce-back)
    readonly property var springCurve: [0.22, 1.06, 0.36, 1.0, 1.0, 1.0]
    // 0 = idle notch, 1 = notification preview: drives the shared bell's travel and the
    // content's unfold from it, so both stay locked together and reverse on close.
    // Expanded/search keep 1 so leaving a preview for them never snaps the bell.
    property real peekReveal: 0

    Timer {
        id: searchCloseTimer
        interval: 250
        onTriggered: {
            appSearch.reset()
            window.searchClosing = false
            window.searchLaunching = false
        }
    }
    property string peekTitle: ""
    property string peekMessage: ""
    property string peekApp: ""
    property string peekIcon: ""
    property real peekIconRadius: 23
    property string peekType: "info"
    readonly property real activePeekWidth: peekType === "recording" ? recordingPeekWidth : peekWidth
    property color peekAccent: "#d0d0d6"
    property bool obsRecordingActive: false
    property bool obsRecordingPaused: false
    property bool obsStopPending: false
    property bool obsStartPending: false
    property string obsRecordingError: ""
    property bool obsPausePending: false
    property real obsAudioLevel: 0.0
    property double obsRecordingStartedAt: 0
    property int obsRecordingElapsedSeconds: 0

    readonly property real maxNotchRadius: Math.max(collapsedNotchRadius, expandedNotchRadius)
    readonly property real maxBarWidth: Math.max(collapsedWidth, expandedWidth, peekWidth, recordingPeekWidth, searchWidth)

    // Width of the notch drawing surface, including room for the OutBack overshoot
    readonly property real notchCanvasWidth: maxBarWidth + maxNotchRadius * 2
                  + Math.max(0, maxBarWidth - collapsedWidth) * expansionOvershootMargin
                  + 2 * Math.max(0, expandedNotchRadius - collapsedNotchRadius) * expansionOvershootMargin
    // Tallest app-search layout, so the fixed surface height never clips results
    readonly property real searchMaxHeight: appSearch.barHeight + 8
                  + appSearch.maxRows * appSearch.rowHeight + (appSearch.maxRows - 1) * appSearch.rowGap
                  + appSearch.rowPadding * 2

    // Fixed height: the surface never resizes while the notch morphs
    implicitHeight: Math.max(searchMaxHeight, expandedHeight
                   + Math.max(0, expandedHeight - collapsedHeight) * expansionOvershootMargin)
                   + (BarSettings.screenBorder ? BarSettings.screenBorderWidth : 0)

    color: "transparent"

    // Compositor blur behind the menu bar (ext-background-effect; Niri 26.04+).
    // Compositors without it simply ignore this and show the plain translucent tint.
    BackgroundEffect.blurRegion: Region {
        Region {
            item: window.transparentBar ? null : menuBar
        }
    }

    // Target value (not the animated inset) so windows reflow once per toggle
    exclusiveZone: menuBarHeight + (BarSettings.screenBorder ? BarSettings.screenBorderWidth : 0)

    // Adaptive light/dark glass for the menu bar (the notch itself stays black).
    // Palette values live in Theme; WallpaperTone sizes the opacity per wallpaper.
    // The bar follows the system scheme, and only switches palette when that one
    // can't reach readable contrast over this wallpaper even at full glass.
    readonly property bool transparentBar: BarSettings.transparentMenuBar
    readonly property bool barDark: {
        if (transparentBar && wallpaperTone.transparentTone !== 0) return wallpaperTone.transparentTone === 2
        if (darkMode) return wallpaperTone.darkReadable || !wallpaperTone.lightReadable
        return !wallpaperTone.lightReadable && wallpaperTone.darkReadable
    }
    readonly property var barPalette: barDark ? Theme.menuBarDark : Theme.menuBarLight
    property real themeDark: barDark ? 1 : 0
    Behavior on themeDark { NumberAnimation { duration: Theme.menuBarTransition; easing.type: Easing.InOutCubic } }
    property real barAlpha: {
        if (transparentBar) return 0
        var a = barDark ? wallpaperTone.darkAlpha : wallpaperTone.lightAlpha
        return a >= 0 ? a : barPalette.baseAlpha
    }
    Behavior on barAlpha { NumberAnimation { duration: Theme.menuBarTransition; easing.type: Easing.InOutCubic } }

    function mixColor(light, dark) {
        var t = window.themeDark
        return Qt.rgba(light.r + (dark.r - light.r) * t,
                       light.g + (dark.g - light.g) * t,
                       light.b + (dark.b - light.b) * t,
                       light.a + (dark.a - light.a) * t)
    }

    // Wallpaper colour the glass leans towards (neutral grey until sampled)
    property color barTint: wallpaperTone.hasTint ? wallpaperTone.tint : Qt.rgba(0.5, 0.5, 0.5, 1)
    Behavior on barTint { ColorAnimation { duration: Theme.menuBarTransition; easing.type: Easing.InOutCubic } }

    function tintGrey(grey, amount) {
        var t = window.barTint
        return Qt.rgba(grey + (t.r - grey) * amount, grey + (t.g - grey) * amount,
                       grey + (t.b - grey) * amount, 1)
    }

    function grey(level, alpha) {
        return Qt.rgba(level, level, level, alpha)
    }

    QtObject {
        id: barTheme
        readonly property var light: Theme.menuBarLight
        readonly property var dark: Theme.menuBarDark
        // Palette grey tinted by the wallpaper, so the glass takes on the desktop's
        // colour instead of washing it out to flat grey
        readonly property color background: {
            var amount = wallpaperTone.hasTint ? 1 : 0
            var c = window.mixColor(window.tintGrey(light.background, light.tintAmount * amount),
                                    window.tintGrey(dark.background, dark.tintAmount * amount))
            return Qt.rgba(c.r, c.g, c.b, window.barAlpha)
        }
        readonly property color hairline: window.mixColor(window.grey(0, light.hairline), window.grey(1, dark.hairline))
        readonly property color foreground: window.mixColor(window.grey(light.text, 1), window.grey(dark.text, 1))
        readonly property color hover: window.mixColor(window.grey(0, light.hover), window.grey(1, dark.hover))
        readonly property color critical: Theme.menuBarCritical
    }

    QtObject {
        id: notificationTheme
        readonly property color panel: "#1e1e22"
        readonly property color card: "#29292f"
        readonly property color border: "#35353c"
        readonly property color primary: "#ffffff"
        readonly property color secondary: "#a4a4ad"
        readonly property color muted: "#707079"
        readonly property color accent: "#d0d0d6"
        readonly property color success: "#d0d0d6"
        readonly property color warning: "#d0d0d6"
        readonly property color error: "#d0d0d6"
    }

    ListModel {
        id: notificationModel
    }

    property bool autoDismissNotifications: false
    property int notificationLifetime: 8000

    function notificationType(notification) {
        var declaredType = String(notification?.type ?? "").toLowerCase()
        if (declaredType === "success" || declaredType === "warning"
                || declaredType === "error" || declaredType === "info")
            return declaredType
        var urgency = Number(notification?.urgency ?? 0)
        if (urgency >= 2) return "error"
        if (urgency === 1) return "warning"
        return "info"
    }

    function notificationAccent(type) {
        if (type === "error") return notificationTheme.error
        if (type === "warning") return notificationTheme.warning
        if (type === "success") return notificationTheme.success
        return notificationTheme.accent
    }

    function peekGlyph(type) {
        if (type === "error") return ""
        if (type === "warning") return ""
        if (type === "success") return ""
        return ""
    }

    function resolvePeekIcon(notification) {
        function toSource(v) {
            if (!v) return ""
            v = String(v)
            if (v.length === 0) return ""
            if (v.indexOf("image://") === 0 || v.indexOf("file://") === 0
                    || v.indexOf("http://") === 0 || v.indexOf("https://") === 0
                    || v.indexOf("data:") === 0)
                return v
            if (v.charAt(0) === "/") return "file://" + v
            return Quickshell.iconPath(v, true)
        }

        var src = toSource(notification.image)
        if (src) return src
        src = toSource(notification.appIcon)
        if (src) return src

        var id = notification.desktopEntry || notification.appName
        if (id) {
            var entry = DesktopEntries.heuristicLookup(String(id))
            if (entry && entry.icon) {
                src = toSource(entry.icon)
                if (src) return src
            }
        }
        return ""
    }

    // Notifications waiting for the island (plain snapshots, so a notification
    // dismissed meanwhile can't leave a dangling object). Cleared whenever the
    // peek closes for another reason; everything is in Page 3's history anyway.
    property var peekQueue: []
    // While more previews are waiting, each shows for 3 s (the last one gets the full
    // 5 s), so a burst never drops anything yet doesn't hold the notch for minutes
    readonly property int peekQueuedDuration: 3000
    property double peekTime: 0
    property var peekSource: null       // notification object behind the current peek

    onPeekingChanged: if (!peeking) peekQueue = []

    function showPeek(notification) {
        if (window.expanded || window.appSearchOpen || window.fullscreenActive) return
        var type = notificationType(notification)
        // Focus: no bell, preview or notch expansion for any notification, urgent
        // included; they are still stored in Page 3 by addNotification
        if (window.doNotDisturb && notification.peekType !== "recording") return

        var item = {
            title: notification.summary || notification.appName || "Notification",
            message: notification.body || "",
            app: notification.appName || "",
            icon: resolvePeekIcon(notification),
            type: notification.peekType || type,
            accent: notification.peekAccent || notificationAccent(type),
            time: Date.now(),
            source: notification
        }

        // One at a time: a notification already on screen (or ringing in) finishes
        // first. Recording status always shows immediately (its peek has no timeout).
        var busy = window.peekRinging || (window.peeking && window.peekType !== "recording")
        if (busy && item.type !== "recording") {
            window.peekQueue.push(item)
            return
        }
        if (item.type === "recording" && window.peekRinging) {
            window.peekQueue.unshift(window.ringingItem)   // recording jumps the ringing one
            window.peekRinging = false
            bellRing.stop()
            peekBell.rotation = 0
        }

        // From the idle notch, ring the bell first; the morph follows when it's done
        if (!window.peeking && item.type !== "recording") {
            window.ringingItem = item
            window.peekRinging = true
            bellRing.restart()
            return
        }
        presentPeek(item)
    }

    // Anticipation: a red bell rings inside the stationary idle notch (700 ms); it then
    // becomes the origin of the reveal and travels with it (see peekBell / peekReveal)
    property bool peekRinging: false
    property var ringingItem: null

    function finishBell() {
        if (!window.peekRinging) return
        var item = window.ringingItem
        window.peekRinging = false
        window.ringingItem = null
        if (window.expanded || window.appSearchOpen || window.fullscreenActive) {
            window.peekQueue = []          // opened meanwhile: it's in Page 3 already
            return
        }
        presentPeek(item)
    }

    function presentPeek(item) {
        // Apps update notifications in place (same id, no new arrival signal): a queued
        // preview shows the latest text, not what it said when it arrived
        if (item.source && item.source.summaryChanged !== undefined) {
            item.title = item.source.summary || item.source.appName || item.title
            item.message = item.source.body || ""
        }
        var wasPeeking = window.peeking
        window.peekTitle = item.title
        window.peekMessage = item.message
        window.peekApp = item.app
        window.peekIcon = item.icon
        window.peekType = item.type
        window.peekAccent = item.accent
        window.peekTime = item.time
        window.peekSource = item.source
        window.peeking = true
        if (wasPeeking) {
            swapPop.restart()
            if (item.type !== "recording") bellWiggle.restart()
        }

        peekTimer.interval = window.peekQueue.length > 0 ? window.peekQueuedDuration : window.peekDuration
        if (barHover.hovered) peekTimer.stop()
        else peekTimer.restart()
    }

    // An open preview follows in-place updates of its notification (e.g. progress)
    Connections {
        target: window.peekSource && window.peekSource.summaryChanged !== undefined ? window.peekSource : null
        ignoreUnknownSignals: true
        function onSummaryChanged() { window.peekTitle = window.peekSource.summary || window.peekSource.appName || window.peekTitle }
        function onBodyChanged() { window.peekMessage = window.peekSource.body || "" }
    }

    // Timer expiry: hand over to the next queued notification, or fold back to the idle notch
    function advancePeek() {
        if (window.peekQueue.length > 0) presentPeek(window.peekQueue.shift())
        else window.peeking = false
    }

    // Clicking the island morphs straight into the Notification Center (Page 3)
    // and briefly highlights the clicked notification. The page jump is instant,
    // so Page 1/2 never slide past, even if a previous collapse is still fading.
    function openNotificationCenter() {
        peekTimer.stop()
        controlPager.jumpTo(2)
        for (var i = 0; i < notificationModel.count; i++) {
            if (window.peekSource && notificationModel.get(i).source === window.peekSource) {
                controlCenterPage3.highlight(i)
                break
            }
        }
        window.expanded = true
    }

    function peekTimeText() {
        var secs = Math.max(0, Math.floor((clockTimer.now.getTime() - window.peekTime) / 1000))
        if (secs < 60) return "now"
        if (secs < 3600) return Math.floor(secs / 60) + "m ago"
        return Qt.formatTime(new Date(window.peekTime), "h:mm AP")
    }

    // Keyboard page switching (via the "notch" IPC target); only while expanded
    function goToControlPage(index) {
        if (!window.expanded) return false
        controlPager.goTo(index)
        return true
    }

    // Dismiss the current preview (auto-collapse timer cancelled so only one
    // transition runs). Queued previews are dropped with it; all stay in Page 3.
    // Click on the notch at y (relative to its top edge)
    function notchClicked(y) {
        if (window.appSearchOpen) window.appSearchCloseRequested()
        // A notification on the notch (ringing or shown): a click anywhere on it
        // dismisses it; only the plain idle notch opens the control center
        else if (!window.expanded && (window.peeking || window.peekRinging)) window.closePeekPopup()
        else if (!window.expanded || y < window.expandedHeaderHeight || y > window.expandedHeaderHeight + controlCenter.implicitHeight)
            window.expanded = !window.expanded
    }

    function closePeekPopup() {
        peekTimer.stop()
        if (window.peekRinging) {
            // Still ringing: let the bell fade out where it is instead of opening
            bellRing.stop()
            window.ringingItem = null
            window.peekQueue = []
            bellCancel.restart()
            return
        }
        window.peeking = false
    }

    function showObsRecordingPeek(active) {
        window.showPeek({
            summary: active ? "Screen Recording" : "Recording Stopped",
            body: active ? "OBS Studio is recording" : "OBS Studio stopped recording",
            appName: "OBS Studio",
            appIcon: "obs",
            type: "info",
            peekType: active ? "recording" : "info",
            peekAccent: active ? "#ff453a" : notificationTheme.accent
        })
        if (active) peekTimer.stop()
    }

    function handleObsRecordingEvent(data) {
        let message
        try {
            message = JSON.parse(data)
        } catch (error) {
            console.warn("Invalid OBS recording monitor event:", error)
            return
        }

        if (message.event === "audio") {
            if (window.obsRecordingActive && Number.isFinite(message.level))
                window.obsAudioLevel = Math.max(0, Math.min(1, message.level))
            return
        }

        // OBS quit (or crashed) mid-recording: OBS finalises the file itself
        if (message.event === "connection") {
            if (!message.connected && window.obsRecordingActive)
                message = { event: "recording", active: false, paused: false }
            else
                return
        }

        if (message.event !== "state" && message.event !== "recording") return
        const active = Boolean(message.active)
        const paused = active && Boolean(message.paused)
        if (active === window.obsRecordingActive) {
            if (active && paused !== window.obsRecordingPaused) {
                if (paused) {
                    window.obsRecordingElapsedSeconds = Math.floor((Date.now() - window.obsRecordingStartedAt) / 1000)
                    window.obsAudioLevel = 0
                } else {
                    window.obsRecordingStartedAt = Date.now() - window.obsRecordingElapsedSeconds * 1000
                }
                window.obsRecordingPaused = paused
                window.obsPausePending = false
            }
            return
        }
        window.obsRecordingActive = active
        if (active) {
            window.obsRecordingStartedAt = Date.now()
            window.obsRecordingElapsedSeconds = 0
            window.obsRecordingPaused = paused
            window.obsStopPending = false
            window.obsStartPending = false
            window.obsPausePending = false
            window.obsRecordingError = ""
        } else {
            window.obsAudioLevel = 0
            window.obsRecordingPaused = false
            window.obsStopPending = false
            window.obsPausePending = false
        }
        window.showObsRecordingPeek(active)
    }

    Behavior on obsAudioLevel {
        NumberAnimation { duration: 55; easing.type: Easing.OutCubic }
    }

    function addNotification(notification, announce) {
        if (!notification) return
        for (var i = 0; i < notificationModel.count; i++) {
            if (notificationModel.get(i).source === notification) return
        }
        notification.tracked = true
        notificationModel.insert(0, {
            source: notification,
            title: notification.summary || notification.appName || "Notification",
            message: notification.body || "",
            app: notification.appName || "",
            icon: window.resolvePeekIcon(notification),
            type: notificationType(notification),
            timestamp: new Date(),
            accent: notificationAccent(notificationType(notification))
        })
        if (announce) window.showPeek(notification)
    }

    ParallelAnimation {
        id: swapPop
        NumberAnimation { target: window; property: "peekContentScale"; from: 0.96; to: 1.0; duration: 340; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "peekContentOpacity"; from: 0.2; to: 1.0; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation { target: window; property: "peekTextShift"; from: 6; to: 0; duration: 340; easing.type: Easing.OutCubic }
    }

    Timer {
        id: peekTimer
        interval: window.peekDuration
        onTriggered: window.advancePeek()
    }

    Timer {
        interval: 250
        running: window.obsRecordingActive && !window.obsRecordingPaused
        repeat: true
        onTriggered: {
            window.obsRecordingElapsedSeconds = Math.floor((Date.now() - window.obsRecordingStartedAt) / 1000)
        }
    }

    NumberAnimation {
        id: recordingWave
        target: recordingWaveState
        property: "phase"
        from: 0
        to: Math.PI * 2
        duration: 1300
        loops: Animation.Infinite
        running: window.obsRecordingActive && !window.obsRecordingPaused
    }

    Item {
        id: recordingWaveState
        property real phase: 0
    }

    function recordingTimeText() {
        const seconds = Math.max(0, window.obsRecordingElapsedSeconds)
        const minutes = Math.floor(seconds / 60)
        return (minutes < 10 ? "0" : "") + minutes + ":"
            + (seconds % 60 < 10 ? "0" : "") + (seconds % 60)
    }

    function stopObsRecording() {
        obsStopProcess.running = true
    }

    // Control-centre toggle: start (launching OBS if needed) or stop recording
    function toggleObsRecording() {
        window.obsRecordingError = ""
        if (window.obsStartPending || window.obsStopPending) return
        if (window.obsRecordingActive) {
            window.requestObsRecordingStop()
        } else {
            window.obsStartPending = true
            obsStartProcess.running = true
        }
    }

    function obsRecordingFailed(title, details) {
        var lines = String(details || "").trim().split("\n")
        var reason = lines[lines.length - 1].replace(/^Unable to [a-z]+ on OBS: /, "")
        if (!reason) reason = "OBS Studio did not respond"
        console.warn("OBS recording: " + title + ": " + reason)
        window.obsRecordingError = reason
        window.showPeek({
            summary: title,
            body: reason,
            appName: "OBS Studio",
            appIcon: "obs",
            type: "error"
        })
    }

    function requestObsRecordingStop() {
        if (window.obsStopPending) return
        window.obsStopPending = true
        recordingStopAnimation.restart()
    }

    function requestObsRecordingPause() {
        if (window.obsPausePending || window.obsStopPending) return
        window.obsPausePending = true
        if (window.obsRecordingPaused) obsResumeProcess.running = true
        else obsPauseProcess.running = true
    }

    SequentialAnimation {
        id: recordingStopAnimation
        PauseAnimation { duration: 170 }
        onFinished: window.stopObsRecording()
    }

    function dismissNotification(index) {
        if (index < 0 || index >= notificationModel.count) return
        var entry = notificationModel.get(index)
        if (entry.source && entry.source.dismiss)
            entry.source.dismiss()
        notificationModel.remove(index)
    }

    function clearNotifications() {
        while (notificationModel.count > 0)
            dismissNotification(notificationModel.count - 1)
    }

    NotificationServer {
        id: notificationServer
        persistenceSupported: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true

        onNotification: notification => window.addNotification(notification, true)
    }

    Process {
        id: obsRecordingMonitor
        command: [
            "python3",
            decodeURIComponent(Qt.resolvedUrl("ObsRecordingMonitor.py").toString().replace(/^file:\/\//, ""))
        ]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => window.handleObsRecordingEvent(data)
        }
    }

    property bool wifiOn: true
    property bool bluetoothOn: false     // off by default; the adapter is powered off on load

    // Remote toggle: the linux-remote production build and backend, run by
    // the linux-remote user service. remoteOn follows RemoteStatus.sh, so it
    // turns blue only once the backend answers.
    readonly property string remoteUnit: "linux-remote.service"
    property bool remoteOn: false
    property bool remoteBusy: false
    property bool remoteWant: false
    property string remoteUrl: ""
    property int remoteWaitTicks: 0

    function toggleRemote() {
        if (window.remoteBusy) return
        window.remoteWant = !window.remoteOn
        window.remoteBusy = true
        window.remoteWaitTicks = 0
        Quickshell.execDetached(["systemctl", "--user", window.remoteWant ? "start" : "stop", window.remoteUnit])
    }

    function handleRemoteStatus(line) {
        var parts = line.trim().split(" ")
        var ready = parts[0] === "ready"
        window.remoteOn = ready
        window.remoteUrl = ready && parts.length > 1 ? parts[1] : ""
        if (!window.remoteBusy) return
        if (window.remoteWant ? ready : parts[0] === "inactive") {
            window.remoteBusy = false
        } else if (++window.remoteWaitTicks > 50) {
            // ~30 s without the expected state: give up, and don't leave a
            // half-started service crash-looping in the background
            window.remoteBusy = false
            if (window.remoteWant)
                Quickshell.execDetached(["systemctl", "--user", "stop", window.remoteUnit])
        }
    }

    Process {
        id: remoteProbe
        command: ["sh", decodeURIComponent(Qt.resolvedUrl("RemoteStatus.sh").toString().replace(/^file:\/\//, ""))]
        stdout: StdioCollector { onStreamFinished: window.handleRemoteStatus(text) }
    }

    Timer {
        interval: window.remoteBusy ? 600 : 4000
        repeat: true
        triggeredOnStart: true
        running: window.remoteBusy || window.expanded
        onTriggered: if (!remoteProbe.running) remoteProbe.running = true
    }

    property bool darkMode: true
    property real brightness: 0.5

    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
    readonly property var audioSink: Pipewire.defaultAudioSink

    readonly property var mediaPlayer: {
        var list = Mpris.players.values
        var fallback = null
        for (var i = 0; i < list.length; i++) {
            if (list[i].isPlaying) return list[i]
            if (!fallback) fallback = list[i]
        }
        return fallback
    }

    readonly property var actionCommands: ({
        "launcher": ["fuzzel"],
        "calculator": ["gnome-calculator"],
        "timer": ["gnome-clocks"],
        "screenshot": ["sh", "-c", "grim -g \"$(slurp)\" - | wl-copy"]
    })

    function runAction(name) {
        var cmd = window.actionCommands[name]
        if (cmd && cmd.length > 0) Quickshell.execDetached(cmd)
    }

    Process {
        id: brightnessReader
        command: ["brightnessctl", "-m"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var pct = parseInt(text.split(",")[3])
                if (!isNaN(pct)) window.brightness = pct / 100
            }
        }
    }

    // Follow the system colour scheme (initial value, then live changes from any screen)
    Process {
        id: colorSchemeWatcher
        command: ["sh", "-c", "gsettings get org.gnome.desktop.interface color-scheme; exec gsettings monitor org.gnome.desktop.interface color-scheme"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (data.trim().length > 0) window.darkMode = data.indexOf("prefer-dark") >= 0
            }
        }
    }

    Timer {
        id: brightnessTimer
        interval: 60
        onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "set", Math.round(window.brightness * 100) + "%"])
    }

    Connections {
        target: window
        function onExpandedChanged() {
            if (window.expanded) brightnessReader.running = true
        }
    }

    Component.onCompleted: {
        for (var notification of notificationServer.trackedNotifications.values)
            window.addNotification(notification)
        // Start with Bluetooth off so the toggle and the adapter agree
        Quickshell.execDetached(["bluetoothctl", "power", "off"])
    }

    Item {
        id: barContent
        anchors.fill: parent
        opacity: 0

        transform: [
            Translate { id: entranceSlide; y: -30 },
            Translate { id: fullscreenSlide; y: 0 }
        ]

        enabled: !window.fullscreenActive
        state: window.debouncedFullscreen ? "hidden" : "shown"

        states: [
            State { name: "shown"; PropertyChanges { target: fullscreenSlide; y: 0 } },
            State { name: "hidden"; PropertyChanges { target: fullscreenSlide; y: -(window.barHeight + window.notchRadius + window.borderInset) } }
        ]

        transitions: [
            Transition {
                to: "shown"
                NumberAnimation { target: fullscreenSlide; property: "y"; duration: 160; easing.type: Easing.OutExpo }
            },
            Transition {
                to: "hidden"
                NumberAnimation { target: fullscreenSlide; property: "y"; duration: 160; easing.type: Easing.OutQuad }
            }
        ]

        SequentialAnimation {
            id: entranceAnim
            running: false
            PauseAnimation { duration: 20 }
            ParallelAnimation {
                NumberAnimation { target: entranceSlide; property: "y"; to: 0; duration: 220; easing.type: Easing.OutCubic }
                OpacityAnimator { target: barContent; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
            }
        }

        Component.onCompleted: entranceAnim.start()

        // Samples this monitor's wallpaper once per change (invisible helper)
        WallpaperTone {
            id: wallpaperTone
            output: window.modelData?.name ?? ""
            screenWidth: window.modelData?.width ?? 1920
            screenHeight: window.modelData?.height ?? 1080
            barHeight: window.menuBarHeight
        }

        // ── macOS-style menu bar (behind the notch) ──────────────────────────
        Item {
            id: menuBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: window.borderInset
            anchors.leftMargin: window.borderInset
            anchors.rightMargin: window.borderInset
            height: window.menuBarHeight

            // Space each side may use without reaching the collapsed notch
            readonly property real sideLimit: width / 2 - window.collapsedWidth / 2
                                              - window.collapsedNotchRadius - 16

            Rectangle {
                anchors.fill: parent
                color: barTheme.background
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: barTheme.hairline
                opacity: window.transparentBar ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.menuBarTransition; easing.type: Easing.InOutCubic } }
            }

            Row {
                id: leftGroup
                anchors.left: parent.left
                anchors.leftMargin: window.menuContentPadding
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                BarButton {
                    id: launcherButton
                    anchors.verticalCenter: parent.verticalCenter
                    hoverColor: barTheme.hover
                    onClicked: window.appSearchToggleRequested()

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        color: barTheme.foreground
                        font.pixelSize: window.menuIconSize + 1
                        font.family: "Symbols Nerd Font"
                        text: "\uf303"  // nf-linux-archlinux
                    }
                }

                WorkspaceIndicator {
                    id: wsIndicator
                    anchors.verticalCenter: parent.verticalCenter
                    output: window.modelData?.name ?? ""
                    inactiveColor: barTheme.foreground
                    ringColor: barTheme.foreground
                    dotSize: 12
                    ringSize: 14
                    ringBorder: 3
                    dotSpacing: 8
                }

                Item { width: 6; height: 1 }

                Text {
                    id: activeAppName
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property var toplevel: ToplevelManager.activeToplevel
                    readonly property string appId: toplevel?.appId ?? ""
                    readonly property var entry: appId ? DesktopEntries.heuristicLookup(appId) : null
                    readonly property real maxWidth: menuBar.sideLimit - window.menuContentPadding
                        - launcherButton.width - wsIndicator.width - 6 - leftGroup.spacing * 3

                    text: entry?.name || appId || toplevel?.title || ""
                    width: Math.max(0, Math.min(implicitWidth, maxWidth))
                    visible: text.length > 0 && maxWidth > 24
                    elide: Text.ElideRight
                    color: barTheme.foreground
                    font.pixelSize: window.menuFontSize
                    font.family: Theme.fontFamily
                    font.styleName: Theme.styleName(Theme.weightMedium)
                    font.italic: false
                    font.weight: Theme.weightMedium
                }
            }

            Row {
                id: rightGroup
                anchors.right: parent.right
                anchors.rightMargin: window.menuContentPadding
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                SystemTrayRow {
                    anchors.verticalCenter: parent.verticalCenter
                    parentWindow: window
                    hoverColor: barTheme.hover
                    iconSize: window.menuIconSize + 2
                }

                BarButton {
                    id: statusButton
                    anchors.verticalCenter: parent.verticalCenter
                    hoverColor: barTheme.hover
                    spacing: 12
                    onClicked: window.expanded = !window.expanded

                    readonly property bool charging: UPower.displayDevice.state === UPowerDeviceState.Charging
                    readonly property color batteryTint: UPower.displayDevice.percentage <= 0.15 && !charging
                                                         ? barTheme.critical : barTheme.foreground

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        color: barTheme.foreground
                        opacity: window.wifiOn ? 1.0 : 0.35
                        font.pixelSize: window.menuIconSize - 1
                        font.family: Theme.fontAwesomeFont
                        font.weight: Font.Black
                        text: "\uf1eb"
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        color: barTheme.foreground
                        opacity: window.bluetoothOn ? 1.0 : 0.35
                        font.pixelSize: window.menuIconSize - 1
                        font.family: Theme.fontAwesomeFont
                        font.weight: Font.Black
                        text: "\uf293"
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: statusButton.charging
                            color: barTheme.foreground
                            font.pixelSize: window.menuIconSize - 2
                            font.family: Theme.fontAwesomeFont
                            font.weight: Font.Black
                            text: "\uf0e7"
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            color: statusButton.batteryTint
                            font.pixelSize: window.menuIconSize + 2
                            font.family: Theme.fontAwesomeFont
                            font.weight: Font.Black
                            text: {
                                var pct = UPower.displayDevice.percentage
                                if (pct >= 0.9) return "\uf240"
                                if (pct >= 0.75) return "\uf241"
                                if (pct >= 0.4) return "\uf242"
                                if (pct >= 0.15) return "\uf243"
                                return "\uf244"
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            color: statusButton.batteryTint
                            font.pixelSize: window.menuFontSize
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightMedium)
                            font.italic: false
                            font.weight: Theme.weightMedium
                            font.features: Theme.tabularFigures
                            text: Math.round(UPower.displayDevice.percentage * 100) + "%"
                        }
                    }
                }

                BarButton {
                    id: clockButton
                    anchors.verticalCenter: parent.verticalCenter
                    hoverColor: barTheme.hover
                    onClicked: window.expanded = !window.expanded

                    Row {
                        id: clockDisplay
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            id: clockDate
                            color: barTheme.foreground
                            font.pixelSize: window.menuFontSize
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightMedium)
                            font.italic: false
                            font.weight: Theme.weightMedium
                            font.features: Theme.tabularFigures
                            text: Qt.formatDateTime(clockTimer.now, "MMM d")
                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            id: clockSeparator
                            color: barTheme.foreground
                            opacity: 0.45
                            leftPadding: 5
                            rightPadding: 5
                            font.pixelSize: window.menuFontSize
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightRegular)
                            font.italic: false
                            font.weight: Theme.weightRegular
                            text: "|"
                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            id: clockHours
                            color: barTheme.foreground
                            font.pixelSize: window.menuFontSize
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightMedium)
                            font.italic: false
                            font.weight: Theme.weightMedium
                            font.features: Theme.tabularFigures
                            text: Qt.formatDateTime(clockTimer.now, "hAP").replace(/[AP]M$/i, "")
                            verticalAlignment: Text.AlignVCenter
                        }

                        Item {
                            id: customColon
                            implicitWidth: dotWidth
                            height: clockHours.height
                            anchors.verticalCenter: parent.verticalCenter

                            property real dotWidth: window.menuFontSize * 0.11
                            property real dotHeight: dotWidth
                            property real dotRadius: dotWidth / 2
                    
                            property real dotSpacing: 1.8

                            Rectangle {
                                id: topDot
                                width: customColon.dotWidth
                                height: customColon.dotHeight
                                radius: customColon.dotRadius
                                color: barTheme.foreground
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: -customColon.dotSpacing
                            }

                            Rectangle {
                                id: bottomDot
                                width: customColon.dotWidth
                                height: customColon.dotHeight
                                radius: customColon.dotRadius
                                color: barTheme.foreground
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: customColon.dotSpacing
                            }
                        }

                        Text {
                            id: clockMinutes
                            color: barTheme.foreground
                            font.pixelSize: window.menuFontSize
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightMedium)
                            font.italic: false
                            font.weight: Theme.weightMedium
                            font.features: Theme.tabularFigures
                            text: Qt.formatDateTime(clockTimer.now, "mm")
                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            id: clockMeridiem
                            anchors.bottom: parent.bottom
                            color: barTheme.foreground
                            font.pixelSize: window.menuFontSize
                            font.family: Theme.fontFamily
                            font.styleName: Theme.styleName(Theme.weightMedium)
                            font.italic: false
                            font.weight: Theme.weightMedium
                            font.capitalization: Font.AllUppercase
                            text: Qt.formatDateTime(clockTimer.now, "AP")
                        }
                    }
                }
            }
        }

        // The strip between the screen top and the notch while the border insets it:
        // part of the notch for clicks (the border above draws it black)
        Item {
            id: notchTopStrip
            x: barArea.x
            y: 0
            width: barArea.width
            height: window.borderInset
            visible: height > 0

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: window.notchClicked(0)
            }
        }

        Item {
            id: barArea
            anchors.top: parent.top
            anchors.topMargin: window.borderInset
            anchors.horizontalCenter: parent.horizontalCenter
            width: window.barWidth + window.notchRadius * 2
            height: window.barHeight

            state: window.expanded ? "expanded"
                 : window.appSearchOpen ? "search"
                 : window.peeking ? "peek" : "collapsed"
            focus: window.expanded || window.appSearchOpen

            Keys.onEscapePressed: event => {
                if (window.appSearchOpen) window.appSearchCloseRequested()
                else window.expanded = false
                event.accepted = true
            }

            states: [
                State {
                    name: "collapsed"
                    PropertyChanges { target: window; barWidth: window.collapsedWidth; barHeight: window.collapsedHeight; notchRadius: window.collapsedNotchRadius; bottomRadius: window.collapsedBottomRadius; expandedContentOpacity: 0.0; expandedContentScale: 0.92; peekContentOpacity: 0.0; peekContentScale: 0.88; peekChipScale: 0.5; peekTextShift: 16; searchContentOpacity: 0.0; searchContentScale: 0.9; peekReveal: 0.0 }
                },
                State {
                    name: "peek"
                    PropertyChanges { target: window; barWidth: window.activePeekWidth; barHeight: window.peekType === "recording" ? window.recordingPeekHeight : window.peekHeight; notchRadius: window.collapsedNotchRadius; bottomRadius: window.peekBottomRadius; expandedContentOpacity: 0.0; peekContentOpacity: 1.0; peekContentScale: 1.0; peekChipScale: 1.0; peekTextShift: 0; peekReveal: 1.0 }
                },
                State {
                    name: "search"
                    PropertyChanges { target: window; barWidth: window.searchWidth; barHeight: appSearch.barHeight; notchRadius: window.collapsedNotchRadius; bottomRadius: 24; expandedContentOpacity: 0.0; expandedContentScale: 0.92; peekContentOpacity: 0.0; peekContentScale: 0.88; peekChipScale: 0.5; peekTextShift: 16; searchContentOpacity: 1.0; searchContentScale: 1.0; peekReveal: 1.0 }
                },
                State {
                    name: "expanded"
                    PropertyChanges { target: window; barWidth: window.expandedWidth; barHeight: window.expandedHeight; notchRadius: window.expandedNotchRadius; bottomRadius: window.expandedBottomRadius; expandedContentOpacity: 1.0; expandedContentScale: 1.0; peekContentOpacity: 0.0; peekContentScale: 0.88; peekChipScale: 0.5; peekTextShift: 16; searchContentOpacity: 0.0; searchContentScale: 0.9; peekReveal: 1.0 }
                }
            ]

            transitions: [
                Transition {
                    from: "collapsed,peek,expanded"; to: "search"
                    ParallelAnimation {
                        NumberAnimation {
                            target: window
                            properties: "expandedContentOpacity,expandedContentScale"
                            duration: 180
                            easing.type: Easing.InOutCubic
                        }
                        NumberAnimation {
                            target: window
                            properties: "barWidth,barHeight,notchRadius,bottomRadius"
                            duration: 380
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.08
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 45 }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: window
                                    property: "searchContentOpacity"
                                    duration: 220
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: window
                                    property: "searchContentScale"
                                    duration: 360
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 1.1
                                }
                            }
                        }
                    }
                },
                Transition {
                    from: "search"; to: "collapsed,peek"
                    ParallelAnimation {
                        NumberAnimation {
                            target: window
                            properties: "barWidth,barHeight,notchRadius,bottomRadius"
                            duration: 230
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: window.niriCurve
                        }
                        NumberAnimation {
                            target: window
                            property: "searchContentOpacity"
                            duration: 170
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: window.niriCurve
                        }
                        NumberAnimation {
                            target: window
                            property: "searchContentScale"
                            duration: 210
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: window.niriCurve
                        }
                    }
                },
                Transition {
                    from: "collapsed,peek"; to: "expanded"
                    ParallelAnimation {
                        NumberAnimation { target: window; properties: "peekContentOpacity,peekContentScale,peekChipScale,peekTextShift,searchContentOpacity,searchContentScale"; duration: 90; easing.type: Easing.OutCubic }
                        NumberAnimation {
                            target: window
                            properties: "barWidth,barHeight,notchRadius,bottomRadius"
                            duration: window.expandDuration
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.35
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 60 }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: window
                                    property: "expandedContentOpacity"
                                    duration: window.expandDuration - 60
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: window
                                    property: "expandedContentScale"
                                    duration: 180
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                },
                Transition {
                    to: "peek"
                    ParallelAnimation {
                        NumberAnimation { target: window; property: "barWidth"; duration: window.peekOpenDuration + 60; easing.type: Easing.BezierSpline; easing.bezierCurve: window.springCurve }
                        NumberAnimation { target: window; property: "barHeight"; duration: window.peekOpenDuration + 60; easing.type: Easing.BezierSpline; easing.bezierCurve: window.springCurve }
                        NumberAnimation { target: window; property: "peekReveal"; duration: window.peekOpenDuration + 120; easing.type: Easing.BezierSpline; easing.bezierCurve: window.springCurve }
                        NumberAnimation { target: window; properties: "notchRadius,bottomRadius"; duration: window.peekOpenDuration; easing.type: Easing.OutCubic }

                        SequentialAnimation {
                            PauseAnimation { duration: 80 }
                            NumberAnimation { target: window; property: "peekContentOpacity"; duration: 300; easing.type: Easing.OutCubic }
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 80 }
                            NumberAnimation { target: window; property: "peekContentScale"; to: 1.02; duration: 210; easing.type: Easing.OutCubic }
                            NumberAnimation { target: window; property: "peekContentScale"; to: 1.0; duration: 150; easing.type: Easing.InOutCubic }
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 110 }
                            NumberAnimation { target: window; property: "peekChipScale"; duration: 280; easing.type: Easing.OutCubic }
                        }
                        SequentialAnimation {
                            PauseAnimation { duration: 130 }
                            NumberAnimation { target: window; property: "peekTextShift"; duration: 260; easing.type: Easing.OutCubic }
                        }
                    }
                },
                Transition {
                    from: "peek"; to: "collapsed"
                    ParallelAnimation {
                        NumberAnimation {
                            target: window
                            properties: "barWidth,barHeight,notchRadius,bottomRadius,peekReveal"
                            duration: window.peekCloseDuration
                            easing.type: Easing.InCubic
                        }
                        NumberAnimation {
                            target: window
                            properties: "peekContentOpacity,peekContentScale,peekChipScale,peekTextShift"
                            duration: window.peekCloseDuration
                            easing.type: Easing.InCubic
                        }
                    }
                },
                Transition {
                    from: "expanded"; to: "collapsed"
                    ParallelAnimation {
                        ParallelAnimation {
                            NumberAnimation {
                                target: window
                                property: "expandedContentOpacity"
                                to: 0.0
                                duration: 150
                                easing.type: Easing.InCubic
                            }
                            NumberAnimation {
                                target: window
                                property: "expandedContentScale"
                                to: 0.92
                                duration: 180
                                easing.type: Easing.InCubic
                            }
                        }
                        ParallelAnimation {
                            NumberAnimation {
                                target: window
                                properties: "barWidth,barHeight,notchRadius,bottomRadius"
                                duration: window.collapseDuration
                                easing.type: Easing.InOutCubic
                            }
                        }
                    }
                }
            ]

            Canvas {
                id: barCanvas
                x: (barArea.width - width) / 2
                y: 0
                width: window.notchCanvasWidth
                height: window.height
                antialiasing: true
                smooth: true

                layer.enabled: true
                layer.smooth: true

                property real w: window.barWidth
                property real h: window.barHeight
                property real nr: window.notchRadius
                property real r: window.bottomRadius
                property real ba: window.peekBorderAlpha * window.peekContentOpacity

                onBaChanged: requestPaint()
                onWChanged: requestPaint()
                onHChanged: requestPaint()
                onNrChanged: requestPaint()
                onRChanged: requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()

                    var ox = (width - w) / 2
                    var topRadius = Math.min(nr, h / 2)
                    var bottomRadius = Math.min(r, Math.max(0, h - topRadius))

                    ctx.beginPath()
                    ctx.moveTo(ox - topRadius, 0)
                    ctx.lineTo(ox + w + topRadius, 0)
                    ctx.arcTo(ox + w, 0, ox + w, topRadius, topRadius)
                    ctx.lineTo(ox + w, h - bottomRadius)
                    ctx.arcTo(ox + w, h, ox + w - bottomRadius, h, bottomRadius)
                    ctx.lineTo(ox + bottomRadius, h)
                    ctx.arcTo(ox, h, ox, h - bottomRadius, bottomRadius)
                    ctx.lineTo(ox, topRadius)
                    ctx.arcTo(ox, 0, ox - topRadius, 0, topRadius)
                    ctx.closePath()

                    ctx.fillStyle = "#000000"
                    ctx.fill()

                    if (ba > 0.002) {
                        ctx.save()
                        ctx.clip()
                        ctx.beginPath()
                        ctx.moveTo(ox + w, topRadius)
                        ctx.lineTo(ox + w, h - bottomRadius)
                        ctx.arcTo(ox + w, h, ox + w - bottomRadius, h, bottomRadius)
                        ctx.lineTo(ox + bottomRadius, h)
                        ctx.arcTo(ox, h, ox, h - bottomRadius, bottomRadius)
                        ctx.lineTo(ox, topRadius)
                        ctx.lineWidth = 2
                        ctx.strokeStyle = Qt.rgba(1, 1, 1, ba)
                        ctx.stroke()
                        ctx.restore()
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => window.notchClicked(mouse.y)
            }

            // Shared bell: rings in the idle notch, then slides right → left with the
            // reveal and settles as a badge on the app icon (and slides back on close).
            // One continuous element; the black disc is invisible on the notch and
            // makes it read as a badge over the icon.
            Item {
                id: peekBell
                property real ringIn: 0          // appearance during the ring
                property real ringScale: 1       // pulse during the ring
                readonly property real t: window.peekReveal
                // Idle spot: right side of the collapsed notch body (fixed to the centre)
                readonly property real idleX: barArea.width / 2 + window.collapsedWidth / 2 - 16 - width / 2
                readonly property real idleY: window.collapsedHeight / 2
                // Final spot: top-right corner of the app icon
                readonly property real finalX: peekContent.x + peekChip.x + peekChip.width - 4
                readonly property real finalY: peekContent.y + peekChip.y + 4
                readonly property string st: barArea.state
                readonly property bool owned: window.peekType !== "recording"

                width: 20
                height: 20
                x: idleX + (finalX - idleX) * t - width / 2
                // Rides along the top first, then drops onto the icon as the notch deepens
                y: idleY + (finalY - idleY) * Math.pow(Math.max(0, Math.min(1, t)), 1.6) - height / 2
                z: 6
                transformOrigin: Item.Top          // swings from its hinge
                scale: ringScale * (1 - 0.1 * Math.max(0, Math.min(1, t)))
                opacity: window.peekRinging ? ringIn
                       : st === "peek" ? (owned ? 1 : 0)
                       : st === "collapsed" ? (owned ? Math.min(1, t * 4) : 0)
                       : window.peekContentOpacity
                visible: opacity > 0.01

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "#000000"
                }

                Text {
                    anchors.centerIn: parent
                    text: "\uf0f3"
                    color: "#ff453a"
                    font.family: Theme.fontAwesomeFont
                    font.weight: Font.Black
                    font.italic: false
                    font.pixelSize: 12
                }
            }

            // Subtle expansion from the bell's exact position as the ring ends
            Rectangle {
                id: bellRipple
                x: peekBell.x + peekBell.width / 2 - width / 2
                y: peekBell.y + peekBell.height / 2 - height / 2
                z: 5
                width: 14
                height: 14
                radius: 7
                color: "transparent"
                border.width: 1.5
                border.color: "#ff453a"
                opacity: 0
                visible: opacity > 0.01
            }

            ParallelAnimation {
                id: rippleAnim
                NumberAnimation { target: bellRipple; property: "scale"; from: 0.6; to: 2.0; duration: 460; easing.type: Easing.OutCubic }
                NumberAnimation { target: bellRipple; property: "opacity"; from: 0.45; to: 0; duration: 460; easing.type: Easing.OutCubic }
            }

            SequentialAnimation {
                id: bellRing
                PropertyAction { target: peekBell; property: "rotation"; value: 0 }
                ParallelAnimation {
                    NumberAnimation { target: peekBell; property: "ringIn"; from: 0; to: 1; duration: 90; easing.type: Easing.OutCubic }
                    NumberAnimation { target: peekBell; property: "ringScale"; from: 0.6; to: 1.12; duration: 110; easing.type: Easing.OutCubic }
                    SequentialAnimation {
                        // 700 ms in total: 50 + 595 of decaying swings + 55 to settle
                        PauseAnimation { duration: 50 }
                        NumberAnimation { target: peekBell; property: "rotation"; to: -16; duration: 55; easing.type: Easing.OutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: 14; duration: 65; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: -12; duration: 65; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: 10; duration: 65; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: -8; duration: 65; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: 6; duration: 60; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: -4; duration: 60; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: 3; duration: 55; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: -2; duration: 55; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: 1; duration: 50; easing.type: Easing.InOutSine }
                        NumberAnimation { target: peekBell; property: "rotation"; to: 0; duration: 55; easing.type: Easing.OutSine }
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 110 }
                        NumberAnimation { target: peekBell; property: "ringScale"; to: 1.05; duration: 200; easing.type: Easing.InOutSine }
                        PauseAnimation { duration: 190 }
                        NumberAnimation { target: peekBell; property: "ringScale"; to: 1.0; duration: 200; easing.type: Easing.InOutSine }
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 230 }
                        ScriptAction { script: rippleAnim.restart() }
                    }
                }
                ScriptAction { script: window.finishBell() }
            }

            // Dismissed while ringing: the bell settles and fades in place
            SequentialAnimation {
                id: bellCancel
                ParallelAnimation {
                    NumberAnimation { target: peekBell; property: "ringIn"; to: 0; duration: 160; easing.type: Easing.OutCubic }
                    NumberAnimation { target: peekBell; property: "rotation"; to: 0; duration: 120; easing.type: Easing.OutSine }
                }
                ScriptAction {
                    script: {
                        // A notification that arrived during the fade rings in normally
                        if (window.peekQueue.length > 0) {
                            window.ringingItem = window.peekQueue.shift()
                            bellRing.restart()
                        } else {
                            window.peekRinging = false
                        }
                    }
                }
            }

            // Small ring when a queued notification swaps into an open preview
            SequentialAnimation {
                id: bellWiggle
                NumberAnimation { target: peekBell; property: "rotation"; to: -12; duration: 60; easing.type: Easing.OutSine }
                NumberAnimation { target: peekBell; property: "rotation"; to: 9; duration: 70; easing.type: Easing.InOutSine }
                NumberAnimation { target: peekBell; property: "rotation"; to: 0; duration: 80; easing.type: Easing.OutSine }
            }

            Item {
                id: recordingIndicator
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                width: 62
                height: window.collapsedHeight
                visible: window.obsRecordingActive && !window.peeking
                    && !window.expanded && !window.appSearchOpen && !window.searchClosing
                z: 5

                Row {
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: width / 2
                        color: "#ff453a"
                        SequentialAnimation on opacity {
                            running: recordingIndicator.visible
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "REC"
                        color: "#ff453a"
                        font.family: Theme.fontFamily
                        font.styleName: Theme.styleName(Theme.weightBold)
                        font.italic: false
                        font.pixelSize: 10
                        font.weight: Theme.weightBold
                        font.letterSpacing: 1
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: window.showObsRecordingPeek(true)
                }
            }

            // Live CAVA bars on the right side of the idle notch (same spot the bell rings in,
            // so they step aside while it does). Input-transparent: clicks reach the notch.
            AudioVisualizer {
                x: barArea.width / 2 + window.collapsedWidth / 2 - 16 - width
                y: (window.collapsedHeight - height) / 2
                width: implicitWidth
                height: implicitHeight
                z: 4
                curve: window.niriCurve
                allowed: barArea.state === "collapsed" && !window.peekRinging
                         && !window.searchClosing && window.expandedContentOpacity < 0.01
            }

            HoverHandler {
                id: barHover
                onHoveredChanged: {
                    if (!window.peeking) return
                    if (hovered || window.peekType === "recording") peekTimer.stop()
                    else peekTimer.restart()
                }
            }

            Timer {
                id: clockTimer
                property var now: new Date()
                interval: 1000
                running: true
                repeat: true
                triggeredOnStart: true
                onTriggered: now = new Date()
            }

            Item {
                id: collapsedContent
                anchors.fill: parent
                opacity: 1.0 - window.expandedContentOpacity
                visible: opacity > 0.01
                layer.enabled: true
            }

            // ── Three-page pager inside the expanded notch ─────────────────────
            Item {
                id: controlPager
                anchors.top: parent.top
                anchors.topMargin: window.expandedHeaderHeight
                anchors.horizontalCenter: parent.horizontalCenter
                width: window.expandedWidth - 2 * window.expandedPanelSidePadding
                height: controlCenter.implicitHeight
                clip: true
                visible: window.expandedContentOpacity > 0.01

                property int currentPage: 0
                readonly property int pageCount: 3
                // Gap between neighbouring pages, so they never look attached mid-swipe
                readonly property real pageSpacing: 16
                readonly property real pageStride: width + pageSpacing
                property real dragOffset: 0
                property real wheelAccum: 0

                function goTo(page) {
                    currentPage = Math.max(0, Math.min(pageCount - 1, page))
                }

                // Page change without the slide animation
                property bool jumping: false
                function jumpTo(page) {
                    jumping = true
                    goTo(page)
                    jumping = false
                }

                // Back to page 1 once the notch has fully closed (invisible, so no visible jump)
                onVisibleChanged: if (!visible) {
                    currentPage = 0; dragOffset = 0; wheelAccum = 0; wheelLocked = false
                    controlCenterPage2.resetMonth()
                    controlCenterPage3.reset()
                }

                // Set after a page change; cleared when the wheel/touchpad gesture ends
                property bool wheelLocked: false

                // Mouse wheel (down → page 2, up → page 1) and touchpad two-finger swipes
                // (left → page 2, right → page 1): one gesture = at most one page.
                // Sliders accept their own wheel events, so scrolling over volume or
                // brightness never reaches this handler.
                WheelHandler {
                    target: null
                    enabled: window.expanded
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => controlPager.handleWheel(event)
                }

                // Shared by the pages and the page-indicator area.
                // Down/right → next page, up/left → previous (negative delta = next).
                function handleWheel(event) {
                    var dx = event.pixelDelta.x !== 0 ? event.pixelDelta.x : event.angleDelta.x / 2
                    var dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2
                    var delta = Math.abs(dx) > Math.abs(dy) ? dx : dy
                    if (delta === 0) return

                    wheelReset.restart()
                    if (wheelLocked || pageCooldown.running) return

                    wheelAccum += delta
                    if (Math.abs(wheelAccum) >= 50) {   // one mouse notch = 60
                        var target = currentPage + (wheelAccum < 0 ? 1 : -1)
                        wheelAccum = 0
                        wheelLocked = true
                        if (target >= 0 && target < pageCount) {
                            goTo(target)
                            pageCooldown.restart()
                        }
                    }
                }

                // Ends the current gesture once wheel events stop arriving (absorbs touchpad inertia)
                Timer {
                    id: wheelReset
                    interval: 220
                    onTriggered: {
                        controlPager.wheelAccum = 0
                        controlPager.wheelLocked = false
                    }
                }

                // Minimum time between page changes, even for separate rapid flicks
                Timer {
                    id: pageCooldown
                    interval: 400
                }

                // Mouse / touch drag that follows the pointer, with edge resistance
                DragHandler {
                    id: pageDrag
                    target: null
                    yAxis.enabled: false
                    onTranslationChanged: {
                        var dx = translation.x
                        var atEdge = (controlPager.currentPage === 0 && dx > 0)
                                  || (controlPager.currentPage === controlPager.pageCount - 1 && dx < 0)
                        controlPager.dragOffset = atEdge ? dx * 0.3 : dx
                    }
                    onActiveChanged: {
                        if (active) return
                        var threshold = controlPager.width * 0.18
                        if (controlPager.dragOffset < -threshold) controlPager.goTo(controlPager.currentPage + 1)
                        else if (controlPager.dragOffset > threshold) controlPager.goTo(controlPager.currentPage - 1)
                        controlPager.dragOffset = 0
                    }
                }

                Item {
                    id: pageStrip
                    width: controlPager.pageStride * controlPager.pageCount - controlPager.pageSpacing
                    height: controlPager.height
                    x: -controlPager.currentPage * controlPager.pageStride + controlPager.dragOffset

                    Behavior on x {
                        enabled: !pageDrag.active && controlPager.visible && !controlPager.jumping
                        NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: window.niriCurve }
                    }

                    ControlCenterPanel {
                        id: controlCenter
                        x: 0
                        y: 0
                        width: controlPager.width
                        gap: window.expandedGap * 0.8

                        wifiOn: window.wifiOn
                        bluetoothOn: window.bluetoothOn
                        remoteOn: window.remoteOn
                        remoteBusy: window.remoteBusy
                        remoteUrl: window.remoteUrl
                        dndActive: window.doNotDisturb
                        darkMode: window.darkMode
                        recording: window.obsRecordingActive
                        recordingBusy: window.obsStartPending || window.obsStopPending
                        recordingError: window.obsRecordingError
                        brightness: window.brightness
                        volume: window.audioSink?.audio?.volume ?? 0

                        mediaAvailable: window.mediaPlayer !== null
                        mediaPlaying: window.mediaPlayer?.isPlaying ?? false
                        mediaTitle: window.mediaPlayer?.trackTitle ?? ""
                        mediaArtist: window.mediaPlayer?.trackArtist ?? ""
                        mediaArt: window.mediaPlayer?.trackArtUrl ?? ""

                        onWifiClicked: {
                            window.wifiOn = !window.wifiOn
                            Quickshell.execDetached(["nmcli", "radio", "wifi", window.wifiOn ? "on" : "off"])
                        }
                        onBluetoothClicked: {
                            window.bluetoothOn = !window.bluetoothOn
                            Quickshell.execDetached(["bluetoothctl", "power", window.bluetoothOn ? "on" : "off"])
                        }
                        onRemoteClicked: window.toggleRemote()
                        onDndClicked: BarSettings.setDoNotDisturb(!BarSettings.doNotDisturb)
                        onDarkModeClicked: {
                            window.darkMode = !window.darkMode
                            Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme",
                                                     window.darkMode ? "prefer-dark" : "prefer-light"])
                        }
                        onBrightnessMoved: value => {
                            window.brightness = value
                            if (!brightnessTimer.running) brightnessTimer.start()
                        }
                        onVolumeMoved: value => {
                            if (window.audioSink && window.audioSink.audio)
                                window.audioSink.audio.volume = value
                        }
                        onMediaPrevious: { if (window.mediaPlayer) window.mediaPlayer.previous() }
                        onMediaToggle: { if (window.mediaPlayer) window.mediaPlayer.togglePlaying() }
                        onMediaNext: { if (window.mediaPlayer) window.mediaPlayer.next() }
                        onActionRequested: name => window.runAction(name)
                        onRecordClicked: window.toggleObsRecording()

                        opacity: window.expandedContentOpacity
                        scale: window.expandedContentScale
                        transformOrigin: Item.Top
                        visible: opacity > 0.01
                        layer.enabled: true
                    }

                    ControlCenterSecondPage {
                        id: controlCenterPage2
                        x: controlPager.pageStride
                        y: 0
                        width: controlPager.width
                        gap: controlCenter.gap
                        active: window.expanded && controlPager.currentPage === 1
                        now: clockTimer.now
                        transparentMenuBar: BarSettings.transparentMenuBar
                        onTransparentMenuBarToggled: BarSettings.setTransparentMenuBar(!BarSettings.transparentMenuBar)
                        screenBorder: BarSettings.screenBorder
                        onScreenBorderToggled: BarSettings.setScreenBorder(!BarSettings.screenBorder)

                        opacity: window.expandedContentOpacity
                        scale: window.expandedContentScale
                        transformOrigin: Item.Top
                        layer.enabled: true
                    }

                    ControlCenterNotificationsPage {
                        id: controlCenterPage3
                        x: controlPager.pageStride * 2
                        y: 0
                        width: controlPager.width
                        gap: controlCenter.gap
                        notifications: notificationModel
                        now: clockTimer.now
                        onNotificationDismissed: index => window.dismissNotification(index)
                        onClearAllRequested: window.clearNotifications()

                        opacity: window.expandedContentOpacity
                        scale: window.expandedContentScale
                        transformOrigin: Item.Top
                        layer.enabled: true
                    }
                }
            }

            // Page indicators (bottom centre, independent of Niri workspaces).
            // The invisible area around the dots takes wheel/touchpad scrolling and
            // swallows near-miss clicks so they don't collapse the notch.
            Item {
                id: pageDotsArea
                anchors.horizontalCenter: parent.horizontalCenter
                y: window.expandedHeaderHeight + controlCenter.implicitHeight
                width: Math.max(140, pageDots.width + 80)
                height: window.expandedFooterHeight
                visible: window.expandedContentOpacity > 0.01
                enabled: window.expanded
                z: 2

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                }

                WheelHandler {
                    target: null
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => controlPager.handleWheel(event)
                }

                // 9px between dots; nudged up 1px so they sit optically centred
                // between the cards and the notch's curved bottom edge
                Row {
                    id: pageDots
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    spacing: 2
                    opacity: window.expandedContentOpacity

                    Repeater {
                        model: controlPager.pageCount
                        delegate: Item {
                            required property int index
                            readonly property bool current: index === controlPager.currentPage
                            width: 16
                            height: 22

                            Rectangle {
                                anchors.centerIn: parent
                                width: 7
                                height: 7
                                radius: width / 2
                                color: parent.current ? "#ffffff" : "#5c5c63"
                                scale: parent.current ? 1.0 : 0.86
                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: controlPager.goTo(index)
                            }
                        }
                    }
                }
            }

            AppSearch {
                id: appSearch
                z: 10
                expanded: window.appSearchOpen || window.searchClosing
                fontAwesomeFont: Theme.fontAwesomeFont
                opacity: window.searchContentOpacity
                scale: window.searchContentScale
                transformOrigin: Item.Top
                visible: window.appSearchOpen || opacity > 0.01
                enabled: window.appSearchOpen
                onRequestClose: window.appSearchCloseRequested()
                onRequestToggle: window.appSearchToggleRequested()
                onLaunchRequested: window.searchLaunching = true
            }

            Item {
                id: peekContent
                width: window.activePeekWidth - 40
                height: window.peekType === "recording" ? window.recordingPeekHeight : window.peekHeight
                x: (barArea.width - width) / 2
                y: 0
                // Recording peeks keep their own fade/scale. Notifications are revealed
                // by the clip below (opacity only softens the first frames), unscaled so
                // the clip matches exactly what is drawn.
                opacity: window.peekType === "recording" ? window.peekContentOpacity
                       : (barArea.state === "peek" || barArea.state === "collapsed")
                         ? Math.min(1, window.peekReveal * 4) : window.peekContentOpacity
                scale: window.peekType === "recording" ? window.peekContentScale : 1
                transformOrigin: Item.Center
                // Fully faded = not there: an invisible preview must never take clicks
                visible: opacity > 0.01

                // Content appears only where the bell has passed (right of it), never
                // outside the notch's current shape; over the last quarter the clip
                // opens fully to uncover the app icon the bell lands on
                readonly property bool notif: window.peekType !== "recording"
                readonly property real reveal: Math.max(0, Math.min(1, window.peekReveal))
                readonly property real openEnd: Math.max(0, Math.min(1, (reveal - 0.75) / 0.25))
                readonly property real bellLocalX: peekBell.x + peekBell.width / 2 - x
                readonly property real bodyRight: window.notchRadius + window.barWidth - 12 - x
                readonly property real bodyBottom: window.barHeight - y

                Item {
                    id: peekUnfoldClip
                    clip: peekContent.notif && peekContent.reveal < 1
                    x: peekContent.notif ? Math.max(0, (peekContent.bellLocalX - 4) * (1 - peekContent.openEnd)) : 0
                    y: 0
                    width: peekContent.notif
                           ? Math.max(0, Math.min(peekContent.width, peekContent.reveal < 1 ? peekContent.bodyRight : peekContent.width) - x)
                           : peekContent.width
                    height: peekContent.notif && peekContent.reveal < 1
                            ? Math.max(0, Math.min(peekContent.height, peekContent.bodyBottom))
                            : peekContent.height

                    Item {
                        id: peekUnfoldContent
                        x: -peekUnfoldClip.x
                        y: -peekUnfoldClip.y
                        width: peekContent.width
                        height: peekContent.height

                        Item {
                            id: recordingContent
                            width: parent.width
                            height: parent.height
                            visible: window.peekType === "recording"

                            MouseArea {
                                anchors.fill: parent
                                z: 0
                                cursorShape: Qt.PointingHandCursor
                                onClicked: window.closePeekPopup()
                            }

                            RowLayout {
                                id: recordingLayout
                                anchors.fill: parent
                                anchors.margins: 14
                                z: 1
                                spacing: 10

                                RowLayout {
                                    id: waveform
                                    Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
                                    Layout.fillHeight: true
                                    spacing: 5

                                    Repeater {
                                        model: 12
                                        delegate: Rectangle {
                                            required property int index
                                            Layout.alignment: Qt.AlignVCenter
                                            Layout.preferredWidth: 3
                                            Layout.preferredHeight: 4 + envelope * (5 + Math.sqrt(window.obsAudioLevel) * 17)
                                            property real envelope: 0.18
                                                + 0.82 * Math.abs(Math.sin(index * 0.42 + recordingWaveState.phase * 0.35))
                                            radius: 2
                                            color: "#e35b5b"
                                            opacity: 0.62 + window.obsAudioLevel * 0.38
                                        }
                                    }

                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredWidth: 5
                                        Layout.preferredHeight: 5
                                        radius: width / 2
                                        color: window.obsRecordingPaused ? "#d69a55" : "#ff5148"

                                        SequentialAnimation on opacity {
                                            running: !window.obsRecordingPaused && window.obsRecordingActive
                                            loops: Animation.Infinite
                                            NumberAnimation { to: 0.35; duration: 700; easing.type: Easing.InOutSine }
                                            NumberAnimation { to: 0.9; duration: 700; easing.type: Easing.InOutSine }
                                        }
                                    }
                                }

                                Item {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.fillWidth: true
                                }

                                Text {
                                    id: recordingTime
                                    Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
                                    text: window.recordingTimeText()
                                    color: "#ffffff"
                                    font.family: Theme.fontFamily
                                    font.styleName: Theme.styleName(Theme.weightBold)
                                    font.italic: false
                                    font.weight: Theme.weightBold
                                    font.pixelSize: 16
                                    font.features: { "tnum": 1 }
                                    verticalAlignment: Text.AlignVCenter
                                }

                                Item {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.fillWidth: true
                                }

                                RowLayout {
                                    id: recordingActions
                                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                                    spacing: 4

                                    Item {
                                        id: recordingPauseButton
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        opacity: window.obsPausePending || window.obsStopPending ? 0.45
                                            : pauseRecordingMouse.pressed ? 0.5
                                            : pauseRecordingMouse.containsMouse ? 0.78 : 1

                                        Accessible.name: window.obsRecordingPaused ? "Resume recording" : "Pause recording"
                                        ToolTip.visible: pauseRecordingMouse.containsMouse
                                        ToolTip.text: window.obsRecordingPaused ? "Resume recording" : "Pause recording"
                                        ToolTip.delay: 500
                                        ToolTip.toolTip.font.family: Theme.fontFamily
                                        ToolTip.toolTip.font.styleName: Theme.styleName(Theme.weightRegular)
                                        ToolTip.toolTip.font.italic: false

                                        Behavior on opacity {
                                            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                        }

                                        Item {
                                            width: 14
                                            height: 14
                                            anchors.centerIn: parent

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 2

                                                Rectangle {
                                                    width: 3
                                                    height: 12
                                                    radius: 1.5
                                                    color: "#ff7770"
                                                }

                                                Rectangle {
                                                    width: 3
                                                    height: 12
                                                    radius: 1.5
                                                    color: "#ff7770"
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: pauseRecordingMouse
                                            anchors.fill: parent
                                            enabled: !window.obsPausePending && !window.obsStopPending
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: window.requestObsRecordingPause()
                                        }
                                    }

                                    Item {
                                        id: recordingStopButton
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        opacity: window.obsStopPending || window.obsPausePending ? 0.45
                                            : stopRecordingMouse.pressed ? 0.5
                                            : stopRecordingMouse.containsMouse ? 0.78 : 1

                                        Accessible.name: "Stop recording"
                                        ToolTip.visible: stopRecordingMouse.containsMouse
                                        ToolTip.text: "Stop recording"
                                        ToolTip.delay: 500
                                        ToolTip.toolTip.font.family: Theme.fontFamily
                                        ToolTip.toolTip.font.styleName: Theme.styleName(Theme.weightRegular)
                                        ToolTip.toolTip.font.italic: false

                                        Behavior on opacity {
                                            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                        }

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 11
                                            height: 11
                                            radius: 2.5
                                            color: "#ff453a"
                                        }

                                        MouseArea {
                                            id: stopRecordingMouse
                                            anchors.fill: parent
                                            enabled: !window.obsStopPending && !window.obsPausePending
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: window.requestObsRecordingStop()
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: peekChip
                            scale: window.peekChipScale
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 46
                            height: 46
                            radius: window.peekIconRadius
                            color: peekIconImage.status === Image.Ready ? "transparent" : "#26262b"
                            visible: window.peekType !== "recording"

                            Image {
                                id: peekIconImage
                                anchors.fill: parent
                                source: window.peekIcon
                                sourceSize: Qt.size(46, 46)
                                fillMode: Image.PreserveAspectFit
                                horizontalAlignment: Image.AlignHCenter
                                verticalAlignment: Image.AlignVCenter
                                asynchronous: true
                                smooth: false
                                mipmap: false
                                visible: status === Image.Ready

                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: peekIconMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }
                            }

                            Item {
                                id: peekIconMask
                                anchors.fill: parent
                                visible: false
                                layer.enabled: true

                                Rectangle {
                                    anchors.fill: parent
                                    radius: window.peekIconRadius
                                    color: "#000000"
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                // Letter only when there is no icon or it failed: no flash while an icon loads
                                visible: peekIconImage.status === Image.Null || peekIconImage.status === Image.Error
                                text: (window.peekApp || window.peekTitle || "?").charAt(0).toUpperCase()
                                font.family: Theme.fontFamily
                                font.styleName: Theme.styleName(Theme.weightBold)
                                font.italic: false
                                font.weight: Theme.weightBold
                                font.pixelSize: 21
                                color: "#a4a4ad"
                            }

                            Rectangle {
                                visible: window.peekType === "recording"
                                anchors.right: parent.right
                                anchors.top: parent.top
                                width: 13
                                height: 13
                                radius: 7
                                color: "#ff453a"
                                border.width: 2
                                border.color: "#000000"
                            }
                        }

                        Column {
                            id: peekTextColumn
                            anchors.left: peekChip.right
                            anchors.leftMargin: 16 + window.peekTextShift
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            visible: window.peekType !== "recording"

                            Item {
                                id: peekTitleRow
                                width: parent.width
                                height: peekTitleText.implicitHeight

                                Text {
                                    id: peekTitleText
                                    anchors.left: parent.left
                                    anchors.right: peekAppText.left
                                    anchors.rightMargin: 8
                                    text: window.peekTitle
                                    color: "#ffffff"
                                    font.family: Theme.fontFamily
                                    font.styleName: Theme.styleName(Theme.weightBold)
                                    font.italic: false
                                    font.weight: Theme.weightBold
                                    font.pixelSize: 17
                                    elide: Text.ElideRight
                                }

                                Text {
                                    id: peekTimeLabel
                                    anchors.right: parent.right
                                            anchors.baseline: peekAppText.baseline
                                    text: window.peekTimeText()
                                    color: "#707079"
                                    font.family: Theme.fontFamily
                                    font.styleName: Theme.styleName(Theme.weightBold)
                                    font.italic: false
                                    font.weight: Theme.weightBold
                                    font.pixelSize: 13
                                    font.features: Theme.tabularFigures
                                }

                                Text {
                                    id: peekAppText
                                    anchors.right: peekTimeLabel.left
                                    anchors.rightMargin: text ? 6 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, parent.width * 0.32)
                                    horizontalAlignment: Text.AlignRight
                                    text: window.peekApp ? window.peekApp + "  ·" : ""
                                    color: "#707079"
                                    font.family: Theme.fontFamily
                                    font.styleName: Theme.styleName(Theme.weightBold)
                                    font.italic: false
                                    font.weight: Theme.weightBold
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: window.peekMessage
                                color: "#a4a4ad"
                                font.family: Theme.fontFamily
                                font.styleName: Theme.styleName(Theme.weightBold)
                                font.italic: false
                                font.weight: Theme.weightBold
                                font.pixelSize: 14
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: 1
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    enabled: window.peeking && window.peekType !== "recording"
                    // Click dismisses the preview: reverses the reveal back to the idle notch.
                    // The notification stays in Page 3's history; nothing is opened or launched.
                    onClicked: window.closePeekPopup()
                }
            }

        }
    }
}
