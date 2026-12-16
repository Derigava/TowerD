extends RefCounted
## Northern-fantasy visual language shared by the Yggdrasil interface.
##
## One source for the HUD (scripts/hud.gd), the overlays (menu_overlay.gd) and the
## widget kit (ui_kit.gd): deep pine surfaces, thin gold incisions, ivory
## active states, material written in gold, and health / wave kept apart.
## Palettes and widgets live here so a new screen cannot drift from the game;
## the fonts stay with the kit (Yggdrasil Ash / Text / Mono) untouched.

# --- surfaces: deep pine forest, not neutral slate -------------------------
const C_PINE_DEEP := Color("08151b")   # window / board background
# S7: the command bar and the shop are a matte deep-navy console (honey gold and
# carved wood on top of it), so the working chrome reads as one painted object
# instead of a row of framed buttons. The pine constants stay for the board.
const C_NAVY_DEEP := Color("1c1914")   # bars / menu veil
const C_NAVY      := Color("2b251f")   # raised navy plate
const C_NAVY_2    := Color("423329")   # navy control surface
const C_PINE      := Color("0f202c")   # raised panel
const C_PINE_2    := Color("172d3a")   # control surface
const C_PINE_3    := Color("213d48")   # control hover / active plate
const C_GRID      := Color("675338")   # hairlines between surfaces

# --- incisions: thin gold, the only decorative line colour ----------------
const C_GOLD      := Color("f6d696")   # headings, ornament
const C_GOLD_DIM  := Color("867657")   # hairline, ornament shadow

# --- active states: ivory ---------------------------------------------
const C_TURQ      := Color("ffe7c9")
const C_TURQ_DEEP := Color("60502f")

# --- inks -----------------------------------------------------------------
const C_PAPER     := Color("f7efde")
const C_MUTED     := Color("c6bba3")
const C_MATTER    := Color("ffd482")   # material, in gold
const C_HEALTH    := Color("b8cb88")   # integrity, green of the tree
const C_WAVE      := Color("bbc5d9")   # the wave, its own blue
const C_ENEMY     := Color("f0a38b")
const C_OK        := Color("b8ff2c")   # valid-link brand green (unchanged)
const C_DANGER    := Color("e2705f")

const PAD := 12.0
const RADIUS := 10

## S6: the painted plates cut from the Luna atlas. StyleBoxes prefer them; the
## flat StyleBoxFlat widgets stay as the fallback when the PNGs are absent.
const Painted := preload("res://scripts/ui/painted_ui.gd")
## S7: the console kit + the glade field, cut from the same painted atlas.
const Grove := preload("res://scripts/ui/grove_ui.gd")


# =========================================================================
# widgets
# =========================================================================
static func _sb(bg: Color, border: Color, radius: int = RADIUS, bw: int = 1,
		margin: int = 8, glow: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	if glow.a > 0.0:
		sb.shadow_color = glow
		sb.shadow_size = 6
	return sb


# A single scalable surface for the entire interface. The corners and rim
# keep their pixel size when a label expands or a panel is resized.
static var _surfaces := {}

static var _wood: Image

# Reuse the same growth rings at control scale. Keep gold corners off the type.
static func wood() -> Image:
	if _wood == null:
		_wood = ASH.get_image().get_region(Rect2i(260,260,700,350))
		_wood.resize(144,48,Image.INTERPOLATE_LANCZOS)
	return _wood

static func surface(fill: Color,edge: Color,pad: Vector2 = Vector2(8,3),r: int = 7) -> StyleBoxTexture:
	var key := [fill,edge,r]
	if not _surfaces.has(key):
		var grain := wood()
		var img := Image.create(144,48,false,Image.FORMAT_RGBA8)
		for y in 48:
			for x in 144:
				var q := (Vector2(x,y)-Vector2(71.5,23.5)).abs()-Vector2(71.5-r,23.5-r)
				var dist := q.max(Vector2.ZERO).dot(Vector2.ONE)+minf(maxf(q.x,q.y),0)-r
				var ridge := grain.get_pixel(x,y).g-grain.get_pixel(x,clampi(y-2,0,47)).g
				var light := clampf(1.11-y*0.004+ridge*3.5,0.72,1.25)
				var c := Color(fill.r*light,fill.g*light,fill.b*light,fill.a)
				c = c.lerp(edge,clampf(dist+1.45,0,1))
				c.a *= clampf(0.52-dist,0,1)
				img.set_pixel(x,y,c)
		_surfaces[key] = ImageTexture.create_from_image(img)
	var box := StyleBoxTexture.new()
	box.texture = _surfaces[key]
	box.set_texture_margin_all(r+2)
	box.content_margin_left = pad.x
	box.content_margin_right = pad.x
	box.content_margin_top = pad.y
	box.content_margin_bottom = pad.y
	return box

const ASH := preload("res://assets/ash_panel.png")
static var _frames := {}

static var _panel_cache: Dictionary = {}

static func panel_style(active: bool = false, height: float = 150.0) -> StyleBox:
	var side := 192 if height < 110 else (256 if height < 220 else 340)
	var ckey := "%s:%d" % [str(active), side]
	if _panel_cache.has(ckey):
		return _panel_cache[ckey]
	if not _frames.has(side):
		var grain := ASH.get_image()
		grain.resize(side,side,Image.INTERPOLATE_LANCZOS)
		for y in side:
			for x in side:
				var pixel := grain.get_pixel(x,y)
				var l := pixel.g*0.84+pixel.r*0.16
				var timber := Color(l*1.24,l*0.96,l*0.69,pixel.a)
				grain.set_pixel(x,y,timber.lerp(pixel,smoothstep(0.18,0.55,pixel.r)))
		_frames[side] = ImageTexture.create_from_image(grain)
	var box := StyleBoxTexture.new()
	box.texture = _frames[side]
	box.set_texture_margin_all(side * 0.21)
	box.modulate_color = Color("ffedc0") if active else Color.WHITE
	box.content_margin_left = 15
	box.content_margin_right = 15
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	_panel_cache[ckey] = box
	return box

static var _bar_cache: Dictionary = {}

static func bar_style(height: float = 52.0) -> StyleBox:
	if _bar_cache.has(height):
		return _bar_cache[height]
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_NAVY_DEEP
	sb.set_border_width_all(0)
	sb.border_width_bottom = 1
	sb.border_color = C_GOLD_DIM
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	_bar_cache[height] = sb
	return sb


## Chip for one topbar stat. A status readout, not a framed widget: the atlas
## bar plate is gold on gold and the ink drowned in it, so the chip is a quiet
## opaque pine backing with NO frame at all — material gold and the wave blue
## keep full contrast on it. `ink` is kept for the caller's intent only.
static func chip_style(ink: Color = C_MATTER, height: float = 42.0) -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1b140ef0")
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(0)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	return sb


## Notice / status line: dark backing, no frame under the text.
static func notice_style() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1d140ef5")
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(0)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


static func menu_backing_style() -> StyleBox:
	var plate := panel_style(false,420)
	plate.set_content_margin_all(22)
	return plate

static func button_styles(primary: bool = false, _height: float = 46.0) -> Dictionary:
	return {
		"normal":surface(Color("66471e"),Color("c99753")) if primary else surface(C_NAVY_2,Color("836746")),
		"hover":surface(Color("815927"),C_TURQ) if primary else surface(Color("594434"),Color("b8945d")),
		"pressed":surface(Color("67481e"),C_TURQ),
		"disabled":surface(Color("28241f"),Color("463e31")),
		"focus":_sb(Color.TRANSPARENT,C_TURQ,7,1,4)
	}

static func card_style(selected: bool = false, affordable: bool = true,
		hover: bool = false, _height: float = 64.0) -> StyleBox:
	if selected:
		return surface(Color("62451c"),C_TURQ)
	if not affordable:
		return surface(Color("25231c"),Color("4b4134"))
	return surface(Color("59412e"),Color("b69461")) if hover else surface(Color("372d22"),Color("70583a"))

static func tab_style(active: bool = false, hover: bool = false,
		_height: float = 40.0) -> StyleBox:
	if active:
		return surface(Color("66441c"),Color("c29652"),Vector2(4,2),6)
	return _sb(C_NAVY_2 if hover else Color.TRANSPARENT,Color.TRANSPARENT,6,0,3)

static func grabber_style(highlight: bool = false) -> StyleBoxFlat:
	var sb := _sb(C_GOLD if highlight else Color("b0884c"), C_GOLD_DIM, 3, 0, 4)
	return sb


static func tool_style(on: bool = false, hover: bool = false) -> StyleBox:
	return surface(C_TURQ_DEEP if on else (Color("58462f") if hover else C_NAVY),C_GRID,Vector2(5,3),5)

static func call_styles(height: float = 36.0) -> Dictionary:
	var family := button_styles(true,height)
	family.normal = surface(Color("f1c57c"),Color("ffe2a8"))
	family.hover = surface(Color("ffdb98"),Color("ffefc7"))
	family.pressed = surface(Color("d2a363"),Color("edc988"))
	return family

static func theme(body: Font, mono: Font) -> Theme:
	var th := Theme.new()
	th.set_stylebox("panel","TooltipPanel",surface(Color("281d16"),Color("956f40"),Vector2(12,8)))
	th.set_font("font","TooltipLabel",body)
	th.set_font_size("font_size","TooltipLabel",15)
	th.set_color("font_color","TooltipLabel",C_PAPER)
	th.set_font("font", "Label", body)
	th.set_font_size("font_size", "Label", 15)
	th.set_color("font_color", "Label", C_PAPER)

	th.set_color("font_shadow_color","Label",Color("0f0904ea"))
	th.set_constant("shadow_offset_y","Label",2)
	th.set_constant("shadow_offset_x","Label",1)
	th.set_color("font_outline_color","Button",Color("170e087f"))
	th.set_constant("outline_size","Button",2)
	th.set_font("font", "Button", body)
	th.set_font_size("font_size", "Button", 14)
	var st := button_styles()
	for k in ["normal", "hover", "pressed", "focus", "disabled"]:
		th.set_stylebox(k, "Button", st[k])
	th.set_color("font_color", "Button", C_PAPER)
	th.set_color("font_hover_color", "Button", C_TURQ)
	th.set_color("font_pressed_color", "Button", C_PAPER)
	th.set_color("font_focus_color", "Button", C_PAPER)
	th.set_color("font_disabled_color", "Button", C_MUTED)

	th.set_stylebox("panel", "PanelContainer", panel_style())
	th.set_stylebox("scroll", "VScrollBar", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	th.set_stylebox("grabber", "VScrollBar", grabber_style(false))
	th.set_stylebox("grabber_highlight", "VScrollBar", grabber_style(true))
	th.set_stylebox("grabber_pressed", "VScrollBar", grabber_style(true))
	th.set_font("font", "SpinBox", mono)
	th.set_color("font_color", "SpinBox", C_PAPER)
	return th


# =========================================================================
# direct drawing (HUD canvas)
# =========================================================================
static func draw_hairline(ci: CanvasItem, a: Vector2, b: Vector2,
		col: Color = C_GOLD_DIM, width: float = 1.0) -> void:
	ci.draw_line(a, b, col, width)
	ci.draw_line(a + Vector2(0, 1), b + Vector2(0, 1), Color(0, 0, 0, 0.35), 1.0)


## Panel drawn on a canvas: pine body, a little depth at the foot, a gold
## incision, and — optionally — a thin branch pattern along the edges.
static func draw_panel(ci: CanvasItem, rect: Rect2, active: bool = false,
		_ornament: bool = true) -> void:
	ci.draw_style_box(panel_style(active,rect.size.y),rect)


## Thin branch ornament: paired twigs at the left and right ends of a panel.
## Kept inside `rect`, never more than a few pixels tall, so it cannot collide
## with labels laid over the same band.
static func draw_ornament(ci: CanvasItem, rect: Rect2, col: Color = C_GOLD_DIM) -> void:
	var h := minf(18.0, rect.size.y - 4.0)
	if h < 8.0 or rect.size.x < 90.0:
		return
	var mid := rect.position.y + rect.size.y * 0.5
	var l := rect.position.x + 8.0
	var r := rect.end.x - 8.0
	for side in [1.0, -1.0]:
		var x := l if side > 0.0 else r
		var dir := 1.0 if side > 0.0 else -1.0
		ci.draw_line(Vector2(x, mid - h * 0.5), Vector2(x, mid + h * 0.5), col, 1.0)
		for k in [0.25, 0.55, 0.8]:
			var y: float = mid - h * 0.5 + h * float(k)
			ci.draw_line(Vector2(x, y), Vector2(x + dir * 7.0, y - 4.0), col, 1.0)
		ci.draw_circle(Vector2(x, mid), 1.4, C_GOLD)


## Two meters, never one: health (integrity) and the wave.
static func meter_segments(health_rect: Rect2, wave_rect: Rect2,
		health_frac: float, wave_frac: float) -> Array:
	return [
		{"kind": "health", "rect": health_rect, "color": C_HEALTH,
			"frac": clampf(health_frac, 0.0, 1.0)},
		{"kind": "wave", "rect": wave_rect, "color": C_WAVE,
			"frac": clampf(wave_frac, 0.0, 1.0)},
	]


static func draw_meter(ci: CanvasItem, seg: Dictionary) -> void:
	var rect: Rect2 = seg["rect"]
	var col: Color = seg["color"]
	ci.draw_rect(rect, Color(0, 0, 0, 0.55), true)
	ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 1.0)), col.darkened(0.55), true)
	var frac: float = float(seg.get("frac", 0.0))
	if frac > 0.0:
		ci.draw_rect(Rect2(rect.position, Vector2(maxf(2.0, rect.size.x * frac), rect.size.y - 1.0)),
			col, true)
	ci.draw_rect(rect, Color(col.r, col.g, col.b, 0.55), false, 1.0)

static func tune_slider(slider: HSlider) -> void:
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.add_theme_stylebox_override("slider",surface(C_NAVY_DEEP,C_GRID,Vector2(2,3),2))
	for state in ["grabber_area","grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state,surface(Color("a57536"),C_GOLD,Vector2(2,3),2))
	for state in ["grabber","grabber_highlight"]:
		var gem := Image.create(18,18,false,Image.FORMAT_RGBA8)
		for y in 18:
			for x in 18:
				var d := absf(x-8.5)+absf(y-8.5)
				if d<10:
					gem.set_pixel(x,y,C_GOLD if d>6 or state=="grabber_highlight" else Color("956326"))
		slider.add_theme_icon_override(state,ImageTexture.create_from_image(gem))
