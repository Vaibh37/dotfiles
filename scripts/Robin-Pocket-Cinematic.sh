#!/usr/bin/env bash
set -eu
launch="$HOME/.local/bin/robin-pocket"
dir="$HOME/.local/share/robin-pocket/current/.config/quickshell"

python3 - "$dir" "$launch" <<'PY'
from pathlib import Path
import re, sys, shutil, subprocess

d=Path(sys.argv[1])
def swap(s,a,b):
    if s.count(a)!=1: raise ValueError("Unexpected source: "+a[:80])
    return s.replace(a,b,1)
def sub(s,a,b):
    s,n=re.subn(a,lambda _:b,s,count=1,flags=re.M|re.S)
    if n!=1: raise ValueError("Unexpected source: "+a[:80])
    return s

def top(s):
    if "id: pocketDismissArea" not in s: raise ValueError("Outside-click fix missing")
    s=swap(s,'import QtQuick\n','import QtQuick\nimport QtQml\n')
    s=sub(s,r'^                Behavior on summonProgress \{.*?(?=^                // Soft veil)','''                Behavior on summonProgress {
                    SequentialAnimation {
                        PauseAnimation { duration: ShellState.open ? 0 : 345 }
                        NumberAnimation { duration: ShellState.open ? 115 : 190; easing.type: Easing.OutQuad }
                    }
                }

''')
    s=swap(s,'y: notch.gap\n\n                    property real nw: win.faceW\n                    property real nh: win.faceH','''y: notch.gap + pocketShift
                    property real pocketShift: ShellState.open ? 0 : -15
                    Behavior on pocketShift { NumberAnimation { duration: ShellState.open ? 400 : 500; easing.type: Easing.OutCubic } }
                    property real nw: ShellState.open ? win.faceW : Math.min(88, win.faceW)
                    property real nh: ShellState.open ? win.faceH : Math.min(30, win.faceH)''')
    for axis,di,do,ti,to,over in [('nw',0,150,460,375,1.15),('nh',54,80,585,340,1.30)]:
        s=sub(s,r'^                    Behavior on '+axis+r' \{[^\n]*\}',f'''                    Behavior on {axis} {{
                        SequentialAnimation {{
                            PauseAnimation {{ duration: ShellState.open ? {di} : {do} }}
                            NumberAnimation {{ duration: ShellState.open ? {ti} : {to}; easing.type: ShellState.open ? Easing.OutBack : Easing.InOutCubic; easing.overshoot: {over} }}
                        }}
                    }}''')
    return sub(s,r'^                    NotchContent \{\n.*?^                    \}','''                    Item {
                        x: root.island ? 0 : notch.fl
                        width: notch.nw; height: notch.height; clip: true
                        NotchContent {
                            id: pocketContent
                            anchors.horizontalCenter: parent.horizontalCenter
                            mode: ShellState.open && win.primary ? win.faceMode : ""
                            width: Math.min(1080, ShellState.maxNotchW); height: 526
                            Binding { target: pocketContent; property: "width"; value: win.faceW; when: ShellState.open && win.primary; restoreMode: Binding.RestoreNone }
                            Binding { target: pocketContent; property: "height"; value: Math.max(1,win.faceH-notch.gap); when: ShellState.open && win.primary; restoreMode: Binding.RestoreNone }
                        }
                    }''')

def layer(s):
    s=swap(s,'    visible: opacity > 0.01','    visible: opacity > 0.01\n    enabled: active')
    return sub(s,r'^    opacity: active \? 1 : 0\n.*?^    transform: Translate \{ x: layer.slide \}','''    opacity: active ? 1 : 0
    Behavior on opacity { SequentialAnimation {
        PauseAnimation { duration: layer.active ? 130 : 0 }
        NumberAnimation { duration: layer.active ? 240 : 135; easing.type: Easing.OutCubic }
    } }
    scale: active ? 1 : 0.985
    Behavior on scale { NumberAnimation { duration: layer.active ? 420 : 180; easing.type: Easing.OutCubic } }
    property real slide: active ? 0 : origin * 16
    property real pocketLift: active ? 0 : 18
    Behavior on slide { NumberAnimation { duration: layer.active ? 390 : 180; easing.type: Easing.OutCubic } }
    Behavior on pocketLift { NumberAnimation { duration: layer.active ? 430 : 180; easing.type: Easing.OutCubic } }
    transform: Translate { x: layer.slide; y: layer.pocketLift }''')

def control(s):
    s=swap(s,'    id: root\n','''    id: root
    component PocketFlight: Translate {
        property int delayMs: 0
        property real drift: 0
        property real progress: ShellState.mode === "control" ? 1 : 0
        x: (1-progress)*drift; y: (1-progress)*34
        Behavior on progress { SequentialAnimation {
            PauseAnimation { duration: ShellState.mode === "control" ? delayMs : 0 }
            NumberAnimation { duration: ShellState.mode === "control" ? 390 : 135; easing.type: ShellState.mode === "control" ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.05 }
        } }
    }
''')
    for anchor,name,delay,drift in [('        MediaPanel {','mediaFlight',105,-26),('        ColumnLayout {\n            // maximumWidth','controlFlight',165,0),('        CalendarPanel {','calendarFlight',235,26)]:
        a,_,b=anchor.partition('\n')
        s=swap(s,anchor,a+f'\n            opacity: Math.max(0,Math.min(1,{name}.progress))\n            transform: PocketFlight {{ id: {name}; delayMs: {delay}; drift: {drift} }}'+('\n'+b if b else ''))
    s=swap(s,'idx: 7\n','idx: 2\n')
    s=swap(s,'tg.idx * 32','180 + tg.idx * 65')
    s=sub(s,r'(?<=PauseAnimation \{ duration: ShellState.mode === "control" \? 180 \+ tg.idx \* 65 : 0 \}\n)                            SpringAnimation \{.*?^                            \}','''                            NumberAnimation { duration: ShellState.mode === "control" ? 330 : 140; easing.type: ShellState.mode === "control" ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.0 }''')
    return swap(s,'                    scale: 0.82 + 0.18 * tg.ent','''                    property real pocketPress: tgMa.pressed ? 0.94 : 1
                    Behavior on pocketPress { NumberAnimation { duration: tgMa.pressed ? 85 : 235; easing.type: tgMa.pressed ? Easing.OutQuad : Easing.OutBack } }
                    scale: (0.90+0.10*tg.ent)*pocketPress''')

edits=[(d/'TopShell.qml',top,'property real pocketShift:'),
       (d/'NotchLayer.qml',layer,'property real pocketLift:'),
       (d/'ControlPanel.qml',control,'component PocketFlight:')]
pending=[]
for p,fn,mark in edits:
    old=p.read_text()
    if mark not in old: pending.append((p,fn(old)))
if pending:
    subprocess.run([sys.argv[2],'stop'],check=True)
    for p,new in pending:
        backup=p.with_name(p.name+'.before-cinema')
        if not backup.exists(): shutil.copy2(p,backup)
        p.write_text(new)
print("Pocket Cinematic motion installed.")
PY

if ! "$launch" show; then
    echo "New motion failed start test. Restoring previous animation."
    "$launch" stop || true
    for name in TopShell NotchLayer ControlPanel; do
        [ ! -f "$dir/$name.qml.before-cinema" ] || cp -p "$dir/$name.qml.before-cinema" "$dir/$name.qml"
    done
    "$launch" show
    exit 1
fi
