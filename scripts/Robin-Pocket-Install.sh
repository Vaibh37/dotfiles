#!/usr/bin/env bash
# Pocket Dots dashboard-only integration for Robin / Hyprland Lua.
# Upstream GPL-3.0 shell; pinned revision; never run upstream install.sh.
set -Eeuo pipefail
umask 077
rev=f1480297f2f7b2f806675ee362fbecc5218d5a9a
base="$HOME/.local/share/robin-pocket"
state="$HOME/.local/state/robin-pocket"
launcher="$HOME/.local/bin/robin-pocket"
conf="$HOME/.config/hypr/hyprland.lua"
hook="$HOME/.config/hypr/robin-pocket-dashboard.lua"
action="${1:-install}"
[[ "$action" == install || "$action" == uninstall ]] || { echo "Usage: bash $0 [install|uninstall]"; exit 2; }
[[ "$EUID" != 0 ]] || { echo 'Run as your normal user, not root.'; exit 1; }
for cmd in python3 hyprctl; do command -v "$cmd" >/dev/null || { echo "Missing $cmd"; exit 1; }; done
mkdir -p "$state"
if [[ "$action" == uninstall ]]; then
    [[ ! -x "$launcher" ]] || "$launcher" stop || true
    python3 - "$conf" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text()
mark='-- ROBIN POCKET DASHBOARD (managed)\ndofile(os.getenv("HOME") .. "/.config/hypr/robin-pocket-dashboard.lua")\n'
if mark in s:
    p.write_text(s.replace(mark,'',1))
PY
    if [[ -f "$hook" ]]; then mv "$hook" "$state/disabled-hook-$(date +%s).lua"; fi
    if [[ -f "$state/key" ]]; then
      key=$(cat "$state/key")
      hyprctl eval "hl.unbind(\"$key\")" >/dev/null || true
      mv "$state/key" "$state/disabled-key-$(date +%s)"
    fi
    echo 'Pocket dashboard disabled. Source and settings retained for recovery.'
    exit 0
fi
[[ -f "$conf" ]] || { echo 'Expected Lua Hyprland config missing; no changes made.'; exit 1; }
[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" && -n "${WAYLAND_DISPLAY:-}" ]] || { echo 'Run this from your Hyprland desktop terminal.'; exit 1; }
for cmd in git qs; do command -v "$cmd" >/dev/null || { echo "Missing $cmd"; exit 1; }; done
# Install only missing isolated dashboard utilities. No blanket -Syu, services or drivers.
missing=()
for pair in jq:jq brightnessctl:brightnessctl cava:cava; do
    cmd="${pair%%:*}"; pkg="${pair#*:}"
    command -v "$cmd" >/dev/null || missing+=("$pkg")
done
if command -v fc-list >/dev/null && ! fc-list : family | grep -Ei 'JetBrains[[:space:]]*Mono Nerd Font' >/dev/null; then
    missing+=(ttf-jetbrains-mono-nerd)
fi
if (( ${#missing[@]} )); then
    echo "Dashboard-only dependencies: ${missing[*]}"
    sudo pacman -S --needed "${missing[@]}"
fi
mkdir -p "$base" "$HOME/.local/bin"
exec 9>"$state/install.lock"
flock 9
stage=$(mktemp -d "$base/.stage.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
echo 'Fetching pinned Pocket Dots Quickshell source (not its system installer)...'
git -C "$stage" init -q repo
git -C "$stage/repo" remote add origin https://github.com/diegoMalagrida/pocket-dots.git
git -C "$stage/repo" config core.sparseCheckout true
git -C "$stage/repo" config core.sparseCheckoutCone false
printf '/home/.config/quickshell/\n/home/.config/quickshell-rice.json\n/LICENSE\n' >"$stage/repo/.git/info/sparse-checkout"
git -C "$stage/repo" fetch --depth=1 --filter=blob:none origin "$rev"
git -C "$stage/repo" checkout -q --detach FETCH_HEAD
[[ "$(git -C "$stage/repo" rev-parse HEAD)" == "$rev" ]] || exit 1
mkdir -p "$stage/runtime/.config" "$stage/runtime/.cache/quickshell" "$stage/runtime/.cache/wal" "$stage/runtime/.local/bin"
cp -a "$stage/repo/home/.config/quickshell" "$stage/runtime/.config/quickshell"
cp "$stage/repo/LICENSE" "$stage/runtime/LICENSE.upstream"
cp "$stage/repo/home/.config/quickshell-rice.json" "$stage/runtime/.config/quickshell-rice.json"
export POCKET_STAGE="$stage/runtime"
python3 - <<'POCKET_PATCH'
from pathlib import Path
import json, os, re
home=Path(os.environ["POCKET_STAGE"])
root=home/".config/quickshell"
def edit(name, fn):
    p=root/name
    old=p.read_text()
    new=fn(old)
    if old == new: raise RuntimeError(f"No planned patch applied: {name}")
    p.write_text(new)
def replace(s,a,b):
    if a not in s: raise RuntimeError("Upstream anchor missing: "+a[:120])
    return s.replace(a,b,1)
# All upstream file/config helper paths are redirected into our private tree.
# Do NOT change actual HOME or XDG_RUNTIME_DIR: PipeWire and Hyprland must keep
# their real sockets.
for p in root.rglob("*.qml"):
    s=p.read_text()
    p.write_text(s.replace('Quickshell.env("HOME")','Quickshell.env("ROBIN_POCKET_HOME")'))
# Only the central Quickshell surface is instantiated.
(root/"shell.qml").write_text('//@ pragma ShellId robin-pocket-dashboard\nimport Quickshell\nScope { TopShell {} }\n')
def top(s):
    s=replace(s,'["launcher", "power", "network", "bluetooth",','["control", "launcher", "power", "network", "bluetooth",')
    a=s.index('    GlobalShortcut { name: "notch"')
    b=s.index('    // ═══════════════════════ la ventana',a)
    s=s[:a]+'''    property double lastPocketToggle: 0
    IpcHandler {
        target: "robinPocket"
        function status(): string { return ShellState.panel || "closed"; }
        function toggle(): void {
            const now = Date.now();
            if (now - root.lastPocketToggle < 300) return;
            root.lastPocketToggle = now;
            if (ShellState.open) ShellState.closePanel();
            else ShellState.togglePanel("control");
        }
        function reveal(): void { if (!ShellState.open) ShellState.togglePanel("control"); }
        function hide(): void { ShellState.closePanel(); }
        function stop(): void { Qt.quit(); }
    }

'''+s[b:]
    s=replace(s,'modelData.name === ShellState.focusedMon','modelData.name === (ShellState.focusedScreen ? ShellState.focusedScreen.name : ShellState.focusedMon)')
    s=replace(s,'exclusiveZone: Config.reserveSpace ? root.barH : 0','exclusiveZone: 0')
    s=replace(s,'WlrLayershell.namespace: "quickshell:bar"','WlrLayershell.namespace: "robin-pocket-dashboard"')
    s=replace(s,'mask: win.fsHidden ? nothing : shellRegion','mask: win.fsHidden || !ShellState.open || !win.primary ? nothing : shellRegion')
    s=replace(s,'                Region { item: leftGroup; intersection: Intersection.Combine }\n','')
    s=replace(s,'                Region { item: rightGroup; intersection: Intersection.Combine }\n','')
    s=replace(s,'active: ShellState.open && root.grabArmed && win.primary','active: false // avoid unintended focus-loss dismissal')
    s=replace(s,'onCleared: ShellState.closePanel()','onCleared: {}')
    s=replace(s,'IdleInhibitor { window: win; enabled: ShellState.caffeine && win.primary }','// Robin: idle inhibition stays with the existing session manager.')
    s=replace(s,'opacity: 1 - win.fsProg','opacity: (1 - win.fsProg) * summonProgress\n                property real summonProgress: win.primary && ShellState.open ? 1 : 0\n                Behavior on summonProgress { NumberAnimation { duration: ShellState.open ? 140 : 360; easing.type: Easing.OutCubic } }')
    # Do not instantiate a second system tray or the side-bar widgets at all.
    s=replace(s,'import Quickshell.Services.SystemTray\n','')
    a=s.index('                // ══════════════ barra: izquierda')
    b=s.index('                // ══════════════ la burbuja satélite',a)
    s=s[:a]+s[b:]
    s=replace(s,'id: bubble\n','id: bubble\n                    enabled: false\n')
    s=replace(s,'opacity: reveal','opacity: 0')
    def swap(old, new):
        nonlocal s
        s = replace(s, old, new)
    swap("anchors { top: true; left: true; right: true }",
         "anchors { top: true; bottom: true; left: true; right: true }")
    swap("mask: win.fsHidden || !ShellState.open || !win.primary ? nothing : shellRegion",
         "mask: win.fsHidden || !ShellState.open || !win.primary ? nothing : pocketDismissRegion")
    swap("Region { id: nothing; width: 0; height: 0 }",
         "Region { id: nothing; width: 0; height: 0 }\n            Region { id: pocketDismissRegion; item: pocketDismissArea }")
    swap("            Item {\n                id: surface", """            MouseArea {
                id: pocketDismissArea
                anchors.fill: parent
                enabled: ShellState.open && win.primary && !win.fsHidden
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: ShellState.closePanel()
            }

            Item {
                id: surface""")
    swap("Behavior on summonProgress { NumberAnimation { duration: ShellState.open ? 140 : 360; easing.type: Easing.OutCubic } }",
         """Behavior on summonProgress {
                    SequentialAnimation {
                        PauseAnimation { duration: ShellState.open ? 0 : 150 }
                        NumberAnimation { duration: ShellState.open ? 230 : 320; easing.type: Easing.OutCubic }
                    }
                }""")
    swap("Behavior on nw { SpringAnimation { spring: Appearance.sprTight; damping: Appearance.dmpTight; epsilon: Appearance.eppPx } }",
         "Behavior on nw { NumberAnimation { duration: ShellState.open ? 340 : 420; easing.type: Easing.OutCubic } }")
    swap("Behavior on nh { SpringAnimation { spring: Appearance.sprLoose; damping: Appearance.dmpLoose; epsilon: Appearance.eppPx } }",
         "Behavior on nh { NumberAnimation { duration: ShellState.open ? 430 : 340; easing.type: Easing.OutCubic } }")
    return s
edit("TopShell.qml",top)
def config(s):
    s=replace(s,'function applyEffects() { debounce.restart(); }','function applyEffects() { /* existing Hyprland effects are not managed here */ }')
    s=replace(s,'property bool batteryAllowIdle: true','property bool batteryAllowIdle: false')
    return s
edit("Config.qml",config)
edit("Appearance.qml",lambda s: replace(s,'readonly property string font: "JetBrains Mono Nerd Font"','readonly property string font: Quickshell.env("ROBIN_POCKET_ICON_FONT") || "JetBrainsMono Nerd Font"'))
def energy(s):
    for name in ('apply','syncDesktop','refresh'):
        s=replace(s,f'function {name}() {{',f'function {name}() {{ return; // Robin: keep power controls external\n')
    return s
edit("Energy.qml", energy)
def state(s):
    a=s.index('    NotificationServer {')
    b=s.index('    // `lastNotif`',a)
    s=s[:a]+'    QtObject { id: notifServer; property var trackedNotifications: null }\n\n'+s[b:]
    s=replace(s,'property bool caffeine: true','property bool caffeine: false')
    s=replace(s,'function updateBatteryIdle() {','function updateBatteryIdle() { return; // Never modify idle behavior.\n')
    s=replace(s,'function flash(kind, ms) {','function flash(kind, ms) { return; // Summon-only: keep automatic OSDs external.\n')
    s=replace(s,'function togglePanel(name) {','function togglePanel(name) {\n        if (["control","network","bluetooth","system","calendar"].indexOf(name) < 0) return;')
    s=replace(s,'onTriggered: Quickshell.execDetached([root.home + "/.config/hypr/awww-hotplug.sh"])','onTriggered: {}')
    s=replace(s,'function githubRefresh() {','function githubRefresh() { return;\n')
    s=replace(s,'function pokeTeamSync(): void {','function pokeTeamSync(): void { return;\n')
    s=replace(s,'function pokeTeamRefresh(): void {','function pokeTeamRefresh(): void { return;\n')
    s=replace(s,'onTriggered: if (!pacmanProc.running) pacmanProc.running = true','onTriggered: {}')
    s=replace(s,'if (String(ev.name) === "configreloaded")\n                readingReapply.restart();','if (false) readingReapply.restart();')
    s=replace(s,'readingProc.command = [root.readingTool, "status"];\n            readingProc.running = true;','// External reading mode is not polled.')
    for name in ('remoteModeProbe','pokeThemeProbe','promptEnvProbe'):
        a=s.index('id: '+name); b=s.index('running: true',a)
        s=s[:b]+s[b:].replace('running: true','running: false',1)
    # No network calls for the unrelated weather and contribution cards.
    s=replace(s,'if (!weatherProc.running)\n                weatherProc.running = true;','return;')
    s=replace(s,'onTriggered: if (!weatherProc.running) weatherProc.running = true','onTriggered: {}')
    return s
edit("ShellState.qml",state)
def control(s):
    # Remove only unsupported quick toggles, not the original control layout.
    for idx in (2,3,4,5,6):
        pattern=r'(?m)^                Toggle \{\n[^\n]*idx: '+str(idx)+r'\b[\s\S]*?^                \}\n'
        s,n=re.subn(pattern,'',s,count=1)
        if n!=1: raise RuntimeError(f"Toggle {idx} not found")
    s=replace(s,'columns: 5','columns: 3')
    s=replace(s,'            PokeTeamStrip {}','            // Desktop companion is not installed.')
    s=replace(s,'id: githubLink','id: githubLink\n                    visible: false')
    a=s.index('            // ---- weather + system')
    b=s.index('            // ---- the two doors:',a)
    s=s[:a]+s[b:]
    # Use upstream calendar in the right column rather than competing for the
    # notification D-Bus name. A calendar fits this original column width.
    index=s.index('        // ══════════════════ derecha: notificaciones')
    s=s[:index]+'''        CalendarPanel {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
'''
    return s
edit("ControlPanel.qml",control)
def notch(s):
    for name in ("launcher","overview","power","github","poke"):
        pattern=r'(?m)^    NotchLayer \{\n        anchors.fill: parent\n        active: root.mode === "'+name+r'"[\s\S]*?^    \}\n'
        s,n=re.subn(pattern,'',s,count=1)
        if n!=1: raise RuntimeError(f"Panel {name} not found")
    return s
edit("NotchContent.qml",notch)
import re

def sub(s, p, new):
    s,n=re.subn(p,lambda _:new,s,flags=re.M|re.S)
    if n!=1: raise ValueError("Unexpected Pocket source: "+p[:85])
    return s

def expand(s):
    if 'id: pocketExpansion' in s:
        return s
    if 'id: pocketStableContent' not in s:
        raise ValueError("The direct smooth patch is required first.")
    s,n=re.subn(r'^                opacity: \(1 - win\.fsProg\) \* summonProgress\n.*?(?=^                // Soft veil)', '''                opacity: (1 - win.fsProg) * Math.min(1, notch.expansion * 8)

''',s,flags=re.M|re.S)
    if n!=1: raise ValueError("Cannot locate surface fade.")
    s,n=re.subn(r'^                    property real nw: .*?(?=^                    readonly property real fl:)', '''                    // One explicit timeline: replay the capsule morph on every summon.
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

''',s, flags=re.M|re.S)
    if n!=1: raise ValueError("Cannot locate the notch geometry.")
    return s

def top(s):
    if 'id: pocketDismissArea' not in s: raise ValueError("Outside click fix missing")
    if 'id: pocketExpansion' in s: return s
    if 'id: pocketStableContent' in s: return expand(s)
    s=sub(s,r'property real nw: win\.faceW', 'property real nw: ShellState.open ? win.faceW : Math.min(88, win.faceW)')
    s=sub(s,r'property real nh: win\.faceH', 'property real nh: ShellState.open ? win.faceH : Math.min(30, win.faceH)')
    for axis,ti,to,over in [('nw',350,320,0.35),('nh',410,300,0.55)]:
        s=sub(s,r'^                    Behavior on '+axis+r' \{[^\n]*\}', f'''                    Behavior on {axis} {{
                        NumberAnimation {{
                            duration: ShellState.open ? {ti} : {to}
                            easing.type: ShellState.open ? Easing.OutBack : Easing.InOutCubic
                            easing.overshoot: {over}
                        }}
                    }}''')
    for name,expr in [('fl','notch.fl'),('rb','notch.rb'),('w','notch.nw'),('h','notch.height')]:
        s=sub(s,r'readonly property real '+name+r': '+re.escape(expr)+r'(?=\s*\n)', f'readonly property real {name}: root.island ? 0 : {expr}')
    return expand(sub(s,r'^                    NotchContent \{\n.*?^                    \}', '''                    Item {
                        x: root.island ? 0 : notch.fl
                        width: notch.nw
                        height: notch.height
                        clip: true
                        NotchContent {
                            id: pocketStableContent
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
                    }'''))

def layer(s):
    if 'property real pocketProgress:' in s: return s
    s=sub(s,r'^    visible: opacity > 0\.01$', '    visible: opacity > 0.01\n    enabled: active')
    return sub(s,r'^    opacity: active \? 1 : 0\n.*?^    transform: Translate \{ x: layer.slide \}', '''    property real pocketProgress: active ? 1 : 0
    Behavior on pocketProgress {
        SequentialAnimation {
            PauseAnimation { duration: layer.active ? 75 : 0 }
            NumberAnimation { duration: layer.active ? 220 : 120; easing.type: Easing.OutCubic }
        }
    }
    opacity: pocketProgress
    scale: 1
    readonly property real slide: (1-pocketProgress)*origin*10
    transform: Translate { x: layer.slide; y: (1-layer.pocketProgress)*8 }''')

def control(s):
    if 'property real pocketPress:' in s: return s
    return sub(s,r'^                    property real ent: ShellState\.mode === "control" \? 1 : 0\n.*?^                    transform: Translate \{ y: \(1 - tg\.ent\) \* 12 \}', '''                    property real ent: ShellState.mode === "control" ? 1 : 0
                    Behavior on ent {
                        SequentialAnimation {
                            PauseAnimation { duration: ShellState.mode === "control" ? 55 + Math.min(tg.idx, 2)*35 : 0 }
                            NumberAnimation { duration: ShellState.mode === "control" ? 210 : 100; easing.type: Easing.OutCubic }
                        }
                    }
                    property real pocketPress: tgMa.pressed ? 0.97 : 1
                    Behavior on pocketPress {
                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                    }
                    scale: pocketPress
                    transform: Translate { y: (1-tg.ent)*5 }''')

edit("TopShell.qml",top)
edit("NotchLayer.qml",layer)
edit("ControlPanel.qml",control)
from pathlib import Path
import re

def once(s,a,b):
    if s.count(a)!=1: raise ValueError("Unexpected Pocket source: "+a[:75])
    return s.replace(a,b,1)

def top_polish(s):
    if "motionProgress: notch.expansion" in s: return s
    if "id: pocketExpansion" not in s: raise ValueError("Install the repeatable expansion patch first.")
    return once(s,"id: pocketStableContent\n","id: pocketStableContent\n                            motionProgress: notch.expansion\n")

def content_polish(s):
    if "id: pocketControlFace" in s: return s
    s=once(s,"property int barH: 32","property int barH: 32\n    property real motionProgress: 1")
    return once(s,'''    NotchLayer {
        anchors.fill: parent
        active: root.mode === "control"
        origin: 1   // the notification bell is on the right
        ControlPanel { anchors.fill: parent }
    }''','''    NotchLayer {
        id: pocketControlFace
        anchors.fill: parent
        active: root.mode === "control"
        origin: 1
        ControlPanel {
            anchors.fill: parent
            motionProgress: Math.min(root.motionProgress, pocketControlFace.pocketProgress)
        }
    }''')

def control_polish(s):
    if "function pocketPhase(" in s: return s
    s=once(s,"    id: root\n",'''    id: root
    property real motionProgress: 1
    function pocketPhase(a, b) {
        const t = Math.max(0, Math.min(1, (motionProgress-a)/(b-a)));
        return t*t*(3-2*t);
    }
''')
    for a,name,start,end,x,y in [
        ("        MediaPanel {","media",0.25,0.78,-20,12),
        ("        ColumnLayout {\n            // maximumWidth","controls",0.36,0.87,0,17),
        ("        CalendarPanel {","calendar",0.47,0.98,20,12)
    ]:
        first,sep,rest=a.partition("\n")
        s=once(s,a,first+f'''
            opacity: root.pocketPhase({start}, {end})
            transform: Translate {{
                x: {x} * (1-root.pocketPhase({start}, {end}))
                y: {y} * (1-root.pocketPhase({start}, {end}))
            }}'''+(sep+rest if sep else ""))
    s,n=re.subn(r'^                    property real ent: ShellState\.mode === "control" \? 1 : 0\n.*?(?=^                    property real pocketPress:)',"",s,flags=re.M|re.S)
    if n!=1: raise ValueError("Toggle animation not found")
    s=once(s,"transform: Translate { y: (1-tg.ent)*5 }",'''transform: Translate {
                        y: 12 * (1-root.pocketPhase(0.40+Math.min(tg.idx,2)*0.07, 0.83+Math.min(tg.idx,2)*0.07))
                    }''')
    s=once(s,"idx: 7\n","idx: 2\n")
    s=once(s,"id: performanceLink\n",'''id: performanceLink
                    scale: performanceMa.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
''')
    return s

def calendar_polish(s):
    if "id: pocketMonthFlight" in s: return s
    s=once(s,"    id: root\n",'''    id: root
    property real monthMotion: 1
    property int monthDirection: 1
    function animateMonth(direction) {
        pocketMonthFlight.stop();
        monthDirection = direction;
        monthMotion = 0;
        pocketMonthFlight.start();
    }
    NumberAnimation {
        id: pocketMonthFlight
        target: root
        property: "monthMotion"
        from: 0; to: 1
        duration: 215
        easing.type: Easing.OutCubic
    }
''')
    s=once(s,"            root.viewMonth--;\n        }\n    }","            root.viewMonth--;\n        }\n        root.animateMonth(-1);\n    }")
    s=once(s,"            root.viewMonth++;\n        }\n    }","            root.viewMonth++;\n        }\n        root.animateMonth(1);\n    }")
    return once(s,"        Grid {\n            Layout.fillWidth: true",'''        Grid {
            opacity: 0.42 + 0.58*root.monthMotion
            transform: Translate { x: 18*(1-root.monthMotion)*root.monthDirection }
            Layout.fillWidth: true''')

def media_polish(s):
    if "property real pocketTransportPress:" in s: return s
    s=once(s,"                    opacity: transport.util ? 1 : 0.3",'''                    property real pocketTransportPress: transportMa.pressed && transport.util ? 0.91 : 1
                    scale: pocketTransportPress
                    Behavior on pocketTransportPress { NumberAnimation { duration: 125; easing.type: Easing.OutCubic } }
                    opacity: transport.util ? 1 : 0.3''')
    s=once(s,"                        scale: transportMa.pressed ? 0.90 : 1\n","")
    s=once(s,"                        Behavior on scale { SpringAnimation { spring: Appearance.sprTight; damping: Appearance.dmpTight; epsilon: Appearance.eppScale } }\n","")
    return once(s,"Behavior on scale { SpringAnimation { spring: Appearance.sprPanel; damping: Appearance.dmpPanel; epsilon: Appearance.eppScale } }","Behavior on scale { enabled: root.visible; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }")

def slider_polish(s):
    if "enabled: root.visible && !drag.pressed" in s: return s
    return once(s,"enabled: !drag.pressed","enabled: root.visible && !drag.pressed")

def state_polish(s):
    if "property bool pocketSpectrumVisible:" in s: return s
    s=once(s,"    readonly property int bands: 8","    readonly property bool pocketSpectrumVisible: root.open && root.mode === \"control\"\n    readonly property int bands: 8")
    s=once(s,"running: cavaProc.running || !root.cavaQuieto","running: root.pocketSpectrumVisible && (cavaProc.running || !root.cavaQuieto)")
    s=once(s,"        running: root.mediaLive\n        onTriggered: cavaProc.running = true","        running: root.pocketSpectrumVisible && root.mediaLive\n        onTriggered: cavaProc.running = true")
    s=once(s,"    onMediaLiveChanged: if (!root.mediaLive) cavaProc.running = false",'''    onMediaLiveChanged: if (!root.mediaLive) cavaProc.running = false
    onPocketSpectrumVisibleChanged: if (!root.pocketSpectrumVisible) {
        cavaProc.running = false;
        root.levels = new Array(root.bands).fill(0);
        root.cavaTarget = new Array(root.bands).fill(0);
        root.cavaQuieto = true;
    }''')
    s=once(s,'                const parts = line.split(";");','                if (!root.pocketSpectrumVisible) return;\n                const parts = line.split(";");')
    return once(s,"interval: 500; repeat: true; running: root.player !== null && (root.open || root.mediaLive)","interval: 500; repeat: true; triggeredOnStart: true; running: root.player !== null && root.pocketSpectrumVisible")

POLISH = [
    ("TopShell.qml",top_polish), ("NotchContent.qml",content_polish),
    ("ControlPanel.qml",control_polish), ("CalendarPanel.qml",calendar_polish),
    ("MediaPanel.qml",media_polish), ("NotchSlider.qml",slider_polish),
    ("ShellState.qml",state_polish),
]

for name,fn in POLISH:
    edit(name,fn)
p=home/".config/quickshell-rice.json"
cfg=json.loads(p.read_text())
cfg.update(language="en",notchStyle="island",notchColor="#000000",islandGap=8,
           reserveSpace=False,showArch=False,showWorkspaces=False,showAppName=False,
           showTray=False,stageEnabled=False,hoverPreview=False,batteryAllowIdle=False,
           fontUI="sans-serif",clockSize=17)
p.write_text(json.dumps(cfg,indent=4)+"\n")
# Original pywal color structure, scoped to our dashboard (no wallpaper change).
palette={"special":{"background":"#111820","foreground":"#e8f3fc","cursor":"#9bcfff"},
         "colors":{f"color{i}":v for i,v in enumerate(["#111820","#de8692","#8fc7b0","#e8c58d","#91c9f6","#b6a8e3","#8ad6e7","#e8f3fc","#53606e","#f2a9b4","#a4d5c1","#f4d6ab","#b2dcff","#d4c7f4","#b9e8ef","#f4f9ff"])},
         "wallpaper":""}
(home/".cache/wal/colors.json").write_text(json.dumps(palette))
print("Pocket direct smooth motion enabled; system integration disabled.")
POCKET_PATCH
chmod +x "$stage/runtime/.config/quickshell/scripts/"*.sh
# Install an independent stable launcher. The actual session's env is preserved.
cat >"$stage/launcher" <<'LAUNCHER'
#!/usr/bin/env bash
set -eu
root="$HOME/.local/share/robin-pocket/current"
qml="$root/.config/quickshell/shell.qml"
state="$HOME/.local/state/robin-pocket"
mkdir -p "$state"
export ROBIN_POCKET_HOME="$root"
ROBIN_POCKET_ICON_FONT="$(fc-list : family 2>/dev/null | tr ',' '\n' | grep -Ei '^JetBrains[[:space:]]*Mono Nerd Font$' | head -1 || true)"
export ROBIN_POCKET_ICON_FONT
ipc() { timeout 2s qs -p "$qml" ipc call robinPocket "$@"; }
exec 9>"$state/start.lock"
flock 9
act="${1:-toggle}"
case "$act" in
    status) ipc status; exit ;;
    stop) ipc stop 2>/dev/null || true; exit ;;
    hide) ipc hide 2>/dev/null || true; exit ;;
    start|show|toggle) ;;
    *) echo 'Usage: robin-pocket [start|toggle|show|hide|status|stop]'; exit 2 ;;
esac
if ! ipc status >/dev/null 2>&1; then
    nohup qs -p "$qml" >"$state/dashboard.log" 2>&1 </dev/null 9>&- &
    for i in {1..60}; do
        ipc status >/dev/null 2>&1 && break
        sleep 0.15
    done
    if ! ipc status >/dev/null 2>&1; then
        echo "Pocket dashboard failed to start. See $state/dashboard.log" >&2
        tail -25 "$state/dashboard.log" >&2
        exit 1
    fi
fi
[[ "$act" == show ]] && act=reveal
[[ "$act" == start ]] || ipc "$act"
LAUNCHER
chmod 700 "$stage/launcher"
# Versioned installation, retain previous version if a smoke test fails.
version=$(mktemp -d "$base/release-${rev:0:10}.XXXXXX")
rmdir "$version"
mv "$stage/runtime" "$version"
old=$(readlink "$base/current" || true)
[[ ! -e "$base/current" || -L "$base/current" ]] || { echo "Unexpected install path; stopping"; exit 1; }
if [[ -x "$launcher" ]]; then "$launcher" stop || true; fi
ln -sfn "$version" "$base/current.new"
mv -Tf "$base/current.new" "$base/current"
install -m 700 "$stage/launcher" "$launcher"
if ! "$launcher" start; then
    "$launcher" stop || true
    if [[ -n "$old" ]]; then ln -sfn "$old" "$base/current"; else unlink "$base/current"; fi
    echo 'Start test failed: no permanent Hyprland binding was installed.' >&2
    exit 1
fi
# Preserve other bindings: choose first unused key on the live instance.
hyprctl -j binds >"$stage/binds.json"
key=$(python3 - "$stage/binds.json" "$state/key" <<'PY'
import json,sys
from pathlib import Path
binds=json.loads(Path(sys.argv[1]).read_text())
previous=Path(sys.argv[2])
if previous.exists():
    last=previous.read_text().strip()
    if any("robin-pocket toggle" in str(b.get("arg","")) for b in binds):
        print(last)
        raise SystemExit
for mask,name,key in [(64,"SUPER","D"),(65,"SUPER + SHIFT","D"),(68,"SUPER + CTRL","D"),(69,"SUPER + CTRL + SHIFT","D"),(72,"SUPER + ALT","D")]:
    if not any(int(b.get("modmask",-1))==mask and (str(b.get("key","")).lower()==key.lower() or int(b.get("keycode",0) or 0)==40) for b in binds):
        print(name+" + "+key)
        break
else: raise SystemExit("No spare dashboard key; launch directly with robin-pocket.")
PY
)
# Add only the dedicated source line. Never replace Hyprland's settings.
backup="$state/hyprland.lua.before-pocket.$(date +%s)"
cp -p "$conf" "$backup"
printf '%s\n' "-- Pocket Dots dashboard only." "hl.bind(\"$key\", hl.dsp.exec_cmd(os.getenv(\"HOME\") .. \"/.local/bin/robin-pocket toggle\"))" >"$stage/hook"
install -m 600 "$stage/hook" "$hook"
python3 - "$conf" <<'PY'
import os,sys,tempfile
from pathlib import Path
p=Path(sys.argv[1])
line='-- ROBIN POCKET DASHBOARD (managed)\ndofile(os.getenv("HOME") .. "/.config/hypr/robin-pocket-dashboard.lua")\n'
s=p.read_text()
if line not in s:
    # append against current contents, not an earlier snapshot
    with p.open("a") as f: f.write("\n"+line)
PY
printf '%s\n' "$key" >"$state/key"
# Reload once rather than register a duplicate after an automatic config reload.
hyprctl reload
"$launcher" show
echo
echo "Installed: Pocket Dots dashboard / $key to open or close."
echo "Existing Waybar, Hyprlock, Hypridle, notification service and lid settings unchanged."
echo "Logs: $state/dashboard.log"
echo "Undo: bash $0 uninstall"
