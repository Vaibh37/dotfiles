
import datetime as dt
import html
import os
import pathlib
import shutil
import subprocess
import sys

def value(key):
    if key == "date":
        return dt.datetime.now().strftime("%A  ·  %d %B %Y")
    if key == "greeting":
        h = dt.datetime.now().hour
        part = "morning" if 5 <= h < 12 else "afternoon" if 12 <= h < 18 else "evening"
        return f"Good {part}, Vaibhav."
    if key == "battery":
        b = next((b for b in pathlib.Path("/sys/class/power_supply").glob("BAT*") if (b / "capacity").exists()), None)
        if b is None:
            return "AC power"
        pct = int((b / "capacity").read_text().strip())
        status = (b / "status").read_text().strip()
        status = {"Not charging": "Plugged in", "Charging": "Charging", "Discharging": "On battery", "Full": "Full"}.get(status, status)
        return f"{pct}%  ·  {status}"
    if key == "network":
        nets = pathlib.Path("/sys/class/net")
        for p in nets.iterdir():
            if (p / "wireless").exists() and (p / "operstate").read_text().strip() == "up":
                return "Wi-Fi connected"
        for p in nets.iterdir():
            if p.name.startswith(("en", "eth")) and (p / "operstate").read_text().strip() == "up":
                return "Ethernet connected"
        return "No active link"
    if key == "memory":
        m = {}
        for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
            k, v = line.split(":", 1)
            m[k] = int(v.split()[0])
        return f"{(m['MemTotal']-m['MemAvailable'])/1048576:.1f} / {m['MemTotal']/1048576:.1f} GiB"
    if key == "disk":
        u = shutil.disk_usage("/")
        return f"{100*u.used/u.total:.0f}% used  ·  {u.free/2**30:.0f} GiB free"
    if key == "uptime":
        mins = int(float(pathlib.Path("/proc/uptime").read_text().split()[0])) // 60
        return f"{mins//60}h {mins%60:02d}m"
    if key == "media":
        if not shutil.which("playerctl"):
            return "No media playing"
        try:
            p = subprocess.run(["playerctl", "metadata", "--format", "{{artist}} — {{title}}"], capture_output=True, text=True, timeout=0.8)
            s = " ".join(p.stdout.split())
            return (s[:35] + "…" if len(s) > 35 else s) if p.returncode == 0 and s else "No media playing"
        except (OSError, subprocess.TimeoutExpired):
            return "No media playing"
    return "Unavailable"

try:
    print(html.escape(value(sys.argv[1])))
except Exception:
    print("Unavailable")
