import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root
    property bool shown: false
    property var entries: []
    property string filterMode: "All"
    property string query: ""
    property int selection: 0
    property var preview: ({})
    property string statusText: ""
    property string actionKind: ""
    property string requestKey: ""
    property string previewKey: ""
    readonly property string helper: Quickshell.shellDir + "/backend.py"
    readonly property color base: "#fcecf3"
    readonly property color surface: "#f8dce8"
    readonly property color edge: "#dab0c3"
    readonly property color ink: "#32212b"
    readonly property color muted: "#775967"
    readonly property color accent: "#9e3f69"
    FontLoader { id: displayRegular; source: "rose-theme/NotoSansDisplay-Regular.ttf" }
    FontLoader { id: displayBold; source: "rose-theme/NotoSansDisplay-Bold.ttf" }
    readonly property string uiFont: displayRegular.status === FontLoader.Ready ? displayRegular.name : "sans-serif"
    readonly property var filtered: entries.filter(function(e) {
        const q = query.trim().toLowerCase()
        return (filterMode === "All" || (filterMode === "Pinned" && e.pinned) ||
                (filterMode === "Text" && e.kind === "text") ||
                (filterMode === "Images" && e.kind === "image")) &&
                (!q || e.title.toLowerCase().indexOf(q) !== -1)
    })
    readonly property var current: filtered.length > selection && selection >= 0 ? filtered[selection] : null
    onFilteredChanged: {
        selection = Math.max(0, Math.min(selection, filtered.length - 1))
        queuePreview()
    }
    onCurrentChanged: queuePreview()

    function openPanel() {
        closeTimer.stop()
        shown = true
        filterMode = "All"
        search.text = ""
        selection = 0
        statusText = ""
        preview = ({})
        refresh()
        queuePreview()
        focusTimer.restart()
    }
    function closePanel() {
        if (!shown) return
        shown = false
        closeTimer.restart()
    }
    function refresh() {
        if (!listProc.running) listProc.running = true
    }
    function moveBy(delta) {
        if (!filtered.length) return
        selection = Math.max(0, Math.min(filtered.length - 1, selection + delta))
        list.positionViewAtIndex(selection, ListView.Contain)
    }
    function queuePreview() {
        if (!shown || !current) { preview = ({}); return }
        if (preview.key !== current.key) preview = ({})
        previewTimer.restart()
    }
    function loadPreview() {
        if (!shown || !current || previewProc.running) return
        previewKey = current.key
        previewProc.command = ["python3", helper, "preview", previewKey]
        previewProc.running = true
    }
    function perform(kind) {
        if (!current || actionProc.running) return
        statusText = ""
        actionKind = kind
        requestKey = current.key
        actionProc.command = ["python3", helper, kind, requestKey]
        actionProc.running = true
    }

    IpcHandler {
        target: "clipboard"
        function ping(): string { return "aer-clip-ready" }
        function toggle() { if (root.shown) root.closePanel(); else root.openPanel() }
        function show() { root.openPanel() }
        function hide() { root.closePanel() }
        function stop() { Qt.quit() }
    }
    Timer { id: closeTimer; interval: 270; onTriggered: { root.entries = []; root.preview = ({}); search.text = ""; root.statusText = "" } }
    Timer { id: focusTimer; interval: 55; onTriggered: search.forceActiveFocus() }
    Timer { id: previewTimer; interval: 85; onTriggered: root.loadPreview() }
    Process {
        id: listProc
        command: ["python3", root.helper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.shown) return
                try {
                    const reply = JSON.parse(text)
                    if (reply.error) root.statusText = reply.error
                    else root.entries = reply.items || []
                } catch (_) { root.statusText = "Could not read clipboard history." }
            }
        }
    }
    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const reply = JSON.parse(text)
                    if (root.shown && root.current && root.current.key === root.previewKey) {
                        root.preview = reply.error ? ({key: root.previewKey, text: reply.error}) : reply
                    }
                } catch (_) {}
            }
        }
        onExited: {
            if (root.shown && root.current && root.previewKey !== root.current.key)
                previewTimer.restart()
        }
    }
    Process {
        id: actionProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const reply = JSON.parse(text)
                    if (reply.error) { root.statusText = reply.error; return }
                    if (root.actionKind === "copy") root.closePanel()
                    else { root.statusText = root.actionKind === "pin" ? "Pinned locally" : "History updated"; root.refresh() }
                } catch (_) { root.statusText = "Clipboard operation failed." }
            }
        }
    }

    PanelWindow {
        id: popup
        visible: root.shown || closeTimer.running
        anchors { top: true }
        margins.top: 64
        implicitWidth: Math.min(850, screen ? screen.width - 32 : 850)
        implicitHeight: Math.min(526, screen ? screen.height - 96 : 526)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "aer-clipboard"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle {
            id: card
            width: parent.width - 16; height: parent.height - 28
            x: 8
            y: root.shown ? 14 : 0
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.97
            transformOrigin: Item.Top
            radius: 23
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#fff5f9" }
                GradientStop { position: 0.52; color: "#fce8f1" }
                GradientStop { position: 1.0; color: "#f2bfd6" }
            }
            border.color: "#e4abc6"; border.width: 1
            clip: true
            Behavior on opacity { NumberAnimation { duration: root.shown ? 230 : 170; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutQuart } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutQuart } }
            Keys.onEscapePressed: root.closePanel()

            // Full-bleed artwork sits *under* the interface; there is no character rail.
            Item {
                id: art
                anchors.fill: parent
                clip: true
                property real bob: 0
                Image {
                    id: robin
                    source: "rose-theme/robin.png"
                    width: parent.width * 0.76
                    height: parent.height - 14
                    x: parent.width * 0.74 - width / 2 + (root.shown ? 0 : 32)
                    y: 9 + art.bob
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    opacity: root.shown ? 0.94 : 0
                    Behavior on opacity { NumberAnimation { duration: 390; easing.type: Easing.OutCubic } }
                    Behavior on x { NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
                }
                // A continuous rose/black veil blends the cutout into the panel, instead of a separate frame.
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#f2fff5f9" }
                        GradientStop { position: 0.37; color: "#e6fff2f7" }
                        GradientStop { position: 0.54; color: "#9afce6ef" }
                        GradientStop { position: 0.78; color: "#18ffe3ed" }
                        GradientStop { position: 1; color: "#80f7d5e3" }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#24fff6fa" }
                        GradientStop { position: 0.28; color: "#00fff6fa" }
                        GradientStop { position: 0.68; color: "#10fff6fa" }
                        GradientStop { position: 1; color: "#adfce7f0" }
                    }
                }
                SequentialAnimation on bob {
                    running: root.shown
                    loops: Animation.Infinite
                    NumberAnimation { to: -3; duration: 1800; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0; duration: 1800; easing.type: Easing.InOutSine }
                }
            }

            ColumnLayout {
                id: content
                anchors.left: parent.left; anchors.leftMargin: 22
                anchors.right: parent.right; anchors.rightMargin: 22
                anchors.top: parent.top; anchors.topMargin: 19
                anchors.bottom: parent.bottom; anchors.bottomMargin: 17
                spacing: 13

                RowLayout {
                    Layout.fillWidth: true; spacing: 11
                    Text {
                        text: "Clipboard"; color: root.ink
                        font.family: root.uiFont; font.pixelSize: 25; font.weight: Font.DemiBold
                    }
                    Text {
                        text: root.entries.length + " items"; color: root.muted
                        font.family: root.uiFont; font.pixelSize: 12; font.weight: Font.Normal
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Item { Layout.fillWidth: true }
                }
                Rectangle {
                    Layout.preferredWidth: content.width * 0.62; Layout.preferredHeight: 45
                    Layout.alignment: Qt.AlignLeft
                    radius: 12; color: "#d9fff9fc"
                    border.color: search.activeFocus ? "#b7507a" : "#dcb0c4"
                    Behavior on border.color { ColorAnimation { duration: 120 } }
                    Item {
                        width: 21; height: 21
                        anchors.left: parent.left; anchors.leftMargin: 13; anchors.verticalCenter: parent.verticalCenter
                        Rectangle { width: 13; height: 13; x: 1; y: 1; radius: 7; color: "transparent"; border.color: root.accent; border.width: 1.6 }
                        Rectangle { width: 8; height: 1.6; x: 11; y: 14; color: root.accent; rotation: 45; transformOrigin: Item.Left }
                    }
                    TextField {
                        id: search
                        anchors.left: parent.left; anchors.leftMargin: 43
                        anchors.right: parent.right; anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        height: parent.height; background: null; padding: 0
                        color: root.ink; placeholderText: "Search your history"; placeholderTextColor: "#8b6376"
                        selectionColor: "#a94d76"; selectedTextColor: "#ffffff"
                        font.family: root.uiFont; font.pixelSize: 14; font.weight: Font.Medium
                        onTextChanged: { root.query = text; root.selection = 0 }
                        Keys.onDownPressed: root.moveBy(1)
                        Keys.onUpPressed: root.moveBy(-1)
                        Keys.onReturnPressed: root.perform("copy")
                        Keys.onEnterPressed: root.perform("copy")
                        Keys.onEscapePressed: root.closePanel()
                        Keys.onPressed: function(event) {
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
                                if(root.current) root.perform(root.current.pinned ? "unpin" : "pin")
                                event.accepted = true
                            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Delete) {
                                root.perform("delete"); event.accepted = true
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: ["All", "Pinned", "Text", "Images"]
                        Rectangle {
                            required property string modelData
                            Layout.preferredWidth: tabText.implicitWidth + 28
                            Layout.preferredHeight: 32
                            radius: 10
                            color: root.filterMode === modelData ? "#f2c4d9" : (tabMouse.containsMouse ? "#f9dfeb" : "transparent")
                            Behavior on color { ColorAnimation { duration: 135 } }
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
                                anchors.bottomMargin: 4; height: 2; width: root.filterMode === modelData ? 13 : 0; radius: 1
                                color: root.accent
                                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                id: tabText; anchors.centerIn: parent; anchors.verticalCenterOffset: -1
                                text: modelData; color: root.filterMode === modelData ? root.accent : root.muted
                                font.family: root.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold
                            }
                            MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { root.filterMode = modelData; root.selection = 0; search.forceActiveFocus() } }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                RowLayout {
                    spacing: 12
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Rectangle {
                        Layout.preferredWidth: content.width * 0.46
                        Layout.fillHeight: true
                        color: "#66fff9fc"; radius: 12; clip: true
                        ListView {
                            id: list
                            anchors.fill: parent; anchors.margins: 5
                            spacing: 4; clip: true
                            model: root.filtered; currentIndex: root.selection
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                                contentItem: Rectangle { implicitWidth: 3; radius: 2; color: "#c98aa7"; opacity: 0.85 }
                            }
                            delegate: Rectangle {
                                id: entry
                                required property var modelData
                                required property int index
                                width: list.width - 5; height: 52; radius: 10
                                color: root.selection === index ? "#eaf3c9dd" : (entryMouse.containsMouse ? "#d9fce0ec" : "#aafff6fa")
                                Behavior on color { ColorAnimation { duration: 120 } }
                                border.width: 1
                                border.color: root.selection === index ? "#d185a7" : "transparent"
                                Behavior on border.color { ColorAnimation { duration: 120 } }
                                Rectangle {
                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                    height: root.selection === index ? 23 : 0; width: 3; radius: 2; color: root.accent
                                    Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                }
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 9; spacing: 9
                                    Rectangle {
                                        Layout.preferredWidth: 32; Layout.preferredHeight: 32
                                        radius: 9; color: modelData.kind === "image" ? "#f4cce0" : "#f4cfdf"
                                        Text {
                                            anchors.centerIn: parent; text: modelData.kind === "image" ? "▧" : (modelData.kind === "binary" ? "· ·" : "Aa")
                                            color: root.accent; font.family: root.uiFont; font.pixelSize: modelData.kind === "image" ? 18 : 12; font.weight: Font.DemiBold
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title; textFormat: Text.PlainText; color: root.ink
                                            font.family: root.uiFont; font.pixelSize: 14; font.weight: Font.Medium
                                            elide: Text.ElideRight; maximumLineCount: 1
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.pinned ? "Pinned" : (modelData.kind === "image" ? "Image" : (modelData.kind === "binary" ? "File / binary" : "Text"))
                                            font.family: root.uiFont; font.pixelSize: 11
                                            color: modelData.pinned ? root.accent : root.muted
                                        }
                                    }
                                }
                                MouseArea {
                                    id: entryMouse; anchors.fill: parent; hoverEnabled: true
                                    onClicked: { root.selection = index; search.forceActiveFocus() }
                                    onDoubleClicked: { root.selection = index; root.perform("copy") }
                                }
                            }
                        }
                        Text {
                            anchors.centerIn: parent; visible: root.filtered.length === 0
                            text: root.query ? "No matching items" : (listProc.running ? "Loading…" : "No items yet")
                            color: root.muted; font.family: root.uiFont; font.pixelSize: 13
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        color: "#55fff8fb"; radius: 12; clip: true
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 13; spacing: 10
                            RowLayout {
                                Text { text: "Preview"; color: root.ink; font.family: root.uiFont; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Item { Layout.fillWidth: true }
                                Text { text: root.preview.size !== undefined ? (root.preview.size > 1024 ? (root.preview.size / 1024).toFixed(1) + " KB" : root.preview.size + " B") : ""; color: root.muted; font.family: root.uiFont; font.pixelSize: 11 }
                            }
                            Rectangle {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                radius: 10; clip: true
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: "#ddfff8fc" }
                                    GradientStop { position: 0.48; color: "#aafff1f7" }
                                    GradientStop { position: 1; color: "#99ffedf5" }
                                }
                                Image {
                                    anchors.fill: parent; anchors.margins: 8
                                    source: root.preview.image || ""; visible: source.toString() !== ""
                                    fillMode: Image.PreserveAspectFit; sourceSize.width: 900; sourceSize.height: 900
                                    asynchronous: true; cache: false
                                }
                                ScrollView {
                                    anchors.fill: parent; anchors.margins: 10
                                    visible: !root.preview.image
                                    TextArea {
                                        padding: 2; readOnly: true; selectByMouse: false
                                        color: root.ink; font.family: root.uiFont; font.pixelSize: 14; font.weight: Font.Normal
                                        text: root.preview.text || (root.current ? "Loading preview…" : "Select an item")
                                        textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap; background: null
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                Repeater {
                                    model: root.current && root.current.pinned
                                        ? [{label: "Copy", action: "copy"}, {label: "Unpin", action: "unpin"}]
                                        : [{label: "Copy", action: "copy"}, {label: "Pin", action: "pin"}, {label: "Delete", action: "delete"}]
                                    Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true; Layout.preferredHeight: 34
                                        radius: 10; opacity: root.current && !actionProc.running ? 1 : .45
                                        color: modelData.action === "copy" ? (actionMouse.containsMouse ? "#f6c0dc" : "#eeb1ce") : (actionMouse.containsMouse ? "#f2c4d9" : "#f5d7e6")
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Text {
                                            anchors.centerIn: parent; text: modelData.label
                                            color: modelData.action === "copy" ? "#3d202f" : root.ink
                                            font.family: root.uiFont; font.weight: Font.DemiBold; font.pixelSize: 12
                                        }
                                        MouseArea { id: actionMouse; anchors.fill: parent; hoverEnabled: true; enabled: !!root.current && !actionProc.running; onClicked: { root.perform(modelData.action); search.forceActiveFocus() } }
                                    }
                                }
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: root.statusText || "↑ ↓  Navigate   ·   Enter  Copy   ·   Ctrl+P  Pin   ·   Ctrl+Del  Delete"
                        color: root.statusText ? root.accent : root.muted
                        font.family: root.uiFont; font.pixelSize: 11
                        Layout.fillWidth: true; elide: Text.ElideRight
                    }
                    Text { text: "Esc"; color: root.muted; font.family: root.uiFont; font.pixelSize: 11 }
                }
            }
            Rectangle {
                id: closeButton
                anchors.top: parent.top; anchors.topMargin: 15
                anchors.right: parent.right; anchors.rightMargin: 15
                width: 32; height: 32; radius: 10
                color: closeMouse.containsMouse ? "#b0efbad2" : "#b0fde5f0"
                Behavior on color { ColorAnimation { duration: 120 } }
                Text { anchors.centerIn: parent; text: "×"; color: root.ink; font.family: root.uiFont; font.pixelSize: 22 }
                MouseArea { id: closeMouse; anchors.fill: parent; hoverEnabled: true; onClicked: root.closePanel() }
            }
        }
    }
}
