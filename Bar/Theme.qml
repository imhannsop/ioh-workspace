pragma Singleton

import QtQuick
import Quickshell

// Central typography tokens for every Quickshell component.
// Every text item uses fontFamily + styleName(weight) from here, so changing the
// family below changes the whole UI. Icons keep their icon fonts.
QtObject {
    readonly property string fontFamily: "Ubuntu"
    readonly property string fontAwesomeFont: "Font Awesome 6 Free"

    // Ubuntu ships Light, Regular, Medium and Bold (no SemiBold)
    readonly property int weightRegular: Font.Normal   // 400 — body text, punctuation
    readonly property int weightMedium: Font.Medium    // 500 — menu bar text, dates, labels
    readonly property int weightBold: Font.Bold        // 700 — headings, metrics

    // Exact upright face for a weight. Text sets font.styleName from this so Qt
    // picks the named face directly (always upright) instead of weight/slant
    // matching; Ubuntu's Medium face even declares weight 600 to fontconfig.
    function styleName(weight) {
        if (weight >= Font.DemiBold) return "Bold"
        if (weight >= Font.Medium) return "Medium"
        if (weight <= Font.Light) return "Light"
        return "Regular"
    }

    // Tabular figures for clocks, dates and percentages (no jitter as digits change)
    readonly property var tabularFigures: ({ "tnum": 1 })

    // Menu bar sizes (top bar only; control center uses its own scale)
    readonly property int menuTextSize: 14
    readonly property int menuIconSize: 14
}
