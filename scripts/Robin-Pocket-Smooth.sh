#!/usr/bin/env bash
set -eu
launch="$HOME/.local/bin/robin-pocket"
dir="$HOME/.local/share/robin-pocket/current/.config/quickshell"
state="$HOME/.local/state/robin-pocket"
python3 - "$dir" "$launch" <<'PY'
from pathlib import Path
import sys, shutil, subprocess, time
import re

def sub(s, p, new):
    s,n=re.subn(p,lambda _:new,s,flags=re.M|re.S)
    if n!=1: raise ValueError("Unexpected Pocket source: "+p[:85])
    return s

def top(s):
    if 'id: pocketDismissArea' not in s: raise ValueError("Outside click fix missing")
    if 'id: enterFade' not in s:
        s=sub(s,r'^                property real summonProgress:.*?(?=^                // Soft veil)', '''                readonly property bool pocketSummoned: win.primary && ShellState.open
                property real summonProgress: 0
                property bool fadeReady: false

                function updateSummonFade() {
                    if (!fadeReady) return;
                    enterFade.stop();
                    exitFade.stop();
                    if (pocketSummoned) {
                        summonProgress = 0;
                        enterFade.restart();
                    } else {
                        exitFade.restart();
                    }
                }

                onPocketSummonedChanged: updateSummonFade()
                Component.onCompleted: {
                    fadeReady = true;
                    if (pocketSummoned) updateSummonFade();
                }

                NumberAnimation {
                    id: enterFade
                    target: surface
                    property: "summonProgress"
                    from: 0
                    to: 1
                    duration: 300
                    easing.type: Easing.InOutSine
                }

                SequentialAnimation {
                    id: exitFade
                    PauseAnimation { duration: 190 }
                    NumberAnimation {
                        target: surface
                        property: "summonProgress"
                        to: 0
                        duration: 135
                        easing.type: Easing.OutCubic
                    }
                }

''')
    if 'id: pocketStableContent' in s: return s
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
    return sub(s,r'^                    NotchContent \{\n.*?^                    \}', '''                    Item {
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
                    }''')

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
d=Path(sys.argv[1])
launch=sys.argv[2]
pending=[]
for name,fn in [('TopShell.qml',top),('NotchLayer.qml',layer),('ControlPanel.qml',control)]:
    p=d/name
    old=p.read_text()
    new=fn(old)
    if new!=old: pending.append((p,new))
if pending:
    subprocess.run([launch,'stop'],check=True)
    for _ in range(30):
        if subprocess.run([launch,'status'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode!=0: break
        time.sleep(.1)
    else:
        raise RuntimeError("Dashboard did not stop; no changes made.")
    time.sleep(.3)
    for p,new in pending:
        b=p.with_name(p.name+'.before-direct-smooth')
        if not b.exists(): shutil.copy2(p,b)
        p.write_text(new)
print("Robin Pocket direct smooth installed.")
PY
if ! "$launch" show; then
    sleep .6
    if ! "$launch" show; then
        echo "Startup failed. Preserving log and restoring last working animation."
        [ ! -f "$state/dashboard.log" ] || cp -p "$state/dashboard.log" "$state/dashboard.failed-smooth.log"
        "$launch" stop || true
        sleep .5
        for name in TopShell NotchLayer ControlPanel; do
            [ ! -f "$dir/$name.qml.before-direct-smooth" ] || cp -p "$dir/$name.qml.before-direct-smooth" "$dir/$name.qml"
        done
        "$launch" show
        exit 1
    fi
fi
"$launch" status
