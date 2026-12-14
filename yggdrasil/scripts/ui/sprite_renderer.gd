extends RefCounted
## Sprite renderer (Phase B integration). Loads and caches the integrated sprites
## (towers, enemies, Yggdrasil, rift, Chrono portals) and exposes draw-ready data:
## texture + destination Rect2 + source Rect2, so hud.gd can call
## draw_texture_rect() in its _draw() pass. All pivot/scale values come from the
## art hand-off notes (WAVE01.md / WAVE02.md / WAVE02_CHRONO.md / animations.json).
##
## Pure presentation: never touches the sim, never mutates balance.

const SPRITES := preload("res://scripts/ui/asset_gallery.gd").SPRITES

# Tower pivots (px from top-left of the 512-wide source). Bottom support point.
const TOWER_PIVOT: Dictionary = {
	"turret": Vector2(256, 491), "laser": Vector2(294, 469), "rocket": Vector2(268, 476),
	"tentacles": Vector2(258, 470), "link": Vector2(256, 491), "curse": Vector2(258, 476),
	"fire": Vector2(222, 470), "cold": Vector2(258, 491), "electric": Vector2(260, 476),
	"slow": Vector2(256, 496), "portal": Vector2(266, 477), "haste": Vector2(293, 494),
	"roots": Vector2(258, 494), "seeds": Vector2(256, 496), "collector": Vector2(257, 477),
	"poison": Vector2(221, 494), "expander": Vector2(257, 496), "transmute": Vector2(260, 477),
}

# Tower source width (px) — all wave sprites are 512 wide; height varies per sheet.
const TOWER_SRC_W := 512.0

# Enemy static sprites: id -> {texture key, pivot px, target height in cells}.
const ENEMY_STATIC: Dictionary = {
	"small": {"key": "enemy.small", "pivot": Vector2(275, 290), "cells": 0.55},
	"medium": {"key": "enemy.medium", "pivot": Vector2(378, 397), "cells": 0.65},
	"large": {"key": "enemy.large", "pivot": Vector2(528, 600), "cells": 0.78},
}

# Chrono portal sprites (WAVE02_CHRONO.md): id -> {key, scale (cells per px)}.
const RIFT_SCALE: Dictionary = {
	"entry": {"key": "rift.entry", "cells_per_px": 0.16 / 1.0},
	"exit": {"key": "rift.exit", "cells_per_px": 0.16 / 1.0},
	"device": {"key": "rift.device", "cells_per_px": 0.23 / 1.0},
}

var _cache: Dictionary = {}

## Texture for a manifest id, cached. null when absent.
func tex(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var path: String = String(SPRITES.get(id, ""))
	var t: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		t = load(path)
	_cache[id] = t
	return t

## Destination + source rect to draw a tower sprite anchored at `center` (screen px,
## cell centre) so the bottom support point sits on the cell floor. Empty dict when
## the sprite is missing (caller falls back to procedural).
func tower_draw(id: String, center: Vector2, cell_px: float) -> Dictionary:
	var t := tex("tower." + id)
	if t == null:
		return {}
	var src_size: Vector2 = t.get_size()
	if src_size.x <= 0.0:
		return {}
	var scale := cell_px / TOWER_SRC_W
	var pivot: Vector2 = TOWER_PIVOT.get(id, Vector2(256, src_size.y))
	var w := src_size.x * scale
	var h := src_size.y * scale
	# anchor: the pivot lands at the cell centre; the sprite sits above the floor.
	var pos := Vector2(center.x - pivot.x * scale, center.y - pivot.y * scale)
	return {"texture": t, "rect": Rect2(pos, Vector2(w, h))}


## Draw data for the motion-atlas walk clip of a form (small/medium/large).
## `t` is an animation clock (seconds); `dir` picks the facing row (e/s/n/w).
## Returns the current frame's source rect + pivot (frame size is 256×256).
func enemy_walk_frame(form: String, t: float, dir: String = "e") -> Dictionary:
	var id := "enemy." + form + "_motion"
	var tex := tex(id)
	if tex == null:
		return {}
	var fps: float = {"small": 12.0, "medium": 10.0, "large": 8.0}.get(form, 10.0)
	var frame := int(floor(t * fps)) % 6
	var fw := 256.0
	var fx := float(frame) * fw
	var fy := 0.0  # row for the facing direction
	match dir:
		"s":
			fy = fw * 1.0
		"n":
			fy = fw * 2.0
		"w":
			fy = fw * 3.0
		_:
			fy = 0.0  # east
	return {"texture": tex, "src": Rect2(fx, fy, fw, fw), "pivot": Vector2(128, 220), "frame_w": fw}


## Draw data for the death clip of a form (row 5, 6 frames, no loop). `t` is the
## elapsed seconds since death; returns the current frame + the clip duration.
func enemy_death_frame(form: String, t: float) -> Dictionary:
	var id := "enemy." + form + "_motion"
	var tex := tex(id)
	if tex == null:
		return {}
	var fps: float = {"small": 9.0, "medium": 8.0, "large": 7.0}.get(form, 8.0)
	var idx := mini(5, int(floor(t * fps)))
	var fw := 256.0
	return {
		"texture": tex,
		"src": Rect2(float(idx) * fw, 5.0 * fw, fw, fw),
		"pivot": Vector2(128, 220),
		"frame_w": fw,
		"duration": 6.0 / fps,
	}


## Draw data for the hit clip (row 4, columns 4–5, 2 frames, no loop). `t` is the
## elapsed seconds since the hit; returns the current frame (0 or 1).
func enemy_hit_frame(form: String, t: float) -> Dictionary:
	var id := "enemy." + form + "_motion"
	var tex := tex(id)
	if tex == null:
		return {}
	var idx := mini(1, int(floor(t * 12.0)))
	var fw := 256.0
	return {
		"texture": tex,
		"src": Rect2((4.0 + float(idx)) * fw, 4.0 * fw, fw, fw),
		"pivot": Vector2(128, 220),
		"frame_w": fw,
	}


# Road ids arrive in two vocabularies: the road geometry (scripts/ui/road_layout.gd)
# emits `turn_NE` / `cross_4`, while AssetGallery.SPRITES holds `road.turn_ne` /
# `road.cross`. ROAD_ALIASES + road_key() are the ONE place that folds a road id
# into its gallery key, so a naming difference can never silently drop a texture
# (that used to paint the procedural fallback square on every corner of the road).
const ROAD_ALIASES: Dictionary = {
	"cross_4": "cross",  # sprite file is road_cross_4.png, the gallery id is road.cross
}

# --- environment / scenery ---------------------------------------------------

## Scenery sprites are 1536×1024 frames with transparent padding, but the size that
## matters on the board is the VISIBLE (opaque) part. These boxes are measured from
## the art (>10% alpha) and are the only place that knows about that padding:
##   * the tree fills its frame (1536×1024), so frame == content;
##   * the rift sits inset (x 203…1291, y 14…938) inside its frame.
## `tests/scenery_fit_test.gd` re-measures the real pixels, so art that drifts from
## these numbers fails the gate instead of silently resizing the scenery.
const SCENERY_CONTENT: Dictionary = {
	"yggdrasil.base": Rect2(0, 0, 1536, 1024),
	"rift.chaos": Rect2(203, 14, 1088, 924),
}

## Visible width of the scenery on the board, in cells. The tree is a landmark but
## must leave the board buildable: 7 cells (the old value) was wider than the
## screen margin around the 15×7 board — it was cut by the frame edges and covered
## buildable cells. 2.2 keeps a readable crown inside the last road cell's
## neighbourhood; 1.7 keeps the portal smaller than the cell pair it feeds.
## Both fit inside the board band on every map, entrances/exits all being on the
## board edge (see tests/scenery_fit_test.gd).
const YGG_VISIBLE_CELLS := 2.2
const RIFT_VISIBLE_CELLS := 1.7

## Base contact point (px in the 1536×1024 source) — the art hand-off pivot: the
## trunk foot of the tree / the stone foot of the rift. It is what lands on the cell
## centre, so the sprite stands ON the road instead of floating over it.
const YGG_PIVOT := Vector2(985, 755)
const RIFT_PIVOT := Vector2(1200, 815)


## Scale + destination rect for a scenery sprite: the VISIBLE art is exactly
## `cells` cells wide (uniform scale, so the aspect ratio is the source's), and its
## base point `pivot` lands on `center`. Returns {} when the texture is missing.
## Extra keys `base` (screen px) and `pivot` (source px) are for tests/diagnostics;
## `hud.gd` draws with `texture` + `rect` only.
func _scenery_draw(id: String, center: Vector2, cell_px: float, cells: float, pivot: Vector2) -> Dictionary:
	var t := tex(id)
	if t == null:
		return {}
	var s := t.get_size()
	if s.x <= 0.0 or s.y <= 0.0 or cell_px <= 0.0:
		return {}
	var content: Rect2 = SCENERY_CONTENT.get(id, Rect2(Vector2.ZERO, s))
	# Art swapped under us (content box bigger than the frame)? Use the whole frame.
	if content.size.x <= 0.0 or content.end.x > s.x + 0.5 or content.end.y > s.y + 0.5:
		content = Rect2(Vector2.ZERO, s)
	var scale := (cell_px * cells) / content.size.x
	var pos := Vector2(center.x - pivot.x * scale, center.y - pivot.y * scale)
	return {
		"texture": t,
		"rect": Rect2(pos, s * scale),
		# the base point as DRAWN (derived from rect + pivot, not echoed from the
		# argument) — this is what the gate checks lands on the cell centre.
		"base": pos + pivot * scale,
		"pivot": pivot,
	}

## The board-background texture (twilight forest ground), stretched to `rect`.
func environment_draw(rect: Rect2) -> Dictionary:
	var t := tex("environment.ground")
	if t == null:
		return {}
	return {"texture": t, "rect": rect}


## The Yggdrasil tree sprite anchored so its base sits at `center` (end-of-route).
func yggdrasil_draw(center: Vector2, cell_px: float) -> Dictionary:
	return _scenery_draw("yggdrasil.base", center, cell_px, YGG_VISIBLE_CELLS, YGG_PIVOT)


## The chaos-rift sprite at the start of the route, base at `center`.
func rift_draw(center: Vector2, cell_px: float) -> Dictionary:
	return _scenery_draw("rift.chaos", center, cell_px, RIFT_VISIBLE_CELLS, RIFT_PIVOT)


## Gallery key suffix for a road tile id: `turn_NE` -> `turn_ne`, `cross_4` ->
## `cross`. Case, dashes, spaces and a `road.` prefix are tolerated (the HUD and
## the geometry name the same tile differently). Anything unknown is returned
## lowercased, so `road_draw` still yields the procedural fallback for it.
func road_key(kind: String) -> String:
	var k := kind.strip_edges().to_lower()
	k = k.replace("-", "_").replace(" ", "_")
	if k.begins_with("road."):
		k = k.substr(5)
	return String(ROAD_ALIASES.get(k, k))


## Road tile draw data. `kind` is one of horizontal/vertical/turn_NE/.../cross_4
## (any spelling road_key() accepts); empty dict when the sprite is missing.
func road_draw(kind: String, center: Vector2, cell_px: float) -> Dictionary:
	var t := tex("road." + road_key(kind))
	if t == null:
		return {}
	var s := t.get_size()
	if s.x <= 0.0:
		return {}
	var scale := cell_px / s.x
	return {"texture": t, "rect": Rect2(center - s * scale * 0.5, s * scale)}


## Pick the road tile kind for a path cell given its incoming and outgoing unit
## directions (Vector2i, one axis non-zero). Returns "" for a corner we can't map.
func road_kind(dir_in: Vector2i, dir_out: Vector2i) -> String:
	if dir_in == dir_out:
		return "horizontal" if dir_in.x != 0 else "vertical"
	# a turn: combine the reverse of dir_in with dir_out
	var a := dir_in * -1
	var b := dir_out
	var n: bool = a == Vector2i(0, -1) or b == Vector2i(0, -1)
	var s: bool = a == Vector2i(0, 1) or b == Vector2i(0, 1)
	var e: bool = a == Vector2i(1, 0) or b == Vector2i(1, 0)
	var w: bool = a == Vector2i(-1, 0) or b == Vector2i(-1, 0)
	if n and e:
		return "turn_NE"
	if n and w:
		return "turn_NW"
	if s and e:
		return "turn_SE"
	if s and w:
		return "turn_SW"
	return ""
