import QtQuick
import Quickshell
import Quickshell.Io

// Wallpaper-aware tone for one monitor's menu bar.
// Watches awww's per-output state file (inotify, no polling); when the wallpaper
// changes it decodes a small copy once, samples the strip behind the bar and
// picks the palette with the better text contrast. tone === 0 means "unknown",
// in which case the bar falls back to the system colour scheme.
Item {
    id: root

    property string output: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property real barHeight: 32

    // Palette (from Theme) the results are computed for
    readonly property real lightBackground: Theme.menuBarLight.background
    readonly property real lightText: Theme.menuBarLight.text
    readonly property real lightBaseAlpha: Theme.menuBarLight.baseAlpha
    readonly property real lightTintAmount: Theme.menuBarLight.tintAmount
    readonly property real darkBackground: Theme.menuBarDark.background
    readonly property real darkText: Theme.menuBarDark.text
    readonly property real darkBaseAlpha: Theme.menuBarDark.baseAlpha
    readonly property real darkTintAmount: Theme.menuBarDark.tintAmount
    readonly property real maxAlpha: Theme.menuBarMaxAlpha
    readonly property real minContrast: Theme.menuBarMinContrast

    // Results
    property int tone: 0                 // 0 unknown, 1 light wallpaper, 2 dark wallpaper
    property int transparentTone: 0      // same, judged with no bar background at all
    // Opacity each palette needs over this wallpaper (-1 = unknown, use baseAlpha),
    // and whether it reaches minContrast at all within maxAlpha
    property real lightAlpha: -1
    property real darkAlpha: -1
    property bool lightReadable: true
    property bool darkReadable: true
    property bool hasTint: false
    property color tint: "#808080"       // average colour of the strip behind the bar (sRGB)
    property string wallpaperPath: ""
    property string cacheDir: ""

    width: 320
    height: 8
    opacity: 0
    enabled: false

    function fail(reason) {
        if (root.tone !== 0) console.info("WallpaperTone[" + root.output + "]: " + reason + ", using system theme")
        root.tone = 0
        root.transparentTone = 0
        root.lightAlpha = -1
        root.darkAlpha = -1
        root.lightReadable = true
        root.darkReadable = true
        root.hasTint = false
    }

    function srgb(l) {
        return l <= 0.0031308 ? l * 12.92 : 1.055 * Math.pow(l, 1 / 2.4) - 0.055
    }

    function luminance(r, g, b) {
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    // Palette grey pulled towards the wallpaper colour (sRGB components)
    function tinted(grey, amount) {
        var t = root.tint
        return [grey + (t.r - grey) * amount, grey + (t.g - grey) * amount, grey + (t.b - grey) * amount]
    }

    function linear(c) {
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)
    }

    function contrast(a, b) {
        return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
    }

    function parseState(text) {
        var parts = String(text).split("\u0000").filter(function (p) { return p.length > 0 })
        var path = parts.length > 0 ? parts[parts.length - 1].trim() : ""
        if (path.charAt(0) !== "/") {
            // Empty while awww rewrites the file, or a plain colour: keep / drop accordingly
            if (String(text).length > 0) root.fail("no image wallpaper")
            return
        }
        root.wallpaperPath = path
    }

    function evaluate(data) {
        var lums = []
        var sr = 0, sg = 0, sb = 0
        for (var i = 0; i + 3 < data.length; i += 4) {
            if (data[i + 3] < 8) continue
            var r = linear(data[i] / 255), g = linear(data[i + 1] / 255), b = linear(data[i + 2] / 255)
            sr += r; sg += g; sb += b
            lums.push(0.2126 * r + 0.7152 * g + 0.0722 * b)
        }
        if (lums.length === 0) { root.fail("empty sample"); return }
        // Average in linear light, like the blur the compositor puts behind the bar
        root.tint = Qt.rgba(srgb(sr / lums.length), srgb(sg / lums.length), srgb(sb / lums.length), 1)
        root.hasTint = true
        lums.sort(function (a, b) { return a - b })
        // Quartiles rather than extremes: the compositor blur averages out small
        // bright or dark spots, so only broad areas threaten readability
        var darkest = lums[Math.floor(lums.length * 0.25)]
        var brightest = lums[Math.min(lums.length - 1, Math.floor(lums.length * 0.75))]
        var median = lums[Math.floor(lums.length / 2)]

        var lc = tinted(root.lightBackground, root.lightTintAmount)
        var dc = tinted(root.darkBackground, root.darkTintAmount)
        var lb = luminance(lc[0], lc[1], lc[2]), lt = linear(root.lightText)
        var db = luminance(dc[0], dc[1], dc[2]), dt = linear(root.darkText)

        // Light glass: lift the darker parts of the strip until dark text has contrast
        var minBg = root.minContrast * (lt + 0.05) - 0.05
        var la = darkest >= minBg ? 0 : (minBg - darkest) / Math.max(0.001, lb - darkest)
        // Dark glass: smoke the brighter parts until light text has contrast
        var maxBg = (dt + 0.05) / root.minContrast - 0.05
        var da = brightest <= maxBg ? 0 : (brightest - maxBg) / Math.max(0.001, brightest - db)

        root.lightReadable = la <= root.maxAlpha
        root.darkReadable = da <= root.maxAlpha
        root.lightAlpha = Math.max(root.lightBaseAlpha, Math.min(root.maxAlpha, la))
        root.darkAlpha = Math.max(root.darkBaseAlpha, Math.min(root.maxAlpha, da))

        // Palette that needs the least glass over this wallpaper
        root.tone = la - root.lightBaseAlpha <= da - root.darkBaseAlpha ? 1 : 2
        // No background: text sits straight on the wallpaper strip
        root.transparentTone = contrast(median, lt) >= contrast(median, dt) ? 1 : 2
        console.info("WallpaperTone[" + root.output + "]: median " + median.toFixed(3)
                     + ", light alpha " + root.lightAlpha.toFixed(2) + (root.lightReadable ? "" : " (unreadable)")
                     + ", dark alpha " + root.darkAlpha.toFixed(2) + (root.darkReadable ? "" : " (unreadable)"))
    }

    // Locate awww's (or legacy swww's) versioned cache directory once
    Process {
        running: root.output !== ""
        command: ["sh", "-c", "for n in awww swww; do d=\"${XDG_CACHE_HOME:-$HOME/.cache}/$n\"; "
                  + "[ -d \"$d\" ] && { ls -1d \"$d\"/*/ 2>/dev/null | sort -V | tail -n1; exit; }; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                var dir = text.trim().replace(/\/$/, "")
                if (dir) root.cacheDir = dir
                else root.fail("awww cache not found")
            }
        }
    }

    FileView {
        id: stateFile
        path: root.cacheDir && root.output ? root.cacheDir + "/" + root.output : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseState(text())
        onLoadFailed: error => root.fail("wallpaper state unreadable")
    }

    readonly property string wallpaperUrl: wallpaperPath
        ? "file://" + wallpaperPath.split("/").map(encodeURIComponent).join("/") : ""
    property string loadedUrl: ""

    onWallpaperUrlChanged: {
        if (sampler.available) sampler.load()
    }

    // One-shot sampler: decodes the wallpaper once per change, reads the strip
    // behind the bar (awww's centre crop for this screen), then frees the image.
    Canvas {
        id: sampler
        width: 320
        height: 8
        onAvailableChanged: if (available) load()

        function load() {
            if (root.loadedUrl) unloadImage(root.loadedUrl)
            root.loadedUrl = root.wallpaperUrl
            if (!root.loadedUrl) return
            if (isImageLoaded(root.loadedUrl)) requestPaint()
            else loadImage(root.loadedUrl)
        }

        onImageLoaded: requestPaint()

        onPaint: {
            var url = root.loadedUrl
            if (!url || !isImageLoaded(url)) return
            if (isImageError(url)) { root.fail("wallpaper image failed to load"); return }
            var ctx = getContext("2d")
            var img = ctx.createImageData(url)
            var iw = img ? img.width : 0, ih = img ? img.height : 0
            if (iw <= 0 || ih <= 0) { root.fail("wallpaper image is empty"); return }

            var aspect = root.screenWidth / Math.max(1, root.screenHeight)
            var cropW = iw, cropH = ih, cx = 0, cy = 0
            if (iw / ih > aspect) { cropW = ih * aspect; cx = (iw - cropW) / 2 }
            else { cropH = iw / aspect; cy = (ih - cropH) / 2 }
            var stripH = Math.max(1, cropH * Math.min(0.2, root.barHeight * 1.5 / Math.max(1, root.screenHeight)))

            ctx.clearRect(0, 0, width, height)
            ctx.drawImage(url, cx, cy, cropW, stripH, 0, 0, width, height)
            root.evaluate(ctx.getImageData(0, 0, width, height).data)

            unloadImage(url)
            root.loadedUrl = ""
        }
    }
}
