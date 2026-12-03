#!/usr/bin/env python3
"""Capture the installed Robin desktop, without modifying the running session."""
import argparse
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import tarfile
from datetime import datetime
from pathlib import Path

HOME = Path.home().resolve()
USER_ROOTS = [
    ".config/hypr", ".config/kitty", ".config/starship.toml", ".config/ble.sh",
    ".blerc", ".bashrc", ".bash_profile", ".profile",
    ".config/quickshell/aer", ".config/quickshell/aer-clip",
    ".config/quickshell/aer-clipboard", ".config/quickshell/robin-pulse",
    ".config/aer", ".config/aer-clip", ".config/robin-moji", ".config/carmenta",
    ".config/robin-moji/emoji-aliases.tsv", ".config/kitty/sessions",
    ".config/dunst", ".config/mako", ".config/swaync", ".config/luciole",
    ".config/robin-notifications", ".config/quickshell/robin-notifications",
    ".config/gtk-3.0", ".config/gtk-4.0", ".config/satty",
    ".config/xdg-desktop-portal", ".config/mimeapps.list",
    ".config/cava", ".config/Kvantum", ".config/qt6ct",
    ".local/share/robin-pocket/current/.config",
    ".local/share/robin-pocket/current/.cache/wal/colors.json",
    ".local/share/robin-pocket/current/LICENSE.upstream",
    ".local/share/robin-pocket/current/.local/bin",
    ".local/share/robin-moji/robin-moji-bin",
    ".local/share/robin-moji/assets", ".local/share/robin-moji/themes",
    ".local/share/themes/Orchis-Purple-Dark",
    "Pictures/Wallpapers/robin.jpg",
]
USER_GLOBS = [
    ".local/bin/robin-*", ".local/bin/aer*", ".local/bin/luciole",
    ".config/systemd/user/robin*", ".config/systemd/user/aer*",
    ".config/systemd/user/dunst*", ".config/systemd/user/hypridle*",
    "Downloads/Robin-*.sh", "Downloads/AER-*.sh", "Downloads/Gargantua*.sh",
    ".local/share/applications/*robin*.desktop", ".local/share/applications/*aer*.desktop",
]
SYSTEM_ROOTS = [
    "etc/sddm.conf", "etc/sddm.conf.d",
    "usr/share/sddm/themes/gargantua-reveal-v2",
    "etc/systemd/logind.conf", "etc/systemd/logind.conf.d",
    "etc/systemd/sleep.conf", "etc/systemd/sleep.conf.d",
    "etc/systemd/system/systemd-logind.service.d",
    "etc/mkinitcpio.conf", "etc/mkinitcpio.conf.d",
    "etc/default/grub", "etc/kernel/cmdline",
]
SYSTEM_GLOBS = [
    "etc/modprobe.d/*nvidia*.conf", "etc/modprobe.d/*loq*.conf",
    "etc/systemd/system/*robin*", "etc/systemd/system/*wake*",
    "etc/systemd/system/*nvidia*.service.d", "etc/systemd/system/*hypr*.service.d",
    "etc/systemd/system-sleep/*robin*", "usr/lib/systemd/system-sleep/*robin*",
]
# Exclude history, data and old experiments even from the local config backup.
SKIP = re.compile(r"(^|[-_.])(backup(s)?|bak|before|cache|history|recent(s)?|logs?|cookies?|sessions?|tokens?|credentials?|secrets?|keyrings?|stickers?|favorites?|pinned|usage)([-_.]|$)", re.I)
SKIP_NAMES = {".git", "__pycache__", "node_modules", "target", ".venv", ".env", "notes.md", "emoji-aliases.tsv"}
SECRET = re.compile(
    r"-----BEGIN [^-\n]*PRIVATE KEY-----|"
    r"\b(?:gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|"
    r"sk-[A-Za-z0-9_-]{20,}|AIza[A-Za-z0-9_-]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|"
    r"AKIA[A-Z0-9]{16})\b|"
    r"(?i:https?://[^\s/:]+:[^\s/@]+@)|"
    r"""(?i:[\x22\x27]?(?:api[_-]?key|access[_-]?token|auth[_-]?token|client[_-]?secret|password|secret)[\x22\x27]?\s*[:=]\s*["'][^"'\n]{4,}["'])"""
)
TEXT_SUFFIXES = {".qml", ".js", ".mjs", ".ts", ".lua", ".conf", ".ini", ".css", ".toml",
                 ".json", ".jsonc", ".sh", ".py", ".rasi", ".desktop", ".service",
                 ".timer", ".md", ".txt", ".svg", ".xml", ".ui"}
REPORTS = {
    "packages/all.txt": ["pacman", "-Q"],
    "packages/explicit.txt": ["pacman", "-Qqe"],
    "packages/foreign.txt": ["pacman", "-Qm"],
    "system/kernel.txt": ["uname", "-r"],
    "system/hyprland-version.txt": ["hyprctl", "version"],
    "system/hyprland-errors.txt": ["hyprctl", "configerrors"],
    "system/keybindings.json": ["hyprctl", "-j", "binds"],
    "system/plugins.txt": ["hyprctl", "plugin", "list"],
    "system/monitors.json": ["hyprctl", "-j", "monitors"],
    "system/user-failed-services.txt": ["systemctl", "--user", "--failed", "--no-pager"],
    "system/failed-services.txt": ["systemctl", "--failed", "--no-pager"],
    "system/display-manager.txt": ["systemctl", "is-enabled", "sddm.service"],
    "system/nvidia-services.txt": ["systemctl", "is-enabled", "nvidia-suspend.service", "nvidia-resume.service", "nvidia-hibernate.service"],
    "system/shell-processes.txt": ["ps", "-C", "qs,quickshell,Hyprland,hypridle,hyprpaper,dunst,robin-moji-bin", "-o", "comm,args"],
    "system/gpu.txt": ["nvidia-smi", "--query-gpu=name,driver_version,memory.total", "--format=csv"],
    "system/gtk-theme.txt": ["gsettings", "get", "org.gnome.desktop.interface", "gtk-theme"],
    "system/gtk-color-scheme.txt": ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"],
    "system/default-file-manager.txt": ["xdg-mime", "query", "default", "inode/directory"],
    "system/qt-quickshell.txt": ["pacman", "-Q", "quickshell", "qt6-base", "qt6-declarative"],
}
issues = []
copied = []
skipped = []

def skip(name):
    return name in SKIP_NAMES or name.startswith(".env.") or bool(SKIP.search(name)) or name.endswith((".log", ".pyc", ".swp"))

def within(path, root):
    try:
        path.relative_to(root)
        return True
    except ValueError:
        return False

def copy_tree(src, dst, root, logical, explicit=True):
    # Never dereference nested links. Explicit directory/file roots may be links
    # only to the same authorized root, e.g. Pocket's installed current symlink.
    if not src.exists() and not src.is_symlink():
        if explicit:
            skipped.append((logical, "not found"))
        return
    if explicit:
        try:
            resolved = src.resolve(strict=True)
        except (OSError, RuntimeError):
            issues.append((logical, "unresolved root link"))
            return
        if not within(resolved, root):
            issues.append((logical, "root resolves outside allowed tree"))
            return
        src = resolved
    try:
        if src.is_symlink():
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.symlink_to(os.readlink(src))
            copied.append(logical)
            issues.append((logical, "symlink target not automatically captured"))
        elif src.is_dir():
            dst.mkdir(parents=True, exist_ok=True)
            for child in sorted(src.iterdir()):
                if skip(child.name):
                    skipped.append((logical + "/" + child.name, "temporary/private name"))
                    continue
                copy_tree(child, dst / child.name, root, logical + "/" + child.name, False)
        elif stat.S_ISREG(src.stat().st_mode):
            dst.parent.mkdir(parents=True, exist_ok=True)
            if dst.exists():
                return
            shutil.copy2(src, dst)
            copied.append(logical)
        else:
            issues.append((logical, "not a regular file"))
    except OSError as exc:
        issues.append((logical, str(exc)))

def active_quickshell_dirs():
    """Discover active explicit Quickshell configs in the current user's config tree."""
    root = HOME / ".config/quickshell"
    found = set()
    for proc in Path("/proc").glob("[0-9]*"):
        try:
            if proc.stat().st_uid != os.getuid():
                continue
            if (proc / "comm").read_text().strip() not in {"qs", "quickshell"}:
                continue
            argv = (proc / "cmdline").read_bytes().decode(errors="replace").split("\x00")
            for i, arg in enumerate(argv[:-1]):
                if arg in {"-p", "--path"}:
                    path = Path(argv[i + 1]).expanduser()
                    if path.is_absolute():
                        folder = path if path.is_dir() else path.parent
                        rel = folder.relative_to(root)
                        if rel.parts and not skip(rel.parts[0]):
                            found.add((root / rel.parts[0]).relative_to(HOME).as_posix())
                elif arg in {"-c", "--config"} and argv[i + 1]:
                    name = argv[i + 1]
                    if Path(name).name == name and not skip(name) and (root / name).is_dir():
                        found.add((root / name).relative_to(HOME).as_posix())
        except (OSError, ValueError, RuntimeError):
            continue
    return sorted(found)

def capture_report(base, name, command):
    dest = base / name
    dest.parent.mkdir(parents=True, exist_ok=True)
    try:
        p = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           timeout=15, check=False)
        dest.write_bytes(p.stdout)
        if p.returncode:
            issues.append(("reports/" + name, "command exit " + str(p.returncode)))
        return p.returncode
    except (OSError, subprocess.TimeoutExpired) as exc:
        dest.write_text(str(exc) + "\n")
        issues.append(("reports/" + name, "command unavailable or timed out"))
        return -1

def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def safe_candidate(src, rel):
    # Explicitly only configuration sources. System files, private shell
    # startup, personal data, archived installers, binaries and assets stay local.
    permitted = (
        ".config/hypr/", ".config/kitty/", ".config/quickshell/aer/",
        ".config/quickshell/aer-clip/", ".config/quickshell/aer-clipboard/",
        ".config/quickshell/robin-pulse/", ".config/robin-moji/",
        ".config/quickshell/", ".config/robin-notifications/",
        ".config/carmenta/", ".config/aer/", ".config/aer-clip/",
        ".config/dunst/", ".config/mako/", ".config/swaync/", ".config/luciole/",
        ".config/gtk-3.0/", ".config/gtk-4.0/", ".config/satty/",
        ".config/xdg-desktop-portal/", ".config/cava/", ".config/systemd/user/",
        ".local/share/robin-pocket/current/.config/", ".local/bin/robin-", ".local/bin/aer",
    )
    if not (rel.startswith(permitted) or rel in (".config/starship.toml", ".config/mimeapps.list",
        ".local/share/robin-pocket/current/.cache/wal/colors.json",
        ".local/share/robin-pocket/current/LICENSE.upstream")):
        return "private-only path"
    if src.is_symlink():
        return "symlink; review target separately"
    if any(skip(x) or re.search(r"preview|\.old(?:$|\.)", x, re.I) for x in Path(rel).parts):
        # Pocket's explicit palette is allowed despite the .cache ancestor.
        if rel != ".local/share/robin-pocket/current/.cache/wal/colors.json":
            return "temporary/private name"
    is_script = rel.startswith(".local/bin/") or src.name.startswith("LICENSE")
    if src.suffix.lower() not in TEXT_SUFFIXES and src.name not in {"qmldir", "dunstrc", "mimeapps.list"} and not is_script:
        return "binary or asset; private backup only"
    if src.stat().st_size > 2 * 1024 * 1024:
        return "over 2 MiB; private backup only"
    try:
        data = src.read_text(encoding="utf-8")
    except (UnicodeError, OSError):
        return "not UTF-8 text"
    if "\x00" in data or SECRET.search(data):
        return "possible secret or binary; manual review required"
    return None

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, help="Prepare v1/ in a local robin-v1 branch checkout; never commit or push.")
    parser.add_argument("--without-system", action="store_true", help="Skip system files (metadata still collected).")
    args = parser.parse_args()
    if os.geteuid() == 0:
        parser.error("Run as your normal Arch user, not sudo/root.")
    if args.stage:
        repo = args.stage.resolve()
        if not repo.is_dir():
            parser.error("Stage directory must be an existing Git checkout.")
        try:
            top = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "--show-toplevel"], text=True).strip()
            branch = subprocess.check_output(["git", "-C", str(repo), "branch", "--show-current"], text=True).strip()
        except (OSError, subprocess.CalledProcessError):
            parser.error("Stage directory must be a Git checkout.")
        if Path(top).resolve() != repo or branch != "robin-v1":
            parser.error("Stage directory must be the root of the robin-v1 branch checkout.")
        if (repo / "v1").exists() or (repo / "v1").is_symlink():
            parser.error("v1 already exists; refusing to overwrite it.")
    os.umask(0o077)
    parent = HOME / "Robin-backups"
    parent.mkdir(mode=0o700, exist_ok=True)
    stamp = datetime.now().astimezone().strftime("%Y%m%d-%H%M%S-%f")
    out = parent / ("V1-" + stamp)
    out.mkdir(mode=0o700)
    payload = out / "payload"
    home = payload / "home"
    system = payload / "system"
    reports = payload / "reports"
    for p in (home, system, reports):
        p.mkdir(parents=True)
    for rel in dict.fromkeys(USER_ROOTS + active_quickshell_dirs()):
        copy_tree(HOME / rel, home / rel, HOME, "home/" + rel)
    for pattern in USER_GLOBS:
        for p in sorted(HOME.glob(pattern)):
            rel = p.relative_to(HOME)
            if not skip(p.name):
                copy_tree(p, home / rel, HOME, "home/" + str(rel))
    if not args.without_system:
        for rel in SYSTEM_ROOTS:
            copy_tree(Path("/") / rel, system / rel, Path("/"), "system/" + rel)
        for pattern in SYSTEM_GLOBS:
            for p in sorted(Path("/").glob(pattern)):
                rel = p.relative_to("/")
                copy_tree(p, system / rel, Path("/"), "system/" + str(rel))
    print("Config and assets captured. Checking package and session inventory...", flush=True)
    report_results = {}
    for name, command in REPORTS.items():
        report_results[name] = capture_report(reports, name, command)
    python = HOME / ".venvs/robin-ml/bin/python"
    if python.exists():
        report_results["packages/robin-ml.txt"] = capture_report(reports, "packages/robin-ml.txt", [str(python), "-c",
            "import importlib.metadata as m; print('\\n'.join(sorted(d.metadata.get('Name', '?')+'=='+d.version for d in m.distributions())))"])
    # A local inventory of other custom config locations; no contents are read.
    for folder in (HOME / ".config", HOME / ".config/quickshell", HOME / ".local/bin", HOME / ".local/share"):
        if folder.is_dir():
            with (reports / "custom-path-inventory.txt").open("a") as f:
                f.write(str(folder.relative_to(HOME)) + "\n")
                f.writelines("  " + p.name + "\n" for p in sorted(folder.iterdir()))
    required = [".config/hypr/hyprland.lua", ".config/quickshell/aer/shell.qml",
                ".local/share/robin-pocket/current/.config/quickshell/shell.qml",
                ".config/quickshell/robin-pulse/shell.qml", ".local/bin/robin-moji",
                ".config/kitty/kitty.conf", "Pictures/Wallpapers/robin.jpg"]
    missing = [r for r in required if not (home / r).is_file()]
    candidate = out / "candidate" / "v1"
    candidate.mkdir(parents=True)
    exclusions = []
    count = 0
    for src in sorted(home.rglob("*")):
        if src.is_symlink() or src.is_file():
            rel = src.relative_to(home).as_posix()
            reason = safe_candidate(src, rel)
            if reason:
                exclusions.append((rel, reason))
                continue
            dest = candidate / "home" / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dest)
            count += 1
    # Package names/versions are useful for reproduction. No runtime args,
    # usernames, machine settings or notes are copied into the candidate.
    for name in ("all.txt", "explicit.txt", "foreign.txt", "robin-ml.txt"):
        src = reports / "packages" / name
        if src.exists() and report_results.get("packages/" + name) == 0:
            dest = candidate / "packages" / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dest)
    summary = {
        "timestamp": datetime.now().astimezone().isoformat(),
        "copied_entries": len(copied), "candidate_source_files": count,
        "missing_expected_paths": missing, "issues": issues, "skipped": skipped,
        "candidate_exclusions": exclusions,
    }
    (payload / "capture-report.json").write_text(json.dumps(summary, indent=2) + "\n")
    manifest = {}
    for p in sorted(payload.rglob("*")):
        if p.is_symlink():
            manifest[p.relative_to(payload).as_posix()] = {"symlink": os.readlink(p)}
        elif p.is_file():
            manifest[p.relative_to(payload).as_posix()] = {"sha256": sha(p)}
    (payload / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    archive = out / "robin-v1-private.tar.gz"
    with tarfile.open(archive, "w:gz", dereference=False) as tar:
        tar.add(payload, arcname="payload")
    # Read the archive back to verify that it can be opened and every member enumerated.
    with tarfile.open(archive, "r:gz") as tar:
        members = tar.getmembers()
        if not members:
            raise RuntimeError("Empty archive")
    (out / "SHA256SUMS").write_text(sha(archive) + "  " + archive.name + "\n")
    (out / "capture-report.json").write_text(json.dumps(summary, indent=2) + "\n")
    (candidate / "README.md").write_text(
        "# Robin V1 live configuration candidate\n\n"
        "Captured from the installed desktop. Review all files before committing. "
        "A basic secret filter is not a guarantee. Personal state, hardware-specific system files, "
        "binary and image assets, backups and logs remain in the private recovery archive. "
        "This tree is not a standalone automated installer. See docs/ROBIN-V1.md.\n")
    if args.stage:
        shutil.copytree(candidate, repo / "v1")
        print("Review-only Git staging directory:", repo / "v1")
        print("No git add, commit, or push was performed.")
    print("Private archive:", archive)
    print("SHA256:", sha(archive))
    print("Review report:", out / "capture-report.json")
    print("Config candidate:", candidate)
    print(f"Captured entries: {len(copied)} | Candidate source files: {count} | Archive members: {len(members)}")
    print("Missing expected paths:", ", ".join(missing) or "none")
    print("Capture/report issues:", len(issues), "| Candidate exclusions:", len(exclusions))
    print("No running desktop settings were changed.")

if __name__ == "__main__":
    main()
