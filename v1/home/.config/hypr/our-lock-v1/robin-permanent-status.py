
import html, json, pathlib, shutil, subprocess, sys, os, hashlib, struct, zlib, time, urllib.parse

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

# All generated media images and cached art are private to this user.
cache = pathlib.Path(os.environ.get("XDG_CACHE_HOME", str(pathlib.Path.home()/".cache")))/"robin-lock-v1"
cache.mkdir(mode=0o700, parents=True, exist_ok=True)
def png(path, w, h, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind+data)&0xffffffff)
    scan = b"".join(b"\x00"+bytes(pixels[y*w*4:(y+1)*w*4]) for y in range(h))
    result=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",w,h,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(scan))+chunk(b"IEND",b"")
    temp=path.with_name(path.name+f".{os.getpid()}.tmp")
    temp.write_bytes(result); temp.replace(path)
    return str(path)
def placeholder():
    p=cache/"no-art.png"
    if not p.exists():
        w=h=160; pixels=bytearray(w*h*4)
        for y in range(h):
            for x in range(w):
                c=(62,39,77,255)
                # Simple record-sleeve mark: concentric disc lines and center dot.
                d=((x-80)**2+(y-80)**2)**0.5
                if d<55: c=(37,25,51,255) if int(d)%11>1 else (99,65,120,255)
                if d<15: c=(231,159,179,255)
                if d<4: c=(37,25,51,255)
                i=(y*w+x)*4; pixels[i:i+4]=bytes(c)
        png(p,w,h,pixels)
    return str(p)
def image_ok(p):
    try:
        if not p.is_file() or p.stat().st_size > 8*1024*1024: return False
        with p.open("rb") as f: signature=f.read(12)
        return signature.startswith((b"\x89PNG\r\n\x1a\n",b"\xff\xd8\xff")) or (signature[:4]==b"RIFF" and signature[8:12]==b"WEBP")
    except OSError: return False
def prune_covers():
    covers=sorted(cache.glob("cover-*.png"),key=lambda p:p.stat().st_mtime,reverse=True)
    for old in covers[20:]: old.unlink(missing_ok=True)
def square_cover(source, path):
    if image_ok(path): return str(path)
    if not image_ok(source): return placeholder()
    temp=path.with_name(path.stem+f".{os.getpid()}.tmp.png")
    try:
        result=subprocess.run(["magick","-limit","memory","64MiB","-limit","map","128MiB","-limit","disk","128MiB",str(source),"-auto-orient","-thumbnail","160x160^","-gravity","center","-extent","160x160","-strip","PNG32:"+str(temp)],timeout=4,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        if result.returncode or not image_ok(temp): return placeholder()
        temp.replace(path); prune_covers(); return str(path)
    except (OSError, subprocess.SubprocessError):
        return placeholder()
    finally: temp.unlink(missing_ok=True)
def art():
    uri=player("metadata","mpris:artUrl")
    if not uri: return placeholder()
    parsed=urllib.parse.urlsplit(uri)
    if parsed.scheme=="file" and parsed.netloc in ("", "localhost"):
        p=pathlib.Path(urllib.parse.unquote(parsed.path))
        if not image_ok(p): return placeholder()
        key=hashlib.sha256((uri+str(p.stat().st_mtime_ns)).encode()).hexdigest()[:24]
        return square_cover(p,cache/f"cover-{key}.png")
    # Standard MPRIS HTTPS artwork. Limit download size and time; no scripts or shell interpolation.
    if parsed.scheme!="https" or not shutil.which("curl"): return placeholder()
    key=hashlib.sha256(uri.encode()).hexdigest()[:24]
    path=cache/f"cover-{key}.png"
    if image_ok(path): return str(path)
    failed=cache/f"cover-{key}.retry"
    if failed.exists() and time.time()-failed.stat().st_mtime<90: return placeholder()
    temp=cache/f"cover-{key}.{os.getpid()}.part"
    try:
        r=subprocess.run(["curl","--silent","--fail","--max-time","3","--max-filesize","8388608","--proto","=https","--output",str(temp),"--",uri],timeout=4,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        if r.returncode or not image_ok(temp): raise ValueError("invalid art")
        result=square_cover(temp,path)
        if result!=str(path): failed.touch()
        return result
    except (OSError, subprocess.SubprocessError, ValueError):
        failed.touch(); return placeholder()
    finally: temp.unlink(missing_ok=True)
def playback():
    try:
        pos=max(0,float(player("position",fallback="0")))
        length=max(0,float(player("metadata","mpris:length",fallback="0"))/1e6)
        return (min(pos,length) if length else pos,length)
    except ValueError: return 0,0
def stamp(t):
    t=int(t); return f"{t//3600}:{t//60%60:02d}:{t%60:02d}" if t>=3600 else f"{t//60}:{t%60:02d}"
def wave(initial=False):
    pos,length=(0,0) if initial else playback(); count=40
    filled=min(count,max(0,int(count*pos/length))) if length else 0
    # Decorative waveform shape; only the elapsed-color split represents audio playback.
    p=cache/f"wave-{filled:02d}.png"
    if p.exists(): return str(p)
    heights=[7,11,15,22,28,24,16,10,5,8,14,19,25,19,13,8,5,11,18,27,23,17,12,7,5,10,15,19,13,8,6,9,14,21,26,20,13,8,5,9]
    w,h=540,32; pixels=bytearray(w*h*4)
    for i,bar in enumerate(heights):
        x=round((i+.5)*w/count); y0=(h-bar)//2
        color=(255,183,145,255) if i<filled else (153,109,173,255)
        for yy in range(y0,y0+bar):
            for xx in range(x-2,x+3):
                if (yy==y0 or yy==y0+bar-1) and abs(xx-x)==2: continue
                j=(yy*w+xx)*4; pixels[j:j+4]=bytes(color)
    return png(p,w,h,pixels)
def value(key):
    if key == "default-art": return placeholder()
    if key == "default-wave": return wave(initial=True)
    if key == "art": return art()
    if key == "wave": return wave()
    if key == "elapsed": return stamp(playback()[0])
    if key == "duration":
        length=playback()[1]; return stamp(length) if length else "—:—"
    if key == "state": return "NOW PLAYING" if player("status")=="Playing" else "PAUSED" if player("status")=="Paused" else "MEDIA"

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
        return shorten(player("metadata","title",fallback="Nothing playing"),17)
    if key == "artist":
        return shorten(player("metadata","artist",fallback="Play something you love"),24)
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
    print(value(sys.argv[1]) if sys.argv[1] in ("art","wave","default-art","default-wave") else html.escape(value(sys.argv[1])))
except Exception:
    if sys.argv[1] in ("art","default-art"): print(placeholder())
    elif sys.argv[1] in ("wave","default-wave"): print(wave(initial=True))
    else: print("—")
