#!/usr/bin/env bash
set -eu
python3 - "$HOME/.local/share/robin-pocket/current/.config/quickshell" "$HOME/.local/bin/robin-pocket" <<'PY'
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

def apply_polish(directory):
    for name,fn in POLISH:
        p=directory/name
        p.write_text(fn(p.read_text()))

def main():
    import sys, subprocess, time, shutil, tempfile
    d=Path(sys.argv[1])
    launch=sys.argv[2]
    pending=[]
    for name,fn in POLISH:
        p=d/name
        old=p.read_text()
        new=fn(old)
        if new!=old: pending.append((p,new))
    if not pending:
        print("Robin Pocket Motion already installed.")
        return
    state=Path.home()/".local/state/robin-pocket"
    state.mkdir(parents=True,exist_ok=True)
    backup=Path(tempfile.mkdtemp(prefix="motion-backup-",dir=state))
    for p,_ in pending: shutil.copy2(p,backup/p.name)
    subprocess.run([launch,"stop"],check=True)
    for _ in range(40):
        if subprocess.run([launch,"status"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode: break
        time.sleep(.1)
    else: raise RuntimeError("Dashboard did not stop; files unchanged.")
    time.sleep(.3)
    try:
        for p,new in pending: p.write_text(new)
        subprocess.run([launch,"start"],check=True)
        subprocess.run([launch,"status"],check=True)
    except BaseException:
        subprocess.run([launch,"stop"],check=False)
        time.sleep(.7)
        for p,_ in pending: shutil.copy2(backup/p.name,p)
        subprocess.run([launch,"start"],check=False)
        raise
    print("Robin Pocket Motion installed. Press Win+D.")
    print("Backup:",backup)

if __name__ == "__main__":
    main()
PY
