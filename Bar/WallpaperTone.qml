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

    // Palette the bar uses (sRGB grey levels) and its default background opacities
    property real lightBackground: 0.97
    property real lightText: 0.11
    property real lightBaseAlpha: 0.58
    property real darkBackground: 0.12
    property real darkText: 0.93
    property real darkBaseAlpha: 0.50
    property real maxAlpha: 0.86
    property real minContrast: 4.5

    // Results
    property int tone: 0                 // 0 unknown, 1 light wallpaper, 2 dark wallpaper
    property int transparentTone: 0      // same, judged with no bar background at all
    property real backgroundAlpha: -1    // -1 = use the palette default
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
        root.backgroundAlpha = -1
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
        for (var i = 0; i + 3 < data.length; i += 4) {
            if (data[i + 3] < 8) continue
            var l = 0.2126 * linear(data[i] / 255) + 0.7152 * linear(data[i + 1] / 255)
                  + 0.0722 * linear(data[i + 2] / 255)
            lums.push(l)
        }
        if (lums.length === 0) { root.fail("empty sample"); return }
        lums.sort(function (a, b) { return a - b })
        var darkest = lums[Math.floor(lums.length * 0.1)]
        var brightest = lums[Math.min(lums.length - 1, Math.floor(lums.length * 0.9))]

        var lb = linear(root.lightBackground), lt = linear(root.lightText)
        var db = linear(root.darkBackground), dt = linear(root.darkText)

        // Typical contrast each palette would get over this wallpaper.
        // Median, not mean: a few bright spots shouldn't flip a mostly dark wallpaper
        var median = lums[Math.floor(lums.length / 2)]
        var lightMix = root.lightBaseAlpha * lb + (1 - root.lightBaseAlpha) * median
        var darkMix = root.darkBaseAlpha * db + (1 - root.darkBaseAlpha) * median
        var useLight = contrast(lightMix, lt) >= contrast(darkMix, dt)

        // Raise opacity just enough for the worst 10 % of the strip (busy wallpapers)
        var alpha
        if (useLight) {
            var minBg = root.minContrast * (lt + 0.05) - 0.05
            alpha = darkest >= minBg ? root.lightBaseAlpha : (minBg - darkest) / Math.max(0.001, lb - darkest)
            alpha = Math.max(root.lightBaseAlpha, Math.min(root.maxAlpha, alpha))
        } else {
            var maxBg = (dt + 0.05) / root.minContrast - 0.05
            alpha = brightest <= maxBg ? root.darkBaseAlpha : (brightest - maxBg) / Math.max(0.001, brightest - db)
            alpha = Math.max(root.darkBaseAlpha, Math.min(root.maxAlpha, alpha))
        }

        root.tone = useLight ? 1 : 2
        // No background: text sits straight on the wallpaper strip
        root.transparentTone = contrast(median, lt) >= contrast(median, dt) ? 1 : 2
        root.backgroundAlpha = alpha
        console.info("WallpaperTone[" + root.output + "]: " + (useLight ? "light" : "dark")
                     + " (median " + median.toFixed(3) + ", alpha " + alpha.toFixed(2) + ")")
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
