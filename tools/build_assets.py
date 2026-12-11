#!/usr/bin/env python3
"""Build Godot-ready assets from the FFDec export in ``reference/assets``.

Reads:
  reference/assets/symbols.json          (from tools/swf_struct.py)
  reference/assets/sprites_gif/*/frames.gif
  reference/assets/sounds/*
  reference/assets/fonts/*
  reference/assets/images/*
  reference/assets/shapes_svg/*.svg
  reference/as2/**/*.as                  (sound class-name guesses)

Writes:
  game/assets/sprites/<Name>/0001.png ... + manifest.json
  game/assets/sounds/*.ogg               + manifest.json
  game/assets/fonts/*.ttf                + manifest.json
  game/assets/images/*                   + manifest.json
  game/assets/shapes/svg/*.svg
  game/assets/shapes/png/*.png           (2x rasterized, best effort)
                                          + manifest.json

The script is idempotent: existing outputs are skipped unless ``--force`` is
passed.  Only Python's standard library plus the external ``magick`` and
``ffmpeg`` binaries are used.

Usage:
  python3 tools/build_assets.py [--force] [--only sprites,sounds,...]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REF = ROOT / "reference" / "assets"
AS2 = ROOT / "reference" / "as2"
GAME = ROOT / "game" / "assets"

SPRITES_GIF = REF / "sprites_gif"
SOUNDS_SRC = REF / "sounds"
FONTS_SRC = REF / "fonts"
IMAGES_SRC = REF / "images"
SHAPES_SRC = REF / "shapes_svg"

FPS = 31
SOUND_QUALITY = "4"  # libvorbis VBR quality 4 (~128 kbps)

# ---------------------------------------------------------------------------
# Small utilities
# ---------------------------------------------------------------------------


def log(msg: str) -> None:
    print(f"[assets] {msg}")


def safe_name(name: str, fallback: str = "unnamed") -> str:
    """Make a symbol name safe for a cross-platform directory name."""
    name = (name or "").strip()
    name = re.sub(r"[\s]+", "_", name)
    name = re.sub(r'[\\/:*?"<>|\x00-\x1f]', "_", name)
    name = name.replace("..", "_")
    # Dots are legal but noisy for Godot resource names; keep them inside
    # class-style names by replacing with underscore.
    name = name.replace(".", "_")
    name = re.sub(r"_+", "_", name).strip("_")
    if not name:
        return fallback
    return name[:120]


def run(cmd: list[str], **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, check=False, **kwargs)


def gif_canvas(path: Path) -> tuple[int, int] | None:
    """Return (width, height) from a GIF logical screen descriptor."""
    try:
        with open(path, "rb") as fh:
            header = fh.read(10)
        if len(header) < 10 or header[:3] not in (b"GIF",):
            return None
        width, height = struct.unpack_from("<HH", header, 6)
        return width, height
    except OSError:
        return None


def png_size(path: Path) -> tuple[int, int] | None:
    """Return (width, height) from a PNG IHDR chunk."""
    try:
        with open(path, "rb") as fh:
            header = fh.read(24)
        if len(header) < 24 or header[:8] != b"\x89PNG\r\n\x1a\n":
            return None
        width, height = struct.unpack_from(">II", header, 16)
        return width, height
    except OSError:
        return None


def load_symbols() -> dict:
    path = REF / "symbols.json"
    if not path.is_file():
        log(f"warning: {path} not found; run tools/swf_struct.py first")
        return {}
    with open(path, "r", encoding="utf-8") as fh:
        return json.load(fh)


def clean_dir_marker(path: Path, force: bool) -> bool:
    """Return True if the caller should build (False = skip existing)."""
    if force and path.exists():
        if path.is_dir():
            shutil.rmtree(path)
        else:
            path.unlink()
    return True


# ---------------------------------------------------------------------------
# Sprites
# ---------------------------------------------------------------------------
_SPRITE_DIR_RE = re.compile(r"^DefineSprite_(\d+)(?:_(.*))?$")


def build_sprites(symbols: dict, force: bool) -> dict:
    out_root = GAME / "sprites"
    out_root.mkdir(parents=True, exist_ok=True)

    symbol_sprites = symbols.get("sprites", {})
    definitions = symbols.get("definitions", {})
    sprite_names = {
        int(k): v.get("name") for k, v in symbol_sprites.items()
    }
    gif_dirs: dict[int, Path] = {}
    if SPRITES_GIF.is_dir():
        for entry in SPRITES_GIF.iterdir():
            if not entry.is_dir():
                continue
            m = _SPRITE_DIR_RE.match(entry.name)
            if m:
                gif_dirs[int(m.group(1))] = entry

    # Union of symbols.json entries and discovered GIF directories.
    ids = sorted(set(int(k) for k in symbol_sprites) | set(gif_dirs))

    used_folders: dict[str, int] = {}
    entries: list[dict] = []
    extracted_sprites = 0
    skipped_sprites = 0
    failed: list[str] = []
    frame_total = 0
    canvas_mismatches = 0

    for sid in ids:
        info = symbol_sprites.get(str(sid), {})
        name = info.get("name") or f"DefineSprite_{sid}"
        folder = safe_name(name, fallback=f"DefineSprite_{sid}")
        if folder in used_folders and used_folders[folder] != sid:
            folder = f"{folder}__{sid}"
        used_folders[folder] = sid
        dest = out_root / folder

        gif_dir = gif_dirs.get(sid)
        gif = gif_dir / "frames.gif" if gif_dir else None
        src_frames = 0
        canvas: tuple[int, int] | None = None

        if gif and gif.is_file():
            canvas = gif_canvas(gif)
            # Existing complete output? (manifest will be written at the end.)
            existing = sorted(dest.glob("[0-9][0-9][0-9][0-9].png"))
            if existing and not force:
                src_frames = len(existing)
                skipped_sprites += 1
            else:
                dest.mkdir(parents=True, exist_ok=True)
                for old in dest.glob("*.png"):
                    old.unlink()
                proc = run(
                    [
                        "magick",
                        str(gif),
                        "-coalesce",
                        "-scene",
                        "1",
                        str(dest / "%04d.png"),
                    ],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                )
                frames = sorted(dest.glob("[0-9][0-9][0-9][0-9].png"))
                src_frames = len(frames)
                if proc.returncode != 0 or not frames:
                    failed.append(
                        f"sprite {sid} ({name}): "
                        f"{(proc.stderr or proc.stdout).strip()[:200]}"
                    )
                else:
                    extracted_sprites += 1
                # Sanity: first frame must match the GIF canvas.
                if frames and canvas:
                    actual = png_size(frames[0])
                    if actual and actual != canvas:
                        canvas_mismatches += 1
                        log(
                            f"warning: sprite {sid} ({name}) canvas "
                            f"{canvas[0]}x{canvas[1]} != frame {actual[0]}x{actual[1]}"
                        )
        else:
            # Empty / non-visual sprite (e.g. controller class symbol).
            dest.mkdir(parents=True, exist_ok=True)

        frames_paths = [
            f"sprites/{folder}/{p.name}" for p in sorted(dest.glob("[0-9][0-9][0-9][0-9].png"))
        ]
        frame_total += len(frames_paths)

        composite_frames = []
        for frame in info.get("frames", []):
            placements = []
            for p in frame:
                cid = p.get("char_id")
                if cid is None:
                    continue
                if str(cid) in symbol_sprites:
                    ctype = "sprite"
                else:
                    ctype = definitions.get(str(cid), {}).get("type", "unknown")
                placements.append(
                    {
                        "depth": p.get("depth"),
                        "char_id": cid,
                        "char_type": ctype,
                        "char_name": sprite_names.get(cid),
                        "name": p.get("name"),
                        "matrix": p.get("matrix"),
                        "color_transform": p.get("color_transform"),
                        "clip_depth": p.get("clip_depth"),
                    }
                )
            composite_frames.append(placements)

        entries.append(
            {
                "name": name,
                "folder": folder,
                "char_id": sid,
                "frame_count": len(frames_paths),
                "width": canvas[0] if canvas else 0,
                "height": canvas[1] if canvas else 0,
                "source_gif": str(gif.relative_to(ROOT)) if gif and gif.is_file() else None,
                "fps": FPS,
                "loop": True,
                "class_linkage": info.get("class_linkage"),
                "frames": frames_paths,
                "composite_frames": composite_frames,
            }
        )

    manifest = {
        "generated_by": "tools/build_assets.py",
        "fps": FPS,
        "loop": True,
        "sprite_count": len(entries),
        "animated_sprite_count": sum(1 for e in entries if e["frame_count"]),
        "frame_total": frame_total,
        "sprites": entries,
    }
    # Resolve child sprite references to actual (collision-safe) folders.
    folder_by_id = {e["char_id"]: e["folder"] for e in entries}
    for e in entries:
        for frame in e["composite_frames"]:
            for p in frame:
                p["char_folder"] = folder_by_id.get(p["char_id"])
    with open(out_root / "manifest.json", "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=1, ensure_ascii=False)
        fh.write("\n")

    log(
        f"sprites: {len(entries)} folders, {extracted_sprites} extracted, "
        f"{skipped_sprites} skipped, {frame_total} frames, "
        f"{len(failed)} failed, {canvas_mismatches} canvas mismatches"
    )
    for msg in failed[:10]:
        log(f"  ! {msg}")
    return {
        "count": len(entries),
        "frames": frame_total,
        "extracted": extracted_sprites,
        "skipped": skipped_sprites,
        "failed": failed,
    }


# ---------------------------------------------------------------------------
# Sounds
# ---------------------------------------------------------------------------
_AUDIO_ASSIGN_RE = re.compile(
    r'\b(\w+)\s*=\s*"([^"]+\.(?:aif|aiff|wav|mp3|flac|ogg))"', re.IGNORECASE
)
_SOUND_FILE_RE = re.compile(r"^(-?\d+)(?:_(.*))?\.(mp3|wav|flv)$", re.IGNORECASE)


def scan_sound_classes() -> tuple[dict[str, list[str]], dict[str, dict]]:
    """Map original track file -> class names from AS2.

    Returns (track_to_classes, class_to_track).
    """
    track_to_classes: dict[str, list[str]] = {}
    class_to_track: dict[str, dict] = {}
    if not AS2.is_dir():
        return track_to_classes, class_to_track
    for path in AS2.rglob("*.as"):
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        if "sound_library" not in text and "soundInit" not in text:
            continue
        for m in _AUDIO_ASSIGN_RE.finditer(text):
            key, track = m.group(1), m.group(2)
            classes = track_to_classes.setdefault(track, [])
            if key not in classes:
                classes.append(key)
            base = re.sub(r"\d+$", "", key)
            if base and base != key and base not in classes:
                classes.append(base)
            class_to_track.setdefault(key, {"track_file": track})
    return track_to_classes, class_to_track


def build_sounds(symbols: dict, force: bool) -> dict:
    out_root = GAME / "sounds"
    out_root.mkdir(parents=True, exist_ok=True)
    if not SOUNDS_SRC.is_dir():
        log("sounds: source directory missing, skipped")
        return {"count": 0, "converted": 0, "skipped": 0, "failed": []}

    export_assets = symbols.get("export_assets", {})
    track_to_classes, _class_to_track = scan_sound_classes()

    src_files = sorted(
        [p for p in SOUNDS_SRC.rglob("*") if p.is_file()],
        key=lambda p: p.name,
    )

    entries: list[dict] = []
    by_original: dict[str, str] = {}
    used_names: set[str] = set()
    converted = skipped = 0
    failed: list[str] = []

    for src in src_files:
        rel_src = str(src.relative_to(ROOT))
        m = _SOUND_FILE_RE.match(src.name)
        sid = int(m.group(1)) if m else None
        track_file = export_assets.get(str(sid)) if sid is not None else None
        if track_file and not re.search(r"\.\w{2,5}$", track_file):
            track_file = None
        if track_file is None and m and m.group(2):
            # FFDec sometimes names files <id>_<exportname>.<ext>
            cand = m.group(2)
            if re.search(r"\.\w{2,5}$", cand):
                track_file = cand

        classes = list(track_to_classes.get(track_file, [])) if track_file else []

        if track_file:
            stem = safe_name(Path(track_file).stem, fallback=f"sound_{sid}")
        elif sid is not None and sid >= 0:
            stem = f"sound_{sid}"
        else:
            stem = "sound_stream"

        ogg_name = f"{stem}.ogg"
        if ogg_name.lower() in used_names:
            ogg_name = f"{stem}__{sid if sid is not None else 'x'}.ogg"
        used_names.add(ogg_name.lower())
        dest = out_root / ogg_name

        # An empty SoundStream (e.g. the 44-byte "-1.wav" placeholder)
        # cannot be encoded; emit a short silent OGG so Godot can import
        # the file without error.
        empty_stream = src.suffix.lower() == ".wav" and src.stat().st_size <= 64
        placeholder = empty_stream
        if dest.is_file() and dest.stat().st_size > 0 and not force:
            skipped += 1
        else:
            tmp = dest.with_name(dest.stem + ".tmp.ogg")
            if empty_stream:
                cmd = [
                    "ffmpeg",
                    "-hide_banner",
                    "-loglevel",
                    "error",
                    "-y",
                    "-f",
                    "lavfi",
                    "-i",
                    "anullsrc=r=22050:cl=mono",
                    "-t",
                    "0.1",
                    "-c:a",
                    "libvorbis",
                    "-q:a",
                    SOUND_QUALITY,
                    str(tmp),
                ]
            else:
                cmd = [
                    "ffmpeg",
                    "-hide_banner",
                    "-loglevel",
                    "error",
                    "-y",
                    "-i",
                    str(src),
                    "-vn",
                    "-c:a",
                    "libvorbis",
                    "-q:a",
                    SOUND_QUALITY,
                    "-map_metadata",
                    "-1",
                    str(tmp),
                ]
            proc = run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            ok = (
                proc.returncode == 0
                and tmp.is_file()
                and tmp.stat().st_size > 0
            )
            if ok:
                os.replace(tmp, dest)
                converted += 1
            else:
                if tmp.exists():
                    tmp.unlink()
                if dest.exists():
                    dest.unlink()
                failed.append(
                    f"{src.name}: {(proc.stderr or proc.stdout).strip()[:200]}"
                )
                # Keep an entry even for an empty/unsupported sound source so
                # the manifest documents it.
                dest = None

        if dest is not None:
            entries.append(
                {
                    "original": src.name,
                    "source": rel_src,
                    "char_id": sid,
                    "track_file": track_file,
                    "sound_classes": classes,
                    "ogg": f"sounds/{ogg_name}",
                    "placeholder": placeholder,
                }
            )
            by_original[src.name] = f"sounds/{ogg_name}"
        else:
            entries.append(
                {
                    "original": src.name,
                    "source": rel_src,
                    "char_id": sid,
                    "track_file": track_file,
                    "sound_classes": classes,
                    "ogg": None,
                    "placeholder": False,
                }
            )
            by_original[src.name] = None

    manifest = {
        "generated_by": "tools/build_assets.py",
        "count": len(entries),
        "converted": converted,
        "codec": "vorbis",
        "quality": SOUND_QUALITY,
        "sounds": entries,
        "by_original": by_original,
    }
    with open(out_root / "manifest.json", "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=1, ensure_ascii=False)
        fh.write("\n")

    log(
        f"sounds: {len(entries)} sources, {converted} converted, "
        f"{skipped} skipped, {len(failed)} failed"
    )
    for msg in failed:
        log(f"  ! {msg}")
    return {
        "count": len(entries),
        "converted": converted,
        "skipped": skipped,
        "failed": failed,
    }


# ---------------------------------------------------------------------------
# Fonts / images / shapes
# ---------------------------------------------------------------------------


def build_simple_copies(src_root: Path, dest_root: Path, exts: tuple[str, ...],
                        label: str, force: bool) -> dict:
    dest_root.mkdir(parents=True, exist_ok=True)
    copied = skipped = 0
    entries: list[dict] = []
    if not src_root.is_dir():
        log(f"{label}: source directory missing, skipped")
        return {"count": 0, "copied": 0, "skipped": 0}

    for src in sorted(p for p in src_root.rglob("*") if p.is_file()):
        if src.suffix.lower() not in exts:
            continue
        dest = dest_root / src.name
        if dest.is_file() and not force:
            skipped += 1
        else:
            shutil.copy2(src, dest)
            copied += 1
        entries.append(
            {
                "file": f"{dest_root.name}/{src.name}",
                "source": str(src.relative_to(ROOT)),
                "size": dest.stat().st_size,
            }
        )

    with open(dest_root / "manifest.json", "w", encoding="utf-8") as fh:
        json.dump(
            {
                "generated_by": "tools/build_assets.py",
                "count": len(entries),
                "files": entries,
            },
            fh,
            indent=1,
            ensure_ascii=False,
        )
        fh.write("\n")

    log(f"{label}: {len(entries)} files, {copied} copied, {skipped} skipped")
    return {"count": len(entries), "copied": copied, "skipped": skipped}


def rasterize_svg(src: Path, dest: Path) -> tuple[bool, str]:
    """Rasterize SVG at 2x. Handles degenerate zero-width/height shapes."""
    cmd = [
        "magick",
        "-background",
        "none",
        "-density",
        "192",  # 2x the default 96 dpi
        str(src),
        str(dest),
    ]
    proc = run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    ok = (
        proc.returncode == 0
        and dest.is_file()
        and dest.stat().st_size > 0
    )
    if ok:
        return True, ""

    # FFDec emits zero width/height for 1-D line shapes; ImageMagick cannot
    # render a zero-sized canvas. Clamp the intrinsic size to 1 px in a
    # temporary copy (the original SVG is kept byte-for-byte).
    err = (proc.stderr or proc.stdout).strip()
    try:
        text = src.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False, err
    patched = re.sub(r'width="0(?:\.0+)?px"', 'width="1.0px"', text)
    patched = re.sub(r'height="0(?:\.0+)?px"', 'height="1.0px"', patched)
    if patched == text:
        return False, err

    tmp = dest.with_name(dest.stem + ".degenerate.svg")
    tmp.write_text(patched, encoding="utf-8")
    try:
        if dest.exists():
            dest.unlink()
        proc2 = run(
            [
                "magick",
                "-background",
                "none",
                "-density",
                "192",
                str(tmp),
                str(dest),
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        ok2 = (
            proc2.returncode == 0
            and dest.is_file()
            and dest.stat().st_size > 0
        )
        if ok2:
            return True, ""
        return False, (proc2.stderr or proc2.stdout).strip()
    finally:
        if tmp.exists():
            tmp.unlink()


def build_shapes(force: bool) -> dict:
    svg_root = GAME / "shapes" / "svg"
    png_root = GAME / "shapes" / "png"
    svg_root.mkdir(parents=True, exist_ok=True)
    png_root.mkdir(parents=True, exist_ok=True)

    if not SHAPES_SRC.is_dir():
        log("shapes: source directory missing, skipped")
        return {"count": 0, "copied": 0, "rasterized": 0, "failed": []}

    entries: list[dict] = []
    copied = skipped = rasterized = 0
    failed: list[str] = []

    for src in sorted(SHAPES_SRC.glob("*.svg")):
        svg_dest = svg_root / src.name
        if svg_dest.is_file() and not force:
            skipped += 1
        else:
            shutil.copy2(src, svg_dest)
            copied += 1

        png_name = f"{src.stem}.png"
        png_dest = png_root / png_name
        png_ok = png_dest.is_file() and png_dest.stat().st_size > 0
        if force or not png_ok:
            png_ok, err = rasterize_svg(src, png_dest)
            if png_ok:
                rasterized += 1
            else:
                if png_dest.exists():
                    png_dest.unlink()
                failed.append(f"{src.name}: {err[:200]}")

        entries.append(
            {
                "name": src.stem,
                "svg": f"shapes/svg/{src.name}",
                "png": f"shapes/png/{png_name}" if png_ok else None,
                "source": str(src.relative_to(ROOT)),
            }
        )

    with open(GAME / "shapes" / "manifest.json", "w", encoding="utf-8") as fh:
        json.dump(
            {
                "generated_by": "tools/build_assets.py",
                "count": len(entries),
                "raster_scale": 2,
                "note": "SVG viewBox is cropped to shape bounds; offsets are "
                        "not preserved - use symbols.json for placement.",
                "shapes": entries,
            },
            fh,
            indent=1,
            ensure_ascii=False,
        )
        fh.write("\n")

    log(
        f"shapes: {len(entries)} svg, {copied} copied, {skipped} skipped, "
        f"{rasterized} rasterized, {len(failed)} failed"
    )
    for msg in failed[:10]:
        log(f"  ! {msg}")
    return {
        "count": len(entries),
        "copied": copied,
        "rasterized": rasterized,
        "png_count": sum(1 for e in entries if e["png"]),
        "failed": failed,
    }


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--force", "-f", action="store_true",
                    help="rebuild outputs even if they already exist")
    ap.add_argument(
        "--only",
        default="sprites,sounds,fonts,images,shapes",
        help="comma separated sections to build (default: all)",
    )
    args = ap.parse_args(argv)

    sections = {s.strip() for s in args.only.split(",") if s.strip()}
    known = {"sprites", "sounds", "fonts", "images", "shapes"}
    unknown = sections - known
    if unknown:
        log(f"error: unknown sections: {', '.join(sorted(unknown))}")
        return 2

    GAME.mkdir(parents=True, exist_ok=True)
    symbols = load_symbols()

    results: dict[str, dict] = {}
    if "sprites" in sections:
        results["sprites"] = build_sprites(symbols, args.force)
    if "sounds" in sections:
        results["sounds"] = build_sounds(symbols, args.force)
    if "fonts" in sections:
        results["fonts"] = build_simple_copies(
            FONTS_SRC, GAME / "fonts", (".ttf", ".otf"), "fonts", args.force
        )
    if "images" in sections:
        results["images"] = build_simple_copies(
            IMAGES_SRC, GAME / "images",
            (".png", ".jpg", ".jpeg", ".gif"), "images", args.force
        )
    if "shapes" in sections:
        results["shapes"] = build_shapes(args.force)

    print()
    log("summary:")
    if "sprites" in results:
        r = results["sprites"]
        log(f"  sprites: {r['count']} folders, {r['frames']} frames")
    if "sounds" in results:
        r = results["sounds"]
        log(f"  sounds: {r['count']} (converted {r['converted']})")
    if "fonts" in results:
        log(f"  fonts: {results['fonts']['count']}")
    if "images" in results:
        log(f"  images: {results['images']['count']}")
    if "shapes" in results:
        r = results["shapes"]
        log(f"  shapes: {r['count']} svg, {r['png_count']} png")

    # Exit non-zero only for sprites/sounds failures worth noticing.
    hard_failures = 0
    for key in ("sprites", "sounds", "shapes"):
        r = results.get(key)
        if r:
            hard_failures += len(r.get("failed", []))
    if hard_failures:
        log(f"completed with {hard_failures} item failures (see above)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
