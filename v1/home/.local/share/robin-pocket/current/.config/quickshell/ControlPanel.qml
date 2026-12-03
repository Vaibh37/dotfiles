// ControlPanel.qml — the Control Centre, unfolded FROM the notch.
//
// Replaces swaync's "control center" (which was a GTK window of its own and so
// could not be put in here). Left: vertical player. Centre: sliders and
// switches. Right: the notification history, served by our own
// NotificationServer (see ShellState.qml).
import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property real motionProgress: 1
    function pocketPhase(a, b) {
        const t = Math.max(0, Math.min(1, (motionProgress-a)/(b-a)));
        return t*t*(3-2*t);
    }

    // swallows clicks on the gaps so they do not close the panel
    MouseArea { anchors.fill: parent }

    RowLayout {
        anchors { fill: parent; leftMargin: 24; rightMargin: 22; topMargin: 20; bottomMargin: 20 }
        spacing: 20

        // ═════════════ izquierda: reproductor vertical ═════════════
        // It is the player from the reference, but INSIDE Super+D: it shares the
        // same surface and the same close-on-click-outside as the rest of the
        // Control Centre.
        MediaPanel {
            opacity: root.pocketPhase(0.25, 0.78)
            transform: Translate {
                x: -20 * (1-root.pocketPhase(0.25, 0.78))
                y: 12 * (1-root.pocketPhase(0.25, 0.78))
            }
            Layout.preferredWidth: 260
            Layout.fillHeight: true
        }

        Rectangle { Layout.fillHeight: true; width: 1; color: Colors.hairline }

        // ═════════════════ centro: controles ═════════════════
        ColumnLayout {
            opacity: root.pocketPhase(0.36, 0.87)
            transform: Translate {
                x: 0 * (1-root.pocketPhase(0.36, 0.87))
                y: 17 * (1-root.pocketPhase(0.36, 0.87))
            }
            // maximumWidth AS WELL AS preferredWidth: in Qt Layouts the preferred size
            // is NOT a cap, and it only takes one row asking for more for the whole
            // column to widen and steal space from the notifications, which ended up
            // with 218 px of the 282 that are theirs. With the cap, what adjusts is
            // the content -- which is what it has elide for.
            Layout.preferredWidth: 410
            Layout.maximumWidth: 410
            Layout.fillHeight: true
            spacing: 14

            // ---- sliders ----
            NotchSlider {
                Layout.fillWidth: true
                icon: ShellState.muted ? Icons.volMute : Icons.volHigh
                value: ShellState.muted ? 0 : ShellState.vol
                accent: Colors.accent
                onMoved: function (v) { ShellState.setVolume(v); }
                onIconClicked: ShellState.toggleMute()
            }
            // On a machine with no internal panel (a tower) there is no
            // /sys/class/backlight at all, brightnessctl finds nothing and `bright`
            // stays at -1 forever. The slider showed up anyway: at zero, motionless
            // and with no effect. A control that controls nothing lies about what
            // you can do, so the whole row disappears and the volume is left on its
            // own. Being a ColumnLayout, an invisible item takes no space and the
            // gap closes by itself (same reasoning as Settings, which already hid
            // its brightness row with `shown`).
            NotchSlider {
                visible: ShellState.bright >= 0
                Layout.fillWidth: true
                icon: Icons.brightness
                value: Math.max(0, ShellState.bright)
                // BOTH SLIDERS ARE THE SAME COLOUR; THE ICON TELLS THEM APART.
                //
                // There used to be `accent: Colors.warn` here, and that was two problems
                // in one line. `warn` is the FIXED amber that means «warning» and so it
                // is not recoloured by pywal: brightness is not a warning, and on top of
                // that this slider stayed un-themed while the volume one, right above
                // it, did change.
                //
                // `accent2` was tried, which does come from the palette, and the flaw in
                // that idea showed as soon as the wallpaper changed: with today's green
                // palette, accent2 (#216655) and accent (#2e8a6b) are almost the same
                // colour, so the distinction we were after is guaranteed by nobody.
                // pywal promises no contrast between color1 and color4.
                //
                // So colour is taken out of the equation, which is what the HIG
                // prescribe: "you can use text labels or glyph shapes to identify
                // objects or states" (color.md) -- never colour alone. The speaker and
                // the sun are already there and already say it. It is what macOS does
                // with these same two sliders.
                onMoved: function (v) { ShellState.setBrightness(v); }
            }

            // ---- switches ----
            GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                columns: 3
                columnSpacing: 10

                // One single target per card. If it has a dedicated panel, any click
                // opens that panel; its switch already lives in the Network/Bluetooth
                // header. The other switches DO act right here.
                component Toggle: Rectangle {
                    id: tg
                    property string icon: ""
                    property string label: ""
                    property bool on: false
                    property string panel: ""      // "" = no dedicated panel
                    property int idx: 0            // its turn in the cascade
                    signal activated()

                    Layout.fillWidth: true
                    Layout.preferredHeight: 58

                    // CASCADE. The six appeared at once, which is the same as saying
                    // they did not appear: a block that switches on has no direction
                    // and cannot be followed with the eye. Staggered, the eye runs
                    // over them from left to right and the panel reads as something
                    // unfolding.
                    //
                    // NOTE: opacity is NOT touched here. The fade is already done by
                    // the NotchLayer that contains this panel, and two chained
                    // opacities multiply: it does not look smoother, it looks like it
                    // arrives late. The layer takes care of appearing; the cascade,
                    // only of getting into place. One gesture, one owner.
                    property real pocketPress: tgMa.pressed ? 0.97 : 1
                    Behavior on pocketPress {
                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                    }
                    scale: pocketPress
                    transform: Translate {
                        y: 12 * (1-root.pocketPhase(0.40+Math.min(tg.idx,2)*0.07, 0.83+Math.min(tg.idx,2)*0.07))
                    }
                    radius: Appearance.radM
                    // THE COLOUR GOES ON THE BACKGROUND, NOT ON THE SYMBOL.
                    //
                    // The on state used to paint the background in accent at 26% AND
                    // ALSO write the icon and the label in accent. Measured with
                    // his palette: the text ended up at 2.78:1 over that background,
                    // while the off state -light grey over a neutral fill- gave
                    // 9.22:1. In other words the state that matters read 3.3 times
                    // WORSE than the other one. You see it as soon as you look: the
                    // three that were on looked like the off ones and vice versa.
                    //
                    // The HIG say it in one line: "To emphasize primary actions,
                    // apply color to the background rather than to symbols or text"
                    // (color.md). The background states the state; the ink only has
                    // to be readable.
                    //
                    // And the fill goes up to 0.42 because at 0.26 the on state was
                    // barely distinguishable from the off one (1.21:1 between the two
                    // backgrounds). At 0.42 it is 1.51:1 and the text stays at 6.8:1.
                    color: tg.on ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.42)
                         : tgMa.containsMouse ? Colors.fill2 : Colors.fill3
                    Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 1
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: tg.icon
                            color: Colors.label
                            font.family: Appearance.font; font.pixelSize: Appearance.fsL
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: tg.label
                            // When on it goes up to full ink: the label of what is
                            // active is not secondary information.
                            color: tg.on ? Colors.label : Colors.label3
                            font.family: Appearance.fontUI; font.pixelSize: Appearance.fsXXS
                            font.weight: tg.on ? Appearance.wMedium : Appearance.wRegular
                        }
                    }
                    MouseArea {
                        id: tgMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (tg.panel.length > 0) ShellState.togglePanel(tg.panel);
                            else tg.activated();
                        }
                    }
                }

                Toggle {
                    icon: ShellState.netIcon; label: I18n.tr("Red"); idx: 0
                    on: ShellState.online
                    panel: "network"
                }
                Toggle {
                    icon: ShellState.btIcon; label: I18n.tr("Bluetooth"); idx: 1
                    on: ShellState.btOn
                    panel: "bluetooth"
                }
                // `on` is always false on purpose: the other tiles switch something on
                // and the colour says whether it is on, but this one is a door, not a
                // switch. Painting it on would promise a state that does not exist.
                Toggle {
                    icon: Icons.calendar; label: I18n.tr("Calendario"); idx: 2
                    on: false
                    panel: "calendar"
                }
            }

            // ---- the pokemon team ----
            // A spacer on EACH side instead of a single one on top: the spare air
            // between the switches and the weather is shared out, and the strip
            // floats in its gap instead of sticking to the grid above, where it
            // would read as one more row of switches.
            Item { Layout.fillHeight: true }

            // ROBIN_TELEMETRY_V2 — reuse ShellState; no additional OS polling.
            ColumnLayout {
                id: robinTelemetry
                Layout.fillWidth: true
                spacing: 8

                function normalPercent(value) {
                    const n = Number(String(value).replace("%", ""))
                    return isFinite(n) && n >= 0 ? Math.min(100, Math.round(n)) : -1
                }
                readonly property int cpuPercent: normalPercent(ShellState.cpu)
                readonly property int ramPercent: normalPercent(ShellState.mem)
                property var cpuHistory: []
                property var ramHistory: []

                Timer {
                    interval: 2000
                    repeat: true
                    running: robinTelemetry.visible && root.motionProgress > 0.94
                    triggeredOnStart: true
                    onRunningChanged: {
                        if (!running) {
                            robinTelemetry.cpuHistory = []
                            robinTelemetry.ramHistory = []
                        }
                    }
                    onTriggered: {
                        robinTelemetry.cpuHistory = robinTelemetry.cpuHistory.concat([robinTelemetry.cpuPercent]).slice(-30)
                        robinTelemetry.ramHistory = robinTelemetry.ramHistory.concat([robinTelemetry.ramPercent]).slice(-30)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: "System activity"
                        color: Colors.label
                        font.family: Appearance.fontUI
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: Colors.accent
                    }
                    Text {
                        text: "LIVE"
                        color: Colors.label3
                        font.family: Appearance.fontUI
                        font.pixelSize: 9
                        font.letterSpacing: 1
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Repeater {
                        model: 2
                        delegate: Rectangle {
                            id: usageCard
                            required property int index
                            readonly property string metricName: index === 0 ? "CPU" : "RAM"
                            readonly property int percent: index === 0 ? robinTelemetry.cpuPercent : robinTelemetry.ramPercent
                            readonly property var samples: index === 0 ? robinTelemetry.cpuHistory : robinTelemetry.ramHistory
                            Layout.fillWidth: true
                            Layout.preferredWidth: 200
                            Layout.minimumWidth: 0
                            Layout.preferredHeight: 126
                            radius: Appearance.radM
                            color: Colors.fill3
                            border.width: 1
                            border.color: Colors.hairline

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: usageCard.metricName
                                        color: Colors.label3
                                        font.family: Appearance.fontUI
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 0.8
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: usageCard.percent < 0 ? "—" : usageCard.percent + "%"
                                        color: Colors.label
                                        font.family: Appearance.fontUI
                                        font.pixelSize: 29
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }

                                Rectangle {
                                    id: usageTrack
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 4
                                    radius: 2
                                    color: Colors.hairline
                                    clip: true
                                    Rectangle {
                                        height: parent.height
                                        width: parent.width * Math.max(0, usageCard.percent) / 100
                                        radius: 2
                                        color: Colors.accent
                                        Behavior on width {
                                            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                // Up to 30 genuine two-second readings; unsampled bins stay empty.
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    clip: true
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        width: parent.width
                                        height: 1
                                        color: Colors.hairline
                                    }
                                    Row {
                                        id: historyRow
                                        anchors.fill: parent
                                        spacing: 2
                                        Repeater {
                                            model: 30
                                            Rectangle {
                                                required property int index
                                                readonly property int sampleIndex: index - (30 - usageCard.samples.length)
                                                readonly property real reading: sampleIndex >= 0 ? usageCard.samples[sampleIndex] : -1
                                                anchors.bottom: parent.bottom
                                                width: Math.max(1, (historyRow.width - historyRow.spacing * 29) / 30)
                                                height: reading < 0 ? 1 : Math.max(2, historyRow.height * reading / 100)
                                                radius: Math.min(width / 2, 2)
                                                color: reading < 0 ? "transparent" : Colors.accent
                                                opacity: 0.25 + index / 29 * 0.75
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // END_ROBIN_TELEMETRY_V2

            Item { Layout.fillHeight: true }

            // ---- the two doors: performance and GitHub ----
            // A row of its own and NOT inside the weather one. With both cards up
            // there, that row asked for 506 px and this column is declared at 410:
            // the RowLayout widened it to 474, and it took those 64 px from the
            // notifications column (218 instead of 282), which came out squeezed
            // against the edge, with the slider percentages treading on the
            // separator and the weather compressed until it vanished. They share
            // the width between the two instead of measuring a fixed 222.
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 10
                spacing: 12

                // The three glyphs with percentages were indecipherable unless you
                // knew by heart what each one meant. Now this is a door with a name:
                // it keeps the quick glance and opens the graphs.
                Rectangle {
                    id: performanceLink
                    // ROBIN_FOOTER_POLISH_V1
                    scale: performanceMa.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    radius: 13
                    color: performanceMa.containsMouse
                        ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.14)
                        : Colors.fill3
                    border.width: 1
                    border.color: performanceMa.containsMouse
                        ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.26)
                        : Colors.hairline
                    Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

                    RowLayout {
                        anchors { fill: parent; leftMargin: 15; rightMargin: 14 }
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text {
                                text: I18n.tr("Tu máquina")
                                color: performanceMa.containsMouse ? Colors.accentInk : Colors.label
                                font.family: Appearance.fontUI; font.pixelSize: 14
                                font.weight: Font.Bold
                            }
                            Text {
                                text: I18n.tr("CPU {0}%  ·  RAM {1}%  ·  SSD {2}%",
                                              ShellState.cpu, ShellState.mem, ShellState.disk)
                                color: Colors.label
                                opacity: 0.82
                                font.family: Appearance.fontUI; font.pixelSize: 12
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                            }
                        }
                        Text {
                            text: "›"
                            color: performanceMa.containsMouse ? Colors.accentInk : Colors.label3
                            font.family: Appearance.fontUI; font.pixelSize: 24
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        id: performanceMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.togglePanel("system")
                    }
                }

                // Same idea as the one above, and the same shape on purpose: a
                // glance (the last twelve weeks, the total and the streak) and a door
                // to the whole panel. The squares take pywal's accent, not GitHub's
                // green, so it does not look bolted on.
                Rectangle {
                    id: githubLink
                    visible: false
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: 13
                    color: githubMa.containsMouse
                        ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.14)
                        : Colors.fill3
                    border.width: 1
                    border.color: githubMa.containsMouse
                        ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.26)
                        : Colors.hairline
                    Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

                    // The last twelve columns of the big grid. If the data has not
                    // arrived yet, this is an empty array and nothing is painted:
                    // the card is still a valid door.
                    readonly property var mini: (ShellState.github.weeks || []).slice(-12)

                    RowLayout {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                text: I18n.tr("GitHub")
                                color: githubMa.containsMouse ? Colors.accentInk : Colors.label
                                font.family: Appearance.fontUI; font.pixelSize: Appearance.fsXXS
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: ShellState.github.stale
                                    ? I18n.tr("sin conexión")
                                    : I18n.tr("{0}  ·  racha {1}",
                                              ShellState.github.total || 0,
                                              ShellState.github.streak || 0)
                                color: Colors.label3
                                font.family: Appearance.fontUI; font.pixelSize: 8
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        // The grid in miniature: 12 columns of 3 px. It has no mouse
                        // over it and counts nothing; that is what the panel is for.
                        Item {
                            implicitWidth: 12 * 4 - 1
                            implicitHeight: 7 * 4 - 1
                            Repeater {
                                model: githubLink.mini.length
                                Item {
                                    id: miniCol
                                    required property int index
                                    readonly property var niveles: githubLink.mini[index] || []
                                    x: index * 4
                                    width: 3
                                    height: 7 * 4 - 1
                                    Repeater {
                                        model: 7
                                        Rectangle {
                                            required property int index
                                            y: index * 4
                                            width: 3; height: 3; radius: 1
                                            readonly property int lvl:
                                                miniCol.niveles[index] !== undefined
                                                    ? miniCol.niveles[index] : -1
                                            color: lvl < 0 ? "transparent"
                                                 : lvl === 0 ? Colors.fill3
                                                 : Qt.rgba(Colors.accent.r, Colors.accent.g,
                                                           Colors.accent.b,
                                                           [0, 0.30, 0.52, 0.74, 1.0][lvl])
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            text: "›"
                            color: githubMa.containsMouse ? Colors.accentInk : Colors.label3
                            font.family: Appearance.fontUI; font.pixelSize: 20
                        }
                    }

                    MouseArea {
                        id: githubMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.togglePanel("github")
                    }
                }
            }
        }

        Rectangle { Layout.fillHeight: true; width: 1; color: Colors.hairline }

        // ROBIN_CLOCK_ART_V1 — clock and blended artwork within the calendar column.
        Item {
            id: robinCalendarColumn
            opacity: root.pocketPhase(0.47, 0.98)
            transform: Translate {
                x: 20 * (1-root.pocketPhase(0.47, 0.98))
                y: 12 * (1-root.pocketPhase(0.47, 0.98))
            }
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: robinCalendarGrid.implicitWidth
            clip: true

            property date clockNow: new Date()
            Timer {
                interval: 1000
                running: robinCalendarColumn.visible
                repeat: true
                triggeredOnStart: true
                onTriggered: robinCalendarColumn.clockNow = new Date()
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 8

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 130
                    Layout.minimumHeight: 105
                    clip: true

                    // Transparent artwork, with its lower and left edges faded.
                    Image {
                        anchors.fill: parent
                        source: Qt.resolvedUrl("RobinClockArtwork.png")
                        fillMode: Image.PreserveAspectFit
                        horizontalAlignment: Image.AlignRight
                        verticalAlignment: Image.AlignVCenter
                        smooth: true
                        asynchronous: true
                        mipmap: true
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 3
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.66
                        spacing: 4

                        Text {
                            text: Qt.formatTime(robinCalendarColumn.clockNow, "hh:mm")
                            color: Colors.label
                            font.family: Appearance.fontUI
                            font.pixelSize: Math.max(28, Math.min(43, parent.width * 0.26))
                            font.weight: Font.DemiBold
                            font.letterSpacing: -1.4
                        }
                        Text {
                            width: parent.width
                            text: Qt.formatDate(robinCalendarColumn.clockNow, "ddd, d MMM yyyy")
                            color: Colors.accent
                            font.family: Appearance.fontUI
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                    }
                }

                CalendarPanel {
                    id: robinCalendarGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
            }
        }
        // END_ROBIN_CLOCK_ART_V1
    }
}
