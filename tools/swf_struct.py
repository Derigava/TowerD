#!/usr/bin/env python3
"""SWF structure parser for Onslaught 2 (stdlib only).

Decompresses CWS/FWS (and best-effort ZWS) SWF files, walks all tags,
and writes a structural dump of every DefineSprite to
``reference/assets/symbols.json``.

The dump is intended to help rebuild composite display objects (for
example a turret base + WeaponLegs + barrel) in Godot, because FFDec's
raster export crops each frame to its content bounds and loses placement
offsets.

Output schema (abridged)::

    {
      "swf": {"file": ..., "signature": "CWS", "version": 8,
              "size": ..., "width": 720, "height": 535,
              "fps": 31.0, "frame_count": 51},
      "class_linkage": {"TurretBlue": "turrets.TurretBlue", ...},
      "export_assets": {"828": "TurretBlue", ...},
      "symbol_classes": {"828": "TurretBlue", ...},
      "sprites": {
        "828": {
          "id": 828, "name": "TurretBlue",
          "frame_count": 2,
          "export_names": ["TurretBlue"],
          "symbol_classes": ["TurretBlue", "turrets.TurretBlue"],
          "class_linkage": "turrets.TurretBlue",
          "frames": [
            [{"depth": 1, "char_id": 829, "name": "base",
              "matrix": {"scale_x": 1.0, "scale_y": 1.0,
                         "rotate_skew0": 0.0, "rotate_skew1": 0.0,
                         "translate_x": 0.0, "translate_y": 0.0,
                         "a": 1.0, "b": 0.0, "c": 0.0,
                         "d": 1.0, "tx": 0.0, "ty": 0.0,
                         "rotation_deg": 0.0}}, ...],
            ...
          ]
        }, ...
      }
    }

Run::

    python3 tools/swf_struct.py [SWF] [-o reference/assets/symbols.json]
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import struct
import sys
import zlib

# --------------------------------------------------------------------------
# SWF tag codes we care about
# --------------------------------------------------------------------------
TAG_END = 0
TAG_SHOW_FRAME = 1
TAG_PLACE_OBJECT = 4
TAG_REMOVE_OBJECT = 5
TAG_DEFINE_BUTTON = 7
TAG_DEFINE_SHAPE = 2
TAG_DEFINE_SPRITE = 39
TAG_REMOVE_OBJECT2 = 28
TAG_PLACE_OBJECT2 = 26
TAG_DEFINE_TEXT = 11
TAG_DEFINE_TEXT2 = 33
TAG_DEFINE_EDIT_TEXT = 37
TAG_FRAME_LABEL = 43
TAG_EXPORT_ASSETS = 56
TAG_IMPORT_ASSETS = 57
TAG_DEFINE_FONT = 10
TAG_DEFINE_SOUND = 14
TAG_DEFINE_FONT2 = 48
TAG_DEFINE_BITS = 6
TAG_DEFINE_BITS_LOSSLESS = 20
TAG_DEFINE_BITS_JPEG2 = 21
TAG_DEFINE_BITS_JPEG3 = 35
TAG_DEFINE_BITS_LOSSLESS2 = 36
TAG_DEFINE_BINARY_DATA = 87
TAG_DEFINE_BUTTON2 = 34
TAG_SYMBOL_CLASS = 76
TAG_PLACE_OBJECT3 = 70
TAG_DEFINE_SCALING_GRID = 78
TAG_DEFINE_SHAPE4 = 83
TAG_DEFINE_MORPH_SHAPE = 46
TAG_DEFINE_MORPH_SHAPE2 = 84
TAG_DEFINE_VIDEO_STREAM = 60
TAG_DEFINE_FONT4 = 91

TAG_NAMES = {
    0: "End",
    1: "ShowFrame",
    2: "DefineShape",
    4: "PlaceObject",
    5: "RemoveObject",
    6: "DefineBits",
    7: "DefineButton",
    8: "JPEGTables",
    9: "SetBackgroundColor",
    10: "DefineFont",
    11: "DefineText",
    12: "DoAction",
    13: "DefineFontInfo",
    14: "DefineSound",
    15: "StartSound",
    17: "DefineButtonSound",
    18: "SoundStreamHead",
    19: "SoundStreamBlock",
    20: "DefineBitsLossless",
    21: "DefineBitsJPEG2",
    22: "DefineShape2",
    23: "DefineButtonCxform",
    24: "Protect",
    26: "PlaceObject2",
    28: "RemoveObject2",
    32: "DefineShape3",
    33: "DefineText2",
    34: "DefineButton2",
    35: "DefineBitsJPEG3",
    36: "DefineBitsLossless2",
    37: "DefineEditText",
    39: "DefineSprite",
    43: "FrameLabel",
    45: "SoundStreamHead2",
    46: "DefineMorphShape",
    48: "DefineFont2",
    56: "ExportAssets",
    57: "ImportAssets",
    58: "EnableDebugger",
    59: "DoInitAction",
    60: "DefineVideoStream",
    61: "VideoFrame",
    62: "DefineFontInfo2",
    64: "EnableDebugger2",
    65: "ScriptLimits",
    66: "SetTabIndex",
    69: "FileAttributes",
    70: "PlaceObject3",
    71: "ImportAssets2",
    73: "DefineFontAlignZones",
    74: "CSMTextSettings",
    75: "DefineFont3",
    76: "SymbolClass",
    77: "Metadata",
    78: "DefineScalingGrid",
    82: "DoABC",
    83: "DefineShape4",
    84: "DefineMorphShape2",
    86: "DefineSceneAndFrameLabelData",
    87: "DefineBinaryData",
    90: "DefineBitsJPEG4",
    91: "DefineFont4",
}


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------
class SwfError(Exception):
    pass


class BitReader:
    """MSB-first bit reader over a byte buffer."""

    __slots__ = ("data", "bitpos", "end")

    def __init__(self, data: bytes, offset: int = 0):
        self.data = data
        self.bitpos = offset * 8
        self.end = len(data) * 8

    def read_bits(self, n: int) -> int:
        if n == 0:
            return 0
        if self.bitpos + n > self.end:
            n = max(0, self.end - self.bitpos)
        val = 0
        for _ in range(n):
            byte = self.data[self.bitpos >> 3]
            bit = (byte >> (7 - (self.bitpos & 7))) & 1
            val = (val << 1) | bit
            self.bitpos += 1
        return val

    def read_sbits(self, n: int) -> int:
        v = self.read_bits(n)
        if n and (v & (1 << (n - 1))):
            v -= 1 << n
        return v

    def read_u8(self) -> int:
        return self.read_bits(8)

    def read_u16(self) -> int:
        # SWF stores byte-aligned UI16/UI32 little-endian while bit-packed
        # fields (RECT, MATRIX) are MSB-first. Read bytes explicitly.
        lo = self.read_bits(8)
        hi = self.read_bits(8)
        return lo | (hi << 8)

    def read_u32(self) -> int:
        v = 0
        for i in range(4):
            v |= self.read_bits(8) << (8 * i)
        return v

    def align(self) -> None:
        self.bitpos = (self.bitpos + 7) & ~7

    @property
    def byte_pos(self) -> int:
        return (self.bitpos + 7) >> 3

    def bytes_read(self) -> int:
        return self.byte_pos


def _le16(data: bytes, off: int) -> int:
    return struct.unpack_from("<H", data, off)[0]


def _le32(data: bytes, off: int) -> int:
    return struct.unpack_from("<I", data, off)[0]


def read_rect(r: BitReader) -> tuple[float, float, float, float]:
    nbits = r.read_bits(5)
    xmin = r.read_sbits(nbits) / 20.0
    xmax = r.read_sbits(nbits) / 20.0
    ymin = r.read_sbits(nbits) / 20.0
    ymax = r.read_sbits(nbits) / 20.0
    r.align()
    return xmin, xmax, ymin, ymax


def _fixed16(v: int) -> float:
    return v / 65536.0


def read_matrix(r: BitReader) -> dict:
    # SWF MATRIX stores raw affine components as 16.16 fixed point:
    #   a = ScaleX, b = RotateSkew0, c = RotateSkew1, d = ScaleY
    # (the names "scale"/"rotate" are historical; the values are not angles).
    a = d = 1.0
    b = c = 0.0
    if r.read_bits(1):
        nbits = r.read_bits(5)
        a = _fixed16(r.read_sbits(nbits))
        d = _fixed16(r.read_sbits(nbits))
    if r.read_bits(1):
        nbits = r.read_bits(5)
        b = _fixed16(r.read_sbits(nbits))
        c = _fixed16(r.read_sbits(nbits))
    nbits = r.read_bits(5)
    tx = r.read_sbits(nbits) / 20.0
    ty = r.read_sbits(nbits) / 20.0
    r.align()

    # Decompose for convenience.  Flash applies:
    #   x' = a*x + c*y + tx
    #   y' = b*x + d*y + ty
    # Godot Transform2D(x_axis=(a,b), y_axis=(c,d), origin=(tx,ty)).
    eff_sx = math.hypot(a, b)
    eff_sy = math.hypot(c, d)
    rot = math.degrees(math.atan2(b, a)) if (a or b) else 0.0
    skew = math.degrees(math.atan2(-c, d)) if (c or d) else 0.0
    return {
        "a": round(a, 6),
        "b": round(b, 6),
        "c": round(c, 6),
        "d": round(d, 6),
        "tx": round(tx, 4),
        "ty": round(ty, 4),
        "translate_x": round(tx, 4),
        "translate_y": round(ty, 4),
        "scale_x": round(eff_sx, 6),
        "scale_y": round(eff_sy, 6),
        "rotation_deg": round(rot, 4),
        "skew_deg": round(skew, 4),
        "raw_scale_x": round(a, 6),
        "raw_scale_y": round(d, 6),
        "raw_rotate_skew0": round(b, 6),
        "raw_rotate_skew1": round(c, 6),
    }


def read_color_transform(r: BitReader) -> dict:
    has_add = r.read_bits(1)
    has_mult = r.read_bits(1)
    nbits = r.read_bits(4)
    mult = [1.0, 1.0, 1.0, 1.0]
    add = [0, 0, 0, 0]
    if has_mult:
        mult = [
            r.read_sbits(nbits) / 256.0,
            r.read_sbits(nbits) / 256.0,
            r.read_sbits(nbits) / 256.0,
            r.read_sbits(nbits) / 256.0,
        ]
    if has_add:
        add = [
            r.read_sbits(nbits),
            r.read_sbits(nbits),
            r.read_sbits(nbits),
            r.read_sbits(nbits),
        ]
    r.align()
    return {"mult": mult, "add": add}


def read_cstring(data: bytes, off: int) -> tuple[str, int]:
    end = data.find(b"\x00", off)
    if end < 0:
        end = len(data)
    raw = data[off:end]
    try:
        s = raw.decode("utf-8")
    except UnicodeDecodeError:
        s = raw.decode("latin-1", errors="replace")
    return s, end + 1


# --------------------------------------------------------------------------
# Tag iteration
# --------------------------------------------------------------------------
def iter_tags(data: bytes, start: int, end: int):
    """Yield (code, body, header_offset) for a tag stream."""
    pos = start
    while pos + 2 <= end:
        code_len = _le16(data, pos)
        code = code_len >> 6
        length = code_len & 0x3F
        hdr = 2
        if length == 0x3F:
            if pos + 6 > end:
                break
            length = _le32(data, pos + 2)
            hdr = 6
        body_start = pos + hdr
        body_end = body_start + length
        if body_end > end:
            body_end = end
        yield code, data[body_start:body_end], pos
        if code == TAG_END:
            break
        pos = body_end


# --------------------------------------------------------------------------
# Parse top level file
# --------------------------------------------------------------------------
def load_swf(path: str) -> tuple[bytes, dict]:
    raw = open(path, "rb").read()
    if len(raw) < 8:
        raise SwfError("file too short")
    sig = raw[:3]
    version = raw[3]
    declared_len = _le32(raw, 4)
    if sig == b"FWS":
        data = raw
    elif sig == b"CWS":
        try:
            body = zlib.decompress(raw[8:])
        except zlib.error as exc:
            raise SwfError(f"zlib decompress failed: {exc}") from exc
        data = raw[:8] + body
    elif sig == b"ZWS":
        # LZMA-compressed SWF. Header: 8 bytes, then 4-byte compressed
        # length, then 5-byte LZMA properties, then raw LZMA stream.
        import lzma

        try:
            props = raw[12:17]
            if props[:1] != b"\x5d":
                raise SwfError("unexpected LZMA properties")
            lc = props[0] % 9
            lp = (props[0] // 9) % 5
            pb = props[0] // 45
            dict_size = struct.unpack_from("<I", props, 1)[0]
            filters = [
                {
                    "id": lzma.FILTER_LZMA1,
                    "lc": lc,
                    "lp": lp,
                    "pb": pb,
                    "dict_size": dict_size,
                }
            ]
            body = lzma.decompress(
                raw[17:], format=lzma.FORMAT_RAW, filters=filters
            )
        except Exception as exc:  # noqa: BLE001
            raise SwfError(f"LZMA decompress failed: {exc}") from exc
        data = raw[:8] + body
    else:
        raise SwfError(f"unknown signature {sig!r}")

    r = BitReader(data, 8)
    xmin, xmax, ymin, ymax = read_rect(r)
    off = r.bytes_read()
    fps_raw = _le16(data, off)
    fps = fps_raw / 256.0
    frame_count = _le16(data, off + 2)
    off += 4

    info = {
        "file": os.path.basename(path),
        "signature": sig.decode("ascii", "replace"),
        "version": version,
        "compressed_size": len(raw),
        "uncompressed_size": len(data),
        "declared_size": declared_len,
        "xmin": round(xmin, 3),
        "xmax": round(xmax, 3),
        "ymin": round(ymin, 3),
        "ymax": round(ymax, 3),
        "width": round(xmax - xmin, 3),
        "height": round(ymax - ymin, 3),
        "fps": fps,
        "frame_count": frame_count,
        "tag_stream_offset": off,
    }
    return data, info


# --------------------------------------------------------------------------
# Body parsers
# --------------------------------------------------------------------------
def parse_export_assets(body: bytes) -> list[tuple[int, str]]:
    if len(body) < 2:
        return []
    count = _le16(body, 0)
    out = []
    off = 2
    for _ in range(count):
        if off + 2 > len(body):
            break
        cid = _le16(body, off)
        off += 2
        name, off = read_cstring(body, off)
        out.append((cid, name))
    return out


def parse_symbol_class(body: bytes) -> list[tuple[int, str]]:
    return parse_export_assets(body)


def _parse_place_object2(body: bytes) -> dict:
    r = BitReader(body)
    flags = r.read_u8()
    depth = r.read_u16()
    has_char = bool(flags & 0x02)
    has_matrix = bool(flags & 0x04)
    has_cxform = bool(flags & 0x08)
    has_ratio = bool(flags & 0x10)
    has_name = bool(flags & 0x20)
    has_clip_depth = bool(flags & 0x40)
    has_clip_actions = bool(flags & 0x80)
    move = bool(flags & 0x01)

    out = {
        "depth": depth,
        "move": move,
        "char_id": None,
        "name": None,
        "matrix": None,
        "color_transform": None,
        "ratio": None,
        "clip_depth": None,
        "clip_actions": has_clip_actions,
        "tag": 2,
    }
    if has_char:
        out["char_id"] = r.read_u16()
    if has_matrix:
        out["matrix"] = read_matrix(r)
    if has_cxform:
        out["color_transform"] = read_color_transform(r)
    if has_ratio:
        out["ratio"] = r.read_u16()
    if has_name:
        pos = r.byte_pos
        name, npos = read_cstring(body, pos)
        out["name"] = name
        r.bitpos = npos * 8
        r.align()
    if has_clip_depth:
        out["clip_depth"] = r.read_u16()
    # clip actions intentionally skipped
    return out


def _parse_place_object3(body: bytes) -> dict:
    r = BitReader(body)
    flags1 = r.read_u8()
    flags2 = r.read_u8()
    depth = r.read_u16()
    has_char = bool(flags1 & 0x02)
    has_matrix = bool(flags1 & 0x04)
    has_cxform = bool(flags1 & 0x08)
    has_ratio = bool(flags1 & 0x10)
    has_name = bool(flags1 & 0x20)
    has_clip_depth = bool(flags1 & 0x40)
    has_clip_actions = bool(flags1 & 0x80)
    move = bool(flags1 & 0x01)
    has_filter = bool(flags2 & 0x01)
    has_blend = bool(flags2 & 0x02)
    has_cache = bool(flags2 & 0x04)
    has_class_name = bool(flags2 & 0x08)
    has_visible = bool(flags2 & 0x20)
    has_image = bool(flags2 & 0x10)

    out = {
        "depth": depth,
        "move": move,
        "char_id": None,
        "class_name": None,
        "name": None,
        "matrix": None,
        "color_transform": None,
        "ratio": None,
        "clip_depth": None,
        "clip_actions": has_clip_actions,
        "tag": 3,
        "visible": None,
        "blend_mode": None,
        "filter": has_filter,
        "cache_as_bitmap": has_cache,
        "background": has_image,
    }
    if has_class_name:
        pos = r.byte_pos
        cn, npos = read_cstring(body, pos)
        out["class_name"] = cn
        r.bitpos = npos * 8
        r.align()
    if has_char:
        out["char_id"] = r.read_u16()
    if has_matrix:
        out["matrix"] = read_matrix(r)
    if has_cxform:
        out["color_transform"] = read_color_transform(r)
    if has_ratio:
        out["ratio"] = r.read_u16()
    if has_name:
        pos = r.byte_pos
        name, npos = read_cstring(body, pos)
        out["name"] = name
        r.bitpos = npos * 8
        r.align()
    if has_clip_depth:
        out["clip_depth"] = r.read_u16()
    # Skip filters / blend / cache / visible / background / clip actions.
    if has_filter:
        _skip_filters(r)
    if has_blend:
        out["blend_mode"] = r.read_u8()
    if has_cache:
        r.read_u8()
    if has_visible:
        out["visible"] = bool(r.read_u8())
    if has_image:
        r.read_u32()
    return out


def _skip_filters(r: BitReader) -> None:
    try:
        n = r.read_u8()
        for _ in range(n):
            fid = r.read_u8()
            if fid in (0, 2, 3, 4, 7):
                r.read_u32()
            elif fid == 1:
                r.read_u32()
                r.read_u32()
                r.read_u32()
                r.read_u32()
                r.read_u8()
            elif fid == 5:
                r.read_u32()
                r.read_u8()
            elif fid == 6:
                # DropShadow: matrix + color + blur/angle/distance/strength
                read_matrix(r)
                r.read_u32()  # RGBA
                r.read_u32()
                r.read_u32()
                r.read_u32()
                r.read_u32()
    except Exception:  # noqa: BLE001
        pass


def _parse_remove_object2(body: bytes) -> dict:
    return {"depth": _le16(body, 0), "tag": "remove2"}


def _parse_remove_object(body: bytes) -> dict:
    return {"char_id": _le16(body, 0), "tag": "remove"}


def _parse_show_frame() -> dict:
    return {"tag": "showframe"}


def parse_sprite_body(body: bytes, sprite_id: int, frame_count: int) -> list[list[dict]]:
    """Parse the control-tag stream of a DefineSprite into frame snapshots.

    Returns a list of frames; each frame is a list of active placements
    (depth-sorted) after applying PlaceObject/RemoveObject/MoveObject
    semantics and flushing on ShowFrame.
    """
    depths: dict[int, dict] = {}
    frames: list[list[dict]] = []
    labels: dict[int, str] = {}
    pending_label = None

    for code, tbody, _off in iter_tags(body, 4, len(body)):
        if code == TAG_SHOW_FRAME:
            snap = []
            for depth in sorted(depths):
                p = depths[depth]
                snap.append(
                    {
                        "depth": depth,
                        "char_id": p.get("char_id"),
                        "name": p.get("name"),
                        "matrix": p.get("matrix"),
                        "color_transform": p.get("color_transform"),
                        "ratio": p.get("ratio"),
                        "clip_depth": p.get("clip_depth"),
                    }
                )
            frames.append(snap)
            if pending_label is not None:
                labels[len(frames) - 1] = pending_label
                pending_label = None
            continue

        if code in (TAG_PLACE_OBJECT, TAG_PLACE_OBJECT2, TAG_PLACE_OBJECT3):
            if code == TAG_PLACE_OBJECT3:
                p = _parse_place_object3(tbody)
            elif code == TAG_PLACE_OBJECT2:
                p = _parse_place_object2(tbody)
            else:
                # PlaceObject v1: charId u16, depth u16, matrix, cxform
                r = BitReader(tbody)
                char_id = r.read_u16()
                depth = r.read_u16()
                matrix = read_matrix(r)
                cxform = None
                if r.bitpos + 1 <= r.end and r.read_bits(1):
                    r.bitpos -= 1
                    cxform = read_color_transform(r)
                p = {
                    "depth": depth,
                    "move": False,
                    "char_id": char_id,
                    "name": None,
                    "matrix": matrix,
                    "color_transform": cxform,
                    "ratio": None,
                    "clip_depth": None,
                    "tag": 1,
                }
            depth = p["depth"]
            if p.get("move") and depth in depths:
                cur = depths[depth]
                if p.get("char_id") is not None:
                    cur["char_id"] = p["char_id"]
                if p.get("matrix") is not None:
                    cur["matrix"] = p["matrix"]
                if p.get("name") is not None:
                    cur["name"] = p["name"]
                if p.get("color_transform") is not None:
                    cur["color_transform"] = p["color_transform"]
                if p.get("ratio") is not None:
                    cur["ratio"] = p["ratio"]
                if p.get("clip_depth") is not None:
                    cur["clip_depth"] = p["clip_depth"]
            else:
                depths[depth] = {
                    "char_id": p.get("char_id"),
                    "name": p.get("name"),
                    "matrix": p.get("matrix"),
                    "color_transform": p.get("color_transform"),
                    "ratio": p.get("ratio"),
                    "clip_depth": p.get("clip_depth"),
                }
            continue

        if code == TAG_REMOVE_OBJECT2:
            depths.pop(_parse_remove_object2(tbody)["depth"], None)
            continue

        if code == TAG_REMOVE_OBJECT:
            cid = _parse_remove_object(tbody)["char_id"]
            for d in [d for d, v in depths.items() if v.get("char_id") == cid]:
                depths.pop(d, None)
            continue

        if code == TAG_FRAME_LABEL:
            pos = 0
            label, pos = read_cstring(tbody, pos)
            # FrameLabel is followed by a named-anchor flag byte in SWF 6+.
            pending_label = label
            continue

    if not frames:
        # Sprite with no explicit ShowFrame (rare): emit one snapshot.
        snap = []
        for depth in sorted(depths):
            p = depths[depth]
            snap.append(
                {
                    "depth": depth,
                    "char_id": p.get("char_id"),
                    "name": p.get("name"),
                    "matrix": p.get("matrix"),
                    "color_transform": p.get("color_transform"),
                    "ratio": p.get("ratio"),
                    "clip_depth": p.get("clip_depth"),
                }
            )
        frames.append(snap)
    return frames


# --------------------------------------------------------------------------
# AS2 class-linkage scan (best effort)
# --------------------------------------------------------------------------
_REGISTER_RE = re.compile(
    r'Object\.registerClass\(\s*"([^"]+)"\s*,\s*(?:eval\(\s*"([^"]+)"\s*\)|([A-Za-z_$][\w.$]*))\s*\)'
)


def scan_class_linkage(as2_dir: str) -> dict[str, str]:
    """Map SWF symbol names to AS2 runtime class paths.

    Scans ``reference/as2/**/*.as`` for ``Object.registerClass("Sym", ...)``.
    ``eval("turrets.TurretBlue")`` resolves to ``turrets.TurretBlue`` while a
    bare identifier (``AttackerEngine``) stays as-is.
    """
    mapping: dict[str, str] = {}
    if not os.path.isdir(as2_dir):
        return mapping
    for root, _dirs, files in os.walk(as2_dir):
        for fn in files:
            if not fn.endswith(".as"):
                continue
            path = os.path.join(root, fn)
            try:
                text = open(path, "r", encoding="utf-8", errors="replace").read()
            except OSError:
                continue
            for m in _REGISTER_RE.finditer(text):
                sym = m.group(1)
                cls = m.group(2) or m.group(3)
                if sym and cls and sym not in mapping:
                    mapping[sym] = cls
    return mapping


# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------
def build_structure(swf_path: str, as2_dir: str) -> dict:
    data, info = load_swf(swf_path)

    export_assets: dict[int, str] = {}
    symbol_classes: dict[int, str] = {}
    class_linkage = scan_class_linkage(as2_dir)

    tag_counts: dict[str, int] = {}
    sprite_ids: set[int] = set()
    sprite_bodies: dict[int, tuple[int, bytes]] = {}
    dup_sprite_ids: set[int] = set()
    definitions: dict[int, dict] = {}

    for code, body, _off in iter_tags(
        data, info["tag_stream_offset"], len(data)
    ):
        tag_counts[TAG_NAMES.get(code, f"Tag{code}")] = (
            tag_counts.get(TAG_NAMES.get(code, f"Tag{code}"), 0) + 1
        )
        if code == TAG_EXPORT_ASSETS:
            for cid, name in parse_export_assets(body):
                export_assets[cid] = name
        elif code == TAG_SYMBOL_CLASS:
            for cid, name in parse_symbol_class(body):
                symbol_classes[cid] = name
        elif code == TAG_DEFINE_SPRITE and len(body) >= 4:
            sid = _le16(body, 0)
            fc = _le16(body, 2)
            if sid in sprite_ids:
                dup_sprite_ids.add(sid)
            else:
                sprite_ids.add(sid)
                sprite_bodies[sid] = (fc, body)
        elif code in (TAG_DEFINE_SHAPE, TAG_DEFINE_SHAPE4, 22, 32,
                      TAG_DEFINE_BUTTON, TAG_DEFINE_BUTTON2,
                      TAG_DEFINE_BITS, TAG_DEFINE_BITS_LOSSLESS,
                      TAG_DEFINE_BITS_JPEG2, TAG_DEFINE_BITS_JPEG3,
                      TAG_DEFINE_BITS_LOSSLESS2,
                      TAG_DEFINE_MORPH_SHAPE, TAG_DEFINE_MORPH_SHAPE2,
                      TAG_DEFINE_TEXT, TAG_DEFINE_TEXT2,
                      TAG_DEFINE_EDIT_TEXT,
                      TAG_DEFINE_FONT, TAG_DEFINE_FONT2, 75,
                      TAG_DEFINE_FONT4, TAG_DEFINE_VIDEO_STREAM,
                      TAG_DEFINE_BINARY_DATA,
                      TAG_DEFINE_SOUND):
            if len(body) >= 2:
                cid = _le16(body, 0)
                kind = TAG_NAMES.get(code, f"Tag{code}")
                definitions.setdefault(cid, {"type": kind})

    sprites: dict[str, dict] = {}
    for sid in sorted(sprite_bodies):
        fc, body = sprite_bodies[sid]
        frames = parse_sprite_body(body, sid, fc)
        export_list = [export_assets[sid]] if sid in export_assets else []
        sym_list = []
        if sid in symbol_classes:
            sym_list.append(symbol_classes[sid])
        # Some SWFs define both a short name and a package-qualified name for
        # the same sprite; collect any linkage whose leaf matches.
        linkage = None
        for nm in export_list + sym_list:
            if nm in class_linkage:
                linkage = class_linkage[nm]
                break
        if linkage is None:
            leaf = export_list[0] if export_list else (
                sym_list[0].split(".")[-1] if sym_list else None
            )
            if leaf and leaf in class_linkage:
                linkage = class_linkage[leaf]
        if linkage is None:
            # Class-only symbols are exported as "__Packages.a.b.Class";
            # strip the decompiler prefix to get the runtime class path.
            for nm in export_list + sym_list + [name]:
                if nm.startswith("__Packages."):
                    linkage = nm[len("__Packages."):]
                    break
        name = export_list[0] if export_list else (
            sym_list[0].split(".")[-1] if sym_list else f"DefineSprite_{sid}"
        )
        sprites[str(sid)] = {
            "id": sid,
            "name": name,
            "frame_count": fc,
            "parsed_frame_count": len(frames),
            "export_names": export_list,
            "symbol_classes": sym_list,
            "class_linkage": linkage,
            "frames": frames,
        }

    # Merge duplicate symbol-class names (e.g. 20584 -> __Packages.turrets.X)
    # back onto the primary short-named sprite by leaf name.
    name_to_sid = {
        info_d["name"]: sid for sid, info_d in sprites.items()
    }
    for sid, nm in symbol_classes.items():
        leaf = nm.split(".")[-1]
        target = name_to_sid.get(leaf)
        if target is not None and target != sid and str(sid) not in sprites:
            sprites[target]["symbol_classes"].append(nm)

    return {
        "swf": info,
        "tag_counts": dict(sorted(tag_counts.items())),
        "define_sprite_count": len(sprite_ids),
        "define_sprite_tag_count": tag_counts.get("DefineSprite", 0),
        "duplicate_sprite_ids": sorted(dup_sprite_ids),
        "id_to_name": {
            str(sid): sprites[str(sid)]["name"] for sid in sorted(sprite_bodies)
        },
        "id_to_linkage": {
            str(sid): sprites[str(sid)]["class_linkage"]
            for sid in sorted(sprite_bodies)
            if sprites[str(sid)]["class_linkage"]
        },
        "class_linkage": dict(sorted(class_linkage.items())),
        "export_assets": {str(k): v for k, v in sorted(export_assets.items())},
        "symbol_classes": {str(k): v for k, v in sorted(symbol_classes.items())},
        "definitions": {str(k): v for k, v in sorted(definitions.items())},
        "sprites": sprites,
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        "swf",
        nargs="?",
        default="Onslaught2.1_playr.swf",
        help="path to the SWF file",
    )
    ap.add_argument(
        "-o",
        "--output",
        default="reference/assets/symbols.json",
        help="output JSON path",
    )
    ap.add_argument(
        "--as2-dir",
        default="reference/as2",
        help="directory with decompiled AS2 (for class linkage)",
    )
    args = ap.parse_args(argv)

    if not os.path.isfile(args.swf):
        print(f"error: SWF not found: {args.swf}", file=sys.stderr)
        return 1

    try:
        structure = build_structure(args.swf, args.as2_dir)
    except SwfError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    out_dir = os.path.dirname(args.output)
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    with open(args.output, "w", encoding="utf-8") as fh:
        json.dump(structure, fh, indent=1, ensure_ascii=False)
        fh.write("\n")

    sprites = structure["sprites"]
    named = sum(1 for s in sprites.values() if s["class_linkage"])
    print(
        "SWF: {} v{} {}x{} @ {} fps, {} frames".format(
            structure["swf"]["signature"],
            structure["swf"]["version"],
            structure["swf"]["width"],
            structure["swf"]["height"],
            structure["swf"]["fps"],
            structure["swf"]["frame_count"],
        )
    )
    print(
        f"DefineSprite tags: {structure['define_sprite_count']} "
        f"(unique ids, {len(structure['duplicate_sprite_ids'])} duplicate ids)"
    )
    print(f"Sprites dumped: {len(sprites)} ({named} with class linkage)")
    print(f"ExportAssets: {len(structure['export_assets'])}, "
          f"SymbolClass: {len(structure['symbol_classes'])}")
    print(f"Wrote {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
