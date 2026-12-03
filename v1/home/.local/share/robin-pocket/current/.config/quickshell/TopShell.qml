// TopShell.qml — the top surface: the notch as lead + a minimal bar.
//
// Philosophy:
//   · The notch is the ONLY shape on the screen. A loose black island, stuck to
//     the top edge, with the MacBook's inverted top corners.
//   · The bar is NOT a surface: it has no background, no strip, no islands.
//     They are loose glyphs over the wallpaper, aligned with the notch.
//   · At rest the notch measures EXACTLY the reserved band (32 px), so it
//     covers nothing. It only sticks out when you make it.
//   · The bar shows STATE; the notch panel holds the CONTROLS.
//
//        Arch  ●━● ●   Kitty          ╭──────╮        󰤨 󰕾 󰁹 50%  16:23
//                                     │      │
//                                     ╰──────╯
//
// One single window (caelestia/drawers approach): one state, one mask, one
// fullscreen handling. Data and state in ShellState.qml.
// Test in isolation:  qs -p ~/.config/quickshell/TopShell.qml
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Layouts

Scope {
    id: root

    // ═══════════════════════ aspecto ═══════════════════════
    readonly property int barH: ShellState.bandH       // reserved band = notch height at rest
    // Resolved here and not stored resolved: Config stores the "theme"
    // sentinel and whoever paints asks the live palette, so a wallpaper change
    // re-themes the notch too. See the Colors.notchTint() block.
    readonly property color notchColor: Colors.notchTint(Config.notchColor)
    readonly property int sideMargin: Config.sideMargin
    readonly property int flare: Config.flare           // radius of the inverted top corner
    readonly property int roundMax: Config.roundMax     // the notch's bottom radius
    // Island mode: the pill comes away from the edge and is rounded on all
    // four sides. The gap above comes out of the reserved band, so it still
    // covers no windows.
    readonly property bool island: Config.island
    // A single source: the panels that compute their exact height (the
    // launcher) subtract it via ShellState, so the gap is defined there.
    readonly property real topGap: ShellState.notchTopGap
    readonly property real kArc: 0.5523

    // Optional veil under the bar. 0 = bar 100 % transparent (the default).
    readonly property real scrimAlpha: Config.scrimAlpha

    readonly property int maxH: 546                    // Super+D is now the tallest face (526 px)

    property bool shown: true

    // The panels that ask for the keyboard. It lives up here because it governs
    // TWO things that had to go together and did not: the layer's
    // keyboardFocus and the re-arming of the "click outside = close" grab.
    readonly property var panelesConTeclado: ["control", "launcher", "power", "network", "bluetooth",
                                              "overview", "system", "calendar", "github", "poke"]
    readonly property bool pideTeclado: root.panelesConTeclado.indexOf(ShellState.panel) >= 0

    // see the note on HyprlandFocusGrab further down
    property bool grabArmed: false
    // -1 = the notch was closed; 0/1 = it was open without/with keyboard.
    property int _tecladoPrevio: -1
    Timer { id: grabArm; interval: 400; onTriggered: root.grabArmed = true }
    Connections {
        target: ShellState
        function onPanelChanged() {
            if (ShellState.panel === "") {
                root.grabArmed = false;
                grabArm.stop();
                root._tecladoPrevio = -1;
                return;
            }
            // IT IS ONLY RELEASED IF THE LAYER IS REALLY GOING TO RECONFIGURE.
            //
            // The delay exists because opening a panel changes keyboardFocus,
            // the layer reconfigures and Hyprland cancels the grab instantly.
            // But this used to disarm on EVERY panel change, even when
            // keyboardFocus did not move: going from network to Bluetooth with
            // the bar icons, or from the launcher to network with the ">" mode
            // actions, there were 400 ms in which a click outside closed
            // nothing. And there releasing the grab cured nothing, because there
            // was nothing to cure.
            const teclado = root.pideTeclado ? 1 : 0;
            if (teclado !== root._tecladoPrevio) {
                root.grabArmed = false;
                grabArm.restart();
            }
            root._tecladoPrevio = teclado;
        }
    }

    // ═══════════════════════ atajos e IPC ═══════════════════════
    //
    // CAREFUL: `description` is THE EXCEPTION to the rule of "all text through
    // I18n.tr". It carries a literal on purpose, not by oversight, and in
    // English, like the rest of what the compositor lists.
    //
    // Quickshell FREEZES this property when the object is created and discards
    // any re-evaluation. Since `I18n.tr()` depends on `I18n.lang`, putting it
    // there created a binding the shell rejected, and every start spat out
    // sixteen "WARN: GlobalShortcut cannot be modified after creation" —one per
    // shortcut— that buried the real warnings. Measured on 2026-09-14: 16
    // warnings, the same 16 shortcuts.
    //
    // And no translation is lost, because these texts are NOT seen in the
    // interface: they are technical labels only the compositor reads (they are
    // listed with `hyprctl globalshortcuts`). The Settings > Shortcuts panel
    // does not use them — SettingsShortcuts.qml reads
    // ~/.config/hypr/hyprland.conf and has its own I18n.tr table, which does
    // repaint when the language changes.
    //
    // If this ever needed translating, the place is that table in
    // SettingsShortcuts.qml, not here.
    IpcHandler {
        target: "robinPocket"
        function status(): string { return ShellState.panel; }
        function toggle(): void {
            if (ShellState.open) ShellState.closePanel();
            else ShellState.togglePanel("control");
        }
        function reveal(): void { if (!ShellState.open) ShellState.togglePanel("control"); }
        function hide(): void { ShellState.closePanel(); }
        function stop(): void { Qt.quit(); }
    }

    // ═══════════════════════ la ventana ═══════════════════════
    // One surface PER SCREEN. Variants instantiates the delegate once per
    // monitor and destroys it when it is unplugged, so plugging in or removing
    // a screen does not need a shell reload.
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            // ── this window belongs to ONE screen ──────────────────────────────
            // Variants creates one copy per monitor; modelData is this one's screen.
            required property var modelData
            screen: modelData

            // The screen with the focus is the one in charge: only there does the
            // notch unfold, do the panels come out and is the keyboard requested.
            // On the others the bar and the notch are still there, but at rest.
            readonly property bool primary: modelData.name === (ShellState.focusedScreen ? ShellState.focusedScreen.name : ShellState.focusedMon)

            // The Hyprland monitor that matches THIS screen. It is looked up by
            // name inside Hyprland.monitors (which is a live model) and NOT with
            // Hyprland.monitorFor(): monitorFor is a method, so a binding on it
            // is not re-evaluated when an output is plugged in or removed and
            // would be left pointing at a monitor that no longer exists.
            readonly property var hlMon: {
                const ms = Hyprland.monitors ? Hyprland.monitors.values : [];
                for (let i = 0; i < ms.length; i++)
                    if (ms[i] && ms[i].name === modelData.name) return ms[i];
                return null;
            }

            // The face this screen paints. Those without the focus always stay on
            // the resting one (the clock, or the music one if something is
            // playing), so they show the time without inheriting the other
            // screen's unfoldings.
            readonly property string faceMode: win.primary ? ShellState.mode
                : (ShellState.mediaLive ? "media" : "idle")
            readonly property int faceW: win.primary ? ShellState.notchW : ShellState.restW
            readonly property int faceH: win.primary ? ShellState.notchH : ShellState.bandH

            // Stepping aside for fullscreen belongs to the screen that has it, not
            // to all of them: a fullscreen video here must not wipe out the bar on
            // the other screen.
            property real fsProg: (ShellState.fullscreen && win.primary) ? 1 : 0
            Behavior on fsProg { NumberAnimation { duration: Appearance.mIn; easing.type: Easing.OutCubic } }
            readonly property bool fsHidden: ShellState.fullscreen && win.primary
            visible: root.shown
            anchors { top: true; bottom: true; left: true; right: true }
            implicitHeight: win.primary ? root.maxH + 40 : root.barH + 40
            // `fsHidden` does NOT go in here: in real fullscreen Hyprland ignores
            // the reserved area and the window takes the whole monitor anyway
            // (measured: exactly 1920x1080 with and without this term). What it
            // did do was drop and re-take the reservation on entering and
            // leaving, and each of those two changes rearranges EVERY tiled
            // window. The `mask` further down still looks at fsHidden, which is
            // needed there: it is what stops the bar eating the clicks.
            exclusiveZone: 0
            color: "transparent"
            // Top, not Overlay: rofi, wlogout and hyprlock must come out on top.
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "robin-pocket-dashboard"
            // Keyboard only for the panels that need it; the rest of the time the
            // layer must not steal focus from the windows.
            // OnDemand, NOT Exclusive: with Exclusive the focus stays stuck and
            // Hyprland no longer cancels the HyprlandFocusGrab, so a click outside
            // did not close the panel and you were trapped inside. With OnDemand
            // it is the grab itself that forces the keyboard focus, and clicking
            // outside cancels it and the panel closes.
            // The list lives up top, in root.panelesConTeclado: it was written
            // twice -here and, in effect, in the head of whoever touched the
            // grab's re-arming- and both were the same rule. A single source.
            WlrLayershell.keyboardFocus: (win.primary && root.pideTeclado)
                ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            // The mask covers ONLY the notch and the two groups of glyphs. The rest
            // of the band lets the mouse through: the bar is not a surface.
            mask: win.fsHidden || !ShellState.open || !win.primary ? nothing : pocketDismissRegion

            Region { id: nothing; width: 0; height: 0 }
            Region { id: pocketDismissRegion; item: pocketDismissArea }
            Region {
                id: shellRegion
                item: notch
                // The bubble goes by coordinates and not by `item:` because it needs
                // to MEASURE ZERO when there is nothing to show. With `item:` the
                // mouse area would still be there even with the bubble invisible,
                // and you would lose your clicks on a 28 px patch of desktop next to
                // the notch without seeing why.
                Region {
                    intersection: Intersection.Combine
                    x: Math.floor(bubble.x); y: Math.floor(bubble.y)
                    width: ShellState.bubbleOn ? Math.ceil(bubble.width) : 0
                    height: ShellState.bubbleOn ? Math.ceil(bubble.height) : 0
                }
            }

            // "Click outside = close".
            // CAREFUL: opening a panel changes keyboardFocus, the layer reconfigures
            // and Hyprland cancels the grab instantly -> the panel closed itself
            // the moment it opened. That is why the grab is armed with a delay,
            // once the layer has settled.
            HyprlandFocusGrab {
                windows: [win]
                active: false
                onCleared: {}
            }

            // Robin: idle inhibition stays with the existing session manager.

            MouseArea {
                id: pocketDismissArea
                anchors.fill: parent
                enabled: ShellState.open && win.primary && !win.fsHidden
                onClicked: ShellState.closePanel()
            }

            Item {
                id: surface
                width: parent.width
                height: root.maxH
                y: -(root.maxH) * win.fsProg
                opacity: (1 - win.fsProg) * Math.min(1, notch.expansion * 8)

                // Soft veil (off by default)
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: root.barH + 12
                    visible: root.scrimAlpha > 0
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, root.scrimAlpha) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // ══════════════ la burbuja satélite ══════════════
                // A small body that peeks out from BEHIND the notch's right edge
                // while something is running in the background (a countdown, a
                // sync). The data and the priority, in ShellState.bubble*.
                //
                // THREE DECISIONS, and none of them is where to put it:
                //
                // 1. IT IS DECLARED BEFORE THE NOTCH, which means the notch PAINTS
                //    OVER it. It is not an oversight: when the notch grows (an OSD,
                //    a panel) it swallows the bubble, and when it shrinks the
                //    bubble peeks out again. It is exactly the metaphor — something
                //    that was behind — and it comes for free, without a single line
                //    hiding anything.
                //
                // 2. ITS SPOT IS MEASURED AGAINST THE NOTCH AT REST, not against
                //    the current notch. If it followed the live edge, opening the
                //    workspace map (1396 px) would send it flying to the other end
                //    of the screen and back. Staying still behind is right.
                //
                // 3. IT FITS INSIDE THE RESERVED BAND (28 of 32 px). A countdown
                //    lasts minutes: if it stuck out, it would cover a window's
                //    corner for minutes, and that is exactly the rule the whole
                //    notch exists not to break.
                Item {
                    id: bubble
                    enabled: false

                    readonly property bool on: ShellState.bubbleOn
                    readonly property real h: 28
                    // The notch's right edge AT REST (see decision 2).
                    readonly property real restRight: (surface.width
                        + (root.island ? ShellState.restW : ShellState.restW + 2 * root.flare)) / 2
                    readonly property real hiddenX: restRight - h * 0.62
                    readonly property real shownX: restRight + 8

                    // A single number governs entry and exit: 0 = hidden behind,
                    // 1 = fully out. On a spring, so if the timer is cancelled
                    // while it is still coming out, it does not cut: it carries
                    // the movement back inwards with the velocity it had.
                    property real reveal: on ? 1 : 0
                    Behavior on reveal {
                        SpringAnimation { spring: Appearance.sprPanel; damping: Appearance.dmpPanel; epsilon: Appearance.eppScale }
                    }

                    readonly property bool wide: bubbleMa.containsMouse || ShellState.bubbleAlert

                    x: hiddenX + (shownX - hiddenX) * reveal
                    y: notch.gap + (root.barH - notch.gap - h) / 2
                    height: h
                    width: h + (wide ? label.implicitWidth + 16 : 0)
                    Behavior on width { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }

                    opacity: 0
                    scale: 0.55 + 0.45 * reveal
                    transformOrigin: Item.Left
                    visible: reveal > 0.01

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: root.notchColor
                    }

                    // ── the ring ──
                    // With known progress it draws what is LEFT (it empties
                    // clockwise); without it, it spins. A spinning arc says "still
                    // going" without lying about how much is left, which is what an
                    // indeterminate bar faking a percentage does.
                    Shape {
                        id: ring
                        width: bubble.h; height: bubble.h
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true
                        readonly property real det: ShellState.bubbleProgress
                        readonly property real r: bubble.h / 2 - 2.5

                        ShapePath {
                            strokeColor: Colors.fill1
                            strokeWidth: 2
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            PathAngleArc {
                                centerX: bubble.h / 2; centerY: bubble.h / 2
                                radiusX: ring.r; radiusY: ring.r
                                startAngle: 0; sweepAngle: 360
                            }
                        }
                        ShapePath {
                            strokeColor: ShellState.bubbleAlert ? Colors.crit : Colors.accent
                            strokeWidth: 2.5
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            PathAngleArc {
                                centerX: bubble.h / 2; centerY: bubble.h / 2
                                radiusX: ring.r; radiusY: ring.r
                                startAngle: -90
                                // 300 degrees and not 360 in indeterminate mode: a
                                // full circle spinning is a circle standing still.
                                sweepAngle: ring.det >= 0 ? 360 * ring.det : 300
                            }
                        }
                        // The spin is the whole arc's and only exists without progress.
                        RotationAnimation on rotation {
                            running: ring.det < 0 && bubble.on
                            from: 0; to: 360
                            duration: 1100
                            loops: Animation.Infinite
                        }
                        onDetChanged: if (det >= 0) rotation = 0
                    }

                    Text {
                        x: (bubble.h - implicitWidth) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: ShellState.bubbleIcon
                        color: ShellState.bubbleAlert ? Colors.crit : Colors.label
                        font.family: Appearance.font
                        font.pixelSize: Appearance.fsS
                    }

                    Text {
                        id: label
                        x: bubble.h + 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: ShellState.bubbleLabel
                        color: Colors.label
                        font.family: Appearance.fontUI
                        font.pixelSize: Appearance.fsS
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })   // the seconds must not move the pill
                        opacity: bubble.wide ? 1 : 0
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: Appearance.mQuick } }
                    }

                    MouseArea {
                        id: bubbleMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function (m) {
                            if (ShellState.bubbleKind !== "timer") return;
                            if (m.button === Qt.RightButton) ShellState.timerClear();
                            else ShellState.timerToggle();
                        }
                    }
                }

                // ══════════════ el notch ══════════════
                Item {
                    id: notch
                    readonly property real gap: root.topGap
                    // Safety net: if a panel does not handle Escape, the key bubbles
                    // up to here and it closes anyway. No panel can leave you
                    // trapped.
                    focus: true
                    Keys.onEscapePressed: function (e) { ShellState.closePanel(); e.accepted = true; }

                    width: root.island ? nw : nw + 2 * root.flare
                    height: nh - notch.gap
                    x: (surface.width - width) / 2
                    y: notch.gap

                    readonly property bool pocketOpen: win.primary && ShellState.open
                    property bool motionReady: false
                    property bool requestedOpen: false
                    property real expansion: 0
                    property real goalW: 88
                    property real goalH: 30

                    function smooth(t) {
                        t = Math.max(0, Math.min(1, t));
                        return t*t*(3-2*t);
                    }

                    readonly property real nw: 88 + (goalW-88)*smooth(expansion/0.80)
                    readonly property real nh: 30 + (goalH-30)*smooth((expansion-0.12)/0.88)

                    Behavior on goalW {
                        enabled: notch.requestedOpen && notch.expansion >= 0.999
                        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                    }

                    Behavior on goalH {
                        enabled: notch.requestedOpen && notch.expansion >= 0.999
                        NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
                    }

                    function syncExpansion() {
                        if (!motionReady) return;
                        if (pocketOpen) {
                            goalW = Math.max(1, win.faceW);
                            goalH = Math.max(gap+1, win.faceH);
                        }
                        if (requestedOpen === pocketOpen) return;
                        requestedOpen = pocketOpen;
                        pocketExpansion.stop();
                        pocketExpansion.from = expansion;
                        pocketExpansion.to = requestedOpen ? 1 : 0;
                        pocketExpansion.duration = Math.max(1, Math.round(
                            (requestedOpen ? 490 : 330) *
                            Math.abs(pocketExpansion.to - pocketExpansion.from)));
                        pocketExpansion.start();
                    }

                    onPocketOpenChanged: Qt.callLater(syncExpansion)

                    Component.onCompleted: {
                        motionReady = true;
                        Qt.callLater(syncExpansion);
                    }

                    Connections {
                        target: win
                        function onFaceWChanged() { Qt.callLater(notch.syncExpansion); }
                        function onFaceHChanged() { Qt.callLater(notch.syncExpansion); }
                    }

                    NumberAnimation {
                        id: pocketExpansion
                        target: notch
                        property: "expansion"
                        easing.type: Easing.Linear
                    }

                    readonly property real fl: root.flare
                    readonly property real rb: Math.max(6, Math.min(root.roundMax, height - fl - 1))

                    // ---- island mode: a pill rounded on all four sides ----
                    Rectangle {
                        anchors.fill: parent
                        visible: root.island
                        radius: Math.min(root.roundMax, height / 2)
                        color: root.notchColor
                    }

                    // ---- notch mode: top corners INVERTED against the edge ----
                    Shape {
                        anchors.fill: parent
                        visible: !root.island
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        ShapePath {
                            id: sp
                            fillColor: root.notchColor
                            strokeWidth: 0
                            strokeColor: "transparent"

                            readonly property real fl: root.island ? 0 : notch.fl
                            readonly property real rb: root.island ? 0 : notch.rb
                            readonly property real w: root.island ? 0 : notch.nw
                            readonly property real h: root.island ? 0 : notch.height
                            readonly property real k: root.kArc
                            readonly property real ik: 1 - k

                            startX: 0; startY: 0
                            // inverted top-left corner
                            PathCubic {
                                control1X: sp.fl * sp.k; control1Y: 0
                                control2X: sp.fl;        control2Y: sp.fl * sp.ik
                                x: sp.fl;                y: sp.fl
                            }
                            PathLine { x: sp.fl; y: sp.h - sp.rb }
                            PathCubic {
                                control1X: sp.fl;                 control1Y: sp.h - sp.rb * sp.ik
                                control2X: sp.fl + sp.rb * sp.ik; control2Y: sp.h
                                x: sp.fl + sp.rb;                 y: sp.h
                            }
                            PathLine { x: sp.fl + sp.w - sp.rb; y: sp.h }
                            PathCubic {
                                control1X: sp.fl + sp.w - sp.rb * sp.ik; control1Y: sp.h
                                control2X: sp.fl + sp.w;                 control2Y: sp.h - sp.rb * sp.ik
                                x: sp.fl + sp.w;                         y: sp.h - sp.rb
                            }
                            PathLine { x: sp.fl + sp.w; y: sp.fl }
                            // inverted top-right corner
                            PathCubic {
                                control1X: sp.fl + sp.w;                control1Y: sp.fl * sp.ik
                                control2X: sp.fl + sp.w + sp.fl * sp.k; control2Y: 0
                                x: sp.fl + sp.w + sp.fl;                y: 0
                            }
                            PathLine { x: 0; y: 0 }
                        }
                    }

                    // Delay before opening the "peek": if you only pass the mouse
                    // over it, the notch does not move.
                    Connections {
                        target: Config
                        function onHoverPreviewChanged() {
                            if (!Config.hoverPreview) { dwell.stop(); ShellState.hovered = false; }
                        }
                    }
                    Timer { id: dwell; interval: Config.hoverDelay; onTriggered: if (Config.hoverPreview) ShellState.hovered = true }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (Config.hoverPreview) dwell.restart()
                        onExited: { dwell.stop(); ShellState.hovered = false; }
                        onClicked: function (m) {
                            if (m.button === Qt.RightButton && ShellState.player)
                                ShellState.player.isPlaying ? ShellState.player.pause() : ShellState.player.play();
                            else ShellState.togglePanel("control");
                        }
                        // Two axes, two things. The vertical one was all there was
                        // and it is unchanged (volume); the horizontal one did
                        // nothing and now switches workspace. The absolute values
                        // are compared to decide which wins: a touchpad always sends
                        // something on both axes, and without this a vertical
                        // gesture a hair off course would switch your workspace as
                        // you turned the volume up.
                        // Only with the notch at rest: with a panel open the wheel
                        // belongs to the panel (a scrolling list, a drag).
                        onWheel: function (w) {
                            const dx = w.angleDelta.x, dy = w.angleDelta.y;
                            if (Math.abs(dx) > Math.abs(dy)) {
                                // The workspace gesture only with the notch at rest:
                                // with a panel open the wheel belongs to the panel.
                                if (!ShellState.open) ShellState.scrollWorkspace(dx);
                                return;
                            }
                            // The `dy !== 0` is not superfluous: `dy > 0 ? 1 : -1`
                            // turns a zero into -1, so a purely horizontal gesture
                            // turned the volume down without anyone asking.
                            if (dy !== 0) ShellState.nudgeVolume(dy > 0 ? 1 : -1);
                        }
                    }

                    Item {
                        x: root.island ? 0 : notch.fl
                        width: notch.nw
                        height: notch.height
                        clip: true
                        NotchContent {
                            id: pocketStableContent
                            motionProgress: notch.expansion
                            anchors.horizontalCenter: parent.horizontalCenter
                            mode: ShellState.open && win.primary ? win.faceMode : ""
                            width: Math.max(1, Math.min(1080, win.width))
                            height: 526
                            function syncSize() {
                                if (ShellState.open && win.primary) {
                                    width = Math.max(1, win.faceW)
                                    height = Math.max(1, win.faceH - notch.gap)
                                }
                            }
                            Component.onCompleted: syncSize()
                            Connections {
                                target: win
                                function onFaceWChanged() { pocketStableContent.syncSize() }
                                function onFaceHChanged() { pocketStableContent.syncSize() }
                                function onPrimaryChanged() { pocketStableContent.syncSize() }
                            }
                            Connections {
                                target: ShellState
                                function onOpenChanged() { pocketStableContent.syncSize() }
                            }
                        }
                    }
                }
            }
        }
    }
}
