
import json, sys, shutil, subprocess, unicodedata
from pathlib import Path

HOME = Path.home()
MANIFEST = Path(__file__).with_name("workflows.json")

def norm(s):
    return "".join(
        c for c in unicodedata.normalize("NFKD", s.casefold())
        if c.isalnum() and c.isascii()
    )

def project(item):
    if item.get("path"):
        p = Path(item["path"]).expanduser()
        if not p.is_absolute():
            p = HOME / p
        if p.is_dir():
            return p.resolve()
        raise ValueError("Invalid project path: " + str(p))

    name = item.get("project")
    if not name:
        return HOME

    favored = {
        "projects", "dev", "code", "desktop", "documents",
        "repos", "git", "github", "downloads", "work", "workspace"
    }

    roots = [HOME] + [
        p for p in HOME.iterdir()
        if p.name.casefold() in favored and p.is_dir()
    ]

    found = set()

    for root in roots:
        try:
            for p in root.iterdir():
                if norm(p.name) == norm(name) and p.is_dir():
                    found.add(p.resolve())
        except OSError:
            continue

    if len(found) == 1:
        return found.pop()

    raise ValueError("Set the project path in workflows.json: " + name)

try:
    entries = {
        w["id"]: w
        for w in json.loads(MANIFEST.read_text())["workflows"]
        if w.get("enabled", True)
    }

    if sys.argv[1] == "list":
        print(json.dumps({"items": [
            {
                "id": key,
                "name": w["name"],
                "icon": w.get("icon", "applications-development"),
                "keywords": " ".join(w.get("keywords", []))
            }
            for key, w in entries.items()
        ]}))

    elif sys.argv[1] == "run":
        w = entries[sys.argv[2]]
        p = project(w)
        commands = []

        for step in w["steps"]:
            if step == "editor":
                editor = next(
                    (x for x in ("code", "codium", "zed")
                     if shutil.which(x)), "xdg-open"
                )
                cmd = [editor, str(p)]
            elif step == "terminal":
                cmd = ["kitty", "--directory", str(p)]
            elif step == "folder":
                cmd = ["xdg-open", str(p)]
            elif isinstance(step, list) and step:
                cmd = [a.replace("{project}", str(p))
                        .replace("{home}", str(HOME)) for a in step]
            else:
                raise ValueError("Invalid workflow step")

            if not shutil.which(cmd[0]):
                raise ValueError("Missing command: " + cmd[0])

            commands.append(cmd)

        for cmd in commands:
            subprocess.Popen(
                cmd, cwd=p, start_new_session=True,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL
            )

except Exception as e:
    if sys.argv[1] == "list":
        print(json.dumps({"items": [], "error": str(e)}))
    else:
        subprocess.run(["notify-send", "-a", "AER",
                        "Workflow error", str(e)])
        sys.exit(1)
