# Assets & decompilation reference

This document describes the reproducible decompilation/asset pipeline for
**Onslaught 2 (v2.1, AS2, Flash 8)** and the resulting Godot-ready assets.

Source binary: `Onslaught2.1_playr.swf` — `CWS`, SWF v8, 720×535 px,
31 fps, 51 timeline frames.

The reference export and the Godot asset tree are generated, never edited by
hand. `reference/` and `tools/.cache/` are gitignored and can be rebuilt at any
time.

---

## 1. Quick start / regeneration

Prerequisites:

* Java 21 (for FFDec)
* Python 3 (standard library only)
* ImageMagick 7 (`magick`)
* ffmpeg with `libvorbis`

```bash
# Decompile AS2 + export every asset into reference/
./tools/decompile.sh

# Explicit full rebuild (regenerates reference/as2 and all asset exports)
./tools/decompile.sh --force

# Only one side
./tools/decompile.sh --scripts-only --force
./tools/decompile.sh --assets-only  --force

# Structural dump (DefineSprite graph, class linkage, placements)
python3 tools/swf_struct.py

# Build Godot-ready assets from reference/assets into game/assets
python3 tools/build_assets.py

# Rebuild only one section, or force everything
python3 tools/build_assets.py --only sprites,sounds
python3 tools/build_assets.py --force
```

`decompile.sh` pins **JPEXS Free Flash Decompiler 26.6.0** and downloads it on
first use to `tools/.cache/ffdec`:

```
https://github.com/jindrapetrik/jpexs-decompiler/releases/download/version26.6.0/ffdec_26.6.0.zip
```

Existing non-empty output directories are skipped, so the script is
idempotent. `reference/as2` is only deleted when script regeneration is
explicitly requested (`--scripts-only` or `--force`).

FFDec CLI always writes AS2 into an extra `scripts/` subdirectory; the script
flattens `reference/as2/scripts/*` back into `reference/as2/` to preserve the
established layout. Note that FFDec's deobfuscation counter can number
generated identifiers slightly differently between runs (`_SafeStr_2` vs
`_SafeStr_3`); semantics are unchanged.

FFDec is invoked with:

```
-config autoDeobfuscate=true,autoDeobfuscateIdentifiers=true
-onerror ignore
```

The SWF contains four duplicate `DefineSprite` tags (character ids
20480–20483). FFDec logs `SEVERE: SWF already contains characterId=...` and
keeps the first definition; this is expected and harmless.

---

## 2. Inventory

### 2.1 Reference export (`reference/`)

| Path | Files | Size | Notes |
|---|---:|---:|---|
| `as2/` | 937 `.as` | ~5.0 MB | auto-deobfuscated AS2 classes, DoAction/DoInitAction |
| `assets/sprites_gif/` | 621 GIFs in 832 dirs | ~3.5 MB | one `frames.gif` per drawable `DefineSprite` |
| `assets/sprites_png/` | 1319 PNGs | ~6.0 MB | per-frame PNG, cropped to content bounds |
| `assets/shapes_svg/` | 318 SVG | ~1.8 MB | `DefineShape`/`Shape2`/`Shape3`/`Shape4` |
| `assets/sounds/` | 43 | ~296 KB | 42 MP3 + one empty SoundStream WAV |
| `assets/fonts/` | 11 TTF | ~120 KB | embedded fonts |
| `assets/images/` | 12 | ~116 KB | bitmaps (PNG/JPEG) |
| `assets/frames_png/` | 51 PNG | ~9.5 MB | main timeline frames |
| `assets/buttons_png/` | 20 PNG | ~80 KB | button states |
| `assets/symbols.csv` | 1 file, 812 rows | 24 KB | `charId;"ExportName"` |
| `assets/symbols.json` | 1 file | ~2.0 MB | structural dump, 832 sprites, 2901 placements |

`sprites_gif/` has **832 sprite directories** but only **621 `frames.gif`**.
Of those 621, 371 have real 2-D content, 11 are degenerate 1-D/line sprites,
and 239 are 1×1 placeholders. The other 211 sprites are class/controller
symbols with no drawable content (empty `mx.*` component shells, manager
classes, etc.); FFDec intentionally does not create a GIF for them.

### 2.2 Godot assets (`game/assets/`)

| Path | Count | Notes |
|---|---:|---|
| `sprites/<Folder>/0001.png …` | 832 folders, 1319 frames | 621 GIF sprites; 211 empty folders kept for id parity |
| `sprites/manifest.json` | 832 entries | fps/loop/canvas/class linkage, frame list, composite placements |
| `sounds/*.ogg` | 43 | Vorbis q4 (~128 kbps), channels preserved |
| `sounds/manifest.json` | 43 entries | original → ogg mapping + guessed sound classes |
| `fonts/*.ttf` | 11 | copied verbatim |
| `fonts/manifest.json` | 11 entries | source mapping |
| `images/*` | 12 | copied verbatim (PNG/JPEG) |
| `images/manifest.json` | 12 entries | source mapping |
| `shapes/svg/*.svg` | 318 | source vectors |
| `shapes/png/*.png` | 318 | rasterized at 2× (192 dpi) |
| `shapes/manifest.json` | 318 entries | SVG ↔ PNG mapping |

All sections are deterministic and idempotent. `build_assets.py` skips
existing outputs unless `--force` is given.

---

## 3. Naming conventions

### Sprites

FFDec directory names follow:

```
DefineSprite_<charId>_<ExportName>     # e.g. DefineSprite_828_TurretBlue
DefineSprite_<charId>                  # no export name
```

`game/assets/sprites/` folders use a filesystem-safe version of the symbol
name:

* whitespace → `_`
* `.`, `/`, `:`, `*`, `?`, `"`, `<`, `>`, `|` → `_`
* leading/trailing/repeated `_` collapsed
* collision-safe suffix `__<charId>`
* unnamed symbols fall back to `DefineSprite_<charId>`

Examples:

| SWF id | Export name | Reference dir | Godot folder |
|---:|---|---|---|
| 828 | `TurretBlue` | `DefineSprite_828_TurretBlue` | `sprites/TurretBlue` |
| 827 | `Cannon` | `DefineSprite_827_Cannon` | `sprites/Cannon` |
| 710 | `Attacker0` | `DefineSprite_710_Attacker0` | `sprites/Attacker0` |
| 821 | `CannonLegs` | `DefineSprite_821_CannonLegs` | `sprites/CannonLegs` |
| 20642 | `__Packages.TurretManager` | `DefineSprite_20642___Packages.TurretManager` | `sprites/Packages_TurretManager` |

169 export names are duplicated (the SWF defines a short name and a
`__Packages.*` copy). The second occurrence gets a `__<charId>` suffix, so
**always resolve the folder from `manifest.json → folder` instead of deriving
it from the symbol name**.

Frames are always `0001.png …` (1-based, zero padded). GIF frame 1 maps to
`0001.png`.

### Sounds

FFDec writes `<charId>_<ExportName>.<ext>`, e.g. `976_976.mp3`. The character
id is looked up in `symbols.json → export_assets`, which yields the original
library name, e.g. `ONS2_cannon_2shrt.aif`. Godot files are named after that
track stem:

```
reference/assets/sounds/976_976.mp3
  → game/assets/sounds/ONS2_cannon_2shrt.ogg
```

`game/assets/sounds/manifest.json` maps both the FFDec filename and the
original `.aif` track name to the OGG path, and lists the AS2 sound classes
recovered from `SoundPlayer.soundInit()` (e.g. `["Cannon", "Cannon01"]`).

### Shapes / images / fonts

* `shapes_svg/<charId>.svg` → `game/assets/shapes/svg/<charId>.svg`
* `game/assets/shapes/png/<charId>.png` — 2× rasterization of the SVG
* images and fonts keep their FFDec filenames (`665.png`, `1000.jpg`,
  `18_Arial.ttf`, …)

---

## 4. `symbols.json` — structural dump

Produced by `tools/swf_struct.py`. Top-level keys:

```json
{
  "swf": { "...": "signature, version, width, height, fps, frame_count" },
  "tag_counts": { "DefineSprite": 836, "PlaceObject2": 313, "...": 0 },
  "define_sprite_count": 832,
  "define_sprite_tag_count": 836,
  "duplicate_sprite_ids": [20480, 20481, 20482, 20483],
  "id_to_name": { "828": "TurretBlue", "710": "Attacker0", "20642": "__Packages.TurretManager" },
  "id_to_linkage": { "828": "turrets.TurretBlue", "710": "AttackerEngine", "20642": "TurretManager" },
  "class_linkage": { "TurretBlue": "turrets.TurretBlue", "...": "..." },
  "export_assets": { "828": "TurretBlue", "...": "..." },
  "symbol_classes": {},
  "definitions": { "818": {"type": "DefineShape"}, "...": {} },
  "sprites": { "828": { "...": "..." } }
}
```

Each sprite entry:

```json
"828": {
  "id": 828,
  "name": "TurretBlue",
  "frame_count": 1,            // declared DefineSprite frame count
  "parsed_frame_count": 1,
  "export_names": ["TurretBlue"],
  "symbol_classes": [],
  "class_linkage": "turrets.TurretBlue",
  "frames": [ [ /* placements for frame 1 */ ] ]
}
```

Each placement:

```json
{
  "depth": 51,
  "char_id": 827,
  "name": "Weapon",
  "matrix": {
    "a": 0.0, "b": -1.0, "c": 1.0, "d": 0.0,
    "tx": 0.0, "ty": 0.0,
    "scale_x": 1.0, "scale_y": 1.0,
    "rotation_deg": -90.0, "skew_deg": -90.0,
    "raw_scale_x": 0.0, "raw_scale_y": 0.0,
    "raw_rotate_skew0": -1.0, "raw_rotate_skew1": 1.0
  },
  "color_transform": null,
  "clip_depth": null
}
```

`frames` are 0-based in JSON; frame 1 is `frames[0]`. Placement state is
resolved: `PlaceObject2/3` with `Move` update the existing depth,
`RemoveObject`/`RemoveObject2` delete it, and a snapshot is emitted on every
`ShowFrame`. `clip_depth` is preserved for masks.

### Matrix convention (important)

The SWF `MATRIX` record stores **raw affine components**, not decomposed
scale/angle:

```
x' = a*x + c*y + tx
y' = b*x + d*y + ty
```

In Godot:

```gdscript
var m := Transform2D(
    Vector2(p.matrix.a, p.matrix.b),   # x axis
    Vector2(p.matrix.c, p.matrix.d),   # y axis
    Vector2(p.matrix.tx, p.matrix.ty)  # origin
)
```

The `raw_*` fields are the 16.16 fixed-point values exactly as stored.
`scale_x/scale_y`, `rotation_deg`, and `skew_deg` are convenience
decompositions (`hypot(a,b)`, `hypot(c,d)`, `atan2(b,a)`, `atan2(-c,d)`).
For the example above, the barrel is rotated −90° with unit scale.

---

## 5. Rebuilding composite sprites (turret base + legs + barrel)

`symbols.json` (and, for convenience, every sprite entry in
`game/assets/sprites/manifest.json → composite_frames`) contains the full
per-frame child graph. Example: `TurretBlue` (id 828) is composed of:

| Depth | Char id | Type | Name | Transform |
|---:|---:|---|---|---|
| 1 | 818 | DefineShape | — | identity |
| 2 | 556 | sprite (`TurretUpgradeLevels`) | `IndicateRate` | a=−0.5 b=−0.866 c=−0.866 d=0.5 |
| 16 | 556 | sprite (`TurretUpgradeLevels`) | `IndicateRange` | a=−0.5 b=0.866 c=0.866 d=0.5 |
| 30 | 556 | sprite (`TurretUpgradeLevels`) | `IndicateDamage` | a=−1 d=−1 (180°) |
| 45 | 819 | DefineShape4 | — | identity |
| 46 | 821 | sprite (`CannonLegs`) | `WeaponLegs` | identity |
| 51 | 827 | sprite (`Cannon`) | `Weapon` | a=0 b=−1 c=1 d=0 (−90°) |

Reconstruction rule:

1. Sort placements by `depth` ascending; that is the draw order.
2. Resolve `char_type == "sprite"` via `char_folder` (collision-safe) to
   `game/assets/sprites/<char_folder>/<frame>.png` (or animate at 31 fps).
3. Resolve shape types (`DefineShape*`) to
   `game/assets/shapes/png/<char_id>.png` (2×; divide by 2) or the SVG.
4. Apply the placement matrix as `Transform2D(Vector2(a,b), Vector2(c,d),
   Vector2(tx,ty))`, multiplied by the parent transform.
5. `DefineEditText`/`DefineText`/button/morph children need runtime text,
   button, or morph handling (see limitations).

For a static turret base, composition is simply:
`TurretBlue/0001.png` already contains the rendered union of all children;
use the child graph when you need independent rotation of the barrel or
upgrade indicators (the barrel is a separate `Cannon` sprite rotated at
runtime by `turrets.Turret`).

---

## 6. Known limitations

1. **GIF palette.** `sprite:gif` is limited to a 256-colour palette and 1-bit
   transparency, so anti-aliased edges and semi-transparent pixels lose
   fidelity. `sprite:png` keeps full RGBA but each frame is cropped to its
   own content bounds. For pixel-perfect art, combine the GIF canvas/placement
   with the PNG frame content.
2. **Cropped rasters / origin lost.** Both `sprite:png` and `shape:svg` are
   cropped to the content bounding box. `sprite:gif` keeps a common canvas for
   all frames but that canvas is the union of the content bounds, not the
   symbol registration point. The symbol origin (0,0) is not recorded in the
   image files. Use `symbols.json` matrices for placement, and add shape
   bounds parsing if an exact anchor is required (TODO).
3. **Empty / 1×1 sprites.** 211 of 832 `DefineSprite` symbols have no
   drawable content (class shells, controllers, empty `mx.*` components); they
   get a Godot folder but `frame_count: 0` and no GIF. Another 239 sprites
   export as a single 1×1 transparent frame — these are also class/controller
   placeholders, not artwork.
4. **Text is not rasterized.** `DefineText`, `DefineText2`, and
   `DefineEditText` (114 edit-text fields) are not exported as images; they
   must be rendered with the embedded fonts or replaced by Godot `Label`/
   `LineEdit` nodes. Composite placements referencing them have
   `char_type: "DefineText"` / `"DefineEditText"`.
5. **Morph shapes are not exported.** `decompile.sh` exports `shape:svg`
   (`DefineShape*`), not `morphshape:svg`. 16 morph shapes (241 composite
   placements) are therefore missing from `game/assets/shapes`. Add a
   `morphshape` export if morph animations are needed.
6. **Buttons.** `buttons_png/` contains 20 rendered state sheets, not a
   per-character button atlas. Six composite placements reference
   `DefineButton2`; map them to the matching `buttons_png` file manually.
7. **Degenerate line shapes.** Three shapes have a zero width or height
   (`344.svg`, `481.svg`, `553.svg` — 1-D lines). ImageMagick cannot render a
   zero-size canvas, so `build_assets.py` clamps the missing dimension to 1 px
   in a temporary copy for rasterization. The original SVG is preserved.
8. **Empty SoundStream.** `-1.wav` is a 44-byte header-only stream. It is
   converted to a 0.1 s silent OGG (`sound_stream.ogg`, `placeholder: true`)
   so Godot imports cleanly.
9. **Sound decoding.** FFDec decodes the AS2 library sounds to MP3; Godot
   consumes Vorbis. Bitrate is VBR q4 (~128 kbps), mono/stereo preserved.
10. **Frame-count expectations.** The actual SWF declares **Cannon = 20
    frames** and **Attacker0 = 9 frames**; both FFDec and `swf_struct.py`
    agree. Any older note mentioning 10/2 frames does not match this
    2.1 `_playr` SWF.
11. **Class linkage.** `classes` are recovered from
    `Object.registerClass("Symbol", eval("pkg.Class"))` / bare identifiers.
    612 sprites have a linkage; class-only exports such as
    `__Packages.TurretManager` are normalised to `TurretManager`.

---

## 7. Verification checklist

```bash
python3 tools/swf_struct.py
# DefineSprite tags: 832 (unique ids, 4 duplicate ids)
# Sprites dumped: 832 (612 with class linkage)
# ExportAssets: 808

python3 tools/build_assets.py
# sprites: 832 folders, 1319 frames
# sounds: 43
# fonts: 11
# images: 12
# shapes: 318 svg, 318 png

# Spot checks
identify -format '%wx%h\n' game/assets/sprites/Cannon/0001.png        # 55x11
identify -format '%wx%h\n' game/assets/sprites/TurretBlue/0001.png    # 44x69
identify -format '%wx%h\n' game/assets/sprites/PlayerBase/0001.png    # 126x83

python3 - <<'PY'
import json
m = json.load(open("game/assets/sprites/manifest.json"))
by = {e["name"]: e for e in m["sprites"]}
for n in ("Cannon", "Attacker0", "TurretBlue", "PlayerBase", "CannonLegs"):
    e = by[n]
    print(n, e["char_id"], e["frame_count"], f'{e["width"]}x{e["height"]}',
          e["class_linkage"])
PY
```

Expected: `Cannon 827 20 55x11 None`, `Attacker0 710 9 23x28 AttackerEngine`,
`TurretBlue 828 1 44x69 turrets.TurretBlue`, `PlayerBase 254 1 126x83
PlayerBase`, `CannonLegs 821 1 25x24 None`.

---

## 8. Source maps used by the port

| Concept | Source |
|---|---|
| Symbol name ↔ character id | `reference/assets/symbols.csv`, `symbols.json` |
| Sprite graph / matrices | `symbols.json → sprites[id].frames` |
| Class linkage | `symbols.json → class_linkage` and `sprites[id].class_linkage` |
| Character type (shape/text/sound/font/button) | `symbols.json → definitions` |
| Sound class → file | `reference/as2/**/SoundPlayer.as`, `soundInit()` |
| Turret part names | `reference/as2/__Packages/turrets/Turret*.as` |
| Frame/canvas size | sprite GIF header / `manifest.json` |
