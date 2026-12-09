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

    // linux-remote: dock / notch control and live state for the phone remote
    signal remoteStateChanged(string json)
    // Cancel in the pairing dialog: the backend invalidates the code
    signal remotePairingCancelled(string requestId)

    PairingDialog {
        id: pairingDialog
        onCancelled: requestId => shell.remotePairingCancelled(requestId)
    }

    function remoteInstance(screenName: string): var {
        var fallback = null
        for (var i = 0; i < bars.instances.length; i++) {
            var inst = bars.instances[i]
            if (!fallback) fallback = inst
            if (inst.modelData.name === screenName) return inst
        }
        return fallback
    }

    function remoteState(screenName: string): string {
        var inst = shell.remoteInstance(screenName)
        if (!inst) return "{}"
        return JSON.stringify({ screen: inst.modelData.name, dock: inst.dock.open, notch: inst.bar.expanded })
    }

    function remoteApply(screenName: string, target: string, op: string): string {
        var inst = shell.remoteInstance(screenName)
        if (!inst) return "{}"
        if (target === "dock") {
            var want = op === "toggle" ? !inst.dock.open : op === "open"
            if (want !== inst.dock.open) {
                if (want) inst.dock.toggle()
                else inst.dock.dismiss()
            }
        } else if (target === "notch") {
            inst.bar.expanded = op === "toggle" ? !inst.bar.expanded : op === "open"
        }
        return shell.remoteState(screenName)
    }

    IpcHandler {
        target: "remote"

        function dock(screenName: string, op: string): string { return shell.remoteApply(screenName, "dock", op) }
        function notch(screenName: string, op: string): string { return shell.remoteApply(screenName, "notch", op) }
        function state(screenName: string): string { return shell.remoteState(screenName) }
    }

    IpcHandler {
        target: "pairing"

        function dismiss(): void { pairingDialog.dismiss() }
        function cancel(): void { pairingDialog.cancel() }
        function isOpen(): bool { return pairingDialog.open }
    }

    // Started just after load: on a hot reload the outgoing config removes the
    // socket path while it tears down, after this one has created it
    Timer {
        id: remoteSocketDelay
        interval: 500
        running: true
    }

    SocketServer {
        active: !remoteSocketDelay.running
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell-remote.sock"
        handler: Socket {
            id: remoteClient

            function send(json: string): void {
                remoteClient.write(json + "\n")
                remoteClient.flush()
            }

            function sendPairingCancel(requestId: string): void { remoteClient.send(JSON.stringify({ pair: "cancel", id: requestId })) }

            parser: SplitParser {
                onRead: line => {
                    var msg
                    try { msg = JSON.parse(line) } catch (e) { return }
                    if ("pairing" in msg) pairingDialog.update(msg.pairing, msg.screen || "")
                    if (msg.target) shell.remoteApply(msg.screen || "", msg.target, msg.op || "toggle")
                    remoteClient.send(shell.remoteState(msg.screen || ""))
                }
            }

            Component.onCompleted: {
                shell.remoteStateChanged.connect(remoteClient.send)
                shell.remotePairingCancelled.connect(remoteClient.sendPairingCancel)
            }
            Component.onDestruction: {
                shell.remoteStateChanged.disconnect(remoteClient.send)
                shell.remotePairingCancelled.disconnect(remoteClient.sendPairingCancel)
            }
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
            readonly property string remoteKey: screenDock.open + ":" + topBar.expanded
            onRemoteKeyChanged: shell.remoteStateChanged(shell.remoteState(modelData.name))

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
