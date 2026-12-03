
import html, json, pathlib, shutil, subprocess, sys

def read(path):
    return pathlib.Path(path).read_text().strip()

def player(*args, fallback=""):
    if not shutil.which("playerctl"):
        return fallback
    try:
        p = subprocess.run(["playerctl", *args], capture_output=True, text=True, timeout=0.8)
        value = " ".join(p.stdout.split())
        return value if p.returncode == 0 and value else fallback
    except (OSError, subprocess.TimeoutExpired):
        return fallback

def shorten(value, count):
    return value if len(value) <= count else value[:count-1] + "…"

def value(key):
    if key == "battery":
        for b in pathlib.Path("/sys/class/power_supply").glob("BAT*"):
            if (b/"capacity").exists():
                pct = read(b/"capacity")
                state = read(b/"status")
                return ("⚡ " if state in ("Charging","Full","Not charging") else "") + pct + "%"
        return "AC"
    if key == "network":
        for p in pathlib.Path("/sys/class/net").iterdir():
            if p.name == "lo":
                continue
            try:
                if read(p/"operstate") != "up":
                    continue
                if (p/"wireless").exists():
                    return "Wi-Fi"
                if p.name.startswith(("en","eth")):
                    return "Ethernet"
            except OSError:
                continue
        return "Offline"
    if key == "layout":
        try:
            keyboards = json.loads(subprocess.check_output(["hyprctl","-j","devices"],text=True,timeout=0.8)).get("keyboards",[])
            main = next((k for k in keyboards if k.get("main")), keyboards[0] if keyboards else {})
            name = main.get("active_keymap","")
            return name[:2].upper() if name else "KB"
        except Exception:
            return "KB"
    if key == "title":
        return shorten(player("metadata","title",fallback="Nothing playing"),22)
    if key == "artist":
        return shorten(player("metadata","artist",fallback="Your music appears here"),27)
    if key == "toggle":
        return "Ⅱ" if player("status") == "Playing" else "▶"
    if key == "stats":
        mem = {}
        for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
            name, rest = line.split(":",1)
            mem[name] = int(rest.split()[0])
        used = (mem["MemTotal"]-mem["MemAvailable"])/1048576
        minutes = int(float(read("/proc/uptime").split()[0]))//60
        return f"{used:.1f} GiB RAM   ·   {minutes//60}h {minutes%60:02d}m"
    return "—"
try:
    print(html.escape(value(sys.argv[1])))
except Exception:
    print("—")
