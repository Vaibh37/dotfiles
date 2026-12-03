#!/usr/bin/env bash
set -eu
python3 - "${1:-preview}" <<'PY'
import json, os, pathlib, shlex, signal, subprocess, sys, time

home = pathlib.Path.home()
root = pathlib.Path(os.environ.get("XDG_CONFIG_HOME",home/".config"))/"waybar"/"robin-quiet"
state = pathlib.Path(os.environ.get("XDG_STATE_HOME",home/".local/state"))/"robin-waybar"
root.mkdir(parents=True,exist_ok=True)
state.mkdir(parents=True,exist_ok=True)
config, css = root/"config.jsonc", root/"style.css"
saved = state/"previous.json"
log = state/"preview.log"

def running():
    result = subprocess.run(["pgrep","-u",str(os.getuid()),"-x","waybar"],capture_output=True,text=True)
    pids=[]
    for v in result.stdout.split():
        try:
            if (pathlib.Path("/proc")/v/"stat").read_text().rsplit(")",1)[1].split()[0]!="Z":
                pids.append(int(v))
        except (FileNotFoundError, ProcessLookupError):
            pass
    return pids

def invocation(pid):
    base = pathlib.Path("/proc")/str(pid)
    return {"argv":[os.fsdecode(v) for v in (base/"cmdline").read_bytes().split(b"\0") if v],
            "cwd":str((base/"cwd").resolve())}

def terminate(pid):
    try: os.kill(pid,signal.SIGTERM)
    except ProcessLookupError: return
    for _ in range(30):
        if pid not in running(): return
        time.sleep(.1)
    raise SystemExit("Waybar did not stop; no second bar was started.")

def launch(args,cwd,filename):
    with filename.open("ab") as fp:
        return subprocess.Popen(args,cwd=cwd,stdout=fp,stderr=subprocess.STDOUT,
                                stdin=subprocess.DEVNULL,start_new_session=True)

def restore():
    if not saved.exists():
        print("No saved Waybar preview to restore."); return
    old = json.loads(saved.read_text())
    for pid in running():
        args = invocation(pid)["argv"]
        if str(config) in args: terminate(pid)
    if not running() and old:
        p=launch(old["argv"],old["cwd"],state/"restored.log")
        time.sleep(1)
        if p.poll() is not None: raise SystemExit("Previous Waybar could not restart; inspect restored.log.")
    saved.unlink()
    print("Previous Waybar restored.")

if sys.argv[1]=="restore":
    restore(); sys.exit()
if sys.argv[1]!="preview": raise SystemExit("Usage: Robin-Waybar-Quiet.sh [preview|restore]")
if not saved.exists():
    pids=running()
    if len(pids)>1: raise SystemExit("Multiple Waybar processes detected. No changes made.")
    saved.write_text(json.dumps(invocation(pids[0]) if pids else None))

pocket = shlex.quote(str(home/".local/bin/robin-pocket"))+" show"
cfg = {
    "layer":"top","position":"top","height":32,"margin-top":4,
    "margin-left":15,"margin-right":15,"spacing":0,"fixed-center":True,
    "modules-left":["hyprland/workspaces"],
    "modules-center":["clock"],
    "modules-right":["mpris","privacy","pulseaudio","network","bluetooth","battery"],
    "hyprland/workspaces":{"format":"{id}","on-click":"activate","disable-scroll":True},
    "clock":{"format":"{:%H:%M}","tooltip-format":"{:%A, %d %B %Y}","on-click":pocket},
    "mpris":{"format":"󰎈 {title}","format-paused":"","format-stopped":"","hide-on-paused":True,
             "max-length":24,"tooltip-format":"{artist} — {title}","on-click":pocket},
    "privacy":{"icon-size":14,"icon-spacing":3,"transition-duration":180,
               "modules":[{"type":"audio-in","tooltip":True}],"ignore-monitor":True,
               "ignore":[{"type":"audio-in","name":"cava"}]},
    "pulseaudio":{"format":"","format-bluetooth":"","format-muted":"󰖁","format-bluetooth-muted":"󰖁",
                  "tooltip-format":"Audio muted","on-click":pocket},
    "network":{"format":"󰤮","format-wifi":"{icon}","format-icons":["󰤯","󰤟","󰤢","󰤥","󰤨"],
               "format-ethernet":"󰈀","format-disconnected":"󰤮","format-disabled":"󰤮",
               "tooltip-format-wifi":"{essid} · {signalStrength}%","tooltip-format-ethernet":"Ethernet",
               "tooltip-format-disconnected":"Offline","interval":10,"on-click":pocket},
    "bluetooth":{"format":"󰂯","format-on":"󰂯","format-connected":"󰂱","format-off":"󰂲",
                 "format-disabled":"󰂲","tooltip-format":"Bluetooth","tooltip-format-connected":"{device_alias}",
                 "tooltip-format-off":"Bluetooth off","on-click":pocket},
    "battery":{"format":"{icon}  {capacity}%","format-charging":"󰂄  {capacity}%",
               "format-plugged":"󰚥  {capacity}%","format-full":"󰁹  {capacity}%",
               "format-icons":["󰁺","󰁻","󰁼","󰁽","󰁾","󰁿","󰂀","󰂁","󰂂","󰁹"],
               "states":{"warning":25,"critical":12},"interval":30,"tooltip-format":"{capacity}% · {time}",
               "on-click":pocket}
}
config.write_text(json.dumps(cfg,ensure_ascii=False,indent=2)+"\n")
css.write_text("""* {
    border: none;
    font-family: "JetBrainsMono Nerd Font", "JetBrains Mono Nerd Font", sans-serif;
    font-size: 12px;
    min-height: 0;
    color: #e9f0f7;
}
window#waybar { background: transparent; }
.modules-left, .modules-center, .modules-right {
    background-color: rgba(9, 15, 22, 0.70);
    border-radius: 6px;
}
.modules-left { padding: 0 4px; }
.modules-center { padding: 0 13px; }
.modules-right { padding: 0 6px; }
#workspaces button {
    background: transparent;
    border: none;
    border-radius: 0;
    box-shadow: none;
    padding: 0 8px;
    color: #718095;
    border-bottom: 2px solid transparent;
    transition: color 160ms ease, border-color 160ms ease;
}
#workspaces button label { color: inherit; }
#workspaces button.active { color: #b2ddff; border-bottom-color: #9ed0ff; }
#workspaces button:hover { color: #f6fbff; background: transparent; }
#workspaces button.urgent { color: #efa3a3; }
#clock { font-size: 13px; font-weight: 600; padding: 0 2px; }
#mpris { padding: 0 9px; color: #b2ddff; }
#privacy { padding: 0 3px; }
#privacy-item.audio-in { color: #efb797; }
#pulseaudio.muted { padding: 0 6px; color: #efb797; }
#network, #bluetooth, #battery { padding: 0 9px; font-size: 14px; }
#battery { font-size: 12px; }
#network.disconnected, #network.disabled, #bluetooth.off, #bluetooth.disabled { color: #718095; }
#bluetooth.connected, #battery.charging { color: #b2ddff; }
#battery.warning { color: #f5c28d; }
#battery.critical { color: #ffa6a6; }
tooltip { background: #101821; border: 1px solid #384858; border-radius: 8px; }
tooltip label { color: #e9f0f7; padding: 5px; }
""")
pids=running()
if len(pids)>1: raise SystemExit("Multiple Waybar processes detected; no preview started.")
for pid in pids:
    args=invocation(pid)["argv"]
    old=json.loads(saved.read_text())
    if str(config) not in args and (not old or old["argv"]!=args):
        raise SystemExit("Waybar invocation changed; preview not started.")
    terminate(pid)
try:
    log.write_text("")
    p=launch(["waybar","-c",str(config),"-s",str(css)],str(home),log)
    time.sleep(2)
    if p.poll() is not None:
        raise RuntimeError("Preview Waybar exited. See "+str(log))
except Exception:
    restore()
    raise
print("Robin Quiet preview started. Existing Waybar config and session settings untouched.")
print("Restore with: bash ~/Downloads/Robin-Waybar-Quiet.sh restore")
PY
