//@ pragma ShellId robin-summon-preview
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Mpris

ShellRoot {
    id: root
    property bool summoned: false
    property int page: 1
    property date now: new Date()
    property var stats: ({})
    property color ink: "#f7e6df"
    property color muted: "#b6a0a0"
    property color accent: "#e7a6b5"
    property color deep: "#20181e"
    property color surface: "#30222a"
    property color edge: "#6c4455"
    property var player: {
        const players = Mpris.players.values
        for (let i = 0; i < players.length; i++)
            if (players[i].isPlaying) return players[i]
        return players.length ? players[0] : null
    }

    function openPage(index) {
        page = Math.max(0, Math.min(2, index))
        summoned = true
        now = new Date()
        if (!statusProcess.running) statusProcess.running = true
        Hyprland.refreshWorkspaces()
    }
    function closeShell() { summoned = false }
    function toggleShell() {
        if (summoned) closeShell()
        else openPage(1)
    }
    function refresh() {
        if (summoned && !statusProcess.running) statusProcess.running = true
    }
    function pct(value) { return value === null || value === undefined ? "—" : Math.round(value) + "%" }
    function workspace(number) {
        const workspaces = Hyprland.workspaces.values
        for (let i = 0; i < workspaces.length; i++)
            if (workspaces[i].id === number) return workspaces[i]
        return null
    }
    function switchWorkspace(number) {
        const ws = workspace(number)
        if (ws) ws.activate()
        else if (Hyprland.usingLua)
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + JSON.stringify(String(number)) + " })")
        else Hyprland.dispatch("workspace " + number)
        closeShell()
    }
    function launcher() {
        closeShell()
        Quickshell.execDetached(["sh", "-c", "if command -v vicinae >/dev/null 2>&1; then exec vicinae open; elif command -v rofi >/dev/null 2>&1; then exec rofi -show drun; fi"])
    }
    function volume(step) {
        if (stats.volume === null || stats.volume === undefined) return
        Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", step])
        refreshLater.restart()
    }

    IpcHandler {
        target: "robin"
        function toggle(): void { root.toggleShell() }
        function show(): void { root.openPage(1) }
        function hide(): void { root.closeShell() }
        function navigation(): void { root.openPage(0) }
        function system(): void { root.openPage(2) }
        function status(): string { return root.summoned ? "open" : "hidden" }
        function quit(): void { Qt.quit() }
    }
    Timer { interval: 1000; running: root.summoned; repeat: true; onTriggered: root.now = new Date() }
    Timer { interval: 3500; running: root.summoned; repeat: true; onTriggered: root.refresh() }
    Timer { id: refreshLater; interval: 450; onTriggered: root.refresh() }
    Process {
        id: statusProcess
        command: ["python3", Quickshell.shellDir + "/status.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.stats = JSON.parse(text) }
                catch (error) { console.warn("Robin snapshot:", error) }
            }
        }
    }

    component Caption: Text {
        color: root.muted
        font.family: "sans-serif"
        font.pixelSize: 11
        font.letterSpacing: 1.8
    }
    component Copy: Text {
        color: root.ink
        font.family: "sans-serif"
        font.pixelSize: 15
        elide: Text.ElideRight
    }
    component RobinButton: Button {
        id: action
        implicitHeight: 38
        implicitWidth: 84
        font.family: "sans-serif"
        font.pixelSize: 13
        focusPolicy: Qt.StrongFocus
        contentItem: Text {
            text: action.text
            color: action.highlighted ? root.deep : root.ink
            opacity: action.enabled ? 1 : 0.35
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font: action.font
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 10
            color: action.highlighted ? root.accent : action.hovered ? "#4d3340" : "#3b2833"
            border.color: action.activeFocus ? root.accent : "transparent"
            Behavior on color { ColorAnimation { duration: 170 } }
        }
    }
    component Header: Button {
        id: header
        property string heading: ""
        property string detail: ""
        property string section: ""
        property bool selected: false
        implicitHeight: 68
        contentItem: Item {
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 14
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 11
                    color: header.selected ? root.accent : "#422936"
                    Text {
                        anchors.centerIn: parent
                        text: header.section
                        color: header.selected ? root.deep : root.accent
                        font.pixelSize: 12
                        font.bold: true
                    }
                    Behavior on color { ColorAnimation { duration: 190 } }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Caption { text: header.heading; Layout.fillWidth: true }
                    Copy { text: header.detail; font.pixelSize: 17; Layout.fillWidth: true }
                }
                Text {
                    text: header.selected ? "−" : "+"
                    color: root.accent
                    font.pixelSize: 24
                }
            }
        }
        background: Rectangle {
            radius: 18
            color: header.selected ? "#3c2833" : "#291e26"
            border.color: header.selected || header.hovered || header.activeFocus ? root.accent : root.edge
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }
    component Meter: Item {
        id: meter
        property string label: ""
        property var value: null
        implicitHeight: 46
        RowLayout {
            anchors.fill: parent
            spacing: 10
            Copy { text: meter.label; Layout.preferredWidth: 65; font.pixelSize: 13 }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: "#4b303e"
                Rectangle {
                    height: parent.height
                    width: meter.value === null || meter.value === undefined ? 0 : parent.width * Math.max(0, Math.min(100, meter.value)) / 100
                    radius: 3
                    color: root.accent
                    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }
            }
            Copy { text: root.pct(meter.value); Layout.preferredWidth: 42; horizontalAlignment: Text.AlignRight }
        }
    }

    PanelWindow {
        id: panel
        // Single laptop preview: focused monitor if available, otherwise the first screen.
        screen: {
            const screens = Quickshell.screens
            const focused = Hyprland.focusedMonitor
            for (let i = 0; i < screens.length; i++)
                if (focused && screens[i].name === focused.name) return screens[i]
            return screens.length ? screens[0] : null
        }
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "robin-summon-preview"
        WlrLayershell.keyboardFocus: root.summoned ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        visible: root.summoned || scene.reveal > 0.001
        onVisibleChanged: {
            if (visible && root.summoned)
                Qt.callLater(function() { scene.forceActiveFocus() })
        }

        FocusScope {
            id: scene
            anchors.fill: parent
            focus: true
            property real reveal: root.summoned ? 1 : 0
            Behavior on reveal { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Keys.onEscapePressed: event => { root.closeShell(); event.accepted = true }
            Rectangle {
                anchors.fill: parent
                color: "#160e13"
                opacity: scene.reveal * 0.46
                MouseArea { anchors.fill: parent; onClicked: root.closeShell() }
            }

            Item {
                id: composition
                width: Math.min(1350, scene.width - 40)
                x: (scene.width - width) / 2
                y: 22 - (1 - scene.reveal) * 28
                height: 540
                opacity: scene.reveal
                enabled: root.summoned

                RowLayout {
                    id: ribbon
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 68
                    spacing: 12
                    Header {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        section: "01"
                        heading: "NAVIGATE"
                        detail: Hyprland.focusedWorkspace ? "Workspace " + Hyprland.focusedWorkspace.name : "Workspaces"
                        selected: root.page === 0
                        onClicked: root.page === 0 ? root.closeShell() : root.openPage(0)
                    }
                    Header {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1.3
                        Layout.fillHeight: true
                        section: "02"
                        heading: Qt.formatDate(root.now, "dddd · dd MMM").toUpperCase()
                        detail: Qt.formatTime(root.now, "HH:mm") + (root.player && root.player.isPlaying ? "  ·  " + root.player.trackTitle : "")
                        selected: root.page === 1
                        onClicked: root.page === 1 ? root.closeShell() : root.openPage(1)
                    }
                    Header {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        section: "03"
                        heading: "SYSTEM"
                        detail: (root.stats.network || "Status") + "   ·   " + root.pct(root.stats.battery)
                        selected: root.page === 2
                        onClicked: root.page === 2 ? root.closeShell() : root.openPage(2)
                    }
                }

                Rectangle {
                    id: body
                    readonly property real desiredWidth: root.page === 1 ? 650 : 385
                    width: Math.min(composition.width, desiredWidth)
                    x: root.page === 0 ? 0 : root.page === 2 ? composition.width - width : (composition.width - width) / 2
                    y: ribbon.height + 12
                    height: Math.max(0, Math.min(root.page === 1 ? 380 : root.page === 0 ? 310 : 335, scene.height - composition.y - y - 16))
                    radius: 22
                    color: root.deep
                    border.color: root.edge
                    clip: true
                    Behavior on x { NumberAnimation { duration: 290; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 290; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 290; easing.type: Easing.OutCubic } }
                    MouseArea { anchors.fill: parent } // keep panel clicks inside

                    Loader {
                        anchors.fill: parent
                        anchors.margins: 18
                        sourceComponent: root.page === 0 ? navigation : root.page === 1 ? dashboard : systemPanel
                    }
                }
            }
        }
    }

    Component {
        id: navigation
        ColumnLayout {
            spacing: 12
            Caption { text: "WORKSPACES" }
            GridLayout {
                Layout.fillWidth: true
                columns: 5
                rowSpacing: 6
                columnSpacing: 6
                Repeater {
                    model: 10
                    RobinButton {
                        required property int index
                        Layout.fillWidth: true
                        implicitWidth: 40
                        text: (index < 9 ? "0" : "") + (index + 1)
                        highlighted: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === index + 1
                        onClicked: root.switchWorkspace(index + 1)
                    }
                }
            }
            Caption { text: "CURRENT WINDOW" }
            Copy {
                Layout.fillWidth: true
                text: Hyprland.activeToplevel ? (Hyprland.activeToplevel.title || "Application") : "Desktop"
                wrapMode: Text.Wrap
                maximumLineCount: 2
            }
            Item { Layout.fillHeight: true }
            RobinButton {
                Layout.fillWidth: true
                highlighted: true
                text: "Open application launcher   ↗"
                onClicked: root.launcher()
            }
            Caption { text: "ESC  ·  DISMISS" }
        }
    }

    Component {
        id: dashboard
        RowLayout {
            spacing: 18
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 245
                Layout.fillWidth: true
                radius: 15
                color: "#38232e"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8
                    Caption { text: "NOW PLAYING" }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.max(0, Math.min(164, parent.width - 12, parent.height - 4))
                            height: width
                            radius: width / 2
                            color: "#231820"
                            border.color: root.accent
                            border.width: 1
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.84
                                height: width
                                radius: width / 2
                                color: "#583647"
                                border.color: "#b5748e"
                                Image {
                                    anchors.centerIn: parent
                                    width: parent.width * 0.78
                                    height: width
                                    source: root.player ? root.player.trackArtUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "♫"
                                    font.pixelSize: 46
                                    color: root.accent
                                    visible: !root.player || !root.player.trackArtUrl
                                }
                            }
                        }
                    }
                    Copy { text: root.player ? root.player.trackTitle || "Unknown track" : "Nothing playing"; Layout.fillWidth: true; font.pixelSize: 18 }
                    Copy { text: root.player ? root.player.trackArtist || root.player.identity : "Open a media player"; Layout.fillWidth: true; color: root.muted; font.pixelSize: 12 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        RobinButton { Layout.fillWidth: true; Layout.preferredWidth: 38; text: "‹‹"; enabled: !!(root.player && root.player.canGoPrevious); onClicked: root.player.previous() }
                        RobinButton { Layout.fillWidth: true; Layout.preferredWidth: 70; highlighted: true; text: root.player && root.player.isPlaying ? "Pause" : "Play"; enabled: !!(root.player && root.player.canTogglePlaying); onClicked: root.player.togglePlaying() }
                        RobinButton { Layout.fillWidth: true; Layout.preferredWidth: 38; text: "››"; enabled: !!(root.player && root.player.canGoNext); onClicked: root.player.next() }
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 295
                spacing: 12
                Caption { text: "TODAY" }
                Text {
                    text: Qt.formatDate(root.now, "dd")
                    color: root.accent
                    font.family: "serif"
                    font.pixelSize: 56
                    lineHeight: 0.8
                }
                Copy { text: Qt.formatDate(root.now, "MMMM yyyy"); font.pixelSize: 20 }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 7
                    rowSpacing: 3
                    columnSpacing: 3
                    Repeater {
                        model: ["M", "T", "W", "T", "F", "S", "S"]
                        Text {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            color: root.muted
                            font.pixelSize: 11
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                    Repeater {
                        model: 42
                        Rectangle {
                            required property int index
                            property int offset: (new Date(root.now.getFullYear(), root.now.getMonth(), 1).getDay() + 6) % 7
                            property int day: index - offset + 1
                            property int maximum: new Date(root.now.getFullYear(), root.now.getMonth() + 1, 0).getDate()
                            property bool valid: day > 0 && day <= maximum
                            property bool today: valid && day === root.now.getDate()
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: 6
                            color: today ? root.accent : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: parent.valid ? parent.day : ""
                                font.pixelSize: 12
                                color: parent.today ? root.deep : root.ink
                            }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                Caption { text: "ESC  ·  RETURN TO DESKTOP" }
            }
        }
    }

    Component {
        id: systemPanel
        ColumnLayout {
            spacing: 8
            Caption { text: "LIVE SYSTEM" }
            Meter { Layout.fillWidth: true; label: "CPU"; value: root.stats.cpu }
            Meter { Layout.fillWidth: true; label: "RAM"; value: root.stats.memory }
            Meter { Layout.fillWidth: true; label: "Battery"; value: root.stats.battery }
            Copy { Layout.fillWidth: true; text: (root.stats.batteryState || "Battery unavailable") + "  ·  " + (root.stats.network || "Network unavailable"); color: root.muted; font.pixelSize: 13 }
            Item { Layout.fillHeight: true }
            Caption { text: "AUDIO   " + root.pct(root.stats.volume) + (root.stats.muted ? "  / MUTED" : "") }
            RowLayout {
                Layout.fillWidth: true
                RobinButton { Layout.fillWidth: true; text: "−"; enabled: root.stats.volume !== undefined && root.stats.volume !== null; onClicked: root.volume("5%-") }
                RobinButton {
                    Layout.fillWidth: true
                    text: root.stats.muted ? "Unmute" : "Mute"
                    enabled: root.stats.volume !== undefined && root.stats.volume !== null
                    onClicked: {
                        Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
                        refreshLater.restart()
                    }
                }
                RobinButton { Layout.fillWidth: true; text: "+"; enabled: root.stats.volume !== undefined && root.stats.volume !== null; onClicked: root.volume("5%+") }
            }
        }
    }
}
