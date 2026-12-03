import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire

ShellRoot {
    id: root

    property bool shown: false
    property bool ready: false
    property string kind: "Volume"
    property bool muted: false
    property real level: 0
    property real visual: muted ? 0 : Math.min(1, level)
    property real reveal: shown ? 1 : 0

    readonly property color accent:
        kind === "Brightness" ? "#A5E1FF" : "#C5B3FF"

    Behavior on reveal {
        NumberAnimation {
            duration: root.shown ? 330 : 240
            easing.type: root.shown ? Easing.OutQuart : Easing.InCubic
        }
    }

    Behavior on visual {
        NumberAnimation {
            duration: 160
            easing.type: Easing.OutCubic
        }
    }

    function display(name, value, mute) {
        kind = name;
        level = value;
        muted = mute;
        shown = true;
        dismiss.restart();
    }

    Timer {
        id: dismiss
        interval: 1400
        onTriggered: root.shown = false
    }

    readonly property var audio:
        Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null

    property real previousVolume: -1
    property bool previousMute: false

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    function syncAudio() {
        if (!audio) return;
        if (ready && previousVolume >= 0 &&
            (Math.abs(audio.volume - previousVolume) > 0.001 ||
             audio.muted !== previousMute)) {
            display("Volume", audio.volume, audio.muted);
        }
        previousVolume = audio.volume;
        previousMute = audio.muted;
    }

    onAudioChanged: {
        previousVolume = -1;
        Qt.callLater(syncAudio);
    }

    Connections {
        target: root.audio
        function onVolumeChanged() { root.syncAudio(); }
        function onMutedChanged() { root.syncAudio(); }
    }

    Timer {
        interval: 1000
        running: true
        onTriggered: {
            root.syncAudio();
            root.ready = true;
        }
    }

    property int previousBrightness: -1

    Process {
        id: brightness
        command: ["brightnessctl", "-m", "-c", "backlight", "info"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                const fields = text.trim().split(",");
                if (fields.length < 5) return;
                const value = parseInt(fields[3]);
                if (isNaN(value)) return;

                if (root.ready && root.previousBrightness >= 0 &&
                    value !== root.previousBrightness)
                    root.display("Brightness", value / 100, false);

                root.previousBrightness = value;
            }
        }
    }

    Timer {
        id: brightnessUpdate
        interval: 45
        onTriggered: {
            if (!brightness.running)
                brightness.running = true;
            else
                restart();
        }
    }

    Process {
        command: ["stdbuf", "-oL", "udevadm", "monitor",
                  "--kernel", "--subsystem-match=backlight"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                if (data.includes("change"))
                    brightnessUpdate.restart();
            }
        }
    }

    PanelWindow {
        anchors.bottom: true
        implicitWidth: 320
        implicitHeight: 100
        margins.bottom: 32
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "robin-pulse"
        focusable: false
        mask: Region {}
        color: "transparent"

        visible: root.shown || root.reveal > 0.001

        Rectangle {
            width: 282
            height: 64
            x: (parent.width - width) / 2
            y: 12 + (1 - root.reveal) * 24
            radius: 23
            color: "#F218162A"
            border.color: "#65586F"
            border.width: 1
            opacity: root.reveal
            scale: 0.82 + 0.18 * root.reveal

            Text {
                x: 22
                y: 12
                text: root.kind
                color: "#EEE9FF"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 22
                y: 10
                text: root.muted ? "Muted" : Math.round(root.level * 100) + "%"
                color: root.accent
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }

            Row {
                x: 22
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 13
                spacing: 3

                Repeater {
                    model: 24

                    Rectangle {
                        required property int index
                        property real fill:
                            Math.max(0, Math.min(1, root.visual * 24 - index))

                        width: 7
                        height: 7 + fill * 7
                        radius: 3
                        anchors.bottom: parent.bottom
                        color: fill > 0.01 ? root.accent : "#393348"
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "robinPulse"
        function preview(): void {
            root.display("Volume", 0.72, false);
        }
    }
}
