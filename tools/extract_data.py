#!/usr/bin/env python3
"""extract_data.py - deterministic gameplay-data extractor for Onslaught 2 (AS2).

Reads the decompiled ActionScript 2 sources under ``reference/as2`` and writes
machine-readable JSON into ``reference/data``:

    turrets.json     - 18 turret classes (base + 17 subclasses)
    enemies.json     - 9 attacker symbols + difficulty / wave tables
    maps.json        - 12 maps + tutorial (base, waypoints, mine-point rule)
    challenges.json  - challenge presets + option catalogue + encoding
    mods.json        - mod defaults library (items/assets/defaults/combos)
    constants.json   - GameStatus / GameManager / PrefData / GameSettings
    sounds.json      - sound library + derived sound classes + play() usage
    strings.json     - UI labels, tooltips, messages, unlock texts

The script is stdlib-only and does not depend on the working directory (it
locates the repository root from its own path).  Run from the repo root:

    python3 tools/extract_data.py

Design notes
------------
* Values are parsed from the real AS2 literals with a small recursive-descent
  value parser (``ValueParser``) instead of being copied by hand.
* AS2 ``undefined`` is represented as JSON ``null`` (documented in GameSpec.md).
* Every record carries a ``source``/``line`` hint where it is cheap to do so.
* Anything algorithmic (mine-point spacing, HP growth formula, ...) is recorded
  as a rule/description in the output rather than expanded into huge tables.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT = Path(__file__).resolve().parent.parent
AS2 = ROOT / "reference" / "as2"
PKG = AS2 / "__Packages"
OUT = ROOT / "reference" / "data"


# ---------------------------------------------------------------------------
# small helpers
# ---------------------------------------------------------------------------

def read(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def rel(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def line_at(src: str, pos: int) -> int:
    return src.count("\n", 0, pos) + 1


def find_matching(src: str, open_pos: int, open_ch: str = "(", close_ch: str = ")") -> int:
    """Return index of the matching close bracket, honouring strings."""
    depth = 0
    i = open_pos
    n = len(src)
    in_str = False
    quote = ""
    while i < n:
        c = src[i]
        if in_str:
            if c == "\\":
                i += 2
                continue
            if c == quote:
                in_str = False
            i += 1
            continue
        if c in ("'", '"'):
            in_str = True
            quote = c
            i += 1
            continue
        if c == open_ch:
            depth += 1
        elif c == close_ch:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise ValueError("unbalanced %s%s" % (open_ch, close_ch))


def find_function_body(src: str, name: str) -> Tuple[Optional[str], int]:
    """Return (body_without_braces, offset_of_body) for ``function name(...)``."""
    m = re.search(r"\bfunction\s+" + re.escape(name) + r"\s*\(", src)
    if not m:
        return None, -1
    brace = src.find("{", m.end())
    if brace < 0:
        return None, -1
    end = find_matching(src, brace, "{", "}")
    return src[brace + 1:end], brace + 1


def find_class_body(src: str) -> Tuple[str, int]:
    m = re.search(r"\bclass\s+[\w.$]+\s+(?:extends\s+[\w.$]+\s+)?\{", src)
    if not m:
        return "", 0
    brace = src.find("{", m.start())
    return src[brace + 1:], brace + 1


def class_level_vars(src: str) -> Dict[str, Any]:
    """Parse ``var`` / ``static var`` declarations before the first method."""
    body, _ = find_class_body(src)
    head = body
    m = re.search(r"(?m)^   function\s+", body)
    if m:
        head = body[:m.start()]
    out: Dict[str, Any] = {}
    for lm in re.finditer(
        r"(?m)^   (?:static\s+)?var\s+([A-Za-z_$][\w$]*)\s*(?:=\s*(.+?))?;\s*$", head
    ):
        name, raw = lm.group(1), lm.group(2)
        if raw is None:
            continue
        val = parse_value(raw.strip())
        if val is not _UNPARSED:
            out[name] = val
    return out


# ---------------------------------------------------------------------------
# AS2 literal value parser
# ---------------------------------------------------------------------------

class _Unparsed:
    def __repr__(self) -> str:
        return "<unparsed>"


_UNPARSED = _Unparsed()


class ValueParser:
    def __init__(self, text: str):
        self.s = text
        self.i = 0
        self.n = len(text)

    def skip(self) -> None:
        while self.i < self.n and self.s[self.i].isspace():
            self.i += 1

    def parse(self) -> Any:
        self.skip()
        if self.i >= self.n:
            return _UNPARSED
        c = self.s[self.i]
        if c in ('"', "'"):
            return self.parse_string()
        if c == "[":
            return self.parse_bracket_list("]")
        if c == "{":
            return self.parse_object("}")
        if c == "-" or c == "." or c.isdigit():
            return self.parse_number()
        word = self.read_ident()
        if word == "true":
            return True
        if word == "false":
            return False
        if word in ("undefined", "null"):
            return None
        if word == "NaN":
            return "NaN"
        if word == "Infinity":
            return "Infinity"
        if word == "new":
            return self.parse_new()
        if word:
            return word  # bare constant such as MOD_NUMBER
        return _UNPARSED

    def read_ident(self) -> str:
        self.skip()
        m = re.match(r"[A-Za-z_$][\w$]*", self.s[self.i:])
        if not m:
            return ""
        self.i += m.end()
        return m.group(0)

    def parse_string(self) -> str:
        q = self.s[self.i]
        i = self.i + 1
        out: List[str] = []
        while i < self.n:
            c = self.s[i]
            if c == "\\":
                nxt = self.s[i + 1] if i + 1 < self.n else ""
                mapping = {"n": "\n", "r": "\r", "t": "\t", "\\": "\\",
                           "'": "'", '"': '"', "0": "\0"}
                out.append(mapping.get(nxt, nxt))
                i += 2
                continue
            if c == q:
                self.i = i + 1
                return "".join(out)
            out.append(c)
            i += 1
        self.i = i
        return "".join(out)

    def parse_number(self) -> Any:
        m = re.match(r"-?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?", self.s[self.i:])
        if not m:
            return _UNPARSED
        raw = m.group(0)
        self.i += m.end()
        try:
            if re.match(r"^-?\d+$", raw):
                return int(raw)
            return float(raw)
        except ValueError:
            return _UNPARSED

    def parse_bracket_list(self, close: str) -> Any:
        self.i += 1  # consume open
        out: List[Any] = []
        self.skip()
        if self.i < self.n and self.s[self.i] == close:
            self.i += 1
            return out
        while True:
            val = self.parse()
            if val is _UNPARSED:
                return _UNPARSED
            out.append(val)
            self.skip()
            if self.i >= self.n:
                return _UNPARSED
            if self.s[self.i] == ",":
                self.i += 1
                self.skip()
                if self.i < self.n and self.s[self.i] == close:  # trailing comma
                    self.i += 1
                    return out
                continue
            if self.s[self.i] == close:
                self.i += 1
                return out
            return _UNPARSED

    def parse_object(self, close: str) -> Any:
        self.i += 1
        out: Dict[str, Any] = {}
        self.skip()
        if self.i < self.n and self.s[self.i] == close:
            self.i += 1
            return out
        while True:
            self.skip()
            if self.i >= self.n:
                return _UNPARSED
            c = self.s[self.i]
            if c in ('"', "'"):
                key = self.parse_string()
            else:
                m = re.match(r"[A-Za-z_$][\w$]*", self.s[self.i:])
                if not m:
                    return _UNPARSED
                key = m.group(0)
                self.i += m.end()
            self.skip()
            if self.i >= self.n or self.s[self.i] != ":":
                return _UNPARSED
            self.i += 1
            val = self.parse()
            if val is _UNPARSED:
                return _UNPARSED
            out[key] = val
            self.skip()
            if self.i >= self.n:
                return _UNPARSED
            if self.s[self.i] == ",":
                self.i += 1
                continue
            if self.s[self.i] == close:
                self.i += 1
                return out
            return _UNPARSED

    def parse_new(self) -> Any:
        self.skip()
        cls = self.read_ident()
        self.skip()
        if self.i >= self.n or self.s[self.i] != "(":
            return _UNPARSED
        start = self.i
        end = find_matching(self.s, start, "(", ")")
        inner = self.s[start + 1:end]
        self.i = end + 1
        if cls == "Array":
            if inner.strip() == "":
                return []
            sub = ValueParser(inner)
            vals: List[Any] = []
            while True:
                sub.skip()
                if sub.i >= sub.n:
                    break
                val = sub.parse()
                if val is _UNPARSED:
                    return _UNPARSED
                vals.append(val)
                sub.skip()
                if sub.i < sub.n and sub.s[sub.i] == ",":
                    sub.i += 1
                    continue
                break
            return vals
        if cls == "Object":
            if inner.strip() == "":
                return {}
            sub = ValueParser(inner)
            val = sub.parse()
            return val if val is not _UNPARSED else _UNPARSED
        return _UNPARSED


def parse_value(text: str) -> Any:
    p = ValueParser(text.strip())
    val = p.parse()
    p.skip()
    if val is _UNPARSED or p.i != p.n:
        return _UNPARSED
    return val


def parse_expression(src: str, start: int) -> Tuple[Any, int]:
    """Parse a value beginning at ``start`` (used for multi-line literals)."""
    p = ValueParser(src[start:])
    val = p.parse()
    return val, start + p.i


# ---------------------------------------------------------------------------
# turrets
# ---------------------------------------------------------------------------

TURRET_ORDER = [
    "Turret", "Blue", "Green", "Red", "Yellow", "Sniper", "Railgun", "Fusion",
    "Combonly", "Targeter", "RangeUp", "DamageUp", "RateUp", "RangeUpExchange",
    "RateUpExchange", "DamageUpBig", "DamageUpBigExchange",
]


def parse_turret_class(path: Path) -> Dict[str, Any]:
    """Parse one turret class file into raw class-vars / constructor pieces."""
    src = read(path)
    cls_name = path.stem
    m = re.search(r"\bclass\s+[\w.$]+\s+extends\s+([\w.$]+)", src)
    parent = m.group(1).split(".")[-1] if m else None

    cvars = class_level_vars(src)
    body, _ = find_function_body(src, cls_name)
    ctor: Dict[str, Any] = {}
    indexed: Dict[str, Dict[str, Any]] = {}
    if body:
        for am in re.finditer(r"(?m)^\s*this\.([A-Za-z_$][\w$]*)\s*=\s*(.+?);\s*$", body):
            val = parse_value(am.group(2))
            if val is not _UNPARSED:
                ctor[am.group(1)] = val
        for am in re.finditer(r"(?m)^\s*this\.([A-Za-z_$][\w$]*)\[(\d+)\]\s*=\s*(.+?);\s*$", body):
            val = parse_value(am.group(3))
            if val is not _UNPARSED:
                indexed.setdefault(am.group(1), {})[am.group(2)] = val
    return {
        "path": path,
        "cls_name": cls_name,
        "parent": parent,
        "src": src,
        "cvars": cvars,
        "ctor": ctor,
        "indexed": indexed,
    }


def extract_turret(rec: Dict[str, Any], registry: Dict[str, Dict[str, Any]],
                   game_costs: Dict[str, Any]) -> Dict[str, Any]:
    path = rec["path"]
    src = rec["src"]
    cls_name = rec["cls_name"]
    suffix = cls_name[len("Turret"):] if cls_name != "Turret" else ""
    tid = suffix if suffix else "Generic"

    # Build inheritance chain root -> self (super() runs first).
    chain: List[str] = []
    cur = rec
    while cur is not None:
        chain.append(cur["cls_name"])
        p = cur.get("parent")
        cur = registry.get(p) if p else None
    chain.reverse()

    effective: Dict[str, Any] = {}
    indexed: Dict[str, Dict[str, Any]] = {}
    for name in chain:
        part = registry[name]
        effective.update(part["cvars"])
        effective.update(part["ctor"])
        for arr_name, items in part["indexed"].items():
            indexed.setdefault(arr_name, {}).update(items)

    arrays: Dict[str, List[Any]] = {}
    for name, items in indexed.items():
        length = max(int(k) for k in items) + 1
        arrays[name] = [items.get(str(i)) for i in range(length)]

    def pick(name: str, default: Any = None) -> Any:
        return effective.get(name, default)

    turret_type = pick("turret_type", tid)
    game_cost = game_costs.get(turret_type, None)
    class_cost = pick("turret_cost", None)

    scalar_params: Dict[str, Any] = {}
    for k in sorted(effective):
        v = effective[k]
        if isinstance(v, (bool, int, float, str)) or v is None:
            if k == "display_name":
                continue
            scalar_params[k] = v

    upgrades: Dict[str, Any] = {}
    for kind in ("damage", "range", "rate"):
        cost = arrays.get("upgrade_%s_cost" % kind)
        amount = arrays.get("upgrade_%s_amount" % kind)
        if cost is None and amount is None:
            continue
        upgrades[kind] = {"cost": cost or [], "amount": amount or []}
    extra_arrays = {
        k: v for k, v in arrays.items()
        if not re.match(r"^upgrade_(damage|range|rate)_(cost|amount)$", k)
    }

    freak_fields = ["freak_capable", "freak_available", "freak_length", "freak_space",
                    "freak_damage_mult", "freak_range_mult", "freak_rate_mult",
                    "freak_level_damage", "freak_level_range", "freak_level_rate"]
    freakout = {f: effective[f] for f in freak_fields if f in effective}

    flags = {}
    for f in ("link_capable", "link_wanted", "link_offered", "fusion_capable",
              "modify_possible", "combo_capable", "combo_never", "join_possible",
              "target_angle_available", "holding_pattern", "target_reacquire"):
        if f in effective:
            flags[f] = effective[f]

    source_lines = {}
    for key, pat in (
        ("class", r"\bclass\s+[\w.$]*" + re.escape(cls_name) + r"\b"),
        ("turret_cost", r"static\s+var\s+turret_cost\s*="),
        ("display_name", r"var\s+display_name\s*="),
        ("weapon_damage", r"this\.weapon_damage\s*="),
        ("upgrade_damage_amount", r"this\.upgrade_damage_amount\[0\]\s*="),
    ):
        m = re.search(pat, src)
        if m:
            source_lines[key] = line_at(src, m.start())

    return {
        "id": tid,
        "class": "turrets." + cls_name if cls_name != "Turret" else "turrets.Turret",
        "file": rel(path),
        "is_base_class": cls_name == "Turret",
        "display_name": pick("display_name", "Generic"),
        "turret_type": turret_type,
        "turret_subtype": pick("turret_subtype", "weapon"),
        "cost": game_cost if game_cost is not None else class_cost,
        "class_cost": class_cost,
        "game_cost": game_cost,
        "buildable": turret_type in game_costs,
        "base": {
            "weapon_damage": pick("weapon_damage", 0),
            "weapon_range": pick("weapon_range", 0),
            "weapon_rate": pick("weapon_rate", 0),
            "weapon_type": pick("weapon_type", None),
            "weapon_poison": pick("weapon_poison", 0),
            "weapon_rotate": pick("weapon_rotate", 270),
            "weapon_must_face": pick("weapon_must_face", True),
            "target_type": pick("target_type", "near"),
            "frame_space": pick("frame_space", 70),
            "sound_fire": pick("sound_fire", None),
        },
        "upgrades": upgrades,
        "upgrade_bullet_chain": arrays.get("upgrade_bullet", []),
        "weapon_chain": arrays.get("upgrade_bullet") or [pick("weapon_type", None)],
        "extra_arrays": extra_arrays,
        "freakout": freakout,
        "flags": flags,
        "parameters": scalar_params,
        "source": rel(path),
        "line": source_lines.get("class"),
        "source_lines": source_lines,
    }


def extract_turrets() -> Dict[str, Any]:
    gm = read(PKG / "GameManager.as")
    costs: Dict[str, Any] = {}
    for m in re.finditer(r"this\.turrets_cost\.([A-Za-z_$][\w$]*)\s*=\s*(.+?);", gm):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            costs[m.group(1)] = val

    registry: Dict[str, Dict[str, Any]] = {}
    for path in sorted((PKG / "turrets").glob("Turret*.as")):
        rec = parse_turret_class(path)
        registry[rec["cls_name"]] = rec

    turrets = [extract_turret(rec, registry, costs) for rec in registry.values()]

    order = {name: i for i, name in enumerate(TURRET_ORDER)}
    turrets.sort(key=lambda t: (order.get(t["id"], 999), t["id"]))

    base_vars = registry["Turret"]["cvars"]
    base_defaults = {
        k: v for k, v in base_vars.items()
        if isinstance(v, (bool, int, float, str)) or v is None
    }
    return {
        "count": len(turrets),
        "source": "reference/as2/__Packages/turrets/*.as",
        "base_class_defaults": base_defaults,
        "turrets": turrets,
    }


# ---------------------------------------------------------------------------
# enemies
# ---------------------------------------------------------------------------

def extract_enemies() -> Dict[str, Any]:
    am_path = PKG / "AttackerManager.as"
    am = read(am_path)
    am_body, am_off = find_function_body(am, "AttackerManager")
    assert am_body is not None
    am_vars = class_level_vars(am)

    hp_rates: Dict[str, Dict[int, Any]] = {}
    for diff in ("easy", "medium", "hard", "extreme"):
        name = "attacker_hp_rate_" + diff
        entries: Dict[int, Any] = {}
        for m in re.finditer(
            r"this\." + name + r"\[(\d+)\]\s*=\s*(.+?);", am_body
        ):
            val = parse_value(m.group(2))
            if val is not _UNPARSED:
                entries[int(m.group(1))] = val
        hp_rates[diff] = entries

    default_speeds = {}
    for diff in ("easy", "medium", "hard", "extreme"):
        name = "attacker_speed_" + diff
        m = re.search(r"if\(this\." + name + r" == undefined\)\s*\{\s*this\." + name +
                      r"\s*=\s*(.+?);", am_body)
        if m:
            val = parse_value(m.group(1))
            if val is not _UNPARSED:
                default_speeds[diff] = val
        if name in am_vars:
            default_speeds.setdefault(diff, am_vars[name])

    wm_path = PKG / "WaveManager.as"
    wm = read(wm_path)
    wm_body, _ = find_function_body(wm, "WaveManager")
    assert wm_body is not None
    attacker_point: List[Any] = []
    points: Dict[int, Any] = {}
    for m in re.finditer(r"this\.attacker_point\[(\d+)\]\s*=\s*(.+?);", wm_body):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            points[int(m.group(1))] = val
    if points:
        attacker_point = [points.get(i) for i in range(max(points) + 1)]

    engine_path = PKG / "AttackerEngine.as"
    eng_src = read(engine_path)
    eng_vars = class_level_vars(eng_src)

    symbol_files = sorted(AS2.glob("Attacker[0-8].as"))
    types = []
    for path in symbol_files:
        idx = int(re.search(r"Attacker(\d+)", path.stem).group(1))
        symbol = path.stem
        link = None
        m = re.search(r'Object\.registerClass\("([^"]+)"\s*,\s*([\w.$]+)\)', read(path))
        if m:
            link = m.group(1)
        types.append({
            "id": symbol,
            "index": idx,
            "symbol": symbol,
            "registered_as": link or symbol,
            "engine_class": "AttackerEngine",
            "repoint": attacker_point[idx] if idx < len(attacker_point) else None,
            "hp_energy_base": eng_vars.get("energy", 10),
            "speed_base": eng_vars.get("move_speed", 60),
            "cash_bounty_base": eng_vars.get("cash_bounty", 1),
            "visual_only": True,
        })

    difficulty = {}
    for diff in ("easy", "medium", "hard", "extreme"):
        rates = hp_rates.get(diff) or {}
        difficulty[diff] = {
            "speed": default_speeds.get(diff),
            "hp_rate_by_wave": {str(k): v for k, v in sorted(rates.items())},
            "hp_rate_waves": sorted(rates.keys()),
            "hp_rate_values": [rates[k] for k in sorted(rates.keys())],
        }

    wave_generation = {
        "attacker_energy": am_vars.get("attacker_energy", 10),
        "attacker_upgrade_rate": am_vars.get("attacker_upgrade_rate", 1.3),
        "attacker_spacing": am_vars.get("attacker_spacing", 700),
        "attacker_types": am_vars.get("attacker_types", 9),
        "attacker_size_change": am_vars.get("attacker_size_change", True),
        "wave_size": am_vars.get("wave_size", 10),
        "wave_spacing": am_vars.get("wave_spacing", 20000),
        "attacker_manager_frame_space": am_vars.get("frame_space", 200),
        "wave_manager_frame_space": class_level_vars(wm).get("frame_space", 200),
        "attacker_point": attacker_point,
        "energy_formula": (
            "wave_num increments; attacker_energy *= attacker_upgrade_rate each wave; "
            "attacker_upgrade_rate is replaced by attacker_hp_rate_<diff>[wave_num] "
            "when that wave key exists. Spawned energy = attacker_energy * scale_bump."
        ),
        "bounty_formula": (
            "attacker_value = wave_num; scale_bump = 10 / wave_size (1 when "
            "attacker_size_change is false); cash_bounty = round(attacker_value * scale_bump)."
        ),
        "type_formula": "type_index = (wave_num - 1) % attacker_types (0..8)",
        "wave_size_list_rule": (
            "if wave_size_list is set (challenges) the value at wave_size_list_cur is used "
            "and the cursor cycles modulo the list length."
        ),
        "attacker_speed_list_rule": (
            "if attacker_speed_list is set (challenges) the value at attacker_speed_list_cur "
            "is used and the cursor cycles modulo the list length."
        ),
        "difficulty_defaults": default_speeds,
    }

    return {
        "count": len(types),
        "source": "reference/as2/Attacker0..8.as, __Packages/AttackerEngine.as, "
                  "AttackerManager.as, WaveManager.as",
        "engine_defaults": {
            k: eng_vars[k] for k in sorted(eng_vars)
            if isinstance(eng_vars[k], (bool, int, float, str)) or eng_vars[k] is None
        },
        "types": types,
        "difficulty": difficulty,
        "wave_generation": wave_generation,
    }


# ---------------------------------------------------------------------------
# maps
# ---------------------------------------------------------------------------

def extract_maps() -> Dict[str, Any]:
    src = read(PKG / "RoadManager.as")
    body, off = find_function_body(src, "layoutBuild")
    assert body is not None
    road_body, _ = find_function_body(src, "roadBuild")
    assert road_body is not None
    bases: Dict[str, Dict[str, Any]] = {}
    names: Dict[str, str] = {}
    layouts: Dict[str, List[Dict[str, Any]]] = {}
    src_lines: Dict[str, int] = {}

    for m in re.finditer(r"this\.map_bases\.([A-Za-z_$][\w$]*)\s*=\s*(new Object\(.*?\));", body):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            bases[m.group(1)] = val
    for m in re.finditer(r'this\.map_names\.([A-Za-z_$][\w$]*)\s*=\s*"([^"]*)";', body):
        names[m.group(1)] = m.group(2)
    for m in re.finditer(r"this\.map_layouts\.([A-Za-z_$][\w$]*)\s*=\s*(new Array\(.*?\));", body):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            layouts[m.group(1)] = val
            src_lines[m.group(1)] = line_at(src, off + m.start())

    aliases = {}
    for m in re.finditer(r"this\.map_bases\.(\w+)\s*=\s*this\.map_bases\.(\w+);", body):
        aliases[m.group(1)] = m.group(2)
    for m in re.finditer(r"this\.map_layouts\.(\w+)\s*=\s*this\.map_layouts\.(\w+);", body):
        aliases.setdefault(m.group(1), m.group(2))

    ids = [k for k in layouts if k in bases]
    def natural(k: str) -> Tuple[int, Any]:
        m = re.match(r"map(\d+)$", k)
        return (0, int(m.group(1))) if m else (1, k)
    ids.sort(key=natural)

    maps = []
    for mid in ids:
        waypoints = [{"x": p.get("x"), "y": p.get("y")} for p in layouts[mid]]
        maps.append({
            "id": mid,
            "name": names.get(mid),
            "base": {"x": bases[mid].get("x"), "y": bases[mid].get("y")},
            "waypoints": waypoints,
            "waypoint_count": len(waypoints),
            "source": rel(PKG / "RoadManager.as"),
            "line": src_lines.get(mid),
        })

    vars_ = class_level_vars(src)

    mine = {
        "line_width": vars_.get("line_width", 28),
        "line_colour": vars_.get("line_colour", 11700315),
        "line_alpha": vars_.get("line_alpha", 100),
        "waypoint_total_default": vars_.get("waypoint_total", 12),
        "rule": (
            "mine_points are generated per road segment (WaypointN -> WaypointN+1): "
            "step = floor(segment_length / SPACING); for i in 1..step push "
            "{x: round(x0 + i/step*dx), y: round(y0 + i/step*dy), waypoint: N+1}. "
            "A segment is always sampled at both ends' interior only (i starts at 1)."
        ),
    }
    m = re.search(r"_loc21_\s*=\s*(\d+);", road_body)
    if m:
        mine["spacing"] = int(m.group(1))
    m = re.search(r"_loc31_\s*=\s*(\d+);", road_body)
    if m:
        mine["first_segment_waypoint"] = int(m.group(1))

    return {
        "count": len(maps),
        "map_count_without_tutorial": sum(1 for m in maps if m["id"] != "tutorial"),
        "source": "reference/as2/__Packages/RoadManager.as#layoutBuild",
        "aliases": aliases,
        "mine_points": mine,
        "maps": maps,
    }


# ---------------------------------------------------------------------------
# challenges
# ---------------------------------------------------------------------------

def extract_challenge_options(src: str) -> Dict[str, Any]:
    body, body_off = find_function_body(src, "onLoad")
    assert body is not None
    options: Dict[str, Any] = {}
    for key in ("difficulty", "objective", "cash", "timelimit", "turretlimit",
                "wavesize", "wavespeed"):
        m = re.search(r"_loc2_\." + key + r"\s*=\s*new Array\(", body)
        if not m:
            continue
        open_pos = body.find("(", m.start())
        close = find_matching(body, open_pos, "(", ")")
        val = parse_value("new Array" + body[open_pos:close + 1])
        if val is not _UNPARSED:
            options[key] = val
    # conditional runtime additions (<key>.push(new Object({...})))
    conditional: Dict[str, List[Any]] = {}
    for m in re.finditer(r"_loc2_\.(\w+)\.push\(\s*(new Object\(.*?\))\s*\)", body):
        key = m.group(1)
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            conditional.setdefault(key, []).append(val)
    if conditional:
        options["_conditional_additions"] = conditional
    return options


def extract_challenges() -> Dict[str, Any]:
    src = read(PKG / "GameSelectChallenge.as")
    body, off = find_function_body(src, "GameSelectChallenge")
    assert body is not None

    presets = []
    starts = [m for m in re.finditer(r"_loc3_\s*=\s*new Object\(\);", body)]
    for idx, m in enumerate(starts):
        seg_end = starts[idx + 1].start() if idx + 1 < len(starts) else len(body)
        seg = body[m.end():seg_end]
        if ".push(_loc3_)" not in seg:
            continue
        rec: Dict[str, Any] = {}
        for am in re.finditer(r"_loc3_\.(\w+)\s*=\s*(.+?);", seg):
            key = am.group(1)
            if key == "encoded":
                continue
            val = parse_value(am.group(2))
            if val is not _UNPARSED and key not in rec:
                rec[key] = val
        if not rec:
            continue
        rec["preset"] = True
        rec["debug_only"] = "debug_mode" in seg
        rec["order"] = len(presets)
        rec["source"] = rel(PKG / "GameSelectChallenge.as")
        rec["line"] = line_at(src, off + m.start())
        presets.append(rec)

    options = extract_challenge_options(src)
    default_form = {}
    for key, items in options.items():
        if key.startswith("_") or not isinstance(items, list) or not items:
            continue
        first = items[0]
        if isinstance(first, dict):
            default_form[key] = first.get("data")

    custom = {
        "name": "Custom challenge",
        "preset": False,
        "source": "GameSelectChallenge.challengeGet()",
        "default_form": default_form,
        "note": (
            "challengeGet builds the object from the seven selectors and then compares "
            "challengeEncode() with every preset; on a match the preset name is used and "
            "preset becomes true."
        ),
    }

    gm = read(PKG / "GameManager.as")
    enc_m = re.search(r'var _loc3_ = "challenge" \+ ";" \+ .*?;', gm)
    encoding = {
        "format": "challenge;<difficulty>;<objective>;<cash>;<timelimit>;<turretlimit>;<wavesize>;<wavespeed>",
        "code": enc_m.group(0) if enc_m else None,
        "undefined_note": "AS2 string concatenation turns undefined into the literal text 'undefined'.",
        "parse_wave_limit": "challengeParseWaveLimit: split(','); if first=='w' -> parseInt(second) else undefined.",
        "parse_kill_target": "challengeParseKillTarget: split(','); if first=='k' -> second (string, not int) else undefined.",
        "parse_wave_size": "challengeParseWaveSize: split(','); undefined -> [10]. Elements stay strings.",
        "parse_wave_speed": "challengeParseWaveSpeed: split(','); undefined -> [60]. Elements stay strings.",
        "custom_definition": {
            "source": "GameSelectChallenge.challengeGet()",
            "name": "Custom challenge",
            "preset": False,
            "fields": ["difficulty", "objective", "cash", "timelimit", "turretlimit",
                       "wavesize", "wavespeed"],
            "preset_match_rule": (
                "the encoded string is compared to every preset; on a match the preset name is "
                "used and preset=true (challenge_preset)."
            ),
        },
        "best_game": {
            "source": "GameManager.challengeSaveBest()",
            "score": "total_spent * total_kills",
            "kills": "total_kills",
            "spend": "total_spent",
            "date": "new Date()",
            "storage_key": "MD5('98230192' + challenge_mode + '912837123')",
            "better_rule": "kill-target challenges compare kills, otherwise compare score",
        },
    }

    return {
        "count": len(presets),
        "preset_count_excluding_debug": sum(1 for p in presets if not p.get("debug_only")),
        "source": "reference/as2/__Packages/GameSelectChallenge.as",
        "encoding": encoding,
        "options": options,
        "custom": custom,
        "presets": presets,
    }


# ---------------------------------------------------------------------------
# mods
# ---------------------------------------------------------------------------

def extract_item_library() -> Dict[str, Any]:
    src = read(PKG / "mods" / "ModDefaults.as")
    m = re.search(r"this\.item_library\s*=\s*(new Object\(.*?\));", src)
    if not m:
        return {}
    val = parse_value(m.group(1))
    return val if val is not _UNPARSED else {}


def extract_mod_defaults() -> Dict[str, Any]:
    src = read(PKG / "mods" / "ModDefaults.as")
    defaults: Dict[str, Dict[str, Any]] = {}
    for fname in ("initTurretsStandard", "initTurretsModifiers", "initTurretsSuper",
                  "initManagers"):
        body, _ = find_function_body(src, fname)
        if body is None:
            continue
        for m in re.finditer(r"this\.(\w+)\.(\w+)\s*=\s*(.+?);\s*$", body, re.M):
            item, field, raw = m.group(1), m.group(2), m.group(3)
            val = parse_value(raw)
            if val is _UNPARSED:
                continue
            defaults.setdefault(item, {})[field] = val
        if fname == "initManagers":
            settings: Dict[str, Any] = {}
            for m in re.finditer(r"(?m)^\s*_loc2_\.(\w+)\s*=\s*(.+?);\s*$", body):
                val = parse_value(m.group(2))
                if val is not _UNPARSED:
                    settings[m.group(1)] = val
            if settings:
                defaults["GameSettings"] = settings
    return defaults


def extract_asset_library() -> Dict[str, Any]:
    src = read(PKG / "mods" / "ModDefaults.as")
    body, _ = find_function_body(src, "initAssetLibrary")
    if body is None:
        return {}
    assets: Dict[str, Any] = {}
    cur2: Optional[Dict[str, Any]] = None
    cur3: Optional[Dict[str, Any]] = None

    def strip_loc(d: Optional[Dict[str, Any]]) -> Optional[Dict[str, Any]]:
        if d is None:
            return None
        return {k: v for k, v in d.items() if not k.startswith("_")}

    for line in body.splitlines():
        s = line.strip()
        if s.startswith("_loc2_ = new mods.ModLibraryItem") or s.startswith("var _loc2_ = new mods.ModLibraryItem"):
            cur2 = {}
            continue
        if s.startswith("_loc3_ = new mods.ModLibraryItem") or s.startswith("var _loc3_ = new mods.ModLibraryItem"):
            cur3 = {}
            continue
        am = re.match(r"(_loc2_|_loc3_)\.(\w+)\s*=\s*(.+?);", s)
        if am:
            target, field, raw = am.groups()
            if raw.strip().startswith("_loc3_"):
                if cur2 is not None and cur3 is not None:
                    cur2[field] = strip_loc(cur3)
                continue
            val = parse_value(raw)
            if val is _UNPARSED:
                continue
            if target == "_loc2_" and cur2 is not None:
                cur2[field] = val
            elif target == "_loc3_" and cur3 is not None:
                cur3[field] = val
            continue
        sm = re.match(r"this\.asset_library\.(\w+)\s*=\s*(_loc2_|_loc3_);", s)
        if sm and sm.group(2) == "_loc2_":
            if cur2 is not None:
                assets[sm.group(1)] = strip_loc(cur2)
            cur2 = None
    return assets


def extract_mod_assets() -> Dict[str, Any]:
    src = read(PKG / "mods" / "ModDefaults.as")
    body, _ = find_function_body(src, "initModAssets")
    if body is None:
        return {}
    env: Dict[str, Any] = {}
    assets: Dict[str, Any] = {}
    for line in body.splitlines():
        s = line.strip()
        m = re.match(r"var (_loc\d+_)\s*=\s*(new Object\(.*?\));", s)
        if m:
            val = parse_value(m.group(2))
            if val is not _UNPARSED:
                env[m.group(1)] = val
            continue
        m = re.match(r"this\.mod_assets\.(\w+)\s*=\s*(_loc\d+_);", s)
        if m:
            ref = env.get(m.group(2))
            if ref is not None:
                assets[m.group(1)] = ref
    return assets


def extract_combo_values() -> Dict[str, Any]:
    src = read(PKG / "Combos.as")
    body, _ = find_function_body(src, "init")
    if body is None:
        return {}
    combos: Dict[str, Any] = {}
    starts = list(re.finditer(r"_loc2_ = new ComboData\(\);", body))
    for idx, m in enumerate(starts):
        seg_end = starts[idx + 1].start() if idx + 1 < len(starts) else len(body)
        seg = body[m.end():seg_end]
        rec = {"recharge": 5000}
        for am in re.finditer(r"_loc2_\.(\w+)\s*=\s*(.+?);", seg):
            val = parse_value(am.group(2))
            if val is not _UNPARSED:
                rec[am.group(1)] = val
        nm = re.search(r"combo_data\.(\w+)\s*=\s*_loc2_;", seg)
        if nm:
            combos[nm.group(1)] = rec
    return combos


def extract_mods(combos: Dict[str, Any]) -> Dict[str, Any]:
    mm_src = read(PKG / "mods" / "ModManager.as")
    types = {}
    for m in re.finditer(r'static var (MOD_\w+)\s*=\s*"([^"]*)";', mm_src):
        types[m.group(1)] = m.group(2)

    def norm(t: Any) -> Any:
        if isinstance(t, str):
            return types.get(t, t)
        return t

    mod_assets = extract_mod_assets()
    for item, attrs in list(mod_assets.items()):
        if isinstance(attrs, dict):
            mod_assets[item] = {k: norm(v) for k, v in attrs.items()}

    # Combo_* assets are generated at runtime from Combos.data_raw()
    for name, data in combos.items():
        attrs = {}
        for k, v in data.items():
            if isinstance(v, bool):
                attrs[k] = types.get("MOD_BOOLEAN", "boolean")
            elif isinstance(v, (int, float)):
                attrs[k] = types.get("MOD_NUMBER", "number")
            elif isinstance(v, str):
                attrs[k] = types.get("MOD_STRING", "string")
        mod_assets["Combo_" + name] = attrs
    mod_assets["_note_combo_generated"] = (
        "Combo_* assets are generated from Combos.data_raw() field types; "
        "the pseudo-entry keys are informational."
    )

    return {
        "source": "reference/as2/__Packages/mods/ModDefaults.as, ModManager.as, Combos.as",
        "types": types,
        "item_library": extract_item_library(),
        "defaults": extract_mod_defaults(),
        "asset_library": extract_asset_library(),
        "mod_assets": mod_assets,
        "combo_defaults": combos,
    }


# ---------------------------------------------------------------------------
# constants
# ---------------------------------------------------------------------------

def extract_constants() -> Dict[str, Any]:
    gs_src = read(PKG / "GameStatus.as")
    game_status = class_level_vars(gs_src)

    gm_src = read(PKG / "GameManager.as")
    gm_vars = class_level_vars(gm_src)
    gm_body, _ = find_function_body(gm_src, "GameManager")
    assert gm_body is not None

    turret_cost = {}
    for m in re.finditer(r"this\.turrets_cost\.(\w+)\s*=\s*(.+?);", gm_body):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            turret_cost[m.group(1)] = val

    turret_unlock = {}
    for m in re.finditer(r"this\.turrets_unlock\.(\w+)\s*=\s*this\.turrets_unlock\[(\d+)\];", gm_body):
        pass
    for m in re.finditer(r"this\.turrets_unlock\[(\d+)\]\s*=\s*(new Array\(.*?\));", gm_body):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            turret_unlock[m.group(1)] = val

    turret_available = {}
    for m in re.finditer(r"this\.turrets_available\.(\w+)\s*=\s*(.+?);", gm_body):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            turret_available[m.group(1)] = val

    starting_cash = {}
    for m in re.finditer(r"this\.starting_cash_levels\.(\w+)\s*=\s*(.+?);", gm_body):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            starting_cash[m.group(1)] = val

    prefs_src = gm_src
    prefs_body, _ = find_function_body(prefs_src, "settingsSetDefault")
    pref_defaults = {}
    if prefs_body:
        for m in re.finditer(r'_loc2_\.data\.(\w+)\s*=\s*(.+?);', prefs_body):
            val = parse_value(m.group(2))
            if val is not _UNPARSED:
                pref_defaults.setdefault(m.group(1), val)

    tm_vars = class_level_vars(read(PKG / "TurretManager.as"))
    tm_src = read(PKG / "TurretManager.as")
    # rename map: TurretBlue -> ["BangBang", ...]
    type_names = {}
    for m in re.finditer(r'this\.type_names\.(\w+)\s*=\s*(new Array\(.*?\));', tm_src):
        val = parse_value(m.group(2))
        if val is not _UNPARSED:
            type_names[m.group(1)] = val

    # keybindings
    kb_src = read(PKG / "KeyboardManager.as")
    kb_body, _ = find_function_body(kb_src, "onKeyDown")
    keybindings = []
    key_names = {
        32: "SPACE", 13: "ENTER", 27: "ESCAPE", 37: "LEFT", 38: "UP",
        39: "RIGHT", 40: "DOWN", 45: "-",
    }
    for i in range(48, 58):
        key_names[i] = chr(i)
    for i in range(65, 91):
        key_names[i] = chr(i)
    symbolic_keys = {"SPACE": 32, "ENTER": 13, "ESCAPE": 27, "LEFT": 37,
                     "RIGHT": 39, "UP": 38, "DOWN": 40}
    if kb_body:
        conds = list(re.finditer(r"_loc2_ == (\d+|Key\.\w+)", kb_body))
        for idx, cm in enumerate(conds):
            token = cm.group(1)
            if token.startswith("Key."):
                code = symbolic_keys.get(token[4:])
                if code is None:
                    continue
            else:
                code = int(token)
            seg_end = conds[idx + 1].start() if idx + 1 < len(conds) else len(kb_body)
            block = kb_body[cm.end():seg_end]
            actions = []
            for am in re.finditer(
                r'turretBuildIfAvailable\("(\w+)"\)|'
                r'TurretManager\.(\w+)\(\)|'
                r'Game\.(\w+)\(\)|'
                r'BuildPanel\.WeaponRack\.(\w+)\(\)|'
                r'_root\.(\w+)\(\)|'
                r'_root\.Game\.TurretManager\.(\w+)\(\)|'
                r'_root\.WeaponRack\.(\w+)\(\)', block):
                act = next(g for g in am.groups() if g)
                actions.append(act)
            if not actions:
                continue
            has_shift = "Key.SHIFT" in block
            for j, act in enumerate(actions):
                keybindings.append({
                    "code": code,
                    "key": key_names.get(code, "code_%d" % code),
                    "shift": bool(has_shift and j == 0),
                    "action": act,
                })

    modes = {
        "extreme_unlock": {
            "condition": "normal game, total_kills == 2000",
            "message": "Well done, you have managed to defeat 200 waves in a normal game.  "
                       "You have unlocked the extreme mode.",
        },
        "sandbox_unlock": {
            "condition": "normal game, game_diff == medium, total_kills == 4000",
            "message": "Excellent work!  400 waves in medium mode has unlocked the sandbox.  Congrats!",
        },
        "sandbox2_unlock": {
            "condition": "normal game, game_diff == hard, total_kills == 4000",
            "message": "Excellent work!  400 waves in hard mode has unlocked the super sandbox.  w00t!",
        },
        "modding_unlock": {
            "condition": "modeIsComplete(easy) and modeIsComplete(medium) and modeIsComplete(hard)",
            "message": "Excellent work!  4000 kills in all three modes unlocks the modding interface! Scha-weet!",
        },
        "challenge_unlock": {
            "condition": "tutorial completed",
            "message": "Well done, you have completed the tutorial mode.  You have unlocked the challenge mode.",
        },
        "storage": {
            "ModesAvailable": "SharedObject 'onslaught'.data.ModesAvailable[mode] == MD5('98230192'+mode+'912837123')",
            "ModesComplete": "SharedObject 'onslaught'.data.ModesComplete[mode] == MD5('98230192'+mode+'912837123')",
            "salt_prefix": "98230192",
            "salt_suffix": "912837123",
        },
    }

    return {
        "source": "reference/as2/__Packages/GameStatus.as, GameManager.as, "
                  "PrefData.as, GameSettings.as, TurretManager.as, "
                  "KeyboardManager.as, OnslaughtVersion.as",
        "version": "2221-nyehi",
        "game_status_defaults": game_status,
        "game_manager": {
            "player_lives": gm_vars.get("player_lives", 10),
            "total_shots": gm_vars.get("total_shots", 0),
            "total_combos": gm_vars.get("total_combos", 0),
            "total_kills": gm_vars.get("total_kills", 0),
            "total_spent": gm_vars.get("total_spent", 0),
            "game_paused": gm_vars.get("game_paused", False),
            "game_over": gm_vars.get("game_over", False),
            "game_demo": gm_vars.get("game_demo", False),
            "game_sandbox": gm_vars.get("game_sandbox", False),
            "attacker_upgrade_rate": gm_vars.get("attacker_upgrade_rate", 1.3),
            "attacker_energy": gm_vars.get("attacker_energy", 10),
            "attacker_speed": gm_vars.get("attacker_speed", 60),
            "attacker_spacing": gm_vars.get("attacker_spacing", 700),
            "attacker_types": gm_vars.get("attacker_types", 9),
            "wave_size": gm_vars.get("wave_size", 10),
            "wave_spacing": gm_vars.get("wave_spacing", 20000),
            "starting_cash_levels": starting_cash,
            "turret_costs": turret_cost,
            "turrets_unlock_by_kills": turret_unlock,
            "turrets_available_default": turret_available,
            "turret_resale": tm_vars.get("turret_resale", 0.7),
            "turret_manager_frame_space": tm_vars.get("frame_space", 66),
            "turret_base_frame_space": class_level_vars(read(PKG / "turrets" / "Turret.as")).get("frame_space", 70),
            "attacker_frame_space": class_level_vars(read(PKG / "AttackerManager.as")).get("frame_space", 200),
            "wave_manager_frame_space": class_level_vars(read(PKG / "WaveManager.as")).get("frame_space", 200),
            "game_clock_frame_space": class_level_vars(read(PKG / "GameClock.as")).get("frame_space", 32),
            "turret_type_names": type_names,
            "turret_name_pools_note": (
                "TurretManager.turretNew picks a random display name from type_names "
                "for Blue/Green/Red/Yellow/Targeter/Sniper/Railgun/Fusion."
            ),
        },
        "prefs_defaults": pref_defaults,
        "prefs_keys": sorted(pref_defaults.keys()),
        "sounds_defaults": {
            "sound_load": game_status.get("sound_load"),
            "sound_on": game_status.get("sound_on"),
            "sound_volume": game_status.get("sound_volume"),
            "sound_pan_max": game_status.get("sound_pan_max"),
            "sound_announce_wave": game_status.get("sound_announce_wave"),
            "rocket_smoke": game_status.get("rocket_smoke"),
            "rocket_smoke_max": game_status.get("rocket_smoke_max"),
            "sniper_brass_max": game_status.get("sniper_brass_max"),
            "freak_now_cost_sec": game_status.get("freak_now_cost_sec"),
        },
        "modes": modes,
        "keybindings": keybindings,
    }


# ---------------------------------------------------------------------------
# sounds
# ---------------------------------------------------------------------------

def extract_sounds() -> Dict[str, Any]:
    src = read(PKG / "SoundPlayer.as")
    body, _ = find_function_body(src, "soundInit")
    assert body is not None
    library: Dict[str, str] = {}
    for m in re.finditer(r'_loc2_\.(\w+)\s*=\s*"([^"]*)";', body):
        library[m.group(1)] = m.group(2)

    classes: Dict[str, List[str]] = {}
    for key in library:
        m = re.match(r"^(.*?)(\d{2})$", key)
        base = m.group(1) if m and m.group(1) else key
        classes.setdefault(base, []).append(key)
    for base in classes:
        classes[base].sort()

    play_calls: Dict[str, List[str]] = {}
    for path in AS2.rglob("*.as"):
        text = read(path)
        for m in re.finditer(r'SoundPlayer\.play\("([^"]+)"', text):
            play_calls.setdefault(m.group(1), [])
            r = rel(path)
            if r not in play_calls[m.group(1)]:
                play_calls[m.group(1)].append(r)
    for k in play_calls:
        play_calls[k].sort()

    # Classes referenced indirectly (turret `sound_fire`, projectile `sound_blast`)
    class_refs: Dict[str, List[str]] = {}
    for path in AS2.rglob("*.as"):
        text = read(path)
        for m in re.finditer(r'(?:sound_fire|sound_blast)\s*=\s*"([^"]+)"', text):
            cls = m.group(1)
            class_refs.setdefault(cls, [])
            r = rel(path)
            if r not in class_refs[cls]:
                class_refs[cls].append(r)
    for k in class_refs:
        class_refs[k].sort()

    vars_ = class_level_vars(src)
    return {
        "source": "reference/as2/__Packages/SoundPlayer.as#soundInit",
        "library": {k: library[k] for k in sorted(library)},
        "count": len(library),
        "classes": {k: classes[k] for k in sorted(classes)},
        "play_calls": {k: play_calls[k] for k in sorted(play_calls)},
        "indirect_class_refs": {k: class_refs[k] for k in sorted(class_refs)},
        "dynamic_play_note": (
            "Turret.fire calls SoundPlayer.play(this.sound_fire, this); therefore Cannon, "
            "Laser, Rocket and Tazer are referenced via turret fields, not string literals."
        ),
        "playback": {
            "chan_max": vars_.get("chan_max", 16),
            "class_lookup": (
                "classCount(sound_class) = sound_library[sound_class] (if present) plus "
                "sound_library[sound_class + NN] for NN=01..99."
            ),
            "pan": (
                "pan = (sound_pan_max * (max(1, src._x) / game_screen_x) - sound_pan_max/2) * 100"
            ),
            "volume": "GameStatus.sound_volume",
        },
    }


# ---------------------------------------------------------------------------
# strings
# ---------------------------------------------------------------------------

def parse_string_concat(expr: str) -> Tuple[str, bool]:
    """Resolve a + concatenation of string literals; non-literals become <var>."""
    p = ValueParser(expr)
    parts: List[str] = []
    dynamic = False
    while True:
        p.skip()
        if p.i >= p.n:
            break
        c = p.s[p.i]
        if c in ('"', "'"):
            parts.append(p.parse_string())
            p.skip()
            if p.i < p.n and p.s[p.i] == "+":
                p.i += 1
                continue
            break
        # skip one operand token
        start = p.i
        while p.i < p.n and p.s[p.i] not in "+":
            p.i += 1
        tok = p.s[start:p.i].strip()
        if tok:
            parts.append("<%s>" % tok)
            dynamic = True
        if p.i < p.n and p.s[p.i] == "+":
            p.i += 1
            continue
        break
    return "".join(parts), dynamic


def read_statement(src: str, start: int) -> Tuple[str, int]:
    """Read an expression until the top-level ';' (strings respected)."""
    depth = 0
    i = start
    n = len(src)
    in_str = False
    quote = ""
    while i < n:
        c = src[i]
        if in_str:
            if c == "\\":
                i += 2
                continue
            if c == quote:
                in_str = False
            i += 1
            continue
        if c in ('"', "'"):
            in_str = True
            quote = c
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif c == ";" and depth == 0:
            return src[start:i], i
        i += 1
    return src[start:], n


def unescape_quoted(raw: str) -> str:
    """Unescape the contents of an AS2 double-quoted string literal."""
    return ValueParser('"' + raw + '"').parse_string()


def extract_strings() -> Dict[str, Any]:
    out: Dict[str, Any] = {
        "source": "reference/as2/__Packages/**/*.as + symbol scripts",
    }

    # --- target modes (OnslaughtObject symbol init script) -----------------
    target_src = read(AS2 / "DoInitAction_7.as")
    modes = []
    for m in re.finditer(r'_loc3_\.mode = "([^"]*)";\s*\n\s*_loc3_\.title = "([^"]*)";', target_src):
        modes.append({"mode": m.group(1), "title": m.group(2)})
    out["target_modes"] = modes

    # --- weapon reviews / tooltips ----------------------------------------
    wr = read(PKG / "WeaponReviews.as")
    reviews: Dict[str, Any] = {}
    cur: Optional[Dict[str, Any]] = None
    for line in wr.splitlines():
        s = line.strip()
        if re.match(r"(?:var\s+)?_loc2_ = new Object\(\);", s):
            cur = {}
            continue
        am = re.match(r'_loc2_\.(\w+)\s*=\s*(.+?);', s)
        if am and cur is not None:
            val = parse_value(am.group(2))
            if val is _UNPARSED:
                # string concatenation tooltips
                if am.group(1) == "tooltip_text":
                    val, _ = parse_string_concat(am.group(2))
            if val is not _UNPARSED:
                cur[am.group(1)] = val
            continue
        sm = re.match(r"weapon_ratings\.(\w+)\s*=\s*_loc2_;", s)
        if sm and cur is not None:
            reviews[sm.group(1)] = cur
            cur = None
    out["turret_reviews"] = {k: reviews[k] for k in sorted(reviews)}

    # --- UI labels ---------------------------------------------------------
    def labels_from(path: Path, pattern: str) -> Dict[str, str]:
        text = read(path)
        res = {}
        for m in re.finditer(pattern, text):
            # keep the first (initial) assignment: later ones may be state updates
            res.setdefault(m.group(1), unescape_quoted(m.group(2)))
        return res

    def tooltips_from(path: Path, pattern: str) -> List[Dict[str, Any]]:
        text = read(path)
        res = []
        for m in re.finditer(pattern, text):
            res.append({
                "button": m.group(1),
                "text": unescape_quoted(m.group(2)),
                "source": rel(path),
                "line": line_at(text, m.start()),
            })
        return res

    ui: Dict[str, Any] = {}
    ui["turret_info_tabs"] = labels_from(PKG / "turretinfo" / "TurretInfo.as",
                                         r'this\.Button(\w+)\.text = "([^"]*)";')
    ui["turret_info_game_buttons"] = labels_from(PKG / "turretinfo" / "TurretInfoGame.as",
                                                r'this\.(Button\w+)\.label = "([^"]*)";')
    ui["turret_info_general"] = labels_from(PKG / "turretinfo" / "TurretInfoGeneral.as",
                                           r'this\.(Button\w+)\.label = "([^"]*)";')
    ui["freakout"] = labels_from(PKG / "turretinfo" / "TurretInfoBlue.as",
                                 r'this\.(Freak\w+)\.label = "([^"]*)";')
    ui["mode_buttons"] = labels_from(PKG / "GameSelectMode.as",
                                     r'this\.(Button\w+)\.the_label = "([^"]*)";')
    ui["mode_unlock_tooltips"] = tooltips_from(
        PKG / "GameSelectMode.as",
        r'ToolTip\.install\(this\.(Button\w+),"((?:[^"\\]|\\.)*)",250\);')
    ui["challenge_end"] = labels_from(
        PKG / "turretinfo" / "TurretInfoChallengeOver.as",
        r'this\.(TheTitle|TheText)\.text = "((?:[^"\\]|\\.)*)";')
    out["ui_labels"] = ui

    # --- messages ----------------------------------------------------------
    messages = []
    seen = set()
    msg_files = [
        PKG / "GameManager.as", PKG / "GameManagerTutorial.as",
        PKG / "GameManagerMapping.as", PKG / "GameSelectMapping.as",
        PKG / "mapping" / "MappingShare.as",
    ]
    for path in msg_files:
        if not path.exists():
            continue
        text = read(path)
        for m in re.finditer(r'messageNew\(', text):
            open_pos = m.end() - 1
            try:
                close = find_matching(text, open_pos, "(", ")")
            except ValueError:
                continue
            expr = text[open_pos + 1:close]
            # only the first argument (drop the no_alert flag)
            depth = 0
            cut = len(expr)
            in_str = False
            quote = ""
            i = 0
            while i < len(expr):
                c = expr[i]
                if in_str:
                    if c == "\\":
                        i += 2
                        continue
                    if c == quote:
                        in_str = False
                elif c in ('"', "'"):
                    in_str = True
                    quote = c
                elif c == "," and depth == 0:
                    cut = i
                    break
                elif c in "([{":
                    depth += 1
                elif c in ")]}":
                    depth -= 1
                i += 1
            msg, dynamic = parse_string_concat(expr[:cut])
            if not msg or msg in seen:
                continue
            if re.match(r"^<[^>]+>$", msg):
                continue  # wrapper call such as messageNew(the_msg)
            seen.add(msg)
            messages.append({
                "text": msg,
                "dynamic": dynamic,
                "source": rel(path),
                "line": line_at(text, m.start()),
            })

    # Messages assembled into a local first and then passed to messageNew(_loc2_),
    # e.g. mode-unlock and challenge-win texts.
    gm_text = read(PKG / "GameManager.as")
    for fname in ("modeUpdate", "gameWin", "setupFinal"):
        fbody, foff = find_function_body(gm_text, fname)
        if fbody is None:
            continue
        for m in re.finditer(r"_loc2_\s*=\s*(?=\")", fbody):
            expr, _ = read_statement(fbody, m.end())
            msg, dynamic = parse_string_concat(expr)
            if not msg or msg in seen or len(msg) < 12:
                continue
            seen.add(msg)
            messages.append({
                "text": msg,
                "dynamic": dynamic,
                "source": rel(PKG / "GameManager.as"),
                "line": line_at(gm_text, foff + m.start()),
                "assembled": True,
            })
        # fragments appended with += (e.g. challenge victory sentences)
        for m in re.finditer(r"_loc2_\s*\+=\s*(?=\")", fbody):
            expr, _ = read_statement(fbody, m.end())
            msg, dynamic = parse_string_concat(expr)
            if not msg or msg in seen:
                continue
            seen.add(msg)
            messages.append({
                "text": msg,
                "dynamic": dynamic,
                "source": rel(PKG / "GameManager.as"),
                "line": line_at(gm_text, foff + m.start()),
                "fragment": True,
            })
    out["messages"] = messages

    # --- turret descriptions from item library + reviews -------------------
    out["turret_descriptions"] = {
        k: {"tooltip": v.get("tooltip_text"), "display_name": v.get("display_name"),
            "ratings": {r: v.get(r) for r in ("rating_damage", "rating_range", "rating_rate")
                        if r in v}}
        for k, v in sorted(reviews.items())
    }
    return out


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

def write_json(name: str, payload: Any) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / name
    with path.open("w", encoding="utf-8") as fh:
        json.dump(payload, fh, indent=2, sort_keys=True, ensure_ascii=False)
        fh.write("\n")
    print("wrote %-22s %8d bytes" % (rel(path), path.stat().st_size))


def main() -> None:
    turrets = extract_turrets()
    enemies = extract_enemies()
    maps = extract_maps()
    challenges = extract_challenges()
    combos = extract_combo_values()
    mods = extract_mods(combos)
    constants = extract_constants()
    sounds = extract_sounds()
    strings = extract_strings()

    write_json("turrets.json", turrets)
    write_json("enemies.json", enemies)
    write_json("maps.json", maps)
    write_json("challenges.json", challenges)
    write_json("mods.json", mods)
    write_json("constants.json", constants)
    write_json("sounds.json", sounds)
    write_json("strings.json", strings)

    print()
    print("counts:")
    print("  turrets            : %d" % turrets["count"])
    print("  enemy types        : %d" % enemies["count"])
    print("  maps (+tutorial)   : %d (+1)" % maps["map_count_without_tutorial"])
    print("  challenge presets  : %d (incl. %d debug-only)" % (
        challenges["count"], challenges["count"] - challenges["preset_count_excluding_debug"]))
    print("  sound library      : %d" % sounds["count"])
    print("  mod asset keys     : %d" % len(mods["asset_library"]))
    print("  messages           : %d" % len(strings["messages"]))


if __name__ == "__main__":
    main()
