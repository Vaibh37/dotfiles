
import datetime as dt
import html, pathlib, shutil, subprocess, sys

def read(p):
    return pathlib.Path(p).read_text().strip()

def player(*args, default=""):
    if not shutil.which("playerctl"):
        return default
    try:
        p = subprocess.run(["playerctl", *args], capture_output=True, text=True, timeout=0.8)
        s = " ".join(p.stdout.split())
        return s if p.returncode == 0 and s else default
    except (OSError, subprocess.TimeoutExpired):
        return default

def clock(seconds):
    s = max(0, int(seconds))
    return f"{s//60}:{s%60:02}"

def value(key):
    if key == "battery":
        for b in pathlib.Path("/sys/class/power_supply").glob("BAT*"):
            if (b / "capacity").is_file():
                pct = read(b / "capacity")
                state = read(b / "status")
                return f"{'⚡ ' if state in ('Charging', 'Full', 'Not charging') else ''}{pct}%"
        return "AC"
    if key == "network":
        try:
            for p in pathlib.Path("/sys/class/net").iterdir():
                if p.name == "lo":
                    continue
                try:
                    if read(p / "operstate") != "up":
                        continue
                    if (p / "wireless").exists():
                        return "Wi-Fi"
                    if p.name.startswith(("en", "eth")):
                        return "Ethernet"
                except OSError:
                    continue
            return "Offline"
        except OSError:
            return "Network"
    if key == "title":
        return player("metadata", "title", default="Nothing playing")[:25]
    if key == "artist":
        return player("metadata", "artist", default="Your music appears here")[:30]
    if key == "toggle":
        return "Ⅱ" if player("status") == "Playing" else "▶"
    if key == "progress":
        try:
            elapsed = float(player("position", default="0"))
            total = int(player("metadata", "mpris:length", default="0")) / 1000000
            if total <= 0:
                return "────────────"
            n = min(12, max(0, round(elapsed/total*12)))
            return f"{clock(elapsed)}  {'━'*n}{'─'*(12-n)}  {clock(total)}"
        except (ValueError, ZeroDivisionError):
            return "────────────"
    if key == "ram":
        m = {}
        for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
            name, rest = line.split(":", 1)
            m[name] = int(rest.split()[0])
        return f"{(m['MemTotal']-m['MemAvailable'])/1048576:.1f} GiB RAM"
    if key == "uptime":
        m = int(float(read("/proc/uptime").split()[0])) // 60
        return f"{m//60}h {m%60:02d}m"
    if key == "event":
        today = dt.date.today()
        events = [(dt.date(2026,12,13), "DevFest Pune"), (dt.date(2026,12,31), "Birthday")]
        for day, name in events:
            if day >= today:
                left = (day-today).days
                return name + ("  ·  Today" if left == 0 else f"  ·  {left} day{'s' if left != 1 else ''}")
        return today.strftime("%A  ·  Week %V")
    return "—"
try:
    print(html.escape(value(sys.argv[1])))
except Exception:
    print("—")
