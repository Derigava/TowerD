"""Index source assets, including dynamically addressed atlases and cues."""
from pathlib import Path
import csv, hashlib, sys
root = Path(__file__).resolve().parents[1] / "yggdrasil"
source = "\n".join(p.read_text() for d in ["scripts","scenes","data"] for p in (root/d).rglob("*") if p.suffix in (".gd",".tscn",".json"))
writer = csv.writer(sys.stdout, lineterminator="\n")
writer.writerow(["asset","bytes","sha256","reference","decision"])
seen = {}
for p in sorted((root/"assets").rglob("*")):
    if not p.is_file() or p.suffix in (".import",".uid"): continue
    name = p.relative_to(root).as_posix()
    digest = hashlib.sha256(p.read_bytes()).hexdigest()
    ref = "literal" if name in source else "indirect or unknown"
    if digest in seen: ref += " duplicate of "+seen[digest]
    seen[digest] = name
    action = "rebuild" if p.stem in ("rocket_explode","ui_click","ui_error","tower_upgrade","enemy_death","hit_generic","turret_shoot","wave_clear","victory","defeat") else "retain"
    if name.startswith("assets/audio/epochs/"):
        action = "new"
    if p.stem in ("assemblies", "artifacts", "brood-ash"):
        action = "redraw"
    writer.writerow([name,p.stat().st_size,digest,ref,action])
