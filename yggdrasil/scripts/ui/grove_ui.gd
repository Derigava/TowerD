extends RefCounted
## S7 · Hand-painted grove interface built from the Luna console kit.
##
## Two sources, one language:
##   * assets/grove/glade.png  — the field itself (mossy glade between waterfalls).
##     Drawn ONCE across the whole band between the top bar and the shop bar, in
##     full width, waterfalls kept at the extreme left/right edges: no tiling,
##     no repeated grass squares, no seam. The board grid and the road are drawn
##     on top, at their unchanged coordinates.
##   * assets/grove/{rail,shelf,active,normal,crest,scroll}.png — the console kit
##     cut with a 2 px bleed: matte navy panel, honey gold, carved wood.
##
## PNGs are loaded like painted_ui.gd: Image.load_from_file + a static cache, so
## nothing depends on the Godot import pass. Plates are PREPARED per on-screen
## height (aspect kept), and the nine-slice margins equal the real carved end
## caps, so the ornament ends never smear and live text always sits on the flat
## navy middle.

const DIR := "res://assets/grove/"

const GLADE := "glade"
const RAIL := "rail"
const SHELF := "shelf"
const ACTIVE := "active"
const NORMAL := "normal"
const CREST := "crest"
const SCROLL := "scroll"

## Cut widgets; the field illustration is opaque and is not nine-sliced.
const PLATES: Array = [RAIL, SHELF, ACTIVE, NORMAL, CREST, SCROLL]

## Fraction of the prepared plate width taken by one carved end cap (the gold
## leaves and the ivory frame). The middle between the caps is what stretches.
const CAP_FRAC := {
	RAIL: 0.15,
	SHELF: 0.11,
	ACTIVE: 0.17,
	NORMAL: 0.17,
	CREST: 0.16,
	SCROLL: 0.13,
}

## Height band a plate is prepared for, so a 26 px tool chip does not decode a
## 700 px atlas cut at full size.
const MIN_H := 16
const MAX_H := 260

static var _images: Dictionary = {}      # name -> Image (raw cut, 2 px bleed)
static var _textures: Dictionary = {}    # name -> ImageTexture (raw)
static var _plates: Dictionary = {}      # "name@h" -> ImageTexture (prepared)
static var _boxes: Dictionary = {}       # "name@h@tint@pad" -> StyleBoxTexture


static func abs_path(name: String) -> String:
	return ProjectSettings.globalize_path(DIR + name + ".png")


static func exists(name: String) -> bool:
	return ResourceLoader.exists(DIR + name + ".png") or FileAccess.file_exists(abs_path(name))


## Raw cut, decoded once. Null when the file is absent (the UI then keeps the
## flat world_theme fallback).
static func image(name: String) -> Image:
	if _images.has(name):
		return _images[name]
	var img: Image = null
	var path := DIR + name + ".png"
	if ResourceLoader.exists(path):
		img = load(path).get_image()
	elif FileAccess.file_exists(path):
		img = Image.load_from_file(path)
		if img != null and img.is_empty():
			img = null
	_images[name] = img
	return img


static func texture(name: String) -> Texture2D:
	if _textures.has(name):
		return _textures[name]
	var tex: Texture2D = null
	var img := image(name)
	if img != null:
		tex = ImageTexture.create_from_image(img)
	_textures[name] = tex
	return tex


## The plate resampled to `height` px with its aspect kept: the carved caps are
## then drawn 1:1 and only the middle band stretches with the control width.
static func prepared(name: String, height: float) -> Texture2D:
	var h := clampi(int(round(height)), MIN_H, MAX_H)
	var key := "%s@%d" % [name, h]
	if _plates.has(key):
		return _plates[key]
	var src := image(name)
	var tex: Texture2D = null
	if src != null:
		var scale := float(h) / float(maxi(1, src.get_height()))
		var w := maxi(8, int(round(float(src.get_width()) * scale)))
		var out := src.duplicate()
		out.convert(Image.FORMAT_RGBA8)
		out.resize(w, h, Image.INTERPOLATE_BILINEAR)
		tex = ImageTexture.create_from_image(out)
	_plates[key] = tex
	return tex


## A nine-slice plate for `name`. `content_pad` is the extra inset that keeps a
## label off the carved cap; by default the cap width plus 4 px.
static func box(name: String, height: float, tint: Color = Color.WHITE,
		content_pad: Vector2 = Vector2(-1, 2)) -> StyleBoxTexture:
	var h := clampi(int(round(height)), MIN_H, MAX_H)
	var key := "%s@%d@%s@%s" % [name, h, str(tint), str(content_pad)]
	if _boxes.has(key):
		return _boxes[key]
	var tex := prepared(name, h)
	var sb: StyleBoxTexture = null
	if tex != null:
		var cap := int(round(float(tex.get_width()) * float(CAP_FRAC.get(name, 0.15))))
		cap = clampi(cap, 4, maxi(4, tex.get_width() / 2 - 2))
		var v_margin := maxi(2, int(round(float(h) * 0.05)))
		sb = StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = cap
		sb.texture_margin_right = cap
		sb.texture_margin_top = v_margin
		sb.texture_margin_bottom = v_margin
		sb.modulate_color = tint
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		var pad := content_pad
		if pad.x < 0.0:
			pad = Vector2(cap + 2.0, 2.0)
		sb.content_margin_left = pad.x
		sb.content_margin_right = pad.x
		sb.content_margin_top = pad.y
		sb.content_margin_bottom = pad.y
	_boxes[key] = sb
	return sb


## Core width of a plate at `height` (cap + a readable middle): used by callers
## that must not shrink a shop card below its own label.
static func min_width(name: String, height: float) -> float:
	var tex := prepared(name, height)
	if tex == null:
		return 0.0
	var cap := float(tex.get_width()) * float(CAP_FRAC.get(name, 0.15))
	return cap * 2.0 + 34.0


# =========================================================================
# direct drawing (HUD canvas)
# =========================================================================
## The field: the whole glade illustration once, across the full band. Full
## width (all side space included), waterfalls untouched, no tiling, no seams.
static func field(ci: CanvasItem, rect: Rect2, tint: Color = Color.WHITE) -> bool:
	var tex := texture(GLADE)
	if tex == null:
		return false
	ci.draw_texture_rect(tex, rect, false, tint)
	return true


## The crest / heraldic emblem, aspect kept, inside `rect` (centred).
static func crest(ci: CanvasItem, rect: Rect2, tint: Color = Color.WHITE) -> bool:
	return _fit(ci, CREST, rect, tint)


## The shelf: a shared plinth. It keeps its own aspect and is never stretched
## across a label — the caller centres it and draws the cards on its top.
static func shelf(ci: CanvasItem, rect: Rect2, tint: Color = Color.WHITE) -> bool:
	return _fit(ci, SHELF, rect, tint)


static func _fit(ci: CanvasItem, name: String, rect: Rect2,
		tint: Color = Color.WHITE) -> bool:
	var tex := texture(name)
	if tex == null:
		return false
	var s := tex.get_size()
	if s.x <= 0.0 or s.y <= 0.0:
		return false
	var sc := minf(rect.size.x / s.x, rect.size.y / s.y)
	if sc <= 0.0:
		return false
	var d := Vector2(s.x * sc, s.y * sc)
	var r := Rect2(rect.position + (rect.size - d) * 0.5, d)
	ci.draw_texture_rect(tex, r, false, tint)
	return true


## Natural size of a widget scaled to `height` (aspect kept).
static func size_at(name: String, height: float) -> Vector2:
	var tex := texture(name)
	if tex == null:
		return Vector2.ZERO
	var s := tex.get_size()
	return Vector2(s.x * (height / maxf(1.0, s.y)), height)
