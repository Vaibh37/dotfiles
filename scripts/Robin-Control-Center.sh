#!/usr/bin/env bash
# Robin Control Center V1 -- original native Quickshell dashboard.
# Only Robin's preview files are installed under ~/.cache; no sudo/autostart.
set -euo pipefail
umask 077
action="${1:-toggle}"
case "$action" in toggle|show|hide|quit|status|log|check) ;; *) echo "Usage: $0 [toggle|show|hide|quit|status|log|check]" >&2; exit 2;; esac
base="$HOME/.cache/robin-control-center/v1"
src="$base/source"
qml="$src/shell.qml"
log="$base/robin.log"
if [[ "$action" == log ]]; then
    [[ -f "$log" ]] && tail -n 100 "$log" || echo "No Robin log yet."
    exit
fi
need=(qs python3 flock timeout base64 tar)
for cmd in "${need[@]}"; do
    command -v "$cmd" >/dev/null || { echo "Required command missing: $cmd" >&2; exit 1; }
done
if [[ "$action" == check ]]; then
    printf 'Required commands: OK\n'
    for cmd in playerctl wpctl brightnessctl nmcli bluetoothctl; do
        if command -v "$cmd" >/dev/null; then printf '%-16s available\n' "$cmd"; else printf '%-16s missing (corresponding control disabled)\n' "$cmd"; fi
    done
    exit
fi
real_runtime="${XDG_RUNTIME_DIR:?Run inside your Wayland session}"
display="${WAYLAND_DISPLAY:?Run inside your Wayland session}"
[[ "$display" = /* ]] || display="$real_runtime/$display"
[[ -S "$display" ]] || { echo "Wayland socket not found: $display" >&2; exit 1; }
runtime="$real_runtime/robin-control-center-v1"
mkdir -p -- "$base" "$runtime"
chmod 700 "$runtime"
font="$(fc-match -f '%{family}' sans-serif 2>/dev/null | cut -d, -f1 || true)"
font="${font:-Sans Serif}"
screen="${ROBIN_SCREEN:-}"
if [[ -z "$screen" ]] && command -v hyprctl >/dev/null; then
    screen="$(hyprctl -j monitors 2>/dev/null | python3 -c 'import json,sys; print(next((m["name"] for m in json.load(sys.stdin) if m.get("focused")),""))' 2>/dev/null || true)"
fi
qsenv=(env XDG_RUNTIME_DIR="$runtime" WAYLAND_DISPLAY="$display" PIPEWIRE_RUNTIME_DIR="$real_runtime"
    ROBIN_FONT="$font" ROBIN_DATA="$src/data.py" ROBIN_SCREEN="$screen")
if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" && -S "$real_runtime/bus" ]]; then
    qsenv+=(DBUS_SESSION_BUS_ADDRESS="unix:path=$real_runtime/bus")
fi
ipc() { [[ -f "$qml" ]] && timeout 2s "${qsenv[@]}" qs -p "$qml" ipc call robin "$@"; }
ready() { ipc status >/dev/null 2>&1; }
exec 9>"$base/launch.lock"
flock 9
if [[ "$action" == status || "$action" == hide || "$action" == quit ]]; then
    if ready; then ipc "$action"; else echo "Robin closed."; fi
    exit
fi
if ready; then
    if [[ "$action" == toggle ]]; then ipc hide; else echo "Robin already open."; fi
    exit
fi
# Close only former Robin preview instances. No broad process killing.
close_old() {
    local old_runtime="$1" old_qml="$2" old_home="$3"
    [[ -d "$real_runtime/$old_runtime" && -f "$old_qml" ]] || return 0
    timeout 2s env HOME="$old_home" XDG_RUNTIME_DIR="$real_runtime/$old_runtime" WAYLAND_DISPLAY="$display" \
        qs -p "$old_qml" ipc call robin quit >/dev/null 2>&1 || true
}
close_old robin-ambxst-summon-v1 "$HOME/.local/src/ambxst-preview/robin-summon.qml" "$HOME/.cache/robin-ambxst-summon-v1/home"
close_old robin-ambxst-island-v2 "$HOME/.local/src/ambxst-preview/robin-island-v2.qml" "$HOME/.cache/robin-ambxst-island-v2/home"
close_old robin-ambxst-island-v3 "$HOME/.cache/robin-ambxst-island-v3/source/robin-island-v3.qml" "$HOME/.cache/robin-ambxst-island-v3/home"
# Stage each release atomically in its own private cache, leaving all user configuration alone.
stage="$(mktemp -d "$base/build.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/icons"

cat > "$stage/DeskCalendar.qml" <<'ROBIN_DESKCALENDAR_QML'
import QtQuick
Item {
    id: cal
    property date now: new Date()
    property int shownYear: now.getFullYear()
    property int shownMonth: now.getMonth()
    property string fontName: "Sans Serif"
    readonly property int offset: (new Date(shownYear,shownMonth,1).getDay()+6)%7
    readonly property int days: new Date(shownYear,shownMonth+1,0).getDate()
    function move(delta) {
        const d = new Date(shownYear,shownMonth+delta,1);
        shownYear = d.getFullYear(); shownMonth = d.getMonth();
    }
    Text {
        y: 3
        text: Qt.formatDateTime(new Date(cal.shownYear,cal.shownMonth,1),"MMMM yyyy")
        color: "#E5F5FF"; font.family: cal.fontName; font.pixelSize: 13; font.weight: Font.DemiBold
    }
    IconButton { anchors.right: next.right; anchors.rightMargin: 28; width: 26; height: 24; glyph: "left"; iconSize: 15; onTriggered: cal.move(-1) }
    IconButton { id: next; anchors.right: parent.right; width: 26; height: 24; glyph: "right"; iconSize: 15; onTriggered: cal.move(1) }
    Row {
        y: 26; width: parent.width
        Repeater {
            model: ["M","T","W","T","F","S","S"]
            Text {
                required property string modelData
                width: cal.width/7
                horizontalAlignment: Text.AlignHCenter
                text: modelData; color: "#81A5BF"; font.family: cal.fontName; font.pixelSize: 10
            }
        }
    }
    Grid {
        y: 43; width: parent.width; columns: 7
        Repeater {
            model: 42
            Item {
                required property int index
                readonly property int dayNumber: index-cal.offset+1
                readonly property bool inMonth: dayNumber>0 && dayNumber<=cal.days
                readonly property bool today: inMonth && dayNumber===cal.now.getDate() && cal.shownMonth===cal.now.getMonth() && cal.shownYear===cal.now.getFullYear()
                width: cal.width/7; height: 19
                Rectangle {
                    anchors.centerIn: parent
                    width: 24; height: 18; radius: 5
                    visible: parent.today; color: "#B1E3FF"
                }
                Text {
                    anchors.centerIn: parent
                    text: parent.inMonth ? parent.dayNumber : ""
                    color: parent.today ? "#153C57" : "#E0F2FF"
                    font.family: cal.fontName; font.pixelSize: 11
                    font.weight: parent.today ? Font.Bold : Font.Normal
                }
            }
        }
    }
}
ROBIN_DESKCALENDAR_QML

cat > "$stage/Glyph.qml" <<'ROBIN_GLYPH_QML'
import QtQuick
Image {
    id: glyph
    property string name: "mark"
    property string tone: "ice"
    source: "icons/" + name + "-" + tone + ".png"
    width: 20; height: 20
    sourceSize.width: 72; sourceSize.height: 72
    fillMode: Image.PreserveAspectFit
    smooth: true
    asynchronous: false
}
ROBIN_GLYPH_QML

cat > "$stage/IconButton.qml" <<'ROBIN_ICONBUTTON_QML'
import QtQuick
Item {
    id: tile
    property string glyph: "mark"
    property string tone: "ice"
    property bool selected: false
    property int iconSize: 19
    property color idleColor: "transparent"
    property color hoverColor: "#294C65"
    signal triggered()
    width: 36; height: 36
    opacity: enabled ? 1 : 0.35

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: tile.selected ? "#A9DFFE" : area.pressed ? "#355F7C" : area.containsMouse ? tile.hoverColor : tile.idleColor
        Behavior on color { ColorAnimation { duration: 130 } }
    }
    Glyph {
        anchors.centerIn: parent
        name: tile.glyph
        tone: tile.selected ? "ink" : tile.tone
        width: tile.iconSize; height: tile.iconSize
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: tile.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: tile.triggered()
    }
}
ROBIN_ICONBUTTON_QML

cat > "$stage/Level.qml" <<'ROBIN_LEVEL_QML'
import QtQuick
Item {
    id: level
    property string glyph: "volume"
    property string heading: "Volume"
    property string fontName: "Sans Serif"
    property real reading: -1
    property int minimum: 0
    property bool available: false
    property bool muted: false
    property bool iconAction: false
    property int localValue: 0
    property bool pending: false
    readonly property real displayed: trackArea.pressed || pending ? localValue : Math.max(0,reading)
    signal adjusted(int newValue)
    signal iconTriggered()
    height: 54
    onReadingChanged: if (!trackArea.pressed && pending && Math.abs(reading-localValue)<3) pending = false
    Timer { id: settle; interval: 1800; onTriggered: level.pending = false }
    Text {
        x: 34; y: 0
        text: level.heading
        color: "#234A64"; font.family: level.fontName; font.pixelSize: 12; font.weight: Font.DemiBold
    }
    Text {
        anchors.right: parent.right; y: 0
        text: level.reading < 0 ? "Unavailable" : level.muted ? "Muted" : Math.round(level.displayed)+"%"
        color: "#335A74"; font.family: level.fontName; font.pixelSize: 11
    }
    IconButton {
        x: -2; y: 17; width: 30; height: 30
        glyph: level.glyph; tone: "ink"
        iconSize: 19; hoverColor: "#A0CDE8"
        enabled: level.iconAction && level.available && level.enabled
        opacity: level.reading >= 0 ? 1 : .4
        onTriggered: level.iconTriggered()
    }
    Item {
        id: track
        x: 34; y: 17; width: parent.width-34; height: 30
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 7; radius: 3.5
            color: "#9FBFD4"
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, Math.min(1,level.displayed/100))*parent.width
            height: 7; radius: 3.5
            color: level.muted ? "#60869F" : "#227EBA"
            Behavior on width {
                enabled: !trackArea.pressed
                NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
            }
        }
        Rectangle {
            visible: level.available
            x: Math.max(0,Math.min(track.width-width,level.displayed/100*(track.width-width)))
            anchors.verticalCenter: parent.verticalCenter
            width: 13; height: 13; radius: 6.5; color: "#1575B0"
            border.width: 2; border.color: "#ECF8FF"
        }
        MouseArea {
            id: trackArea
            anchors.fill: parent
            enabled: level.available && level.enabled
            cursorShape: Qt.PointingHandCursor
            function pick(px) { level.localValue = Math.max(level.minimum,Math.min(100,Math.round(px/Math.max(1,width)*100))) }
            onPressed: mouse => { level.pending = false; pick(mouse.x) }
            onPositionChanged: mouse => { if (pressed) pick(mouse.x) }
            onReleased: {
                level.pending = true
                settle.restart()
                level.adjusted(level.localValue)
            }
            onCanceled: level.pending = false
        }
    }
}
ROBIN_LEVEL_QML

cat > "$stage/Metric.qml" <<'ROBIN_METRIC_QML'
import QtQuick
Item {
    id: metric
    property string label: ""
    property real value: -1
    property string suffix: "%"
    property string detail: ""
    property string fontName: "Sans Serif"
    height: 49
    Text {
        text: metric.label.toUpperCase(); color: "#86ABC4"
        font.family: metric.fontName; font.pixelSize: 10; font.letterSpacing: 1.4
    }
    Text {
        anchors.right: parent.right
        text: metric.value<0 ? "—" : Math.round(metric.value)+metric.suffix
        color: "#E1F4FF"; font.family: metric.fontName; font.pixelSize: 13; font.weight: Font.DemiBold
    }
    Rectangle {
        y: 22; width: parent.width; height: 3; radius: 1.5; color: "#33566F"
        Rectangle {
            width: parent.width * Math.max(0,Math.min(1,metric.value/100))
            height: 3; radius: 1.5; color: "#A9E1FF"
            Behavior on width { NumberAnimation { duration: 270; easing.type: Easing.OutCubic } }
        }
    }
    Text {
        y: 30; width: parent.width; elide: Text.ElideRight
        text: metric.detail
        color: "#87A8BF"; font.family: metric.fontName; font.pixelSize: 10
    }
}
ROBIN_METRIC_QML

cat > "$stage/RadioTile.qml" <<'ROBIN_RADIOTILE_QML'
import QtQuick
Item {
    id: tile
    property string glyph: "wifi"
    property string heading: ""
    property string detail: ""
    property bool activeState: false
    property bool available: false
    property string fontName: "Sans Serif"
    signal triggered()
    height: 70
    Rectangle {
        anchors.fill: parent
        radius: 11
        color: tile.activeState ? "#A0D3F1" : "#DAF0FC"
        border.color: tile.activeState ? "#79BCE4" : "#A7CBDD"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 170 } }
    }
    Glyph { name: tile.glyph; tone: "ink"; width: 20; height: 20; x: 10; y: 10; opacity: tile.available ? 1 : 0.5 }
    Rectangle {
        width: 6; height: 6; radius: 3
        anchors.right: parent.right; anchors.rightMargin: 10
        y: 14
        color: tile.activeState ? "#1382C2" : "#7896A9"
    }
    Text {
        x: 10; y: 34; width: parent.width-20
        text: tile.heading; color: "#173A52"
        font.family: tile.fontName; font.pixelSize: 12; font.weight: Font.DemiBold
        textFormat: Text.PlainText; elide: Text.ElideRight
    }
    Text {
        x: 10; y: 50; width: parent.width-20
        text: tile.detail; color: "#3C6784"
        font.family: tile.fontName; font.pixelSize: 10
        textFormat: Text.PlainText; elide: Text.ElideRight
    }
    MouseArea {
        anchors.fill: parent
        enabled: tile.enabled && tile.available
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.triggered()
    }
}
ROBIN_RADIOTILE_QML

cat > "$stage/shell.qml" <<'ROBIN_SHELL_QML'
//@ pragma ShellId robin-control-center-v1
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

ShellRoot {
    id: root
    property var stats: ({})
    property bool loaded: false
    property date now: new Date()
    property string fontName: Quickshell.env("ROBIN_FONT") || "Sans Serif"
    property string helper: Quickshell.env("ROBIN_DATA")
    property bool expanded: false
    property bool closing: false
    property bool calendarOpen: false
    property real morphWidth: 124
    property real morphHeight: 28
    property real topOffset: -30
    property real rounding: 14
    property real shellAlpha: 0
    property real seedAlpha: 1
    property real contentAlpha: 0
    property real contentOffset: 9
    property var actionArgs: []
    property string statusMessage: ""
    readonly property real targetWidth: Math.min(748, Math.max(100,panel.width-24))
    readonly property real targetHeight: 418
    readonly property bool busy: actionProc.running
    readonly property bool hasPlayer: !!stats.player
    function val(key) {
        const n = stats[key];
        return typeof n === "number" && isFinite(n) ? n : -1;
    }
    function present(key) { return stats[key] !== null && stats[key] !== undefined }
    function durationText(s) {
        if (!isFinite(s) || s < 0) return "0:00";
        const x = Math.floor(s); return Math.floor(x/60)+":"+("0"+(x%60)).slice(-2);
    }
    function refresh() { if (!sampleProc.running && !busy && !closing) sampleProc.running = true }
    function action(args) {
        if (busy || closing) return;
        statusMessage = "";
        actionArgs = args;
        actionProc.running = true;
    }
    function dismiss() {
        if (closing) return;
        openMotion.stop();
        closing = true;
        expanded = false;
        closeMotion.start();
    }
    Timer { interval: 1000; repeat: true; running: !root.closing; triggeredOnStart: true; onTriggered: root.now = new Date() }
    Timer { interval: 1800; repeat: true; running: !root.closing; triggeredOnStart: true; onTriggered: root.refresh() }
    Timer { id: clearMessage; interval: 4500; onTriggered: root.statusMessage = "" }
    Timer { id: refreshAfterAction; interval: 100; onTriggered: root.refresh() }
    Process {
        id: sampleProc
        command: ["python3",root.helper,"snapshot"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    root.stats = JSON.parse(text);
                    root.loaded = true;
                } catch(error) {
                    root.statusMessage = "Data temporarily unavailable";
                    clearMessage.restart();
                }
            }
        }
    }
    Process {
        id: actionProc
        command: ["python3",root.helper,"act"].concat(root.actionArgs)
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    root.statusMessage = JSON.parse(text).error || "";
                } catch(error) { root.statusMessage = "Control unavailable"; }
                clearMessage.restart();
            }
        }
        onExited: refreshAfterAction.restart()
    }
    IpcHandler {
        target: "robin"
        function status(): string { return root.closing ? "closing" : "open" }
        function hide(): void { root.dismiss() }
        function quit(): void { Qt.quit() }
    }
    Timer {
        interval: 65; running: true; repeat: true
        onTriggered: {
            if (root.closing) { stop(); return }
            if (panel.width >= 400 && panel.height >= root.targetHeight) { stop(); openMotion.start() }
        }
    }
    SequentialAnimation {
        id: openMotion
        ParallelAnimation {
            NumberAnimation { target: root; property: "topOffset"; to: 15; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "morphWidth"; to: 156; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 34; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "rounding"; to: 17; duration: 160 }
            NumberAnimation { target: root; property: "shellAlpha"; to: 1; duration: 100 }
        }
        PauseAnimation { duration: 45 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: root.targetWidth; duration: 370; easing.type: Easing.OutQuint }
            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation { target: root; property: "morphHeight"; to: root.targetHeight; duration: 330; easing.type: Easing.OutQuint }
            }
            NumberAnimation { target: root; property: "rounding"; to: 25; duration: 300; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "seedAlpha"; to: 0; duration: 160 }
            SequentialAnimation {
                PauseAnimation { duration: 230 }
                ParallelAnimation {
                    NumberAnimation { target: root; property: "contentAlpha"; to: 1; duration: 220; easing.type: Easing.OutCubic }
                    NumberAnimation { target: root; property: "contentOffset"; to: 0; duration: 220; easing.type: Easing.OutCubic }
                }
            }
        }
        ScriptAction { script: root.expanded = true }
    }
    SequentialAnimation {
        id: closeMotion
        ParallelAnimation {
            NumberAnimation { target: root; property: "contentAlpha"; to: 0; duration: 100; easing.type: Easing.InQuad }
            NumberAnimation { target: root; property: "contentOffset"; to: 9; duration: 100 }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: 156; duration: 300; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 34; duration: 270; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "rounding"; to: 17; duration: 270 }
            SequentialAnimation {
                PauseAnimation { duration: 190 }
                NumberAnimation { target: root; property: "seedAlpha"; to: 1; duration: 110 }
            }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "topOffset"; to: -38; duration: 160; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "shellAlpha"; to: 0; duration: 150 }
            NumberAnimation { target: root; property: "morphWidth"; to: 124; duration: 155; easing.type: Easing.InCubic }
        }
        ScriptAction { script: Qt.quit() }
    }
    PanelWindow {
        id: panel
        screen: Quickshell.screens.find(s => s.name === Quickshell.env("ROBIN_SCREEN")) || Quickshell.screens[0]
        anchors { left: true; right: true; top: true; bottom: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "robin-control-center"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
        Rectangle {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.topOffset
            width: root.expanded ? root.targetWidth : root.morphWidth
            height: root.morphHeight
            radius: root.rounding
            clip: true
            antialiasing: true
            opacity: root.shellAlpha
            border.width: 1; border.color: "#4B7897"
            gradient: Gradient {
                GradientStop { position: 0; color: "#203A53" }
                GradientStop { position: 1; color: "#11273A" }
            }
            MouseArea { anchors.fill: parent; onClicked: {} }
            // The opening capsule and the dashboard share a single rounded surface.
            Row {
                anchors.centerIn: parent; spacing: 9
                opacity: root.seedAlpha
                Glyph { name: "mark"; width: 19; height: 19 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "R O B I N"; color: "#C6ECFF"; font.family: root.fontName
                    font.pixelSize: 10; font.weight: Font.DemiBold
                }
            }
            Item {
                id: content
                width: root.targetWidth-42; height: root.targetHeight-38
                anchors.centerIn: parent; anchors.verticalCenterOffset: root.contentOffset
                opacity: root.contentAlpha
                visible: opacity > 0
                enabled: root.expanded && !root.closing
                // Header: tiny signature and an explicit dismiss affordance.
                Row {
                    anchors.left: parent.left; anchors.top: parent.top; spacing: 7
                    Glyph { name: "mark"; width: 19; height: 19 }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "R O B I N"; color: "#B9DFF6"
                        font.family: root.fontName; font.pixelSize: 11; font.weight: Font.Medium
                    }
                }
                Text {
                    anchors.right: closeButton.left; anchors.rightMargin: 10; y: 5
                    width: Math.max(0,content.width*0.53)
                    horizontalAlignment: Text.AlignRight
                    text: root.statusMessage || "ESC"
                    color: root.statusMessage ? "#F3B9B8" : "#92B3C9"
                    font.family: root.fontName; font.pixelSize: 10
                    textFormat: Text.PlainText; elide: Text.ElideRight
                }
                IconButton {
                    id: closeButton
                    anchors.right: parent.right; y: -4; width: 29; height: 29
                    glyph: "close"; iconSize: 17
                    onTriggered: root.dismiss()
                }

                Item {
                    id: desk
                    y: 37; x: 0
                    width: content.width-controlPanel.width-18
                    height: 268
                    Text {
                        x: 0; y: 0
                        text: Qt.formatDateTime(root.now,"dddd, dd MMMM")
                        font.family: root.fontName; font.pixelSize: 14
                        color: "#9EC9E5"
                    }
                    Text {
                        x: -3; y: 17
                        text: Qt.formatDateTime(root.now,"HH:mm")
                        font.family: root.fontName; font.pixelSize: 65
                        font.weight: Font.Light; font.letterSpacing: -3
                        color: "#ECF9FF"
                    }
                    IconButton {
                        anchors.right: parent.right; y: 19; width: 38; height: 38
                        glyph: root.calendarOpen ? "music" : "calendar"
                        selected: root.calendarOpen
                        onTriggered: root.calendarOpen = !root.calendarOpen
                    }
                    Rectangle { y: 98; width: parent.width; height: 1; color: "#3E627D" }

                    Item {
                        id: media
                        y: 110; width: parent.width; height: 157
                        visible: opacity > 0
                        enabled: !root.calendarOpen
                        opacity: root.calendarOpen ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        Rectangle {
                            id: cover
                            x: 0; y: 0; width: 60; height: 60; radius: 12
                            color: "#335673"; border.color: "#507C9C"; clip: true
                            Glyph { name: "music"; anchors.centerIn: parent; width: 29; height: 29 }
                            Image {
                                anchors.fill: parent; anchors.margins: 2
                                source: root.stats.art || ""; sourceSize.width: 144; sourceSize.height: 144
                                fillMode: Image.PreserveAspectCrop; asynchronous: true
                                visible: status === Image.Ready
                            }
                        }
                        Text {
                            x: 73; y: 6; width: Math.max(0,media.width-x)
                            text: root.hasPlayer ? (root.stats.title || "Untitled media") : "Nothing playing"
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            font.family: root.fontName; font.pixelSize: 16; font.weight: Font.DemiBold
                            color: "#EAF7FF"
                        }
                        Text {
                            x: 73; y: 32; width: Math.max(0,media.width-x)
                            text: root.hasPlayer ? (root.stats.artist || root.stats.player) : "Start music or a video"
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            font.family: root.fontName; font.pixelSize: 12
                            color: "#A0BED3"
                        }
                        Item {
                            id: progress
                            y: 72; width: parent.width; height: 12
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 3; radius: 1.5; color: "#3C5E78" }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width*Math.max(0,Math.min(1,root.val("position")/Math.max(1,root.val("duration"))))
                                height: 3; radius: 1.5; color: "#A8DFFF"
                                visible: root.val("duration") > 0
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: root.hasPlayer && root.val("duration")>0 && !root.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => root.action(["seek",String(Math.max(0,Math.min(1,mouse.x/Math.max(1,width)))*root.val("duration")),root.stats.player])
                            }
                        }
                        Text {
                            y: 88; text: root.hasPlayer ? root.durationText(root.val("position")) : "—"
                            color: "#92B4CC"; font.family: root.fontName; font.pixelSize: 10
                        }
                        Text {
                            anchors.right: parent.right; y: 88
                            text: root.val("duration")>0 ? root.durationText(root.val("duration")) : "—"
                            color: "#92B4CC"; font.family: root.fontName; font.pixelSize: 10
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 108; spacing: 15
                            IconButton { glyph: "previous"; enabled: root.hasPlayer && !root.busy; onTriggered: root.action(["media","previous",root.stats.player]) }
                            IconButton { width: 48; height: 39; iconSize: 22; glyph: root.stats.playing ? "pause" : "play"; selected: root.hasPlayer; enabled: root.hasPlayer && !root.busy; onTriggered: root.action(["media","play-pause",root.stats.player]) }
                            IconButton { glyph: "next"; enabled: root.hasPlayer && !root.busy; onTriggered: root.action(["media","next",root.stats.player]) }
                        }
                    }
                    DeskCalendar {
                        y: 105; width: parent.width; height: 163
                        now: root.now
                        fontName: root.fontName
                        opacity: root.calendarOpen ? 1 : 0
                        visible: opacity>0
                        enabled: root.calendarOpen
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }
                }

                Rectangle {
                    id: controlPanel
                    anchors.right: parent.right; y: 37; width: Math.min(300,content.width*0.47); height: 268
                    radius: 17
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#D4EFFF" }
                        GradientStop { position: 1; color: "#BBDFF4" }
                    }
                    border.width: 1; border.color: "#E6F5FD"
                    Item {
                        anchors.fill: parent; anchors.margins: 14
                        Text {
                            text: "Control"
                            color: "#153D59"; font.family: root.fontName; font.pixelSize: 18
                            font.weight: Font.DemiBold
                        }
                        Row {
                            y: 34; width: parent.width; spacing: 8
                            RadioTile {
                                width: (parent.width-parent.spacing)/2; fontName: root.fontName
                                glyph: "wifi"; heading: "Wi-Fi"
                                available: root.present("wifi")
                                activeState: root.stats.wifi===true
                                detail: !root.loaded ? "Reading…" : !available ? "Unavailable" : activeState ? (root.stats.ssid || "On") : "Off"
                                enabled: !root.busy
                                onTriggered: root.action(["wifi",activeState ? "off" : "on"])
                            }
                            RadioTile {
                                width: (parent.width-parent.spacing)/2; fontName: root.fontName
                                glyph: "bluetooth"; heading: "Bluetooth"
                                available: root.present("bluetooth")
                                activeState: root.stats.bluetooth===true
                                detail: !root.loaded ? "Reading…" : !available ? "Unavailable" : activeState ? "On" : "Off"
                                enabled: !root.busy
                                onTriggered: root.action(["bluetooth",activeState ? "off" : "on"])
                            }
                        }
                        Rectangle { y: 115; width: parent.width; height: 1; color: "#A5CADF" }
                        Level {
                            y: 127; width: parent.width; fontName: root.fontName
                            glyph: "volume"; heading: "Volume"; reading: root.val("volume")
                            iconAction: true; muted: !!root.stats.muted; available: reading>=0
                            enabled: !root.busy
                            onAdjusted: v => root.action(["volume",String(v)])
                            onIconTriggered: root.action(["mute"])
                        }
                        Level {
                            y: 188; width: parent.width; fontName: root.fontName
                            glyph: "sun"; heading: "Brightness"; reading: root.val("brightness")
                            minimum: 5; available: reading>=0 && root.stats.brightnessControl===true
                            enabled: !root.busy
                            onAdjusted: v => root.action(["brightness",String(v)])
                        }
                    }
                }
                Rectangle { y: 319; width: parent.width; height: 1; color: "#3B5E78" }
                Row {
                    y: 331; width: parent.width; spacing: 21
                    Metric {
                        width: (parent.width-63)/4; fontName: root.fontName
                        label: "CPU"; value: root.val("cpu"); detail: "Processor"
                    }
                    Metric {
                        width: (parent.width-63)/4; fontName: root.fontName
                        label: "Memory"; value: root.val("memory"); detail: root.stats.memoryDetail || "Reading"
                    }
                    Metric {
                        width: (parent.width-63)/4; fontName: root.fontName
                        label: "Disk"; value: root.val("disk"); detail: "Root filesystem"
                    }
                    Metric {
                        width: (parent.width-63)/4; fontName: root.fontName
                        label: "Battery"; value: root.val("battery")
                        detail: value<0 ? "Not available" : root.stats.charging ? "Plugged in" : "On battery"
                    }
                }
            }
        }
        Shortcut { sequence: "Esc"; context: Qt.ApplicationShortcut; onActivated: root.dismiss() }
    }
}
ROBIN_SHELL_QML

cat > "$stage/data.py" <<'ROBIN_DATA_PY'
"""Robin's local data adapter. No network calls, daemon, or privileged commands."""
import concurrent.futures
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import time
from urllib.parse import urlparse, unquote

def run(*args, timeout=0.7):
    try:
        result = subprocess.run(args, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout,
                                env={**os.environ, "LC_ALL": "C.UTF-8"}, check=False)
        return result.stdout.strip() if result.returncode == 0 else None
    except (OSError, subprocess.TimeoutExpired, UnicodeError):
        return None

def number(value, default=None):
    try: return float(value)
    except (ValueError, TypeError): return default

def system():
    def cpu():
        vals = [int(v) for v in pathlib.Path("/proc/stat").read_text().splitlines()[0].split()[1:9]]
        return sum(vals), vals[3] + vals[4]
    t1, i1 = cpu()
    time.sleep(.16)
    t2, i2 = cpu()
    cpu_usage = round(max(0, min(100, 100 * (1 - (i2-i1)/max(1,t2-t1)))))
    mem = {}
    for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
        key, val = line.split(":", 1)
        mem[key] = int(val.split()[0])
    total = mem["MemTotal"]
    consumed = total - mem.get("MemAvailable", mem["MemFree"])
    disk = shutil.disk_usage("/")
    battery, charging = None, False
    for path in pathlib.Path("/sys/class/power_supply").glob("*"):
        try:
            if (path/"type").read_text().strip() != "Battery": continue
            battery = int((path/"capacity").read_text().strip())
            charging = (path/"status").read_text().strip() in ("Charging", "Full")
            break
        except (OSError, ValueError): continue
    return dict(cpu=cpu_usage, memory=round(100*consumed/total),
                memoryDetail=f"{consumed/1048576:.1f} / {total/1048576:.1f} GiB",
                disk=round(100*disk.used/disk.total), battery=battery, charging=charging)

def audio():
    val = run("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@")
    if not val: return {"volume": None, "muted": False}
    m = re.search(r"Volume:\s*([\d.]+)", val)
    return {"volume": round(float(m.group(1))*100) if m else None, "muted": "MUTED" in val}

def brightness():
    # Read the actual panel's sysfs value; writes use brightnessctl on that exact device.
    for path in sorted(pathlib.Path("/sys/class/backlight").glob("*")):
        try:
            maximum = int((path/"max_brightness").read_text())
            current = int((path/"brightness").read_text())
            if maximum > 0:
                return {"brightness": round(current*100/maximum), "backlight": path.name,
                        "brightnessControl": bool(shutil.which("brightnessctl"))}
        except (OSError, ValueError): pass
    return {"brightness": None, "backlight": "", "brightnessControl": False}

def wifi():
    enabled = run("nmcli", "radio", "wifi")
    if enabled not in ("enabled", "disabled"): return {"wifi": None, "ssid": ""}
    ssid = ""
    if enabled == "enabled":
        # Use only already-known results; never trigger a network scan.
        listing = run("nmcli", "-t", "-e", "no", "-f", "ACTIVE,SSID", "device", "wifi", "list", "--rescan", "no")
        for line in (listing or "").splitlines():
            if line.startswith("yes:"):
                ssid = line[4:]; break
    return {"wifi": enabled == "enabled", "ssid": ssid}

def bluetooth():
    val = run("bluetoothctl", "show")
    m = re.search(r"^\s*Powered:\s*(yes|no)\s*$", val or "", re.M)
    return {"bluetooth": m.group(1)=="yes" if m else None}

def media():
    names = (run("playerctl", "-l") or "").splitlines()
    if not names:
        return {"player": "", "playing": False, "title": "", "artist": "", "art": "", "duration": 0, "position": 0}
    # Prefer a currently playing client.
    chosen = names[0]
    for player in names[:8]:
        if run("playerctl", "--player", player, "status") == "Playing":
            chosen = player; break
    args = ("playerctl", "--player", chosen)
    # Delimiter is a Unicode control-picture sequence unlikely to occur in titles.
    sep = "\u241f"
    data = run(*args, "metadata", "--format", sep.join(["{{status}}","{{title}}","{{artist}}","{{mpris:artUrl}}","{{mpris:length}}","{{position}}"]))
    parts = (data or "").split(sep, 5)
    if len(parts)!=6:
        return {"player": chosen, "playing": run(*args,"status")=="Playing", "title": "", "artist": "", "art": "", "duration": 0, "position": 0}
    playing, title, artist, art, length, position = parts
    parsed = urlparse(art)
    # No remote artwork fetches or external URL launches.
    artwork = ""
    if parsed.scheme == "file" and not parsed.netloc:
        p = pathlib.Path(unquote(parsed.path))
        if p.is_file(): artwork = p.as_uri()
    return {"player": chosen, "playing": playing=="Playing", "title":title,
            "artist":artist, "art":artwork, "duration":max(0,number(length,0)/1e6),
            "position":max(0,number(position,0)/1e6)}

def snapshot():
    methods=(system,audio,brightness,wifi,bluetooth,media)
    info={}
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(methods)) as pool:
        for method, future in zip(methods, [pool.submit(m) for m in methods]):
            try: info.update(future.result())
            except Exception: pass
    return info

def act(args):
    action=args[0]
    # Strict command allowlist, no shell, no arbitrary execution.
    if action == "volume": cmd=("wpctl","set-volume","@DEFAULT_AUDIO_SINK@",f"{max(0,min(100,int(args[1])))}%")
    elif action == "mute": cmd=("wpctl","set-mute","@DEFAULT_AUDIO_SINK@","toggle")
    elif action == "brightness":
        val=max(5,min(100,int(args[1])))
        device=brightness()["backlight"]
        if not device: return "Backlight device unavailable"
        cmd=("brightnessctl","-d",device,"set",f"{val}%")
    elif action == "wifi" and args[1] in ("on","off"): cmd=("nmcli","radio","wifi",args[1])
    elif action == "bluetooth" and args[1] in ("on","off"): cmd=("bluetoothctl","power",args[1])
    elif action == "media" and args[1] in ("previous","play-pause","next"):
        player=args[2]
        if player not in (run("playerctl","-l") or "").splitlines(): return "Player is no longer available"
        cmd=("playerctl","--player",player,args[1])
    elif action == "seek":
        player=args[2]
        if player not in (run("playerctl","-l") or "").splitlines(): return "Player is no longer available"
        cmd=("playerctl","--player",player,"position",str(max(0,float(args[1]))))
    else: return "Unsupported control"
    return "" if run(*cmd, timeout=3) is not None else "Control not available or permission denied"

if __name__=="__main__":
    try:
        if len(sys.argv)==2 and sys.argv[1]=="snapshot": output=snapshot()
        elif len(sys.argv)>=3 and sys.argv[1]=="act": output={"error":act(sys.argv[2:])}
        else: output={"error":"Invalid request"}
    except (ValueError,IndexError,TypeError,OverflowError): output={"error":"Invalid control value"}
    print(json.dumps(output,ensure_ascii=True,allow_nan=False))
ROBIN_DATA_PY

cat > "$stage/make-icons.py" <<'ROBIN_MAKE_ICONS_PY'
from pathlib import Path
import sys
root=Path(sys.argv[1]);root.mkdir(parents=True,exist_ok=True)
# Drawn as fixed 24px geometric glyphs. Every state uses the same stroke weight.
icons={
"mark":'<path d="M3 15 10 8l4 4 6-6M3 20l7-7 4 4 6-6"/><path d="M17 6h3v3"/>',
"close":'<path d="m6 6 12 12M18 6 6 18"/>',
"calendar":'<rect x="4" y="5.5" width="16" height="15" rx="2.5"/><path d="M8 3.5v4M16 3.5v4M4 10h16M8 14h2m4 0h2m-8 3h2"/>',
"music":'<path d="M9 18V6l10-2v12M9 9l10-2"/><ellipse cx="6" cy="18" rx="3" ry="2.3"/><ellipse cx="16" cy="16" rx="3" ry="2.3"/>',
"previous":'<path d="M5 5v14M18 5 8 12l10 7Z"/>',
"next":'<path d="M19 5v14M6 5l10 7-10 7Z"/>',
"play":'<path d="m8 5 12 7-12 7Z"/>',
"pause":'<path d="M9 5v14M15 5v14" stroke-width="3.3"/>',
"wifi":'<path d="M3 9a14 14 0 0 1 18 0M6.2 12.6a9 9 0 0 1 11.6 0M9.4 16.1a4 4 0 0 1 5.2 0"/><circle cx="12" cy="19.2" r=".7" fill="currentColor"/>',
"bluetooth":'<path d="m7 7 10 10-5 4V3l5 4L7 17"/>',
"volume":'<path d="M4 9v6h4l5 4V5L8 9ZM16 9a4 4 0 0 1 0 6M18.5 6a8 8 0 0 1 0 12"/>',
"sun":'<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4m10.6 10.6 1.4 1.4m0-13.4-1.4 1.4M6.7 17.3l-1.4 1.4"/>',
"left":'<path d="m14 6-6 6 6 6"/>',
"right":'<path d="m10 6 6 6-6 6"/>',
"bolt":'<path d="m13 2-8 12h6l-1 8 9-12h-7Z"/>',
}
for name,paths in icons.items():
    for variant,color in (("ice","#D7F1FF"),("ink","#143C58"),("muted","#7E9CB4")):
        svg=f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" color="{color}"><g fill="none" stroke="{color}" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">{paths}</g></svg>'
        (root/(name+"-"+variant+".svg")).write_text(svg)
ROBIN_MAKE_ICONS_PY

base64 -d <<'ROBIN_ICON_ASSETS' | tar -xzf - -C "$stage"
H4sIAHhGEGsC/+29B1TTy9b/HVoIvfcWmoIUQ+8SehOkSkd6710QCB2RLooIKL0KUgIIiCiCgALSq42mdEQUFcT8E8s53uPzvuc5
3sdjzr3ZCzK/BNa4Btd89sx39uztYufl6XfU1j3Awd/Ly99ZwMXOQdDb0wnwf2kQpIlDIJ9ayPetkJD4b8+fPxcSFhGSAIAhgL/B
Avz8bXyR/zzgv9PO6uqokRAyEiIfSTTUlfWRrTrqG4SDfLUVUQpANrd1jxuqIBCIyZeIiZeIyW3Uw+QWYmT30/M2ogOBGN9CTL1C
oPNAI5d13ZAN1F9fxwBwcFlEFUox0I4LsfmRvohawlsAACw2DWUFw+CZjUumpNEQYryzedCs/afNAmna2tyUJ0oqOzt4OPcjT7mX
riR1ENPoxSxcmcNKuwnVqSHvFRDB9dXhTTMqJ/YVVgLn6PI5Y8WYKfieK2+jEB2gq9KV4TkXYFHe2kLp/CpPsXqAhjF/o89n5KSi
MyxDd2RnLgbIc/Jwj9aDYkrqPWVCmgrAOJm07ysx9f2cZtkMqLQtdncBaERIpK8nMC3lsr70jUj/R4/m+cw0mQg4H1duCgAHTrLr
1AzqG3MeHuWmTDtzJCP9/LkdXcV7mTx1FZPXn+7V4msYjuqLKzIwOTRmvjeYpAhQsDUWF1e2tiMRd7Ypehpv8/rIvQoW1tSKSBZz
9tqSOMuG8m4yM5WKJXqTyTo20NTRZJHwo6zJWcBsqrRzT1B/Mg0VHeUaResoAMbQylz+yH9Pt7+f/2Ji3/FfVBTDf3TjP7WsCZWM
CZWsCbWMMfKBWtIU+QlAxBEAhdLIGgOMjNB5oDSHl2i/4b+SyABNOx6uDc6P9NV5nHoXyX/mr/zfIO0EE6sU+I+u7Hdcl+4ByGcM
X+G+dy2CTueZotdsrHfXqbhEns6zb9UB6qz5PFS4iXdBkbaGhIs0lbDCXPa0E+UMogDFAfBwUqukgo3s6Vgz6NyRx4qNfRcU2It1
CqwyqmBXTjWdLw4Lo3Gm0Qxh1dkD3C87v6HGV8yYuaesSVKBXfKk2G3XEDpz9eabDJpiWqpyWoe0mf5ifnOoq1hJwFwGPNDvgbHo
mLitsEayl42oeaykUWvbwCl2nYbDTkKa5GXMKTNp55XPalt2bL6pTeY64sLLVJCUXG92/0OFrzKN+jV7O23ciQnrZNqJvTAX1cM+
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
j4b6z+Q2Yvrlp4eXiOnNLyrQ1AEqHAjNB0qndvbx7/zP5jp+jWrIDR/6Q30R87bwfhP/Y7xB2QkmNudls9tC3F595M/Kh7v+6DSn
PJ8jt0AaqZKaGvbW2jwlcXrFWS36lRSK1BeUMwdwagRd4fK03Mdnknco39b1275IvWjjfjEO5w4oVyO+Enyo2/CsBnl25dzS5acO
Z4zVKhlPrM0cV0x6M8yhRH2hyVnJTG/rPRR4s0FD+vYOR/zV8MNnX6fjebMxJIBusCsU7jLNv1eCQKKUF8uxPON54OSxnGfHmkoP
NXm+lxkmUL5J+/5NMDdFgvMOpI46MkF8K/DYKxGOxuqKs2HVce6cmm5j6pmBA9PKrub7Vu7xWafgYg1v2XPVRc3Et/K2l+rAmzWH
U6VCZX0oTENlgwXuWskrvhxWSn5yqUTiXXWRM1Yvz4wP7yPAiVHCmh0GFyYMr/85/P8ZGtCfn/9+x38hiBiG/+in/xhTyRjTynyJ
/0GFAMmaUCgbAYyMyGVPcmlooDrkMyKHWqPhQM+xjMp/y3+Na0NuZDhM+FhA8r/cV6+UDQmS/4e/8D/LHMV/FSZs+O7cxyw3laq8
gkgiVRa1TSfCsjRc9daaCt4RSOY0Xh5xutRcoJ5c9apPG49fnrX3/nVYafrjgKgF9aB9ySVe8Q+iR+3O0+/iPvCzlTLk8tE7XqzI
WGHiJPW8iunqcHrhPXN1UhGb1jA7/tRNTxPlE+ai7NXLJd7gg6QoxwxSb/rFl6NbXIc3jCMfqQGx2CW4QJUd7J5sNyOXuNOKCFtw
0q5jvQ+KQnqB5+6PX0oM0UFv4r3fDlahBcFDL5nUQ/Mft+U1nSEubhITc0IYK05EztMbRc1fey+u7uF2XWZ2bo7uwWXd/aEk30XF
B6VuTmfeZfhs2mjfKr5v98CU+8HCpsXH12SaArgdbRXDbg2vGTuqaQZALio5HzXpvFmJjrE317tg/ADa8/+naEB/zn+JP/JfVEwI
w3+0039QMT8NsLyGM7lNYTkNfhdvIF/Dc1ESkFFlJQz5o5w6AAIBQ8v4H8+V4vff8J+D9xrx8SE3HGUGLOBf7qtWsOEtkv+CX+M/
ZymjwcTKJLgKyL+S31pjgGo0Ube0x+OecrUpXGLa7mpzpgsOFha61QmGyT0qRmNVnQuFYy9hnQtPsY+0i9/FUfUS7ZFLa3U8s1KX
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
ROBIN_ICON_ASSETS

python3 -m py_compile "$stage/data.py"
if [[ -d "$src" ]]; then mv -- "$src" "$stage.previous"; fi
if ! mv -- "$stage" "$src"; then
    [[ ! -d "$stage.previous" ]] || mv -- "$stage.previous" "$src"
    exit 1
fi
rm -rf -- "$stage.previous"
trap - EXIT
nohup "${qsenv[@]}" qs -p "$qml" >"$log" 2>&1 </dev/null 9>&- &
pid=$!
for ((n=0;n<65;n++)); do
    if ready; then echo "Robin summoned. Esc or click outside to retract."; exit; fi
    kill -0 "$pid" 2>/dev/null || break
    sleep .12
done
kill "$pid" 2>/dev/null || true
echo "Robin could not start. Log:" >&2
tail -n 80 "$log" >&2
exit 1
