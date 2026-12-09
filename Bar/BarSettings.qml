pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Persistent bar preferences shared by every monitor.
// Stored next to the app-launch counts in ~/.local/state/quickshell/.
Singleton {
    id: root

    property bool transparentMenuBar: false
    // Focus / Do Not Disturb: one state for every bar and the notification handling
    property bool doNotDisturb: false
    // Outer screen border (ScreenBorder.qml), independent of the menu bar appearance
    property bool screenBorder: false
    // Border geometry: ScreenBorder draws it and TopBar insets itself by it
    readonly property real screenBorderWidth: 5
    readonly property real screenBorderRadius: 18
    // Dock: desktop-entry ids pinned in order (Dock.qml)
    property var pinnedApps: ["org.gnome.Nautilus", "firefox", "code-oss", "antigravity-ide", "vesktop", "com.obsproject.Studio"]

    readonly property string path: Quickshell.env("HOME") + "/.local/state/quickshell/bar-settings.json"

    function setTransparentMenuBar(enabled) {
        if (root.transparentMenuBar === enabled) return
        root.transparentMenuBar = enabled
        root.save()
    }

    function setScreenBorder(enabled) {
        if (root.screenBorder === enabled) return
        root.screenBorder = enabled
        root.save()
    }

    function setDoNotDisturb(enabled) {
        if (root.doNotDisturb === enabled) return
        root.doNotDisturb = enabled
        root.save()
    }

    function isPinned(id) {
        return root.pinnedApps.indexOf(id) >= 0
    }

    function togglePinned(id) {
        if (!id) return
        var list = root.pinnedApps.slice()
        var i = list.indexOf(id)
        if (i >= 0) list.splice(i, 1)
        else list.push(id)
        root.pinnedApps = list
        root.save()
    }

    function save() {
        settingsFile.setText(JSON.stringify({
            transparentMenuBar: root.transparentMenuBar,
            doNotDisturb: root.doNotDisturb,
            screenBorder: root.screenBorder,
            pinnedApps: root.pinnedApps
        }, null, 2) + "\n")
    }

    function apply(text) {
        try {
            var saved = JSON.parse(text)
            root.transparentMenuBar = !!saved.transparentMenuBar
            root.doNotDisturb = !!saved.doNotDisturb
            root.screenBorder = !!saved.screenBorder
            if (Array.isArray(saved.pinnedApps)) root.pinnedApps = saved.pinnedApps
        } catch (e) {
            // Missing or malformed file: keep defaults
        }
    }

    FileView {
        id: settingsFile
        path: root.path
        // Read synchronously at startup so the bar never flashes the wrong mode
        blockLoading: true
        printErrors: false
        onLoaded: root.apply(text())
    }
}
