
import json, os, sys, subprocess, shutil
from pathlib import Path
from datetime import datetime

def hypr(query):
    try:
        data = json.loads(subprocess.check_output(
            ["hyprctl", "-j", query],
            text=True, timeout=0.30,
            stderr=subprocess.DEVNULL))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}

def context():
    win = hypr("activewindow")
    app = str(win.get("initialClass") or win.get("class") or "").lower()[:100]
    if "quickshell" in app or app == "aer":
        app = ""
    ws = win.get("workspace")
    if not isinstance(ws, dict) or ws.get("id") is None:
        ws = hypr("activeworkspace")
    ident = ws.get("id")
    return {
        "app": app,
        "workspace": str(ident) if isinstance(ident, int) else ""
    }

def notes_file():
    folder = Path(os.environ.get("XDG_DATA_HOME") or Path.home()/".local/share") / "aer/notes"
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    folder.chmod(0o700)
    return folder / "notes.md"

def notify(title, body):
    if shutil.which("notify-send"):
        subprocess.run(["notify-send", "-a", "AER", title, body], check=False)

try:
    mode = sys.argv[1]
    if mode == "context":
        print(json.dumps(context()))
    elif mode in ("note", "open-notes"):
        p = notes_file()
        text = sys.argv[2].strip() if mode == "note" else ""
        if mode == "note" and not 1 <= len(text) <= 4000:
            raise ValueError("Note must contain 1–4000 characters.")
        fd = os.open(p, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "a", encoding="utf-8") as f:
            os.fchmod(f.fileno(), 0o600)
            if mode == "note":
                stamp = datetime.now().astimezone().strftime("%Y-%m-%d %H:%M:%S %Z")
                f.write("\n## " + stamp + "\n\n" + text + "\n")
        if mode == "note":
            notify("Note saved", str(p))
        else:
            subprocess.run(["kitty", "--session", "none", "--title", "AER Notes", "nano", str(p)], check=True)
except Exception as e:
    if sys.argv[1] == "context":
        print("{}")
    else:
        notify("AER notes error", str(e))
        sys.exit(1)
