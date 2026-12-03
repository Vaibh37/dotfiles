#!/usr/bin/env python3
"""Read-only snapshot. No NVIDIA polling, state writes, or privileged actions."""
import glob
import json
import re
import shutil
import subprocess
import time
from pathlib import Path


def read(path):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return ""


def cpu_sample():
    line = read("/proc/stat").splitlines()[0].split()[1:9]
    fields = [int(x) for x in line]
    return sum(fields), fields[3] + fields[4]


def cpu_usage():
    try:
        total1, idle1 = cpu_sample()
        time.sleep(0.12)
        total2, idle2 = cpu_sample()
        delta = total2 - total1
        return round(100 * (1 - (idle2 - idle1) / delta)) if delta > 0 else None
    except (OSError, IndexError, ValueError, ZeroDivisionError):
        return None


def memory():
    try:
        values = {line.split(":")[0]: int(line.split()[1]) for line in read("/proc/meminfo").splitlines()}
        return round(100 * (1 - values["MemAvailable"] / values["MemTotal"]))
    except (KeyError, IndexError, ValueError, ZeroDivisionError):
        return None


def battery():
    for supply in sorted(glob.glob("/sys/class/power_supply/*")):
        if read(supply + "/type") == "Battery":
            value = read(supply + "/capacity")
            if value.isdigit():
                return int(value), read(supply + "/status") or "Unknown"
    return None, ""


def network():
    return "Link up" if any(
        read(path + "/operstate") == "up"
        for path in glob.glob("/sys/class/net/*") if Path(path).name != "lo"
    ) else "Link down"


def command(args):
    if not shutil.which(args[0]):
        return ""
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=1,
                              check=False).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def volume():
    raw = command(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
    match = re.search(r"Volume:\s*([\d.]+)", raw)
    return (round(float(match.group(1)) * 100), "[MUTED]" in raw) if match else (None, False)


def snapshot():
    charge, state = battery()
    sound, muted = volume()
    return {"cpu": cpu_usage(), "memory": memory(), "battery": charge,
            "batteryState": state, "network": network(), "volume": sound, "muted": muted}


if __name__ == "__main__":
    print(json.dumps(snapshot()))
