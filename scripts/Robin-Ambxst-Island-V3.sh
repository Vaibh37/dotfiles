#!/usr/bin/env bash
# Robin Island V3: isolated Ambxst 1.4.1, fixed layout and local data.
set -euo pipefail
umask 077

action="${1:-toggle}"
case "$action" in toggle|show|hide|quit|status|log) ;; *) echo "Usage: $0 [toggle|show|hide|quit|status|log]" >&2; exit 2;; esac
upstream="$HOME/.local/src/ambxst-preview"
base="$HOME/.cache/robin-ambxst-island-v3"
src="$base/source"
qml="$src/robin-island-v3.qml"
log="$base/dashboard.log"
if [[ "$action" == log ]]; then
    tail -n 80 "$log"
    exit
fi
[[ -f "$upstream/modules/widgets/dashboard/Dashboard.qml" ]] || { echo "Ambxst source missing at $upstream" >&2; exit 1; }
[[ "$(git -C "$upstream" rev-parse HEAD)" == 5db90ba000713b5cb991a2abce1b766ab47fbd2b ]] || { echo "Expected Ambxst 1.4.1; stopping." >&2; exit 1; }
command -v qs >/dev/null || { echo "Quickshell (qs) is required." >&2; exit 1; }
command -v python3 >/dev/null && command -v fc-match >/dev/null || { echo "Python and fontconfig are required." >&2; exit 1; }
real_home="$HOME"
pictures="$(xdg-user-dir PICTURES 2>/dev/null || true)"
[[ "$pictures" == "$real_home" ]] && pictures=""

real_runtime="${XDG_RUNTIME_DIR:?Run inside your Wayland session}"
display="${WAYLAND_DISPLAY:?Run inside your Wayland session}"
[[ "$display" = /* ]] || display="$real_runtime/$display"
[[ -S "$display" ]] || { echo "Wayland socket not found: $display" >&2; exit 1; }
runtime="$real_runtime/robin-ambxst-island-v3"
home="$base/home"
mkdir -p -- "$base" "$home"/{.cache/ambxst,.config,.local/share,.local/state} "$runtime"
chmod 700 "$runtime"
if [[ -f "$real_home/.face.icon" && ! -L "$real_home/.face.icon" ]]; then cp -- "$real_home/.face.icon" "$home/.face.icon"; fi

# Separate runtime and HOME protect the existing shell and theme files.
qsenv=(env HOME="$home" XDG_CONFIG_HOME="$home/.config"
    XDG_CACHE_HOME="$home/.cache" XDG_DATA_HOME="$home/.local/share"
    XDG_STATE_HOME="$home/.local/state" XDG_RUNTIME_DIR="$runtime"
    WAYLAND_DISPLAY="$display" PIPEWIRE_RUNTIME_DIR="$real_runtime"
    QT_MEDIA_BACKEND=ffmpeg ROBIN_REAL_HOME="$real_home" ROBIN_PICTURES="$pictures"
    ROBIN_WALLPAPERS="${ROBIN_WALLPAPERS:-}" ROBIN_HELPER="$base/local-data.py")
ipc() { timeout 2s "${qsenv[@]}" qs -p "$qml" ipc call robin "$@"; }
ready() { ipc status >/dev/null 2>&1; }
exec 9>"$base/launch.lock"
flock 9

if [[ "$action" == status || "$action" == hide || "$action" == quit ]]; then
    if ready; then ipc "$action"; else echo "Dashboard closed."; fi
    exit
fi
if ready; then
    if [[ "$action" == toggle ]]; then ipc hide; else echo "Dashboard already open."; fi
    exit
fi

# The upstream clone is never modified. Rebuild a clean private copy of the pinned release.
tmp="$(mktemp -d "$base/build.XXXXXX")"
cleanup() { rm -rf -- "$tmp"; }
trap cleanup EXIT
git -C "$upstream" archive HEAD | tar -xf - -C "$tmp"

cat > "$base/local-data.py" <<'ROBIN_LOCAL'
import glob, json, os, pathlib, shutil, sys, time
def sample():
    def cpu():
        a=[int(x) for x in pathlib.Path('/proc/stat').read_text().splitlines()[0].split()[1:9]]
        return sum(a), a[3]+a[4]
    t1,i1=cpu(); time.sleep(.18); t2,i2=cpu()
    info=pathlib.Path('/proc/cpuinfo').read_text()
    model=next((line.split(':',1)[1].strip() for line in info.splitlines() if line.startswith('model name')), 'CPU')
    mem={}
    for line in pathlib.Path('/proc/meminfo').read_text().splitlines():
        key, val=line.split(':',1); mem[key]=int(val.split()[0])
    d=shutil.disk_usage('/')
    temp=-1
    for path in glob.glob('/sys/class/hwmon/hwmon*/name'):
        try:
            if pathlib.Path(path).read_text().strip() in ('k10temp','coretemp','zenpower'):
                temp=round(int(pathlib.Path(path).with_name('temp1_input').read_text())/1000);break
        except OSError: pass
    print(json.dumps(dict(cpuUsage=round(100*max(0,1-(i2-i1)/max(1,t2-t1)),1),cpuModel=model,
      cpuTemp=temp,ramTotal=mem['MemTotal'],ramAvailable=mem.get('MemAvailable',mem['MemFree']),disk=round(d.used/d.total*100,1))))
def gallery():
    home=pathlib.Path(os.environ['ROBIN_REAL_HOME'])
    custom=sys.argv[2].strip() if len(sys.argv)>2 else ''
    if custom:
        path=pathlib.Path(custom.replace('~',str(home),1) if custom.startswith('~/') else custom)
        if not path.is_dir():
            print(json.dumps({'items':[],'error':'Folder not found. Enter an existing folder.'}));return
        roots=[path]
    else:
        roots=[home/'Pictures',home/'Wallpapers',home/'wallpapers',home/'.local/share/wallpapers',home/'.config/hypr/wallpapers',pathlib.Path('/usr/share/backgrounds'),pathlib.Path('/usr/share/wallpapers')]
        if os.environ.get('ROBIN_PICTURES'): roots.insert(0,pathlib.Path(os.environ['ROBIN_PICTURES']))
    items=[]; seen=set(); visited=0
    for root in roots:
        if not root.is_dir(): continue
        for directory,dirs,names in os.walk(root,followlinks=False):
            dirs[:]=sorted(d for d in dirs if not d.startswith('.'))
            if pathlib.Path(directory).relative_to(root).parts and len(pathlib.Path(directory).relative_to(root).parts)>4: dirs[:]=[]
            for name in sorted(names):
                visited+=1
                if visited>6000 or len(items)>=180: break
                path=pathlib.Path(directory)/name
                if path.suffix.lower() not in {'.jpg','.jpeg','.png','.webp','.avif','.bmp','.gif'} or path.is_symlink(): continue
                if path in seen: continue
                seen.add(path); items.append({'name':name,'url':path.absolute().as_uri()})
            if visited>6000 or len(items)>=180: break
        if visited>6000 or len(items)>=180: break
    print(json.dumps({'items':items,'error':''},ensure_ascii=True))
if sys.argv[1]=='sample':sample()
elif sys.argv[1]=='gallery':gallery()
def radios():
    import subprocess
    def run(cmd):
        try:
            out=subprocess.run(cmd, capture_output=True, text=True, timeout=4, env={**os.environ, 'LC_ALL':'C'})
            return out.returncode==0, out.stdout.strip()
        except (OSError,subprocess.TimeoutExpired):return False,''
    action=sys.argv[1]
    if action in ('wifi','bluetooth'):
        val=sys.argv[2]
        if val not in ('on','off'): raise ValueError(val)
        ok,_=run(['nmcli','radio','wifi',val] if action=='wifi' else ['bluetoothctl','power',val])
    else: ok=True
    w,wifi=run(['nmcli','radio','wifi'])
    b,bt=run(['bluetoothctl','show'])
    powered=next((x.strip().split(':',1)[1].strip() for x in bt.splitlines() if x.strip().startswith('Powered:')),'')
    print(json.dumps(dict(wifi=wifi if w and wifi in ('enabled','disabled') else 'unavailable',bluetooth=powered if b and powered in ('yes','no') else 'unavailable',error='' if ok else 'Change was not permitted')))
if sys.argv[1] in ('radios','wifi','bluetooth'): radios()
ROBIN_LOCAL

cat > "$tmp/modules/widgets/dashboard/wallpapers/WallpapersTab.qml" <<'ROBIN_GALLERY'
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.theme
import qs.config

Item {
    id: gallery
    property var pictures: []
    property string errorText: ""
    property string selectedUrl: ""
    property string selectedName: ""
    property var filtered: pictures.filter(function(p) {
        return p.name.toLowerCase().indexOf(search.text.toLowerCase()) !== -1
    })
    function focusSearchInput() { search.forceActiveFocus() }
    function refresh() {
        if (!scan.running) scan.running = true
    }
    Component.onCompleted: refresh()
    Process {
        id: scan
        command: ["python3", Quickshell.env("ROBIN_HELPER"), "gallery", folder.text]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    gallery.pictures = result.items;
                    gallery.errorText = result.error || "";
                } catch(e) {
                    gallery.errorText = "Unable to read this folder";
                }
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Wallpapers"
                color: Colors.overBackground
                font.family: Config.theme.font
                font.pixelSize: 21
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            Text {
                text: gallery.filtered.length + " images  ·  preview only"
                color: Colors.overSurfaceVariant
                font.family: Config.theme.font
                font.pixelSize: 12
            }
        }
        RowLayout {
            Layout.fillWidth: true
            TextField {
                id: folder
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                placeholderText: "Wallpaper folder (default: Pictures)"
                text: Quickshell.env("ROBIN_WALLPAPERS") || ""
                color: Colors.overBackground
                placeholderTextColor: Colors.overSurfaceVariant
                font.family: Config.theme.font
                selectByMouse: true
                onAccepted: gallery.refresh()
                background: Rectangle {
                    radius: 9
                    color: Colors.surfaceContainerLow
                    border.color: folder.activeFocus ? Colors.primary : Colors.outlineVariant
                }
            }
            Button {
                Layout.preferredHeight: 38
                Layout.preferredWidth: 80
                text: scan.running ? "Reading" : "Browse"
                enabled: !scan.running
                onClicked: gallery.refresh()
                background: Rectangle {
                    radius: 9
                    color: parent.down ? Colors.primaryContainer : Colors.surfaceContainerHigh
                }
                contentItem: Text {
                    text: parent.text
                    font.family: Config.theme.font
                    color: Colors.overBackground
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
        TextField {
            id: search
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            placeholderText: "Filter by filename"
            color: Colors.overBackground
            placeholderTextColor: Colors.overSurfaceVariant
            font.family: Config.theme.font
            selectByMouse: true
            background: Rectangle {
                radius: 9
                color: Colors.surfaceContainerLow
                border.color: search.activeFocus ? Colors.primary : Colors.outlineVariant
            }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            GridView {
                id: grid
                anchors.fill: parent
                clip: true
                model: gallery.filtered
                cellWidth: width / 3
                cellHeight: 125
                cacheBuffer: 125
                visible: !gallery.selectedUrl
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: Item {
                    required property var modelData
                    width: grid.cellWidth
                    height: grid.cellHeight
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 10
                        color: Colors.surfaceContainerLow
                        border.color: cardMouse.containsMouse ? Colors.primary : Colors.outlineVariant
                        clip: true
                        Image {
                            anchors.fill: parent
                            anchors.margins: 5
                            anchors.bottomMargin: 25
                            source: modelData.url
                            asynchronous: true
                            sourceSize.width: 380
                            sourceSize.height: 210
                            fillMode: Image.PreserveAspectFit
                        }
                        Text {
                            anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: 7 }
                            text: modelData.name
                            elide: Text.ElideMiddle
                            color: Colors.overSurfaceVariant
                            font.family: Config.theme.font
                            font.pixelSize: 11
                        }
                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { gallery.selectedUrl = modelData.url; gallery.selectedName = modelData.name }
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 40
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                visible: !gallery.selectedUrl && gallery.filtered.length === 0
                text: scan.running ? "Reading images…" : (gallery.errorText || "No matching images. Enter your wallpaper folder above.")
                color: Colors.overSurfaceVariant
                font.family: Config.theme.font
                font.pixelSize: 14
            }
            Rectangle {
                anchors.fill: parent
                visible: !!gallery.selectedUrl
                radius: 12
                color: Colors.surfaceContainerLowest
                border.color: Colors.outlineVariant
                Image {
                    anchors.fill: parent
                    anchors.margins: 10
                    anchors.bottomMargin: 30
                    source: gallery.selectedUrl
                    sourceSize.width: 1100
                    sourceSize.height: 700
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
                Text {
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 8 }
                    text: "Click to return"
                    color: Colors.overSurfaceVariant
                    font.family: Config.theme.font
                    font.pixelSize: 12
                }
                MouseArea { anchors.fill: parent; onClicked: gallery.selectedUrl = "" }
            }
        }
    }
}
ROBIN_GALLERY

cat > "$tmp/modules/widgets/dashboard/widgets/QuickControls.qml" <<'ROBIN_RADIOS'
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.theme
import qs.config

Rectangle {
    id: controls
    implicitWidth: 286
    implicitHeight: 82
    Layout.fillWidth: true
    radius: 12
    color: Colors.surfaceContainerLow
    border.color: Colors.outlineVariant
    property string wifi: "reading"
    property string bluetooth: "reading"
    property string error: ""
    property var args: ["radios"]
    function runAction(a) {
        if (!radio.running) { args = a; radio.running = true }
    }
    Component.onCompleted: runAction(["radios"])
    Timer {
        interval: 6000
        running: controls.visible
        repeat: true
        onTriggered: controls.runAction(["radios"])
    }
    Process {
        id: radio
        command: ["python3", Quickshell.env("ROBIN_HELPER")].concat(controls.args)
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    controls.wifi = data.wifi;
                    controls.bluetooth = data.bluetooth;
                    controls.error = data.error || "";
                } catch(e) { controls.error = "Radio controls unavailable" }
            }
        }
    }
    component RadioTile: Button {
        id: tile
        required property string glyph
        required property string label
        required property string detail
        required property bool active
        Layout.fillWidth: true
        Layout.fillHeight: true
        background: Rectangle {
            radius: 9
            color: tile.active ? Colors.primaryContainer : Colors.surfaceContainerLowest
            border.color: tile.hovered ? Colors.primary : "transparent"
            Behavior on color { ColorAnimation { duration: 160 } }
        }
        contentItem: RowLayout {
            spacing: 6
            Text {
                text: tile.glyph
                font.family: Icons.font
                font.pixelSize: 20
                color: tile.active ? Colors.overPrimaryContainer : Colors.overBackground
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: tile.label
                    font.family: Config.theme.font
                    color: Colors.overBackground
                    font.pixelSize: 12
                }
                Text {
                    text: tile.detail
                    font.family: Config.theme.font
                    color: Colors.overSurfaceVariant
                    font.pixelSize: 11
                }
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6
            RadioTile {
                glyph: Icons.wifiHigh
                label: "Wi-Fi"
                active: controls.wifi === "enabled"
                detail: active ? "On" : controls.wifi === "disabled" ? "Off" : controls.wifi === "reading" ? "Reading" : "Unavailable"
                enabled: !radio.running && (controls.wifi === "enabled" || controls.wifi === "disabled")
                onClicked: controls.runAction(["wifi", active ? "off" : "on"])
            }
            RadioTile {
                glyph: Icons.bluetooth
                label: "Bluetooth"
                active: controls.bluetooth === "yes"
                detail: active ? "On" : controls.bluetooth === "no" ? "Off" : controls.bluetooth === "reading" ? "Reading" : "Unavailable"
                enabled: !radio.running && (controls.bluetooth === "yes" || controls.bluetooth === "no")
                onClicked: controls.runAction(["bluetooth", active ? "off" : "on"])
            }
        }
        Text {
            Layout.fillWidth: true
            visible: controls.error !== ""
            text: controls.error
            font.family: Config.theme.font
            font.pixelSize: 10
            color: Colors.error
        }
    }
}
ROBIN_RADIOS

# Extracted and modified only in the preview cache.
cat > "$base/patch-preview.py" <<'ROBIN_PATCH'
import json, re, pathlib, sys, subprocess
src=pathlib.Path(sys.argv[1])
home=pathlib.Path(sys.argv[2])
def edit(rel, fn):
    p=src/rel
    original=p.read_text()
    revised=fn(original)
    if original == revised: raise RuntimeError("No changes: "+rel)
    p.write_text(revised)
def replace(s,a,b):
    if a not in s: raise RuntimeError("Missing upstream anchor: "+a[:100])
    return s.replace(a,b,1)

def dashboard(s):
    s=replace(s,'readonly property real nonAnimWidth: (state.currentTab === 0 ? 600 : 400) + tabWidth + 16','readonly property real nonAnimWidth: 724')
    s=replace(s,'implicitHeight: 430','implicitHeight: 460')
    s=replace(s,'property string screenName: ""','property string screenName: ""\n    signal dismissRequested()')
    s=replace(s,'height: Math.abs(animatedY2 - animatedY1) + width','height: width')
    s=replace(s,'y: Math.min(animatedY1, animatedY2)','y: animatedY1')
    s=s.replace('font.weight: Font.Medium','font.weight: Font.Normal').replace('textFormat: Text.RichText','textFormat: Text.PlainText')
    s=s.replace('opacity: GlobalStates.settingsWindowVisible ? 0 : 1','opacity: 1')
    s=replace(s,'text: Icons.gear','text: Icons.caretUp')
    s=replace(s,'color: GlobalStates.settingsWindowVisible ? Styling.srItem("primary") : Colors.overBackground','color: Colors.overBackground')
    s=replace(s,'onClicked: GlobalShortcuts.toggleSettings()','onClicked: root.dismissRequested()')
    s=s.replace('enabled: GlobalStates.dashboardOpen','enabled: root.isVisible')
    # No independent scaling or overshoot: the outer island owns the animation.
    return s
edit('modules/widgets/dashboard/Dashboard.qml',dashboard)

def widgets(s):
    s=replace(s,'Layout.preferredWidth: controlButtonsContainer.implicitWidth','Layout.fillWidth: true\n            Layout.minimumWidth: 280')
    s=replace(s,'Layout.preferredWidth: 216','Layout.preferredWidth: 234\n            Layout.minimumWidth: 216\n            Layout.maximumWidth: 250')
    s=replace(s,'''                    StyledRect {
                        variant: "pane"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 150
                    }''','')
    s=replace(s,'''        // Notification History
        NotificationHistory {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

''','')
    s=replace(s,'''        // Circular controls column
        ColumnLayout {
            Layout.fillHeight: true''','''        // Circular controls column
        ColumnLayout {
            Layout.preferredWidth: 48
            Layout.maximumWidth: 48
            Layout.fillHeight: true''')
    # Keep the sun glyph fixed, not rotated/scaled with the slider value.
    s=replace(s,'rotation: iconContainer.showingSyncFeedback ? syncIconRotation : brightnessIconRotation','rotation: iconContainer.showingSyncFeedback ? syncIconRotation : 0')
    s=replace(s,'scale: iconContainer.showingSyncFeedback ? 1 : brightnessIconScale','scale: 1')
    return s
edit('modules/widgets/dashboard/widgets/WidgetsTab.qml',widgets)

def metrics(s):
    s=replace(s,'Layout.preferredWidth: 250','Layout.preferredWidth: 320')
    s=replace(s,'command: ["hostname"]','command: ["uname", "-n"]')
    s=replace(s,'color: Colors.overSurfaceVariant\n                            visible: userAvatar.status','color: Colors.overPrimary\n                            visible: userAvatar.status')
    s=replace(s,'onClicked: GlobalStates.pickUserAvatar()','onClicked: {}')
    s=replace(s,'cursorShape: Qt.PointingHandCursor\n                            hoverEnabled: true','enabled: false\n                            cursorShape: Qt.ArrowCursor\n                            hoverEnabled: false')
    s=replace(s,'text: SystemResources.cpuModel || "CPU"','text: SystemResources.cpuModel || "CPU"\n                                    Layout.maximumWidth: 245')
    # Show useful feedback while the graph collects its first two samples.
    s=replace(s,'// Chart area\n                    Canvas {','''Text {
                        anchors.centerIn: parent
                        visible: SystemResources.cpuHistory.length < 2
                        text: SystemResources.sampleError || "Collecting live samples…"
                        color: Colors.overSurfaceVariant
                        font.family: Config.theme.font
                        font.pixelSize: 13
                        z: 1
                    }

                    // Chart area
                    Canvas {''')
    return s
edit('modules/widgets/dashboard/metrics/MetricsTab.qml',metrics)

def resources(s):
    s=replace(s,'import Quickshell\n','import Quickshell\nimport Quickshell.Io\n')
    s=replace(s,'const configuredDisks = Config.system.disks || ["/"];','const configuredDisks = ["/"];')
    a=s.index('    property int subscriptionHandle: -1')
    b=s.index('    Connections {\n        target: Config.system',a)
    return s[:a]+'''    property string sampleError: ""
    readonly property bool monitoringActive: GlobalStates.dashboardCurrentTab === 2

    Component.onCompleted: validateDisks()

    Timer {
        interval: Math.max(700, root.updateInterval)
        running: root.monitoringActive
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!localSample.running) localSample.running = true
    }
    Process {
        id: localSample
        command: ["python3", Quickshell.env("ROBIN_HELPER"), "sample"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    root.cpuUsage = data.cpuUsage;
                    root.cpuModel = data.cpuModel;
                    root.cpuTemp = data.cpuTemp;
                    root.ramTotal = data.ramTotal;
                    root.ramAvailable = data.ramAvailable;
                    root.ramUsed = data.ramTotal - data.ramAvailable;
                    root.ramUsage = root.ramTotal > 0 ? root.ramUsed / root.ramTotal * 100 : 0;
                    root.diskUsage = {"/": data.disk};
                    root.sampleError = "";
                    root.updateHistory();
                } catch (e) {
                    root.sampleError = "Live telemetry unavailable";
                    console.warn("Robin telemetry:", e);
                }
            }
        }
    }
''' + s[b:]
edit('modules/services/SystemResources.qml',resources)

# Avoid fontconfig's fallback to an unrelated icon font.
def iconfont(s):
    family=subprocess.check_output(['fc-match','-f','%{family}','Phosphor-Bold'],text=True).split(',')[0].strip()
    if 'phosphor' not in family.lower(): family='Phosphor-Bold'
    return replace(s,'readonly property string font: "Phosphor-Bold"', 'readonly property string font: '+json.dumps(family)) if family!='Phosphor-Bold' else s+'\n'
edit('modules/theme/Icons.qml',iconfont)

# Do not run cross-application theme generators in the isolated preview.
def colors(s):
    a=s.index('    property Timer generationTimer: Timer {')
    b=s.index('    adapter: JsonAdapter {',a)
    return s[:a]+'''    property Timer generationTimer: Timer {
        id: generationTimer
        interval: 100
        repeat: false
    }

'''+s[b:]
edit('modules/theme/Colors.qml',colors)

# Every color understood by Ambxst gets an explicit value (no inherited red/brown defaults).
p=home/'.cache/ambxst/colors.json'
palette=json.loads(p.read_text())
defaults=dict(re.findall(r'property color (\w+): "(#[0-9a-fA-F]{6})"',(src/'modules/theme/Colors.qml').read_text().split('    property color background: Config')[0]))
groups={'blue':('#9fdaff','#254968','#0c2d49','#d6efff'),
        'cyan':('#a2e7ed','#26515f','#123a43','#d6f6fa'),
        'green':('#a5e0c8','#254f46','#133a2d','#d8f7e8'),
        'magenta':('#c0cfff','#374568','#202c4e','#e1e6ff'),
        'red':('#f2afba','#633846','#43202c','#ffdee5'),
        'yellow':('#e5d59c','#51482e','#362c14','#fff1c7'),
        'white':('#eaf6ff','#344862','#192e46','#f1f8ff')}
for key,(accent,container,on,onc) in groups.items():
    cap=key.capitalize()
    palette.update({key:accent,key+'Container':container,'over'+cap:on,'over'+cap+'Container':onc,key+'Source':accent,key+'Value':accent})
    if 'light'+cap in defaults: palette['light'+cap]=accent
palette.update({'background':'#102235','surface':'#102235','surfaceBright':'#284258','surfaceContainer':'#193247','surfaceContainerLow':'#162c40','surfaceContainerLowest':'#0d1b2b','surfaceContainerHigh':'#20394e','surfaceContainerHighest':'#2b4860','primary':'#9fdaff','primaryFixedDim':'#9fdaff','primaryContainer':'#285977','overPrimary':'#102b40','outline':'#7297b1','outlineVariant':'#36566d','scrim':'#000000','shadow':'#000000'})
missing=defaults.keys()-palette.keys()
if missing: raise RuntimeError("Missing palette keys: "+str(missing))
p.write_text(json.dumps(palette,indent=2)+'\n')
theme=json.loads((src/'assets/presets/Ambxst Default/theme.json').read_text())
family=subprocess.check_output(['fc-match','-f','%{family}','sans-serif'],text=True).split(',')[0].strip()
theme.update(font=family,fontSize=14,roundness=12,animDuration=220,tintIcons=False)
for name,variant in theme.items():
    if name.startswith('sr') and isinstance(variant,dict) and 'border' in variant:
        variant['border']=['outlineVariant', 1 if name in ('srPane','srPopup') else 0]
        if name == 'srPane': variant['gradient']=[['surfaceContainerLow',0]]
        if name == 'srInternalBg': variant['gradient']=[['surfaceContainerLowest',0]]
theme_path=home/'.config/ambxst/config/theme.json'
theme_path.parent.mkdir(parents=True,exist_ok=True)
theme_path.write_text(json.dumps(theme,indent=2)+'\n')
ROBIN_PATCH

# Preserve the previous private copy until the new one has been successfully built.
# The palette is written below before the compatibility patch is applied.

cat > "$tmp/robin-island-v3.qml" <<'ROBIN_QML'
//@ pragma UseQApplication
//@ pragma ShellId robin-ambxst-island-v3
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.modules.widgets.dashboard

ShellRoot {
    id: root

    property bool expanded: false
    property bool closing: false
    property bool dashboardShown: false
    property real morphWidth: 112
    property real morphHeight: 24
    property real topOffset: -24
    property real shellAlpha: 0
    property real corner: 12
    property real seedAlpha: 1
    property real contentsAlpha: 0
    readonly property real targetWidth: 756
    readonly property real targetHeight: 492

    function dismiss() {
        if (closing) return;
        openMotion.stop();
        morphWidth = island.width;
        morphHeight = island.height;
        expanded = false;
        closing = true;
        dashboardShown = false;
        closeMotion.start();
    }

    Timer {
        interval: 70
        running: true
        onTriggered: if (!root.closing) openMotion.start()
    }

    SequentialAnimation {
        id: openMotion
        ParallelAnimation {
            NumberAnimation { target: root; property: "topOffset"; to: 12; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "shellAlpha"; to: 1; duration: 115 }
            NumberAnimation { target: root; property: "morphWidth"; to: 148; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 32; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "corner"; to: 16; duration: 180 }
        }
        PauseAnimation { duration: 55 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: root.targetWidth; duration: 360; easing.type: Easing.OutQuint }
            SequentialAnimation {
                PauseAnimation { duration: 45 }
                NumberAnimation { target: root; property: "morphHeight"; to: root.targetHeight; duration: 350; easing.type: Easing.OutQuint }
            }
            NumberAnimation { target: root; property: "corner"; to: 24; duration: 300; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "seedAlpha"; to: 0; duration: 140 }
        }
        ScriptAction { script: { root.expanded = true; root.dashboardShown = true; } }
        NumberAnimation { target: root; property: "contentsAlpha"; to: 1; duration: 210; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: closeMotion
        NumberAnimation { target: root; property: "contentsAlpha"; to: 0; duration: 115; easing.type: Easing.InQuad }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: 148; duration: 330; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 32; duration: 280; easing.type: Easing.InOutCubic }
            NumberAnimation { target: root; property: "corner"; to: 16; duration: 280 }
            SequentialAnimation {
                PauseAnimation { duration: 200 }
                NumberAnimation { target: root; property: "seedAlpha"; to: 1; duration: 130 }
            }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "morphWidth"; to: 112; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "morphHeight"; to: 24; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "topOffset"; to: -26; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "shellAlpha"; to: 0; duration: 170; easing.type: Easing.InQuad }
            NumberAnimation { target: root; property: "corner"; to: 12; duration: 170 }
        }
        ScriptAction { script: Qt.quit() }
    }

    IpcHandler {
        target: "robin"
        function status(): string { return root.closing ? "closing" : "open"; }
        function hide() { root.dismiss(); }
        function quit() { Qt.quit(); }
    }

    PanelWindow {
        id: panel
        screen: Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "robin-ambxst-island-v3"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }

        Rectangle {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.topOffset
            width: root.expanded ? root.targetWidth : root.morphWidth
            height: root.expanded ? root.targetHeight : root.morphHeight
            radius: root.corner
            opacity: root.shellAlpha
            color: "#102235"
            border.color: "#42617a"
            border.width: 1
            clip: true
            antialiasing: true

            MouseArea { anchors.fill: parent; onClicked: {} }
            Row {
                anchors.centerIn: parent
                spacing: 6
                opacity: root.seedAlpha
                Rectangle { width: 19; height: 2; radius: 1; color: "#538bb4"; anchors.verticalCenter: parent.verticalCenter }
                Rectangle { width: 6; height: 6; radius: 3; color: "#9bdcff"; anchors.verticalCenter: parent.verticalCenter }
                Rectangle { width: 19; height: 2; radius: 1; color: "#538bb4"; anchors.verticalCenter: parent.verticalCenter }
            }
            Item {
                anchors.fill: parent
                opacity: root.contentsAlpha
                enabled: root.expanded && !root.closing
                Dashboard {
                    id: dashboard
                    anchors.centerIn: parent
                    screenName: panel.screen ? panel.screen.name : ""
                    isVisible: root.dashboardShown
                    scale: 1
                    opacity: 1
                    visible: true
                    onDismissRequested: root.dismiss()
                }
            }
        }
        Shortcut {
            sequence: "Esc"
            context: Qt.ApplicationShortcut
            onActivated: root.dismiss()
        }
    }
}
ROBIN_QML

# Ambxst's own Colors singleton reads this cache JSON.
cat > "$home/.cache/ambxst/colors.json" <<'ROBIN_COLORS'
{
  "sourceColor": "#68bff2",
  "background": "#091727",
  "surface": "#091727",
  "surfaceDim": "#091727",
  "surfaceBright": "#29445d",
  "surfaceContainerLowest": "#06101d",
  "surfaceContainerLow": "#102236",
  "surfaceContainer": "#142c43",
  "surfaceContainerHigh": "#1c3a52",
  "surfaceContainerHighest": "#25495f",
  "surfaceTint": "#91d7ff",
  "surfaceVariant": "#31506c",
  "primary": "#91d7ff",
  "primaryContainer": "#20547a",
  "primaryFixed": "#d6f1ff",
  "primaryFixedDim": "#91d7ff",
  "overPrimary": "#08283d",
  "overPrimaryContainer": "#d0efff",
  "overPrimaryFixed": "#071b2d",
  "overPrimaryFixedVariant": "#1c4c71",
  "secondary": "#b2dbf5",
  "secondaryContainer": "#2a4d65",
  "secondaryFixed": "#e0f1ff",
  "secondaryFixedDim": "#b2dbf5",
  "overSecondary": "#173044",
  "overSecondaryContainer": "#dbf0ff",
  "overSecondaryFixed": "#0b2133",
  "overSecondaryFixedVariant": "#2a4a60",
  "tertiary": "#a7e5f6",
  "tertiaryContainer": "#25505f",
  "tertiaryFixed": "#d1f6ff",
  "tertiaryFixedDim": "#a7e5f6",
  "overTertiary": "#0e303b",
  "overTertiaryContainer": "#d1f6ff",
  "overTertiaryFixed": "#09232b",
  "overTertiaryFixedVariant": "#25505f",
  "overBackground": "#eaf6ff",
  "overSurface": "#eaf6ff",
  "overSurfaceVariant": "#b0cfe4",
  "outline": "#6d98b9",
  "outlineVariant": "#2f4c65",
  "inverseOnSurface": "#19384f",
  "inversePrimary": "#21658e",
  "inverseSurface": "#def0fa",
  "error": "#ff9ba8",
  "errorContainer": "#612b3a",
  "overError": "#3e1521",
  "overErrorContainer": "#ffdce2",
  "blue": "#91d7ff",
  "blueContainer": "#20547a",
  "overBlue": "#08283d",
  "overBlueContainer": "#d0efff",
  "lightBlue": "#91d7ff"
}
ROBIN_COLORS

python3 "$base/patch-preview.py" "$tmp" "$home"
# Only this version's cache is replaced. No other configuration files are removed.
if [[ -d "$src" ]]; then mv -- "$src" "$tmp.previous"; fi
if ! mv -- "$tmp" "$src"; then
    [[ ! -d "$tmp.previous" ]] || mv -- "$tmp.previous" "$src"
    exit 1
fi
rm -rf -- "$tmp.previous"
trap - EXIT
nohup "${qsenv[@]}" qs -p "$qml" >"$log" 2>&1 </dev/null 9>&- &
pid=$!
for ((n=0; n<50; n++)); do
    if ready; then echo "Robin Island V3 summoned. Esc or click outside to retract."; exit; fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.12
done
kill "$pid" 2>/dev/null || true
echo "Dashboard did not start; last log lines:" >&2
tail -n 40 "$log" >&2
exit 1
