import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Second page of the expanded notch: a full-width calendar on top, then CPU/RAM
// and the Transparent toggle side by side. Uses the same 4×4 grid maths and card
// palette as ControlCenterPanel, so both pages always have identical dimensions.
Item {
    id: root

    property real gap: 4
    property int tileSize: 26

    // Only poll system stats while this page is actually on screen
    property bool active: false
    property var now: new Date()

    property bool transparentMenuBar: false

    // Independent toggles: menu bar transparency and the outer screen border
    property bool screenBorder: false
    signal transparentMenuBarToggled()
    signal screenBorderToggled()

    readonly property real cell: ((width > 0 ? width : tileSize * 4 + gap * 3) - 3 * gap) / 4
    readonly property real step: cell + gap
    readonly property real wide: cell * 2 + gap
    readonly property real corner: Math.round(cell * 0.30)
    readonly property real pad: Math.max(3, Math.round(cell * 0.16))
    // Internal spacing tokens for this page's cards
    readonly property real calendarPad: 22   // calendar card, all sides
    readonly property real cardPad: 16       // CPU/RAM and Transparent cards
    readonly property real headingGap: 14    // month heading → weekday letters
    readonly property real weekdayGap: 6     // weekday letters → first week

    // Type scale shared by every card on this page
    readonly property int captionSize: Math.round(cell * 0.13)   // labels, weekday letters
    readonly property int labelSize: Math.round(cell * 0.15)     // card titles
    readonly property int dateSize: Math.round(cell * 0.17)      // calendar dates
    readonly property int headlineSize: Math.round(cell * 0.21)  // month, percentages

    implicitWidth: tileSize * 4 + gap * 3
    implicitHeight: cell * 4 + gap * 3

    QtObject {
        id: pal
        readonly property color card: "#1c1c1e"
        readonly property color fill: "#e6e6ea"
        readonly property color ink: "#17171a"
        readonly property color muted: "#8b8b94"
        readonly property color faint: "#8e8e93"       // 5.2:1 — tertiary (weekend letters, GB)
        readonly property color secondary: "#98989f"   // 5.9:1 — labels, year, weekday letters
        readonly property color weekend: "#a1a1a8"     // 6.6:1 — weekend dates
        readonly property color control: "#c7c7cc"     // 10:1  — navigation arrows at rest
        readonly property color track: "#2e2e33"
        readonly property color primary: "#ffffff"
        readonly property color accent: "#0a84ff"
        // Tile states and state-aware text tints (each ≥ 4.5:1 on its background)
        readonly property color hover: "#2c2c2e"
        readonly property color pressed: "#38383a"
        readonly property color accentHover: "#409cff"
        readonly property color accentPressed: "#5eb0ff"
        readonly property color mutedHover: "#98989f"
        readonly property color mutedPressed: "#aeaeb2"
    }

    component UsageMeter: Item {
        id: usage
        property string glyph
        property string label
        property string detail: ""
        property real value: 0

        Text {
            id: usageGlyph
            anchors.left: parent.left
            anchors.verticalCenter: usageLabel.verticalCenter
            width: root.captionSize + 2          // fixed slot so both labels start at the same x
            text: usage.glyph
            font.family: Theme.fontAwesomeFont
            font.weight: Font.Black
            font.pixelSize: root.captionSize - 2
            color: pal.faint
        }

        Text {
            id: usageLabel
            anchors.left: usageGlyph.right
            anchors.top: parent.top
            text: usage.label
            font.family: Theme.fontFamily
            font.styleName: Theme.styleName(Theme.weightMedium)
            font.italic: false
            font.weight: Theme.weightMedium
            font.pixelSize: root.captionSize
            color: pal.secondary
        }

        Text {
            anchors.right: parent.right
            anchors.baseline: usageLabel.baseline
            text: usage.detail
            font.family: Theme.fontFamily
            font.styleName: Theme.styleName(Theme.weightMedium)
            font.italic: false
            font.weight: Theme.weightMedium
            font.pixelSize: root.captionSize - 1
            font.features: Theme.tabularFigures
            color: pal.faint
        }

        Text {
            anchors.left: parent.left
            anchors.bottom: usageTrack.top
            anchors.bottomMargin: 8
            text: Math.round(usage.value * 100) + "%"
            font.family: Theme.fontFamily
            font.styleName: Theme.styleName(Theme.weightBold)
            font.italic: false
            font.weight: Theme.weightBold
            font.pixelSize: root.headlineSize
            font.features: Theme.tabularFigures
            color: pal.primary
        }

        Rectangle {
            id: usageTrack
            anchors.bottom: parent.bottom
            width: parent.width
            height: 4
            radius: height / 2
            color: pal.track

            Rectangle {
                width: Math.max(height, parent.width * Math.max(0, Math.min(1, usage.value)))
                height: parent.height
                radius: height / 2
                color: pal.fill
                Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
            }
        }
    }

    component RoundButton: Rectangle {
        id: roundButton
        property string glyph
        signal clicked()

        width: Math.round(root.cell * 0.32)
        height: width
        radius: width / 2
        color: buttonArea.pressed ? pal.pressed : buttonArea.containsMouse ? pal.hover : "transparent"
        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Text {
            anchors.centerIn: parent
            text: roundButton.glyph
            font.family: Theme.fontAwesomeFont
            font.weight: Font.Black
            font.pixelSize: root.captionSize
            color: buttonArea.containsMouse ? pal.primary : pal.control
            Behavior on color { ColorAnimation { duration: 150 } }
        }

        // Hit area extends 6px beyond the circle (buttons are spaced so they never overlap)
        MouseArea {
            id: buttonArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: roundButton.clicked()
        }
    }

    // ── System stats (only while visible) ─────────────────────────────────
    property real cpuUsage: 0
    property real ramUsage: 0
    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property var lastCpu: null

    function applyStats(text) {
        var lines = text.split("\n")
        var cpu = lines[0].trim().split(/\s+/).slice(1).map(Number)
        if (cpu.length >= 4) {
            var idle = cpu[3] + (cpu[4] || 0)
            var total = cpu.reduce(function (a, b) { return a + b }, 0)
            if (root.lastCpu && total > root.lastCpu.total)
                root.cpuUsage = 1 - (idle - root.lastCpu.idle) / (total - root.lastCpu.total)
            root.lastCpu = { idle: idle, total: total }
        }
        var mem = {}
        for (var i = 1; i < lines.length; i++) {
            var m = lines[i].match(/^(\w+):\s+(\d+)/)
            if (m) mem[m[1]] = Number(m[2])
        }
        if (mem.MemTotal > 0 && mem.MemAvailable >= 0) {
            root.ramUsage = 1 - mem.MemAvailable / mem.MemTotal
            root.ramTotalGb = mem.MemTotal / 1048576
            root.ramUsedGb = (mem.MemTotal - mem.MemAvailable) / 1048576
        }
    }

    Process {
        id: statsProc
        command: ["sh", "-c", "head -n1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo"]
        stdout: StdioCollector { onStreamFinished: root.applyStats(text) }
    }

    Timer {
        interval: 1500
        repeat: true
        triggeredOnStart: true
        running: root.active
        onTriggered: if (!statsProc.running) statsProc.running = true
    }

    // ── Calendar state: current month plus an offset from month navigation ─
    property int monthOffset: 0
    function resetMonth() { monthOffset = 0 }

    readonly property int day: now.getDate()
    readonly property var viewDate: new Date(now.getFullYear(), now.getMonth() + monthOffset, 1)
    readonly property int month: viewDate.getMonth()
    readonly property int year: viewDate.getFullYear()
    readonly property int weekStart: Qt.locale().firstDayOfWeek % 7
    readonly property int leadingDays: (viewDate.getDay() - weekStart + 7) % 7
    readonly property int daysInMonth: new Date(year, month + 1, 0).getDate()
    // Only as many week rows as the month needs, so there's no empty row at the bottom
    readonly property int weekCount: Math.ceil((leadingDays + daysInMonth) / 7)

    function isWeekend(column) {
        var dow = (root.weekStart + column) % 7
        return dow === 0 || dow === 6
    }

    // Row 1 — calendar, full width, three grid rows tall
    Rectangle {
        id: calendarCard
        x: 0
        y: 0
        width: root.width
        height: 3 * root.cell + 2 * root.gap
        radius: root.corner
        color: pal.card

        readonly property real innerW: width - 2 * root.calendarPad
        // Sized for a six-week month so the circle and header never move between months
        readonly property real todaySize: Math.min(innerW / 7, calendarGrid.sixWeekRowH) - 4
        // Columns are justified: the first circle starts on the left padding and the
        // last ends on the right padding, so dates line up with the heading and arrows
        readonly property real colStep: (innerW - todaySize) / 6
        function columnX(column) { return root.calendarPad + column * colStep }

        Item {
            id: calendarHeader
            // Heading text starts on the padding; the arrows' circles overhang by their
            // own padding so the glyphs sit on that edge optically
            x: root.calendarPad
            y: root.calendarPad - (monthNav.height - root.headlineSize) / 2
            width: calendarCard.innerW
            height: monthNav.height

            Row {
                id: monthTitle
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    text: Qt.locale().standaloneMonthName(root.month)
                    font.family: Theme.fontFamily
                    font.styleName: Theme.styleName(Theme.weightBold)
                    font.italic: false
                    font.weight: Theme.weightBold
                    font.pixelSize: root.headlineSize
                    color: pal.primary
                }

                Text {
                    text: root.year
                    font.family: Theme.fontFamily
                    font.styleName: Theme.styleName(Theme.weightMedium)
                    font.italic: false
                    font.weight: Theme.weightMedium
                    font.pixelSize: root.headlineSize
                    font.features: Theme.tabularFigures
                    color: pal.secondary
                }
            }

            // Tapping the title jumps back to the current month
            MouseArea {
                anchors.fill: monthTitle
                enabled: root.monthOffset !== 0
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.resetMonth()
            }

            Row {
                id: monthNav
                anchors.right: parent.right
                // Chevron glyphs are ~0.62em wide: put the right glyph's edge on the card padding
                anchors.rightMargin: -(height - root.captionSize * 0.62) / 2
                spacing: 12

                RoundButton { glyph: ""; onClicked: root.monthOffset-- }
                RoundButton { glyph: ""; onClicked: root.monthOffset++ }
            }
        }

        Item {
            id: calendarGrid
            x: 0
            y: root.calendarPad + root.headlineSize + root.headingGap
            width: calendarCard.width
            height: calendarCard.height - y - root.calendarPad

            readonly property real dayRowH: root.captionSize + 6
            readonly property real datesTop: dayRowH + root.weekdayGap
            readonly property real weekRowH: (height - datesTop) / root.weekCount
            readonly property real sixWeekRowH: (height - datesTop) / 6

            Repeater {
                model: 7
                delegate: Text {
                    required property int index
                    x: calendarCard.columnX(index)
                    width: calendarCard.todaySize
                    height: calendarGrid.dayRowH
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Qt.locale().standaloneDayName((root.weekStart + index) % 7, Locale.NarrowFormat)
                    font.family: Theme.fontFamily
                    font.styleName: Theme.styleName(Theme.weightMedium)
                    font.italic: false
                    font.weight: Theme.weightMedium
                    font.pixelSize: root.captionSize
                    color: root.isWeekend(index) ? pal.faint : pal.secondary
                }
            }

            Repeater {
                model: root.weekCount * 7
                delegate: Item {
                    required property int index
                    readonly property int date: index - root.leadingDays + 1
                    readonly property bool inMonth: date >= 1 && date <= root.daysInMonth
                    readonly property bool isToday: root.monthOffset === 0 && date === root.day
                    x: calendarCard.columnX(index % 7)
                    y: calendarGrid.datesTop + Math.floor(index / 7) * calendarGrid.weekRowH
                    width: calendarCard.todaySize
                    height: calendarGrid.weekRowH

                    Rectangle {
                        anchors.centerIn: parent
                        width: calendarCard.todaySize
                        height: width
                        radius: width / 2
                        color: pal.fill
                        visible: parent.isToday
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: parent.inMonth
                        text: parent.date
                        font.family: Theme.fontFamily
                        font.styleName: Theme.styleName(parent.isToday ? Theme.weightBold : Theme.weightMedium)
                        font.italic: false
                        font.weight: parent.isToday ? Theme.weightBold : Theme.weightMedium
                        font.pixelSize: root.dateSize
                        font.features: Theme.tabularFigures
                        color: parent.isToday ? pal.ink
                             : root.isWeekend(index % 7) ? pal.weekend : pal.primary
                    }
                }
            }
        }
    }

    // Row 2 — CPU / RAM (left half)
    Rectangle {
        x: 0
        y: 3 * root.step
        width: root.wide
        height: root.cell
        radius: root.corner
        color: pal.card

        Row {
            anchors.fill: parent
            anchors.margins: root.cardPad
            spacing: root.cardPad

            UsageMeter {
                width: (parent.width - parent.spacing) / 2
                height: parent.height
                glyph: "\uf2db"
                label: "CPU"
                value: root.cpuUsage
            }

            UsageMeter {
                width: (parent.width - parent.spacing) / 2
                height: parent.height
                glyph: "\uf1c0"
                label: "RAM"
                detail: root.ramTotalGb > 0 ? root.ramUsedGb.toFixed(1) + "G" : ""
                value: root.ramUsage
            }
        }
    }

    // Row 2 — two independent toggles (right half), in the old Transparent card's
    // space; Page 1's IconTile, so styling, states and animation match exactly
    ControlCenterPanel.IconTile {
        x: 2 * root.step
        y: 3 * root.step
        width: root.cell
        height: root.cell
        colors: pal
        corner: root.corner
        glyph: "\uf2d0"
        iconSize: Math.round(root.cell * 0.30)   // same as Page 1's tiles
        active: root.transparentMenuBar
        onClicked: root.transparentMenuBarToggled()
    }

    ControlCenterPanel.IconTile {
        x: 3 * root.step
        y: 3 * root.step
        width: root.cell
        height: root.cell
        colors: pal
        corner: root.corner
        glyph: "\uf096"
        iconSize: Math.round(root.cell * 0.30)
        active: root.screenBorder
        onClicked: root.screenBorderToggled()
    }
}
