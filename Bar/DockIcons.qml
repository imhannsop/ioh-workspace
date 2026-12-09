pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Dock-only icon lookup: Conflux first, then the global icon theme.
// Quickshell.iconPath() only searches the global theme, so the Conflux app
// icons are indexed once at startup (name -> file) and every resolved source is
// cached, so animations and model rebuilds never repeat a lookup.
Singleton {
    id: root

    readonly property string themeDir: Quickshell.env("HOME") + "/.local/share/icons/Conflux"
    property var index: ({})
    property var cache: ({})
    // Bumped when the index is ready so bindings resolve again
    property int revision: 0

    // Apps whose Conflux icon lives under another name
    readonly property var aliases: ({
        "vesktop": "discord",
        "vencord": "discord",
        "code-oss": "vscode"
    })
    // Reverse-DNS segments that never name an app on their own
    readonly property var genericSegments: ["com", "org", "io", "net", "dev", "app", "desktop", "github", "oss", "studio", "www"]

    Process {
        // apps/scalable (svg) and apps/512 (png); symbolic and @2x copies skipped
        command: ["find", root.themeDir + "/apps", "-path", "*/symbolic", "-prune", "-o",
                  "(", "-name", "*.svg", "-o", "-name", "*.png", ")", "-print"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var idx = {}
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var path = lines[i]
                    if (!path) continue
                    var file = path.substring(path.lastIndexOf("/") + 1)
                    var name = file.replace(/\.(svg|png)$/, "")
                    var prev = idx[name]
                    // Prefer scalable svg over png
                    if (!prev || (path.endsWith(".svg") && !prev.endsWith(".svg")))
                        idx[name] = path
                }
                root.index = idx
                root.cache = {}
                root.revision++
            }
        }
    }

    function candidates(names) {
        var out = []
        function add(n) {
            if (!n) return
            n = String(n)
            if (out.indexOf(n) < 0) out.push(n)
            var lower = n.toLowerCase()
            if (out.indexOf(lower) < 0) out.push(lower)
        }
        for (var i = 0; i < names.length; i++) add(names[i])
        // com.visualstudio.code.oss -> code, visualstudio
        var direct = out.slice()
        for (var j = 0; j < direct.length; j++) {
            var parts = direct[j].split(".")
            if (parts.length < 2) continue
            for (var k = parts.length - 1; k >= 0; k--)
                if (root.genericSegments.indexOf(parts[k]) < 0) add(parts[k])
        }
        for (var a = 0; a < direct.length; a++)
            if (root.aliases[direct[a]]) add(root.aliases[direct[a]])
        return out
    }

    // app: { icon, entry, key } as built by Dock.qml
    function resolve(app) {
        void root.revision
        var entry = app.entry
        var icon = app.icon ? String(app.icon) : ""
        var key = icon + "|" + app.key
        if (root.cache[key] !== undefined) return root.cache[key]

        var src = ""
        if (icon.charAt(0) === "/") {
            src = "file://" + icon
        } else {
            var names = candidates([icon, entry ? entry.id : "", entry ? entry.startupClass : "", app.key])
            for (var i = 0; i < names.length && !src; i++)
                if (root.index[names[i]]) src = "file://" + root.index[names[i]]
            // Fallback: the global theme, by the .desktop icon name first
            for (var j = 0; j < names.length && !src; j++)
                src = Quickshell.iconPath(names[j], true)
            if (!src) src = Quickshell.iconPath("application-x-executable", true)
        }
        root.cache[key] = src
        return src
    }
}
