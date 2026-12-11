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

    // ── Adaptive menu bar glass ──────────────────────────────────────────────
    // The bar is a translucent tint over the (compositor-blurred) wallpaper.
    // Light mode: frosted light glass, dark text. Dark mode: smoked charcoal
    // glass, light text. Grey levels are sRGB 0–1; tintAmount pulls the glass
    // towards the wallpaper's average colour; baseAlpha is the opacity on calm
    // wallpapers, raised (up to menuBarMaxAlpha) only when contrast needs it.
    readonly property var menuBarLight: ({
        background: 0.96, tintAmount: 0.35, baseAlpha: 0.30,
        text: 0.11, hairline: 0.08, hover: 0.08
    })
    readonly property var menuBarDark: ({
        background: 0.11, tintAmount: 0.28, baseAlpha: 0.34,
        text: 0.94, hairline: 0.09, hover: 0.14
    })
    readonly property real menuBarMaxAlpha: 0.72
    // Short medium-weight labels: the large-text contrast threshold is enough
    readonly property real menuBarMinContrast: 3.0
    readonly property color menuBarCritical: "#ff453a"
    // Theme / wallpaper changes fade colours and opacity over this many ms
    readonly property int menuBarTransition: 250
}
