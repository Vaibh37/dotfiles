#!/usr/bin/env bash
# Repair only the installed Pocket dashboard and its launcher.
set -Eeuo pipefail
root="$HOME/.local/share/robin-pocket/current"
top="$root/.config/quickshell/TopShell.qml"
launcher="$HOME/.local/bin/robin-pocket"
state="$HOME/.local/state/robin-pocket"
test -f "$top" && test -x "$launcher"
backup=$(mktemp -d "$state/repair.XXXXXX")
cp -p "$top" "$backup/TopShell.qml"
cp -p "$launcher" "$backup/robin-pocket"
"$launcher" stop || true
python3 - "$top" "$launcher" <<'PY'
from pathlib import Path
import sys
p, l = map(Path,sys.argv[1:])
s=p.read_text()
if 'property double lastPocketToggle: 0' not in s:
    a='    IpcHandler {\n        target: "robinPocket"'
    assert a in s, "Unexpected dashboard entrypoint"
    s=s.replace(a,'    property double lastPocketToggle: 0\n'+a,1)
    s=s.replace('function toggle(): void {\n','function toggle(): void {\n            const now = Date.now();\n            if (now - root.lastPocketToggle < 300) return;\n            root.lastPocketToggle = now;\n',1)
    s=s.replace('function show(): void','function reveal(): void',1)
    s=s.replace('return ShellState.panel;', 'return ShellState.panel || "closed";',1)
    s=s.replace('active: ShellState.open && root.grabArmed && win.primary','active: false // focus grab was dismissing this panel',1)
    s=s.replace('onCleared: ShellState.closePanel()','onCleared: {}',1)
    p.write_text(s)
s=l.read_text()
if '[[ "$act" == show ]] && act=reveal' not in s:
    a='[[ "$act" == start ]] || ipc "$act"'
    assert a in s,"Unexpected launcher"
    l.write_text(s.replace(a,'[[ "$act" == show ]] && act=reveal\n'+a))
PY
# Clear any duplicated runtime bindings after the initial installer both
# appended config and ran hyprctl eval. No unrelated configuration is edited.
hyprctl reload
sleep 0.5
"$launcher" show
sleep 1
echo "Dashboard status: $("$launcher" status)"
echo 'Use your installed dashboard shortcut to close or reopen.'
echo "Repair backups: $backup"
