"""Verify all Godot source assets including computed paths in an Android package."""
from pathlib import Path
import re
import sys
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1] / "yggdrasil"
errors = []
count = 0
with ZipFile(sys.argv[1]) as package:
    names = set(package.namelist())
    for asset in sorted((root/"assets").rglob("*")):
        if not asset.is_file() or asset.suffix in {".import", ".uid"}:
            continue
        count += 1
        path = "assets/" + asset.relative_to(root).as_posix()
        if path in names and package.getinfo(path).file_size:
            continue
        remap = path + ".import"
        if remap not in names:
            errors.append(path)
            continue
        targets = re.findall(r'^path(?:\.\w+)?="res://([^"]+)"',package.read(remap).decode(),re.M)
        if not targets or not all("assets/"+t in names and package.getinfo("assets/"+t).file_size for t in targets):
            errors.append(remap)
    errors.extend(path for path in names if path.startswith("assets/tests/"))
if errors:
    raise SystemExit("Invalid package contents\n"+"\n".join(errors))
print(f"Verified {count} source assets and their Android import targets")
