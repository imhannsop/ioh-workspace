//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."

ShellRoot {
    id: shell
    property var appLauncherOpenByScreen: ({})

    function screenKey(screenName: string): string {
        return screenName ? String(screenName) : ""
    }

    function isAppLauncherOpen(screenName: string): bool {
        var key = screenKey(screenName)
        return !!key && !!appLauncherOpenByScreen[key]
    }

    function toggleAppLauncher(screenName: string): void {
        var key = screenKey(screenName)
        if (!key) return

        var states = Object.assign({}, appLauncherOpenByScreen)
        states[key] = !states[key]
        appLauncherOpenByScreen = states
    }

    function closeAppLauncher(screenName: string): void {
        var key = screenKey(screenName)
        if (!key) return

        var states = Object.assign({}, appLauncherOpenByScreen)
        states[key] = false
        appLauncherOpenByScreen = states
    }

    IpcHandler {
        target: "app-search"

        function toggle(screenName: string): void {
            shell.toggleAppLauncher(screenName)
        }
    }

    // Super+1 / Super+2 (bound in niri): switch control-center pages while a notch
    // is expanded, otherwise fall through to the normal workspace switch.
    IpcHandler {
        target: "notch"

        function pageOrWorkspace(index: int): void {
            for (var i = 0; i < bars.instances.length; i++) {
                var bar = bars.instances[i].bar
                if (bar && bar.goToControlPage(index - 1)) return
            }
            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(index)])
        }
    }

    // Dock toggle for one output (the first one if the name is empty or unknown)
    function toggleDock(screenName: string): void {
        var fallback = null
        for (var i = 0; i < bars.instances.length; i++) {
            var inst = bars.instances[i]
            if (!fallback) fallback = inst.dock
            if (inst.modelData.name === screenName) { inst.dock.toggle(); return }
        }
        if (fallback) fallback.toggle()
    }

    IpcHandler {
        target: "dock"

        function toggle(screenName: string): void {
            shell.toggleDock(screenName)
        }
    }

    // Standalone Super tap (niri has no modifier-only binds): prints the
    // focused output's name on each tap. Reads input without grabbing it.
    Process {
        command: ["python3", decodeURIComponent(Qt.resolvedUrl("SuperTap.py").toString().replace(/^file:\/\//, ""))]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => shell.toggleDock(data.trim())
        }
    }

    // Outer screen border, toggled from Page 2 (persisted in BarSettings).
    // Not created at all while off.
    LazyLoader {
        active: BarSettings.screenBorder
        ScreenBorder {}
    }

    Variants {
        id: bars
        model: Quickshell.screens
        delegate: Item {
            id: screenContainer
            required property var modelData
            property alias bar: topBar
            property alias dock: screenDock

            TopBar {
                id: topBar
                modelData: screenContainer.modelData
                appSearchOpen: shell.isAppLauncherOpen(screenContainer.modelData.name)
                onAppSearchCloseRequested: shell.closeAppLauncher(screenContainer.modelData.name)
                onAppSearchToggleRequested: shell.toggleAppLauncher(screenContainer.modelData.name)
            }

            Dock {
                id: screenDock
                modelData: screenContainer.modelData
            }
        }
    }
}
