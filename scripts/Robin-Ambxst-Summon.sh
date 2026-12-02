#!/usr/bin/env bash
# Robin: summon the genuine Ambxst 1.4.1 dashboard without its system daemon.
set -euo pipefail
umask 077

action="${1:-toggle}"
case "$action" in toggle|show|hide|quit|status|log) ;; *) echo "Usage: $0 [toggle|show|hide|quit|status|log]" >&2; exit 2;; esac
src="$HOME/.local/src/ambxst-preview"
qml="$src/robin-summon.qml"
base="$HOME/.cache/robin-ambxst-summon-v1"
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
runtime="$real_runtime/robin-ambxst-summon-v1"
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
//@ pragma ShellId robin-ambxst-summon-v1
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.modules.widgets.dashboard
import qs.modules.components
import qs.config

ShellRoot {
    id: root
    property bool opened: false
    property bool closing: false

    function dismiss() {
        if (closing) return;
        closing = true;
        opened = false;
        exitTimer.restart();
    }
    Timer {
        interval: 90
        running: true
        onTriggered: if (!root.closing) root.opened = true
    }
    Timer {
        id: exitTimer
        interval: Math.max(450, Config.animDuration + 100)
        onTriggered: Qt.quit()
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
        WlrLayershell.namespace: "robin-ambxst-summon"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }
        Item {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 65
            width: Math.ceil(dashboard.width + 32)
            height: Math.ceil(dashboard.height + 32)
            opacity: dashboard.opacity
            MouseArea { anchors.fill: parent; onClicked: {} }
            StyledRect {
                anchors.fill: parent
                variant: "bg"
            }
            Dashboard {
                id: dashboard
                anchors.centerIn: parent
                screenName: panel.screen ? panel.screen.name : ""
                isVisible: root.opened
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
  "sourceColor": "#8e6dbd",
  "background": "#191225",
  "surface": "#191225",
  "surfaceDim": "#191225",
  "surfaceBright": "#40334e",
  "surfaceContainerLowest": "#120d1c",
  "surfaceContainerLow": "#21192f",
  "surfaceContainer": "#2a203b",
  "surfaceContainerHigh": "#352748",
  "surfaceContainerHighest": "#413151",
  "surfaceTint": "#dba7f1",
  "surfaceVariant": "#483b58",
  "primary": "#dba7f1",
  "primaryContainer": "#583b73",
  "primaryFixed": "#f0d5ff",
  "primaryFixedDim": "#dba7f1",
  "overPrimary": "#352044",
  "overPrimaryContainer": "#f4e0ff",
  "overPrimaryFixed": "#241333",
  "overPrimaryFixedVariant": "#573c71",
  "secondary": "#c9b3e7",
  "secondaryContainer": "#48395e",
  "secondaryFixed": "#e9ddff",
  "secondaryFixedDim": "#c9b3e7",
  "overSecondary": "#332641",
  "overSecondaryContainer": "#efe2ff",
  "overSecondaryFixed": "#23172f",
  "overSecondaryFixedVariant": "#4b3b60",
  "tertiary": "#ffbf9e",
  "tertiaryContainer": "#613b47",
  "tertiaryFixed": "#ffdfcf",
  "tertiaryFixedDim": "#ffbf9e",
  "overTertiary": "#49262f",
  "overTertiaryContainer": "#ffdfcf",
  "overTertiaryFixed": "#321921",
  "overTertiaryFixedVariant": "#653848",
  "overBackground": "#fff4f5",
  "overSurface": "#fff4f5",
  "overSurfaceVariant": "#cbbdd8",
  "outline": "#a594b7",
  "outlineVariant": "#4d3f60",
  "inverseOnSurface": "#352843",
  "inversePrimary": "#79519b",
  "inverseSurface": "#f1e4f8",
  "error": "#ff9dae",
  "errorContainer": "#702c44",
  "overError": "#4a152b",
  "overErrorContainer": "#ffdee6"
}
ROBIN_COLORS

nohup "${qsenv[@]}" qs -p "$qml" >"$log" 2>&1 </dev/null 9>&- &
pid=$!
for ((n=0; n<50; n++)); do
    if ready; then echo "Robin Ambxst opened. Esc or click outside to dismiss."; exit; fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.12
done
kill "$pid" 2>/dev/null || true
echo "Dashboard did not start; last log lines:" >&2
tail -n 40 "$log" >&2
exit 1
