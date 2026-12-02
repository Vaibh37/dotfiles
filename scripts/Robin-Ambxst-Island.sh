#!/usr/bin/env bash
# Robin: summon the genuine Ambxst 1.4.1 dashboard without its system daemon.
set -euo pipefail
umask 077

action="${1:-toggle}"
case "$action" in toggle|show|hide|quit|status|log) ;; *) echo "Usage: $0 [toggle|show|hide|quit|status|log]" >&2; exit 2;; esac
src="$HOME/.local/src/ambxst-preview"
qml="$src/robin-island-v2.qml"
base="$HOME/.cache/robin-ambxst-island-v2"
log="$base/dashboard.log"
if [[ "$action" == log ]]; then
    tail -n 80 "$log"
    exit
fi
[[ -f "$src/modules/widgets/dashboard/Dashboard.qml" ]] || { echo "Ambxst source missing at $src" >&2; exit 1; }
[[ "$(git -C "$src" rev-parse HEAD)" == 5db90ba000713b5cb991a2abce1b766ab47fbd2b ]] || { echo "Expected Ambxst 1.4.1; stopping." >&2; exit 1; }
command -v qs >/dev/null || { echo "Quickshell (qs) is required." >&2; exit 1; }
real_runtime="${XDG_RUNTIME_DIR:?Run inside your Wayland session}"
display="${WAYLAND_DISPLAY:?Run inside your Wayland session}"
[[ "$display" = /* ]] || display="$real_runtime/$display"
[[ -S "$display" ]] || { echo "Wayland socket not found: $display" >&2; exit 1; }
runtime="$real_runtime/robin-ambxst-island-v2"
home="$base/home"
mkdir -p -- "$base" "$home"/{.cache/ambxst,.config,.local/share,.local/state} "$runtime"
chmod 700 "$runtime"

# Separate runtime and HOME protect the existing shell and theme files.
qsenv=(env HOME="$home" XDG_CONFIG_HOME="$home/.config"
    XDG_CACHE_HOME="$home/.cache" XDG_DATA_HOME="$home/.local/share"
    XDG_STATE_HOME="$home/.local/state" XDG_RUNTIME_DIR="$runtime"
    WAYLAND_DISPLAY="$display" PIPEWIRE_RUNTIME_DIR="$real_runtime"
    QT_MEDIA_BACKEND=ffmpeg)
ipc() { timeout 2s "${qsenv[@]}" qs -p "$qml" ipc call robin "$@"; }
ready() { ipc status >/dev/null 2>&1; }
exec 9>"$base/launch.lock"
flock 9

if [[ "$action" == status || "$action" == hide || "$action" == quit ]]; then
    if ready; then ipc "$action"; else echo "Dashboard closed."; fi
    exit
fi
if ready; then
    if [[ "$action" == toggle ]]; then ipc hide; else echo "Dashboard already open."; fi
    exit
fi

# Only our explicitly named QML entry is written; upstream source stays intact.
cat > "$qml" <<'ROBIN_QML'
//@ pragma UseQApplication
//@ pragma ShellId robin-ambxst-island-v2
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.modules.widgets.dashboard

ShellRoot {
    id: root

    property bool expanded: false
    property bool closing: false
    property bool dashboardShown: false
    property real morphWidth: 112
    property real morphHeight: 24
    property real topOffset: -24
    property real shellAlpha: 0
    property real corner: 12
    property real seedAlpha: 1
    property real contentsAlpha: 0
    readonly property real targetWidth: Math.min(panel.width > 100 ? panel.width - 20 : 10000, Math.ceil(dashboard.width + 32))
    readonly property real targetHeight: Math.min(panel.height > 100 ? panel.height - 30 : 10000, Math.ceil(dashboard.height + 32))

    function dismiss() {
        if (closing) return;
        openMotion.stop();
        morphWidth = island.width;
        morphHeight = island.height;
        expanded = false;
        closing = true;
        dashboardShown = false;
        closeMotion.start();
    }

    Timer {
        interval: 70
        running: true
        onTriggered: if (!root.closing) openMotion.start()
    }

    SequentialAnimation {
        id: openMotion
        ParallelAnimation {
            NumberAnimation { target: root; property: "topOffset"; to: 12; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "shellAlpha"; to: 1; duration: 115 }
            NumberAnimation { target: root; property: "morphWidth"; to: 148; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 32; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "corner"; to: 16; duration: 180 }
        }
        PauseAnimation { duration: 55 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: root.targetWidth; duration: 360; easing.type: Easing.OutQuint }
            SequentialAnimation {
                PauseAnimation { duration: 45 }
                NumberAnimation { target: root; property: "morphHeight"; to: root.targetHeight; duration: 350; easing.type: Easing.OutQuint }
            }
            NumberAnimation { target: root; property: "corner"; to: 24; duration: 300; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "seedAlpha"; to: 0; duration: 140 }
        }
        ScriptAction { script: { root.expanded = true; root.dashboardShown = true; } }
        NumberAnimation { target: root; property: "contentsAlpha"; to: 1; duration: 210; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: closeMotion
        NumberAnimation { target: root; property: "contentsAlpha"; to: 0; duration: 115; easing.type: Easing.InQuad }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: 148; duration: 330; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 32; duration: 280; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "corner"; to: 16; duration: 280 }
            SequentialAnimation {
                PauseAnimation { duration: 200 }
                NumberAnimation { target: root; property: "seedAlpha"; to: 1; duration: 130 }
            }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: 112; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 24; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "topOffset"; to: -26; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "shellAlpha"; to: 0; duration: 170; easing.type: Easing.InQuad }
            NumberAnimation { target: root; property: "corner"; to: 12; duration: 170 }
        }
        ScriptAction { script: Qt.quit() }
    }

    IpcHandler {
        target: "robin"
        function status(): string { return root.closing ? "closing" : "open"; }
        function hide() { root.dismiss(); }
        function quit() { Qt.quit(); }
    }

    PanelWindow {
        id: panel
        screen: Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "robin-ambxst-island-v2"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }

        Rectangle {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.topOffset
            width: root.expanded ? root.targetWidth : root.morphWidth
            height: root.expanded ? root.targetHeight : root.morphHeight
            radius: root.corner
            opacity: root.shellAlpha
            color: "#091727"
            border.color: "#31516d"
            border.width: 1
            clip: true
            antialiasing: true

            MouseArea { anchors.fill: parent; onClicked: {} }
            Row {
                anchors.centerIn: parent
                spacing: 6
                opacity: root.seedAlpha
                Rectangle { width: 19; height: 2; radius: 1; color: "#538bb4"; anchors.verticalCenter: parent.verticalCenter }
                Rectangle { width: 6; height: 6; radius: 3; color: "#9bdcff"; anchors.verticalCenter: parent.verticalCenter }
                Rectangle { width: 19; height: 2; radius: 1; color: "#538bb4"; anchors.verticalCenter: parent.verticalCenter }
            }
            Item {
                anchors.fill: parent
                opacity: root.contentsAlpha
                enabled: root.expanded && !root.closing
                Dashboard {
                    id: dashboard
                    anchors.centerIn: parent
                    screenName: panel.screen ? panel.screen.name : ""
                    isVisible: root.dashboardShown
                }
            }
        }
        Shortcut {
            sequence: "Esc"
            context: Qt.ApplicationShortcut
            onActivated: root.dismiss()
        }
    }
}
ROBIN_QML

# Ambxst's own Colors singleton reads this cache JSON.
cat > "$home/.cache/ambxst/colors.json" <<'ROBIN_COLORS'
{
  "sourceColor": "#68bff2",
  "background": "#091727",
  "surface": "#091727",
  "surfaceDim": "#091727",
  "surfaceBright": "#29445d",
  "surfaceContainerLowest": "#06101d",
  "surfaceContainerLow": "#102236",
  "surfaceContainer": "#142c43",
  "surfaceContainerHigh": "#1c3a52",
  "surfaceContainerHighest": "#25495f",
  "surfaceTint": "#91d7ff",
  "surfaceVariant": "#31506c",
  "primary": "#91d7ff",
  "primaryContainer": "#20547a",
  "primaryFixed": "#d6f1ff",
  "primaryFixedDim": "#91d7ff",
  "overPrimary": "#08283d",
  "overPrimaryContainer": "#d0efff",
  "overPrimaryFixed": "#071b2d",
  "overPrimaryFixedVariant": "#1c4c71",
  "secondary": "#b2dbf5",
  "secondaryContainer": "#2a4d65",
  "secondaryFixed": "#e0f1ff",
  "secondaryFixedDim": "#b2dbf5",
  "overSecondary": "#173044",
  "overSecondaryContainer": "#dbf0ff",
  "overSecondaryFixed": "#0b2133",
  "overSecondaryFixedVariant": "#2a4a60",
  "tertiary": "#a7e5f6",
  "tertiaryContainer": "#25505f",
  "tertiaryFixed": "#d1f6ff",
  "tertiaryFixedDim": "#a7e5f6",
  "overTertiary": "#0e303b",
  "overTertiaryContainer": "#d1f6ff",
  "overTertiaryFixed": "#09232b",
  "overTertiaryFixedVariant": "#25505f",
  "overBackground": "#eaf6ff",
  "overSurface": "#eaf6ff",
  "overSurfaceVariant": "#b0cfe4",
  "outline": "#6d98b9",
  "outlineVariant": "#2f4c65",
  "inverseOnSurface": "#19384f",
  "inversePrimary": "#21658e",
  "inverseSurface": "#def0fa",
  "error": "#ff9ba8",
  "errorContainer": "#612b3a",
  "overError": "#3e1521",
  "overErrorContainer": "#ffdce2",
  "blue": "#91d7ff",
  "blueContainer": "#20547a",
  "overBlue": "#08283d",
  "overBlueContainer": "#d0efff",
  "lightBlue": "#91d7ff"
}
ROBIN_COLORS

nohup "${qsenv[@]}" qs -p "$qml" >"$log" 2>&1 </dev/null 9>&- &
pid=$!
for ((n=0; n<50; n++)); do
    if ready; then echo "Robin Island summoned. Esc or click outside to retract."; exit; fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.12
done
kill "$pid" 2>/dev/null || true
echo "Dashboard did not start; last log lines:" >&2
tail -n 40 "$log" >&2
exit 1
