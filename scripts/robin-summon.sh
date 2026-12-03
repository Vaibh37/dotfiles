#!/usr/bin/env bash
set -euo pipefail
base="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
config="$base/config/quickshell/robin-summon"
if command -v qs >/dev/null; then qs=qs
elif command -v quickshell >/dev/null; then qs=quickshell
else printf 'Quickshell is required.\n' >&2; exit 1
fi
if [[ ! -f "$config/shell.qml" || ! -f "$config/status.py" ]]; then
    echo "Missing preview files in $config" >&2; exit 1
fi
ipc() { "$qs" -p "$config" ipc call robin "$@"; }
ready() { ipc status >/dev/null 2>&1; }
action="${1:-toggle}"
case "$action" in
    toggle|show|navigation|system)
        if ! ready; then
            command -v python3 >/dev/null || { echo "python3 is required" >&2; exit 1; }
            cache="${XDG_CACHE_HOME:-$HOME/.cache}/robin-summon-preview"
            mkdir -p -- "$cache"
            log="$cache/preview.log"
            # Serialize launches so simultaneous summons do not create two shells.
            exec 9>"$cache/start.lock"
            flock 9
            if ! ready; then
                nohup "$qs" -p "$config" >"$log" 2>&1 </dev/null 9>&- &
                pid=$!
                for ((n=0;n<50;n++)); do
                    if ready; then break; fi
                    if ! kill -0 "$pid" 2>/dev/null; then break; fi
                    sleep 0.1
                done
                if ! ready; then
                    # Only terminate the process we launched; never kill other shells.
                    kill "$pid" 2>/dev/null || true
                    echo "Preview did not start. Last log lines:" >&2
                    tail -n 40 "$log" >&2 || true
                    exit 1
                fi
            fi
            flock -u 9
            exec 9>&-
        fi
        ipc "$action"
        ;;
    hide|status|quit)
        ipc "$action"
        ;;
    foreground)
        if ready; then echo "Preview already running; use 'toggle' or 'quit'."; exit 0; fi
        echo "Hidden until summoned. Run '$0 toggle' in another terminal."
        exec "$qs" -p "$config"
        ;;
    *) echo "Usage: $0 {toggle|show|hide|navigation|system|status|quit|foreground}" >&2; exit 2;;
esac
