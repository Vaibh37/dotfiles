//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: shell
    Settings { id: settings }
    property bool windowVisible: false
    property var selectedScreen: null

    function chooseScreen() {
        var focused = Hyprland.focusedMonitor;
        var screens = Quickshell.screens;
        for (var i = 0; focused && i < screens.length; ++i)
            if (screens[i].name === focused.name) return screens[i];
        return screens.length ? screens[0] : null;
    }
    function show() {
        if (view.pendingApp) return;
        if (!windowVisible) {
            selectedScreen = chooseScreen();
            windowVisible = true;
        }
        view.showLauncher();
    }
    function hide() { if (windowVisible) view.dismiss(null); }
    function toggle() { if (view.opening) hide(); else show(); }
    function launch(app) {
        if (!app) return;
        try {
            if (app.runInTerminal) {
                var cmd = [];
                for (var i = 0; i < settings.terminalCommand.length; ++i) cmd.push(settings.terminalCommand[i]);
                for (var j = 0; j < app.command.length; ++j) cmd.push(app.command[j]);
                if (!cmd.length || !app.command.length) return;
                Quickshell.execDetached({ command: cmd, workingDirectory: app.workingDirectory || "" });
            } else {
                app.execute();
            }
        } catch (e) { console.warn("AER could not launch", app.name, e); }
    }
    IpcHandler {
        target: "aer"
        function toggle(): void { shell.toggle(); }
        function openLauncher(): void { shell.show(); }
        function hide(): void { shell.hide(); }
        function ping(): string { return "aer-ready"; }
        function stop(): void { Qt.quit(); }
    }
    PanelWindow {
        id: overlay
        visible: shell.windowVisible
        screen: shell.selectedScreen || (Quickshell.screens.length ? Quickshell.screens[0] : null)
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "aer-launcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: shell.windowVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        LauncherView {
            id: view
            anchors.fill: parent
            config: settings
            apps: DesktopEntries.applications.values
            iconResolver: function(app) {
                if (!app.icon) return "";
                if (String(app.icon).charAt(0) === "/") return "file://" + app.icon;
                return Quickshell.iconPath(app.icon, true);
            }
            onDismissed: function(app) {
                shell.windowVisible = false;
                if (app) Qt.callLater(function() { shell.launch(app); });
            }
        }
    }
}
