extends RefCounted
## Лёгкий общий стиль UI: только цвета и StyleBoxFlat, без внешних ассетов.
## Используется Menu/Settings/HUD. Значения совпадают с palette проекта.

const BG := Color(0.043, 0.047, 0.059)          # #0b0c0f
const PANEL := Color(0.086, 0.102, 0.125)       # #161a20
const PANEL_ALT := Color(0.110, 0.133, 0.165)   # #1c222a
const PANEL_HOVER := Color(0.157, 0.192, 0.235) # #28313c
const PANEL_PRESSED := Color(0.075, 0.094, 0.125) # #131820
const PANEL_DISABLED := Color(0.078, 0.094, 0.118) # #14181e
const ACCENT := Color(0.878, 0.639, 0.243)      # #e0a33e
const ACCENT_DARK := Color(0.541, 0.388, 0.125) # #8a6320
const TEXT := Color(0.910, 0.902, 0.890)        # #e8e6e3
const MUTED := Color(0.541, 0.569, 0.612)       # #8a919c
const DANGER := Color(0.851, 0.325, 0.310)      # #d9534f
const BORDER := Color(0.165, 0.188, 0.227)      # #2a303a


static func panel_box(
	bg: Color = PANEL,
	border: Color = BORDER,
	border_width: int = 1,
	radius: int = 8,
	padding: int = 0,
	padding_v: int = -1
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	var pad_v := padding if padding_v < 0 else padding_v
	box.content_margin_left = float(padding)
	box.content_margin_top = float(pad_v)
	box.content_margin_right = float(padding)
	box.content_margin_bottom = float(pad_v)
	return box


## variant: "default" | "primary" | "selected" | "danger"
static func style_button(
	button: Button,
	variant: String = "default",
	padding: int = 8,
	padding_v: int = -1
) -> void:
	var normal := panel_box(PANEL_ALT, BORDER, 1, 6, padding, padding_v)
	var hover := panel_box(PANEL_HOVER, ACCENT, 1, 6, padding, padding_v)
	var pressed := panel_box(PANEL_PRESSED, ACCENT, 1, 6, padding, padding_v)
	var disabled := panel_box(PANEL_DISABLED, BORDER, 1, 6, padding, padding_v)
	var normal_color := TEXT
	var hover_color := Color.WHITE
	var pressed_color := ACCENT
	var disabled_color := MUTED

	match variant:
		"primary":
			normal = panel_box(PANEL_ALT, ACCENT, 1, 6, padding, padding_v)
			normal_color = ACCENT
		"selected":
			normal = panel_box(PANEL_HOVER, ACCENT, 2, 6, padding, padding_v)
			hover = panel_box(PANEL_HOVER, ACCENT, 2, 6, padding, padding_v)
			normal_color = ACCENT
			hover_color = ACCENT
		"danger":
			normal = panel_box(PANEL_ALT, DANGER, 1, 6, padding, padding_v)
			hover = panel_box(PANEL_HOVER, DANGER, 1, 6, padding, padding_v)
			pressed = panel_box(PANEL_PRESSED, DANGER, 1, 6, padding, padding_v)
			normal_color = DANGER
			hover_color = Color.WHITE
			pressed_color = DANGER

	var focus := panel_box(Color(0.0, 0.0, 0.0, 0.0), ACCENT, 1, 6, 0, 0)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_color_override("font_color", normal_color)
	button.add_theme_color_override("font_hover_color", hover_color)
	button.add_theme_color_override("font_pressed_color", pressed_color)
	button.add_theme_color_override("font_focus_color", normal_color)
	button.add_theme_color_override("font_disabled_color", disabled_color)


static func style_option(option: OptionButton) -> void:
	style_button(option)
	option.add_theme_font_size_override("font_size", 14)
	var popup := option.get_popup()
	popup.add_theme_stylebox_override("panel", panel_box(PANEL, BORDER, 1, 6, 6))
	popup.add_theme_stylebox_override("hover", panel_box(PANEL_HOVER, ACCENT, 1, 4, 4))
	popup.add_theme_color_override("font_color", TEXT)
	popup.add_theme_color_override("font_hover_color", Color.WHITE)
	popup.add_theme_color_override("font_disabled_color", MUTED)
	popup.add_theme_font_size_override("font_size", 14)


static func style_check_box(check: CheckBox) -> void:
	check.add_theme_font_size_override("font_size", 14)
	check.add_theme_color_override("font_color", TEXT)
	check.add_theme_color_override("font_hover_color", Color.WHITE)
	check.add_theme_color_override("font_pressed_color", ACCENT)
	check.add_theme_color_override("font_focus_color", TEXT)
	check.add_theme_color_override("font_disabled_color", MUTED)


static func style_slider(slider: Slider) -> void:
	slider.add_theme_stylebox_override("slider", panel_box(PANEL_ALT, BORDER, 1, 3, 4))
	slider.add_theme_stylebox_override("grabber_area", panel_box(ACCENT_DARK, ACCENT_DARK, 0, 3, 4))
	slider.add_theme_stylebox_override("grabber_area_highlight", panel_box(ACCENT, ACCENT, 0, 3, 4))


static func make_label(text_value: String, font_size: int = 14, color: Color = TEXT) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
