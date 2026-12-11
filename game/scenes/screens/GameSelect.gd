extends Control
## Экран выбора игры: сложность, карта, кампания, песочница и туториал.
## Весь UI строится кодом на Control-контейнерах; сцена — только корневой Control.

const UITheme = preload("res://scripts/ui/ui_theme.gd")

const DIFFICULTIES: Array[String] = ["easy", "medium", "hard", "extreme"]
const DIFFICULTY_LABELS: Array[String] = ["Easy", "Medium", "Hard", "Extreme"]

## Все подписи собраны здесь, чтобы экран было проще переводить.
const TEXT := {
	"title": "Select Game",
	"subtitle": "Pick a difficulty and a map, then start a campaign.",
	"difficulty": "Difficulty",
	"sandbox": "Sandbox",
	"sandbox2": "Super Sandbox",
	"tutorial": "Tutorial",
	"campaign": "Start Campaign",
	"back": "Back",
	"map": "Map",
	"no_maps": "No maps available.",
	"no_preview": "No map preview",
	"locked_extreme": "Make 2000 kills on any difficulty to unlock Extreme.",
	"locked_sandbox2": "Score 4000 kills on Hard to unlock Super Sandbox.",
	"hint": "Enter: select  •  Esc: back",
	"campaign_status": "Campaign: %s — %s",
	"sandbox_status": "Sandbox: %s",
}


## Мини-превью карты: ломаная waypoints + база. Рисуется кодом, без ассетов.
class MapPreview:
	extends Control

	var line_color := Color(0.878, 0.639, 0.243)
	var start_color := Color(0.541, 0.569, 0.612)
	var base_color := Color(0.851, 0.325, 0.310)
	var text_color := Color(0.541, 0.569, 0.612)

	var _points := PackedVector2Array()
	var _base := Vector2.ZERO
	var _has_map := false

	func _ready() -> void:
		clip_contents = true
		resized.connect(queue_redraw)

	func set_map(data: Dictionary) -> void:
		_points = PackedVector2Array()
		var raw_points: Variant = data.get("waypoints", [])
		if typeof(raw_points) == TYPE_ARRAY:
			for raw in raw_points:
				if typeof(raw) == TYPE_DICTIONARY:
					_points.append(Vector2(float(raw.get("x", 0.0)), float(raw.get("y", 0.0))))
		var raw_base: Variant = data.get("base", {})
		if typeof(raw_base) == TYPE_DICTIONARY:
			_base = Vector2(float(raw_base.get("x", 0.0)), float(raw_base.get("y", 0.0)))
		_has_map = _points.size() > 1
		queue_redraw()

	func _draw() -> void:
		if not _has_map:
			draw_string(
				ThemeDB.fallback_font,
				Vector2(8.0, size.y * 0.5),
				"No map preview",
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				11,
				text_color
			)
			return

		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for point in _points:
			low = Vector2(minf(low.x, point.x), minf(low.y, point.y))
			high = Vector2(maxf(high.x, point.x), maxf(high.y, point.y))
		low = Vector2(minf(low.x, _base.x), minf(low.y, _base.y))
		high = Vector2(maxf(high.x, _base.x), maxf(high.y, _base.y))

		var span := high - low
		span = Vector2(maxf(span.x, 1.0), maxf(span.y, 1.0))

		var pad := 10.0
		var available := size - Vector2(pad * 2.0, pad * 2.0)
		if available.x <= 1.0 or available.y <= 1.0:
			return

		var factor := minf(available.x / span.x, available.y / span.y)
		var offset := (size - span * factor) * 0.5 - low * factor

		var mapped := PackedVector2Array()
		for point in _points:
			mapped.append(point * factor + offset)

		draw_polyline(mapped, line_color, 2.0, true)
		for point in mapped:
			draw_circle(point, 2.0, line_color)
		draw_circle(mapped[0], 4.0, start_color)
		draw_circle(_base * factor + offset, 5.0, base_color)


var _selected_difficulty := "easy"
var _selected_map_id := "map1"
var _maps: Array[Dictionary] = []

var _built := false
var _difficulty_buttons: Dictionary = {}
var _map_buttons: Dictionary = {}

var _map_name_label: Label
var _status_label: Label
var _preview: MapPreview
var _campaign_button: Button
var _back_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_maps = DataRegistry.map_list()
	_build_ui()
	_built = true
	_apply_selection()
	call_deferred("_focus_default")


## Вызывается роутером после add_child. Принимает defaults из меню.
func setup(params: Dictionary) -> void:
	var difficulty := String(params.get("difficulty", _selected_difficulty))
	if DIFFICULTIES.has(difficulty):
		_selected_difficulty = difficulty

	var map_id := String(params.get("map_id", _selected_map_id))
	if _find_map_index(map_id) >= 0:
		_selected_map_id = map_id

	if _built:
		_apply_selection()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


## ------------------------------------------------------------------- build ---

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = UITheme.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 1, 12, 18))
	margin.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)

	box.add_child(_build_header())

	var subtitle := UITheme.make_label(_t("subtitle"), 12, UITheme.MUTED)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(subtitle)

	box.add_child(HSeparator.new())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	box.add_child(body)

	body.add_child(_build_left_column())
	body.add_child(_build_right_column())

	_status_label = UITheme.make_label("", 11, UITheme.ACCENT)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0.0, 16.0)
	box.add_child(_status_label)

	var hint := UITheme.make_label(_t("hint"), 10, UITheme.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _build_header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var title := UITheme.make_label(_t("title"), 26, UITheme.TEXT)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	_back_button = Button.new()
	_back_button.text = _t("back")
	_back_button.custom_minimum_size = Vector2(92.0, 30.0)
	_back_button.focus_mode = Control.FOCUS_ALL
	_back_button.add_theme_font_size_override("font_size", 13)
	UITheme.style_button(_back_button)
	_back_button.pressed.connect(_go_back)
	row.add_child(_back_button)
	return row


func _build_left_column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(248.0, 0.0)
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)

	var difficulty_label := UITheme.make_label(_t("difficulty"), 13, UITheme.TEXT)
	column.add_child(difficulty_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)

	var extreme_unlocked := SaveGame.is_unlocked("extreme")
	for i in DIFFICULTIES.size():
		var id := DIFFICULTIES[i]
		var button := Button.new()
		button.name = "Difficulty_%s" % id
		button.text = DIFFICULTY_LABELS[i]
		button.toggle_mode = false
		button.custom_minimum_size = Vector2(0.0, 30.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_size_override("font_size", 13)
		if id == "extreme" and not extreme_unlocked:
			button.disabled = true
			button.tooltip_text = _t("locked_extreme")
		UITheme.style_button(button)
		button.pressed.connect(_on_difficulty_pressed.bind(id))
		grid.add_child(button)
		_difficulty_buttons[id] = button

	column.add_child(HSeparator.new())
	column.add_child(UITheme.make_label(_t("sandbox"), 13, UITheme.TEXT))

	var sandbox_row := HBoxContainer.new()
	sandbox_row.add_theme_constant_override("separation", 8)
	column.add_child(sandbox_row)

	var sandbox_button := Button.new()
	sandbox_button.text = _t("sandbox")
	sandbox_button.custom_minimum_size = Vector2(0.0, 32.0)
	sandbox_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sandbox_button.focus_mode = Control.FOCUS_ALL
	sandbox_button.add_theme_font_size_override("font_size", 12)
	UITheme.style_button(sandbox_button)
	sandbox_button.pressed.connect(_on_sandbox_pressed.bind("sandbox"))
	sandbox_row.add_child(sandbox_button)

	var sandbox2_button := Button.new()
	sandbox2_button.text = _t("sandbox2")
	sandbox2_button.custom_minimum_size = Vector2(0.0, 32.0)
	sandbox2_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sandbox2_button.focus_mode = Control.FOCUS_ALL
	sandbox2_button.add_theme_font_size_override("font_size", 11)
	var sandbox2_unlocked := SaveGame.is_unlocked("sandbox2")
	sandbox2_button.disabled = not sandbox2_unlocked
	if not sandbox2_unlocked:
		sandbox2_button.tooltip_text = _t("locked_sandbox2")
	UITheme.style_button(sandbox2_button)
	sandbox2_button.pressed.connect(_on_sandbox_pressed.bind("sandbox2"))
	sandbox_row.add_child(sandbox2_button)

	var tutorial_button := Button.new()
	tutorial_button.text = _t("tutorial")
	tutorial_button.custom_minimum_size = Vector2(0.0, 34.0)
	tutorial_button.focus_mode = Control.FOCUS_ALL
	tutorial_button.add_theme_font_size_override("font_size", 13)
	UITheme.style_button(tutorial_button)
	tutorial_button.pressed.connect(_on_tutorial_pressed)
	column.add_child(tutorial_button)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)

	_campaign_button = Button.new()
	_campaign_button.text = _t("campaign")
	_campaign_button.custom_minimum_size = Vector2(0.0, 40.0)
	_campaign_button.focus_mode = Control.FOCUS_ALL
	_campaign_button.add_theme_font_size_override("font_size", 15)
	UITheme.style_button(_campaign_button, "primary")
	_campaign_button.pressed.connect(_on_campaign_pressed)
	column.add_child(_campaign_button)
	return column


func _build_right_column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)

	header.add_child(UITheme.make_label(_t("map"), 13, UITheme.TEXT))

	_map_name_label = UITheme.make_label("", 12, UITheme.ACCENT)
	_map_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_map_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_map_name_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	if _maps.is_empty():
		scroll.add_child(UITheme.make_label(_t("no_maps"), 12, UITheme.MUTED))
	else:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		scroll.add_child(grid)

		for map_info in _maps:
			var map_id := String(map_info.get("id", ""))
			if map_id.is_empty():
				continue
			var button := Button.new()
			button.name = "Map_%s" % map_id
			button.text = String(map_info.get("name", map_id))
			button.toggle_mode = false
			button.custom_minimum_size = Vector2(0.0, 30.0)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.focus_mode = Control.FOCUS_ALL
			button.add_theme_font_size_override("font_size", 12)
			button.tooltip_text = String(map_info.get("name", map_id))
			UITheme.style_button(button)
			button.pressed.connect(_on_map_pressed.bind(map_id))
			grid.add_child(button)
			_map_buttons[map_id] = button

	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(0.0, 128.0)
	preview_frame.add_theme_stylebox_override(
		"panel", UITheme.panel_box(UITheme.PANEL_ALT, UITheme.BORDER, 1, 8, 8)
	)
	column.add_child(preview_frame)

	_preview = MapPreview.new()
	_preview.line_color = UITheme.ACCENT
	_preview.start_color = UITheme.MUTED
	_preview.base_color = UITheme.DANGER
	_preview.text_color = UITheme.MUTED
	preview_frame.add_child(_preview)
	return column


## ---------------------------------------------------------------- selection ---

func _find_map_index(map_id: String) -> int:
	for i in _maps.size():
		if String(_maps[i].get("id", "")) == map_id:
			return i
	return -1


func _selected_map_name() -> String:
	var index := _find_map_index(_selected_map_id)
	if index < 0:
		return _selected_map_id
	return String(_maps[index].get("name", _selected_map_id))


func _apply_selection() -> void:
	if not _built:
		return

	for key in _difficulty_buttons.keys():
		var id := String(key)
		var button: Button = _difficulty_buttons[key]
		if is_instance_valid(button):
			UITheme.style_button(button, "selected" if id == _selected_difficulty else "default")

	for key in _map_buttons.keys():
		var map_id := String(key)
		var button: Button = _map_buttons[key]
		if is_instance_valid(button):
			UITheme.style_button(button, "selected" if map_id == _selected_map_id else "default")

	if _map_name_label != null:
		_map_name_label.text = _selected_map_name()
	if _preview != null:
		_preview.set_map(DataRegistry.get_map(_selected_map_id))
	if _status_label != null:
		_status_label.text = _t("campaign_status") % [
			_selected_map_name(),
			_selected_difficulty.capitalize(),
		]


func _on_difficulty_pressed(id: String) -> void:
	if not DIFFICULTIES.has(id):
		return
	if id == "extreme" and not SaveGame.is_unlocked("extreme"):
		return
	_selected_difficulty = id
	_apply_selection()


func _on_map_pressed(map_id: String) -> void:
	if _find_map_index(map_id) < 0:
		return
	_selected_map_id = map_id
	_apply_selection()


## ------------------------------------------------------------------ actions ---

func _on_campaign_pressed() -> void:
	Events.screen_requested.emit("game", {
		"mode": "normal",
		"difficulty": _selected_difficulty,
		"map_id": _selected_map_id,
	})


func _on_sandbox_pressed(kind: String) -> void:
	if kind == "sandbox2" and not SaveGame.is_unlocked("sandbox2"):
		return
	var cash := DataRegistry.starting_cash(kind)
	Events.screen_requested.emit("game", {
		"mode": "sandbox",
		"difficulty": "easy",
		"map_id": _selected_map_id,
		"cash": cash,
	})


func _on_tutorial_pressed() -> void:
	Events.screen_requested.emit("game", {
		"mode": "tutorial",
		"difficulty": "easy",
		"map_id": "tutorial",
		"cash": DataRegistry.starting_cash("easy"),
	})


func _go_back() -> void:
	Events.screen_requested.emit("menu", {})


## ------------------------------------------------------------------ helpers ---

func _focus_default() -> void:
	if is_instance_valid(_campaign_button) and _campaign_button.is_inside_tree():
		_campaign_button.grab_focus()


func _t(key: String) -> String:
	return tr(String(TEXT.get(key, key)))
