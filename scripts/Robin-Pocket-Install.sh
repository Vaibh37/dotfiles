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
from pathlib import Path
import re

def exact(s, old, new):
    if s.count(old) != 1:
        raise ValueError("Unexpected Pocket source: " + old[:90])
    return s.replace(old, new, 1)

def pattern(s, old, new):
    s, n = re.subn(old, lambda _: new, s, count=1, flags=re.M|re.S)
    if n != 1:
        raise ValueError("Unexpected Pocket source: " + old[:90])
    return s

def cinematic_top(s):
    if "property real pocketShift:" in s:
        return s
    if "id: pocketDismissArea" not in s:
        raise ValueError("Apply the outside-click patch first.")
    s = exact(s, "import QtQuick\n", "import QtQuick\nimport QtQml\n")
    s = pattern(s, r'^                Behavior on summonProgress \{.*?(?=^                // Soft veil)', '''
                Behavior on summonProgress {
                    SequentialAnimation {
                        PauseAnimation { duration: ShellState.open ? 0 : 345 }
                        NumberAnimation {
                            duration: ShellState.open ? 115 : 190
                            easing.type: ShellState.open ? Easing.OutQuad : Easing.InQuad
                        }
                    }
                }

'''.lstrip("\n"))
    s = exact(s, '''                    y: notch.gap

                    property real nw: win.faceW
                    property real nh: win.faceH''', '''                    y: notch.gap + pocketShift
                    property real pocketShift: ShellState.open ? 0 : -15
                    Behavior on pocketShift {
                        NumberAnimation { duration: ShellState.open ? 400 : 500; easing.type: Easing.OutCubic }
                    }

                    property real nw: ShellState.open ? win.faceW : Math.min(88, win.faceW)
                    property real nh: ShellState.open ? win.faceH : Math.min(30, win.faceH)''')
    for axis, delay_in, delay_out, dur_in, dur_out, overshoot in (
        ("nw", 0, 150, 460, 375, 1.15),
        ("nh", 54, 80, 585, 340, 1.30),
    ):
        s = pattern(s, r'^                    Behavior on '+axis+r' \{[^\n]*\}', f'''                    Behavior on {axis} {{
                        SequentialAnimation {{
                            PauseAnimation {{ duration: ShellState.open ? {delay_in} : {delay_out} }}
                            NumberAnimation {{
                                duration: ShellState.open ? {dur_in} : {dur_out}
                                easing.type: ShellState.open ? Easing.OutBack : Easing.InOutCubic
                                easing.overshoot: {overshoot}
                            }}
                        }}
                    }}''')
    s = pattern(s, r'^                    NotchContent \{\n.*?^                    \}', '''                    Item {
                        x: root.island ? 0 : notch.fl
                        width: notch.nw
                        height: notch.height
                        clip: true
                        NotchContent {
                            id: pocketContent
                            anchors.horizontalCenter: parent.horizontalCenter
                            mode: ShellState.open && win.primary ? win.faceMode : ""
                            width: Math.min(1080, ShellState.maxNotchW)
                            height: 526
                            Binding {
                                target: pocketContent; property: "width"
                                value: win.faceW
                                when: ShellState.open && win.primary
                                restoreMode: Binding.RestoreNone
                            }
                            Binding {
                                target: pocketContent; property: "height"
                                value: Math.max(1, win.faceH - notch.gap)
                                when: ShellState.open && win.primary
                                restoreMode: Binding.RestoreNone
                            }
                        }
                    }''')
    return s

def cinematic_layer(s):
    if "property real pocketLift:" in s:
        return s
    s = exact(s, '    visible: opacity > 0.01', '    visible: opacity > 0.01\n    enabled: active')
    s = pattern(s, r'^    opacity: active \? 1 : 0\n.*?^    transform: Translate \{ x: layer.slide \}', '''    opacity: active ? 1 : 0
    Behavior on opacity {
        SequentialAnimation {
            PauseAnimation { duration: layer.active ? 130 : 0 }
            NumberAnimation { duration: layer.active ? 240 : 135; easing.type: Easing.OutCubic }
        }
    }

    scale: active ? 1 : 0.985
    Behavior on scale {
        NumberAnimation { duration: layer.active ? 420 : 180; easing.type: Easing.OutCubic }
    }

    property real slide: active ? 0 : origin * 16
    property real pocketLift: active ? 0 : 18
    Behavior on slide {
        NumberAnimation { duration: layer.active ? 390 : 180; easing.type: Easing.OutCubic }
    }
    Behavior on pocketLift {
        NumberAnimation { duration: layer.active ? 430 : 180; easing.type: Easing.OutCubic }
    }
    transform: Translate { x: layer.slide; y: layer.pocketLift }''')
    return s

def cinematic_control(s):
    if "component PocketFlight:" in s:
        return s
    s = exact(s, "    id: root\n", '''    id: root

    component PocketFlight: Translate {
        property int delayMs: 0
        property real drift: 0
        property real progress: ShellState.mode === "control" ? 1 : 0
        x: (1 - progress) * drift
        y: (1 - progress) * 34
        Behavior on progress {
            SequentialAnimation {
                PauseAnimation { duration: ShellState.mode === "control" ? delayMs : 0 }
                NumberAnimation {
                    duration: ShellState.mode === "control" ? 390 : 135
                    easing.type: ShellState.mode === "control" ? Easing.OutBack : Easing.OutCubic
                    easing.overshoot: 1.05
                }
            }
        }
    }
''')
    for anchor, name, delay, drift in (
        ("        MediaPanel {", "mediaFlight", 105, -26),
        ("        ColumnLayout {\n            // maximumWidth", "controlFlight", 165, 0),
        ("        CalendarPanel {", "calendarFlight", 235, 26),
    ):
        parts = anchor.split("\n", 1)
        replacement = parts[0] + f'''
            opacity: Math.max(0, Math.min(1, {name}.progress))
            transform: PocketFlight {{ id: {name}; delayMs: {delay}; drift: {drift} }}'''
        if len(parts) == 2:
            replacement += "\n" + parts[1]
        s = exact(s, anchor, replacement)
    s = exact(s, 'idx: 7\n', 'idx: 2\n')
    s = exact(s, 'tg.idx * 32', '180 + tg.idx * 65')
    s = pattern(s, r'(?<=PauseAnimation \{ duration: ShellState.mode === "control" \? 180 \+ tg.idx \* 65 : 0 \}\n)                            SpringAnimation \{.*?^                            \}', '''                            NumberAnimation {
                                duration: ShellState.mode === "control" ? 330 : 140
                                easing.type: ShellState.mode === "control" ? Easing.OutBack : Easing.OutCubic
                                easing.overshoot: 1.0
                            }''')
    s = exact(s, '                    scale: 0.82 + 0.18 * tg.ent', '''                    property real pocketPress: tgMa.pressed ? 0.94 : 1
                    Behavior on pocketPress {
                        NumberAnimation { duration: tgMa.pressed ? 85 : 235; easing.type: tgMa.pressed ? Easing.OutQuad : Easing.OutBack }
                    }
                    scale: (0.90 + 0.10 * tg.ent) * pocketPress''')
    return s

edit("TopShell.qml", cinematic_top)
edit("NotchLayer.qml", cinematic_layer)
edit("ControlPanel.qml", cinematic_control)

from pathlib import Path
import re, sys

def change(s,a,b):
    if s.count(a)!=1: raise ValueError("Unexpected Pocket source: "+a[:90])
    return s.replace(a,b,1)

def rx(s,a,b):
    s,n=re.subn(a,lambda _:b,s,count=1,flags=re.M|re.S)
    if n!=1: raise ValueError("Unexpected Pocket source: "+a[:90])
    return s

def smooth_top(s):
    if 'property real pocketShift:' not in s: raise ValueError("Cinematic patch missing")
    s=change(s,'ShellState.open ? 0 : 345','ShellState.open ? 0 : 250')
    s=change(s,'ShellState.open ? 115 : 190','ShellState.open ? 90 : 130')
    s=change(s,'ShellState.open ? 0 : -15','ShellState.open ? 0 : -8')
    s=change(s,'ShellState.open ? 400 : 500','ShellState.open ? 290 : 350')
    s=change(s,'ShellState.open ? 0 : 150','ShellState.open ? 0 : 80')
    s=change(s,'ShellState.open ? 460 : 375','ShellState.open ? 365 : 300')
    s=change(s,'ShellState.open ? 54 : 80','ShellState.open ? 24 : 20')
    s=change(s,'ShellState.open ? 585 : 340','ShellState.open ? 425 : 290')
    s=change(s,'easing.overshoot: 1.15','easing.overshoot: 0.35')
    s=rx(s,r'easing\.overshoot: 1\.3[0]?\b','easing.overshoot: 0.55')
    for name,expr in [('fl','notch.fl'),('rb','notch.rb'),('w','notch.nw'),('h','notch.height')]:
        s=change(s,f'readonly property real {name}: {expr}',f'readonly property real {name}: root.island ? 0 : {expr}')
    return s

def smooth_layer(s):
    return rx(s,r'^    opacity: active \? 1 : 0\n.*?^    transform: Translate \{ x: layer.slide; y: layer.pocketLift \}','''    // Robin smooth: one animation drives opacity and translation.
    property real pocketProgress: active ? 1 : 0
    Behavior on pocketProgress {
        SequentialAnimation {
            PauseAnimation { duration: layer.active ? 85 : 0 }
            NumberAnimation { duration: layer.active ? 190 : 105; easing.type: Easing.OutCubic }
        }
    }
    opacity: pocketProgress
    scale: 1
    readonly property real slide: (1-pocketProgress)*origin*8
    readonly property real pocketLift: (1-pocketProgress)*8
    transform: Translate { x: layer.slide; y: layer.pocketLift }''')

def smooth_control(s):
    s=rx(s,r'(?:x: \(1\s*-\s*progress\)\s*\*\s*drift;?\s*\n?\s*y: \(1\s*-\s*progress\)\s*\*\s*)34','x: (1-progress)*drift; y: (1-progress)*16')
    s=change(s,'ShellState.mode === "control" ? 390 : 135','ShellState.mode === "control" ? 235 : 100')
    s=rx(s,r'(easing\.type: ShellState\.mode === "control" \? Easing\.OutBack : Easing\.OutCubic\s*;?\s*)easing\.overshoot: 1\.05','easing.type: Easing.OutCubic')
    for old,new in [('delayMs: 105; drift: -26','delayMs: 100; drift: -12'),('delayMs: 165; drift: 0','delayMs: 135; drift: 0'),('delayMs: 235; drift: 26','delayMs: 170; drift: 12')]:
        s=change(s,old,new)
    s=rx(s,r'^                    property real ent: ShellState\.mode === "control" \? 1 : 0\n.*?^                    property real pocketPress:', '                    // The column cascade is enough; no nested entrance animation.\n                    property real pocketPress:')
    s=change(s,'tgMa.pressed ? 0.94 : 1','tgMa.pressed ? 0.97 : 1')
    s=change(s,'tgMa.pressed ? 85 : 235','tgMa.pressed ? 75 : 150')
    s=change(s,'tgMa.pressed ? Easing.OutQuad : Easing.OutBack','Easing.OutCubic')
    s=rx(s,r'^                    scale: \(0\.90\s*\+\s*0\.10\s*\*\s*tg\.ent\)\s*\*\s*pocketPress\n                    transform: Translate \{ y: \(1 - tg\.ent\) \* 12 \}', '                    scale: pocketPress')
    return s

edit("TopShell.qml", smooth_top)
edit("NotchLayer.qml", smooth_layer)
edit("ControlPanel.qml", smooth_control)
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
print("Pocket Cinematic motion enabled; system integration disabled.")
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
