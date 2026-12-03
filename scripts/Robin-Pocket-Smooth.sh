#!/usr/bin/env bash
set -eu
launch="$HOME/.local/bin/robin-pocket"
dir="$HOME/.local/share/robin-pocket/current/.config/quickshell"

python3 - "$dir" "$launch" <<'PY'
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
import shutil, subprocess
d=Path(sys.argv[1])
edits=[("TopShell.qml",smooth_top,"easing.overshoot: 0.35"),
       ("NotchLayer.qml",smooth_layer,"property real pocketProgress:"),
       ("ControlPanel.qml",smooth_control,"scale: pocketPress")]
pending=[]
for name,fn,mark in edits:
    p=d/name
    s=p.read_text()
    if mark not in s:
        pending.append((p,fn(s)))
if pending:
    subprocess.run([sys.argv[2],"stop"],check=True)
    for p,new in pending:
        b=p.with_name(p.name+".before-smooth")
        if not b.exists(): shutil.copy2(p,b)
        p.write_text(new)
print("Robin Pocket Smooth installed.")
PY

if ! "$launch" show; then
    echo "Restoring previous animation."
    "$launch" stop || true
    for name in TopShell NotchLayer ControlPanel; do
        [ ! -f "$dir/$name.qml.before-smooth" ] || cp -p "$dir/$name.qml.before-smooth" "$dir/$name.qml"
    done
    "$launch" show
    exit 1
fi
