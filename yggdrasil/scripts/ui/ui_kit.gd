extends RefCounted
## Shared visual language for the Yggdrasil UI modules (palette, fonts, widgets).
##
## Lives outside hud.gd so the overlays (menu / map select / settings), the stat
## panel and the map tabs can style themselves identically while hud.gd keeps
## ownership of the contract (bind(sim), refresh(), set_notice(text)) and of the
## board rendering + input.

const WorldTheme := preload("res://scripts/ui/world_theme.gd")
# Northern-fantasy palette comes from the shared theme, so the overlays cannot
# drift from the board: deep pine plates, gold incisions, turquoise activity.
const C_BG      := WorldTheme.C_PINE_DEEP   # window background
const C_PANEL   := WorldTheme.C_PINE        # raised surface
const C_PANEL_2 := WorldTheme.C_PINE_2      # button surface
const C_GRID    := WorldTheme.C_GRID        # grid / hairlines
const C_ACCENT  := WorldTheme.C_TURQ        # active accent (turquoise)
const C_DEEP    := WorldTheme.C_TURQ_DEEP   # active plate
const C_PAPER   := WorldTheme.C_PAPER       # primary text
const C_MUTED   := WorldTheme.C_MUTED       # secondary text
const C_ENEMY   := WorldTheme.C_ENEMY       # enemies (Personal coral)
const C_OK      := WorldTheme.C_OK          # success / valid link (brand green)
const C_WARN    := WorldTheme.C_MATTER      # warning / bonus, in gold
const C_GOLD    := WorldTheme.C_GOLD        # headings and ornament
const C_MATTER  := WorldTheme.C_MATTER      # material

const FONT_HEAD := "res://assets/fonts/YggdrasilAsh.ttf"
const FONT_BODY := "res://assets/fonts/YggdrasilAshText.ttf"
const FONT_MONO := "res://assets/fonts/YggdrasilAshMono.ttf"

const PAD := 12.0

static var _fonts: Dictionary = {}

static func font_head() -> Font:
	return _font("head", FONT_HEAD)
static func font_body() -> Font:
	return _font("body", FONT_BODY)
static func font_mono() -> Font:
	return _font("mono", FONT_MONO)

static func _font(key: String, path: String) -> Font:
	if _fonts.has(key):
		return _fonts[key]
	var f := load(path) as FontFile
	f.allow_system_fallback = false
	if key != "head":
		f.fallbacks = [font_head()]
	_fonts[key] = f
	return f

static func flat(bg: Color, border: Color, radius: int = 8, bw: int = 1, margin: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	return sb

static func panel_style(active: bool = false, height: float = 150.0) -> StyleBox:
	return WorldTheme.panel_style(active, height)

## Apply font + size + colour to a Control in one call.
static func style_text(node: Control, font: Font, size_px: int, col: Color) -> void:
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", size_px)
	node.add_theme_color_override("font_color", col)
	if node is Label:
		node.add_theme_color_override("font_shadow_color",Color("0c0704db"))
		node.add_theme_constant_override("shadow_offset_y",2)
		node.add_theme_constant_override("shadow_offset_x",1)
		if font==font_head() and size_px>=15:
			var foil := ShaderMaterial.new()
			foil.shader = preload("res://scripts/ui/inscription.gdshader")
			foil.set_shader_parameter("height",float(size_px)*1.25)
			node.material = foil

static func label(text: String, font: Font, size_px: int, col: Color, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	style_text(l, font, size_px, col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func button(text: String, min_size: Vector2 = Vector2.ZERO, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_override("font", font_body())
	b.add_theme_font_size_override("font_size", 15)
	# Every overlay button comes from the shared family: gold hairline when idle,
	# turquoise when hot. `accent` marks the one main action of a screen.
	var st: Dictionary = WorldTheme.button_styles(accent)
	for k in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(k, st[k])
	b.add_theme_color_override("font_color", C_PAPER)
	b.add_theme_color_override("font_hover_color", C_ACCENT)
	b.add_theme_color_override("font_pressed_color", C_PAPER)
	b.add_theme_color_override("font_disabled_color", C_MUTED)
	return b

## A thin horizontal rule sized to `width`.
static func hrule(width: float, col: Color = WorldTheme.C_GOLD_DIM) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(width, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Text metric helper used by layout code that must reserve a label's height.
static func text_height(font: Font, size_px: int, text: String, wrap_width: float) -> float:
	var ts: TextServer = TextServerManager.get_primary_interface()
	var lines: RID = ts.shaped_text_create()
	ts.shaped_text_set_direction(lines, TextServer.DIRECTION_AUTO)
	ts.shaped_text_add_string(lines, text, font.get_rids(), size_px)
	ts.shaped_text_set_width(lines, wrap_width)
	ts.shaped_text_set_orientation(lines, TextServer.ORIENTATION_HORIZONTAL)
	ts.shaped_text_set_flags(lines, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	ts.shaped_text_shape(lines)
	var h := ts.shaped_text_get_size(lines).y
	ts.free_rid(lines)
	if h <= 0.0:
		h = float(size_px) * 1.4 * float(maxi(1, int(text.length() * float(size_px) / maxf(1.0, wrap_width))))
	return h
