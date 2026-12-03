#!/usr/bin/env python3
"""AER Clipboard: local history adapter. Never executes clipboard contents."""
import base64
import hashlib
import json
import os
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

os.umask(0o077)
DATA = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))) / "aer-clipboard"
MAX_PIN = 20 * 1024 * 1024
MAX_PREVIEW = 6 * 1024 * 1024
MAX_PINS = 50

def db():
    DATA.mkdir(mode=0o700, parents=True, exist_ok=True)
    DATA.chmod(0o700)
    conn = sqlite3.connect(DATA / "pins.sqlite3")
    conn.execute("CREATE TABLE IF NOT EXISTS pins (key TEXT PRIMARY KEY, source TEXT, title TEXT, mime TEXT, data BLOB, created INTEGER DEFAULT (unixepoch()))")
    return conn

def cli(args, data=None):
    p = subprocess.run(args, input=data, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE, timeout=10, check=False)
    if p.returncode:
        raise RuntimeError("Clipboard operation failed: " + args[0])
    return p.stdout

def clip_id(key):
    if not re.fullmatch(r"[0-9]+", key):
        raise ValueError("Invalid clipboard item")
    return key

def decode(key):
    return cli(["cliphist", "decode"], (clip_id(key) + "\t_\n").encode())

def mime(data):
    if data.startswith(b"\x89PNG\r\n\x1a\n"): return "image/png"
    if data.startswith(b"\xff\xd8\xff"): return "image/jpeg"
    if data.startswith((b"GIF87a", b"GIF89a")): return "image/gif"
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP": return "image/webp"
    if data.startswith(b"BM"): return "image/bmp"
    try:
        if b"\0" not in data:
            data.decode("utf-8")
            return "text/plain;charset=utf-8"
    except UnicodeDecodeError:
        pass
    return ""

def title(data, kind):
    if kind.startswith("image/"):
        return "Image · " + kind.split("/")[1].upper()
    if kind.startswith("text/"):
        return " ".join(data.decode("utf-8", "replace").split())[:240] or "Whitespace"
    return "Binary clipboard item"

def row(key, name, kind, pinned=False):
    return {"key": key, "title": name or "Empty preview", "kind": kind, "pinned": pinned}

def rows():
    with db() as conn:
        pins = conn.execute("SELECT key,source,title,mime FROM pins ORDER BY created DESC, key").fetchall()
    result = [row(k, t, "image" if m.startswith("image/") else ("text" if m.startswith("text/") else "binary"), True)
              for k, _, t, m in pins]
    pinned_ids = {p[1] for p in pins}
    for line in cli(["cliphist", "list"]).decode("utf-8", "replace").splitlines():
        key, sep, label = line.partition("\t")
        if not sep or not key.isdecimal() or key in pinned_ids:
            continue
        lower = label.lower()
        kind = "text"
        if lower.startswith("[[ binary data"):
            kind = "image" if re.search(r"\b(png|jpeg|jpg|gif|webp|bmp)\b", lower) else "binary"
        result.append(row(key, label, kind))
        if len(result) >= 300 + len(pins): break
    return result

def get(key):
    if key.startswith("p:"):
        with db() as conn:
            item = conn.execute("SELECT data,mime FROM pins WHERE key=?", (key,)).fetchone()
        if item is None: raise ValueError("Pinned item no longer exists")
        return item[0], item[1]
    data = decode(key)
    return data, mime(data)

def pin(key):
    data, kind = get(key)
    if len(data) > MAX_PIN: raise ValueError("Item exceeds 20 MiB pin limit")
    digest = "p:" + hashlib.sha256(data).hexdigest()
    with db() as conn:
        count = conn.execute("SELECT count(*) FROM pins").fetchone()[0]
        if count >= MAX_PINS and not conn.execute("SELECT 1 FROM pins WHERE key=?", (digest,)).fetchone():
            raise ValueError("Maximum of 50 pinned items reached")
        conn.execute("INSERT OR IGNORE INTO pins(key,source,title,mime,data) VALUES(?,?,?,?,?)",
                     (digest, key, title(data,kind), kind, data))

def unpin(key):
    with db() as conn:
        conn.execute("DELETE FROM pins WHERE key=?", (key,))

def copy(key):
    data, kind = get(key)
    args = ["wl-copy"]
    if kind: args += ["--type", kind]
    # No captured pipes: wl-copy may fork into a background Wayland owner.
    subprocess.run(args, input=data, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                   timeout=10, check=True)

def preview(key):
    data, kind = get(key)
    out = {"key": key, "mime": kind, "size": len(data), "text": "", "image": ""}
    if kind.startswith("image/"):
        if len(data) <= MAX_PREVIEW:
            out["image"] = "data:" + kind + ";base64," + base64.b64encode(data).decode("ascii")
        else: out["text"] = "Image is larger than the 6 MiB preview limit. Copy still works."
    elif kind.startswith("text/"):
        out["text"] = data.decode("utf-8", "replace")[:12000]
        if len(data) > 12000: out["text"] += "\n…"
    else: out["text"] = "Binary item · " + str(len(data)) + " bytes"
    return out

def main():
    action = sys.argv[1]
    key = sys.argv[2] if len(sys.argv) > 2 else ""
    if action == "list": result = {"items": rows()}
    elif action == "preview": result = preview(key)
    elif action == "pin": pin(key); result = {"ok": True}
    elif action == "unpin": unpin(key); result = {"ok": True}
    elif action == "delete":
        if key.startswith("p:"): unpin(key)
        else: cli(["cliphist","delete"], (clip_id(key)+"\t_\n").encode())
        result = {"ok": True}
    elif action == "copy": copy(key); result = {"ok": True}
    else: raise ValueError("Unsupported operation")
    print(json.dumps(result, ensure_ascii=True))

if __name__ == "__main__":
    try: main()
    except Exception as exc:
        # No clipboard data, IDs or paths are logged.
        print(json.dumps({"error": str(exc) if isinstance(exc, (RuntimeError, ValueError)) else "Clipboard operation failed"}))
        sys.exit(1)
