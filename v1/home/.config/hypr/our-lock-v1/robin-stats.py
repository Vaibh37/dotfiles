
import os
import sys
import shutil
from pathlib import Path

key = sys.argv[1]

try:
    if key == "battery":
        b = next(Path("/sys/class/power_supply").glob("BAT*"))
        print(f"{(b / 'capacity').read_text().strip()}% · {(b / 'status').read_text().strip()}")

    elif key == "ram":
        m = {l.split(":")[0]: int(l.split()[1])
             for l in open("/proc/meminfo")}
        t = m["MemTotal"]
        u = t - m["MemAvailable"]
        print(f"{u/1048576:.1f} / {t/1048576:.1f} GiB")

    elif key == "disk":
        d = shutil.disk_usage("/")
        print(f"{d.used/2**30:.0f} / {d.total/2**30:.0f} GiB")

    elif key == "cpu":
        print(f"{os.getloadavg()[0]:.2f}")

    elif key == "uptime":
        m = int(float(open("/proc/uptime").read().split()[0])) // 60
        print(f"{m//60}h {m%60}m")

    elif key == "network":
        interfaces = Path("/sys/class/net")
        connected = any(
            (p / "wireless").exists()
            and (p / "operstate").read_text().strip() == "up"
            for p in interfaces.iterdir()
        )
        print("Wi-Fi linked" if connected else "No Wi-Fi link")

    elif key == "kernel":
        print(os.uname().release)

except Exception:
    print("Unavailable")
