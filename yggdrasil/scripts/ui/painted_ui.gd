extends RefCounted
## S6 · Hand-painted interface skin cut from the Luna atlas.
##
## The atlas (assets/interface/*.png) is NOT imported as a Godot resource: the
## files are loaded at runtime with Image.load_from_file, exactly like the shop
## icons in hud.gd (_shop_icon). One cache holds the decoded images and one holds
## the prepared nine-slice plates, so a screen costs a single decode per widget.
##
## The cut PNGs are hollow ornamental frames several hundred pixels wide: drawn
## as-is their corner band is 50-70 px and the horizontal/vertical gold bands
## cross the labels. So each cut is PREPARED once into a compact plate: the
## corner band is resampled to CORNER px, the edge strips keep the gold art, and
## the middle is filled with an even opaque pine colour. The nine-slice margins
## then equal the real on-screen corner size (10-14 px for panels, 2-3 px for
## compact buttons), the plate never inflates a control's minimum size, and live
## text always sits on a flat, opaque, dark middle.

const DIR := "res://assets/interface/"

## Six cut widgets + the full-bleed menu illustration.
const PANEL := "panel"    # dialog / HUD plates
const BAR := "bar"        # long HUD slab, gold edge bands
const BUTTON := "button"  # raised button, idle
const ACTIVE := "active"  # the same button lit, cyan crystal ends
const CARD := "card"      # shop purchase card
const TAB := "tab"        # recessed tab, inactive
const GROVE := "grove"    # menu illustration (opaque, no alpha)
const NAMES: Array = [PANEL, BAR, BUTTON, ACTIVE, CARD, TAB, GROVE]

## Corner band of each source widget, in atlas pixels, measured from the cut PNGs.
const SRC_MARGIN := {
	PANEL: Vector4(104, 66, 104, 66),    # left, top, right, bottom
	BAR: Vector4(72, 34, 72, 34),
	BUTTON: Vector4(104, 46, 104, 46),
	ACTIVE: Vector4(100, 46, 100, 46),
	CARD: Vector4(98, 46, 98, 46),
	TAB: Vector4(96, 46, 96, 46),
}

## Real on-screen corner size of the prepared plate, in pixels. Panels stay in
## the 10-14 px band; compact buttons keep a 2-3 px edge so the plate reads as a
## thin carved border and never squeezes the label.
const CORNER := {
	PANEL: Vector2i(12, 12),
	BAR: Vector2i(6, 5),
	BUTTON: Vector2i(3, 3),
	ACTIVE: Vector2i(3, 3),
	CARD: Vector2i(10, 8),
	TAB: Vector2i(8, 6),
}

## Even, opaque middle of every plate: the atlas frame is hollow, the UI needs a
## quiet surface for live text (gold on gold was unreadable).
const PLATE_FILL := {
	PANEL: Color(0.043, 0.086, 0.067),
	BAR: Color(0.031, 0.063, 0.051),
	BUTTON: Color(0.067, 0.118, 0.094),
	ACTIVE: Color(0.055, 0.145, 0.129),
	CARD: Color(0.055, 0.102, 0.078),
	TAB: Color(0.051, 0.094, 0.074),
}

## Width/height of the stretchable middle band of the prepared texture.
const EDGE_MID := {PANEL: 8, BAR: 6, BUTTON: 4, ACTIVE: 4, CARD: 6, TAB: 6}

static var _images: Dictionary = {}     # name -> Image (raw cut)
static var _textures: Dictionary = {}   # name -> ImageTexture (prepared plate)
static var _margins: Dictionary = {}    # name -> Vector4 (real corner px)


static func abs_path(name: String) -> String:
	return ProjectSettings.globalize_path(DIR + name + ".png")


static func exists(name: String) -> bool:
	return ResourceLoader.exists(DIR + name + ".png") or FileAccess.file_exists(abs_path(name))


## Decoded atlas cut, cached. Null when the file is missing (UI then falls back
## to the flat StyleBoxFlat language in world_theme.gd).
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


## Compose the compact plate: corners resampled to CORNER, edge strips kept from
## the atlas, middle filled with an even opaque colour. Cached per widget.
static func prepared(name: String) -> Image:
	var key := "%s@plate" % name
	if _images.has(key):
		return _images[key]
	var src: Image = image(name)
	var out: Image = null
	if src != null and CORNER.has(name):
		var c: Vector2i = CORNER[name]
		var mid: int = int(EDGE_MID.get(name, 6))
		var w := c.x * 2 + mid
		var h := c.y * 2 + mid
		out = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		out.fill(PLATE_FILL.get(name, Color(0.05, 0.10, 0.08)))
		var m: Vector4 = SRC_MARGIN[name]
		var sw := src.get_width()
		var sh := src.get_height()
		var il: int = clampi(int(m.x), 1, maxi(1, sw / 2))
		var it: int = clampi(int(m.y), 1, maxi(1, sh / 2))
		var ir: int = clampi(int(m.z), 1, maxi(1, sw / 2))
		var ib: int = clampi(int(m.w), 1, maxi(1, sh / 2))
		var mx := maxi(1, sw - il - ir)
		var my := maxi(1, sh - it - ib)
		# four corners
		_blit(out, src, Rect2i(0, 0, il, it), Vector2i(0, 0), c)
		_blit(out, src, Rect2i(sw - ir, 0, ir, it), Vector2i(c.x + mid, 0), c)
		_blit(out, src, Rect2i(0, sh - ib, il, ib), Vector2i(0, c.y + mid), c)
		_blit(out, src, Rect2i(sw - ir, sh - ib, ir, ib),
			Vector2i(c.x + mid, c.y + mid), c)
		# four edges
		_blit(out, src, Rect2i(il, 0, mx, it), Vector2i(c.x, 0), Vector2i(mid, c.y))
		_blit(out, src, Rect2i(il, sh - ib, mx, ib), Vector2i(c.x, c.y + mid),
			Vector2i(mid, c.y))
		_blit(out, src, Rect2i(0, it, il, my), Vector2i(0, c.y), Vector2i(c.x, mid))
		_blit(out, src, Rect2i(sw - ir, it, ir, my), Vector2i(c.x + mid, c.y),
			Vector2i(c.x, mid))
		# the plate is opaque everywhere: a hollow middle is exactly the defect
		for y in range(h):
			for x in range(w):
				var px := out.get_pixel(x, y)
				if px.a < 1.0:
					out.set_pixel(x, y, Color(px.r, px.g, px.b, 1.0))
	_images[key] = out
	return out


static func _blit(dst: Image, src: Image, srect: Rect2i, dpos: Vector2i,
		dsize: Vector2i) -> void:
	if srect.size.x <= 0 or srect.size.y <= 0 or dsize.x <= 0 or dsize.y <= 0:
		return
	if srect.position.x < 0 or srect.position.y < 0:
		return
	if srect.end.x > src.get_width() or srect.end.y > src.get_height():
		return
	var part := src.get_region(srect)
	if part == null or part.is_empty():
		return
	if part.get_size() != dsize:
		part.resize(dsize.x, dsize.y, Image.INTERPOLATE_BILINEAR)
	dst.blend_rect(part, Rect2i(Vector2i.ZERO, dsize), dpos)


## Texture for the illustration (grove, full size) or the prepared plate.
static func texture(name: String, height: float = 0.0) -> Texture2D:
	if _textures.has(name):
		return _textures[name]
	var tex: Texture2D = null
	if name == GROVE:
		var g: Image = image(name)
		if g != null:
			tex = ImageTexture.create_from_image(g)
	else:
		var p: Image = prepared(name)
		if p != null:
			tex = ImageTexture.create_from_image(p)
	_textures[name] = tex
	return tex


## Nine-slice margins for the widget: the REAL corner size of the prepared
## plate (texture pixels are drawn 1:1), independent of the control height.
static func margins(name: String, height: float = 0.0) -> Vector4:
	if _margins.has(name):
		return _margins[name]
	var c: Vector2i = CORNER.get(name, Vector2i(4, 4))
	var v := Vector4(c.x, c.y, c.x, c.y)
	_margins[name] = v
	return v


## A StyleBoxTexture for `name`, tinted with `tint` (states are the same painted
## plate lit or dimmed, never a different flat colour). `content_pad` keeps a
## dark margin around the whole label so text never touches the gold edge.
static func box(name: String, height: float, tint: Color = Color.WHITE,
		content_pad: Vector2 = Vector2(10, 3)) -> StyleBoxTexture:
	var tex := texture(name, height)
	if tex == null:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	var m := margins(name, height)
	sb.texture_margin_left = m.x
	sb.texture_margin_top = m.y
	sb.texture_margin_right = m.z
	sb.texture_margin_bottom = m.w
	sb.modulate_color = tint
	sb.content_margin_left = content_pad.x
	sb.content_margin_right = content_pad.x
	sb.content_margin_top = content_pad.y
	sb.content_margin_bottom = content_pad.y
	# Stretchable bands: text sits on the quiet opaque middle, the gold art
	# stays on the 2-3 px (buttons) or 10-14 px (panels) edge.
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


## Draw a painted plate straight on a canvas (HUD bars, chips).
static func draw_box(ci: CanvasItem, name: String, rect: Rect2,
		tint: Color = Color.WHITE, height_hint: float = 0.0) -> bool:
	var h := height_hint if height_hint > 0.0 else rect.size.y
	var sb := box(name, h, tint)
	if sb == null:
		return false
	ci.draw_style_box(sb, rect)
	return true


## Full-bleed illustration as a texture (opaque RGB PNG).
static func grove() -> Texture2D:
	return texture(GROVE, -1.0)
