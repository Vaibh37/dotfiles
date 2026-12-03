
import os, sys, time, json, heapq
from pathlib import Path
from collections import deque

SKIP = {
    "node_modules", "__pycache__", "venv", "env",
    "site-packages", "target", "build", "dist",
    "vendor", "coverage", "lost+found"
}

IMAGE = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg"}
CODE = {
    ".py", ".js", ".ts", ".tsx", ".rs", ".c",
    ".cpp", ".java", ".go", ".qml", ".lua",
    ".sh", ".html", ".css", ".ipynb"
}

def search(home, query, seconds=1.5, cap=350000, limit=30):
    query = query.casefold().strip()
    terms = query.split()

    if not terms:
        return [], False

    root = os.path.abspath(home)
    root_dev = os.stat(root).st_dev
    queue = deque([root])
    deadline = time.monotonic() + seconds

    count = 0
    candidates = []
    limited = False

    while queue:
        directory = queue.popleft()

        if time.monotonic() > deadline:
            limited = True
            break

        try:
            with os.scandir(directory) as entries:
                for e in entries:
                    count += 1

                    if count >= cap or (
                        count % 128 == 0 and
                        time.monotonic() > deadline
                    ):
                        limited = True
                        break

                    if e.name.startswith(".") or e.is_symlink():
                        continue

                    try:
                        folder = e.is_dir(follow_symlinks=False)

                        if folder:
                            if e.name.casefold() in SKIP:
                                continue
                            if e.stat(follow_symlinks=False).st_dev != root_dev:
                                continue
                            queue.append(e.path)

                        elif not e.is_file(follow_symlinks=False):
                            continue

                    except OSError:
                        continue

                    name = e.name.casefold()
                    rel = os.path.relpath(e.path, root)
                    rel_fold = rel.casefold()

                    if not all(t in name or t in rel_fold for t in terms):
                        continue

                    score = (
                        0 if name == query else
                        1 if name.startswith(query) else
                        2 if query in name else
                        3 if all(t in name for t in terms) else 4,
                        len(name), len(rel), rel_fold, e.path
                    )

                    suffix = Path(e.name).suffix.lower()

                    icon = (
                        "folder" if folder else
                        "application-pdf" if suffix == ".pdf" else
                        "image-x-generic" if suffix in IMAGE else
                        "text-x-script" if suffix in CODE else
                        "text-x-generic"
                    )

                    candidates.append((score, {
                        "name": e.name,
                        "path": e.path,
                        "detail": "~/" + rel,
                        "icon": icon
                    }))

                    if len(candidates) >= limit * 4:
                        candidates = heapq.nsmallest(
                            limit, candidates, key=lambda x: x[0]
                        )

        except OSError:
            continue

        if limited:
            break

    results = heapq.nsmallest(
        limit, candidates, key=lambda x: x[0]
    )

    return [x[1] for x in results], limited

token, query = sys.argv[1:3]

try:
    items, limited = search(str(Path.home()), query)
    print(json.dumps({
        "token": token,
        "items": items,
        "limited": limited
    }))
except OSError:
    print(json.dumps({
        "token": token,
        "items": [],
        "error": True
    }))
