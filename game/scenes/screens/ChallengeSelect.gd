extends Control
## Экран челленджей: список пресетов, детали, выбор карты/сложности и запуск.
## Данные берутся из DataRegistry; все подписи собраны локально.

const UITheme = preload("res://scripts/ui/ui_theme.gd")

const DIFFICULTIES: Array[String] = ["easy", "medium", "hard", "extreme"]
const DIFFICULTY_LABELS: Array[String] = ["Easy", "Medium", "Hard", "Extreme"]

const TEXT := {
	"title": "Challenges",
	"subtitle": "Pick a preset, tune the difficulty or map, then play.",
	"presets": "Presets",
	"back": "Back",
	"play": "Play Challenge",
	"none": "No challenges available.",
	"difficulty": "Difficulty",
	"map": "Map",
	"objective": "Objective",
	"cash": "Cash",
	"time_limit": "Time limit",
	"turret_limit": "Turret limit",
	"wave_size": "Wave size",
	"wave_speed": "Wave speed",
	"unlimited": "Unlimited",
	"objective_survive": "Last as long as you can",
	"objective_kills": "Make %d kills",
	"objective_waves": "Beat %d waves",
	"hint": "Enter: select  •  Esc: back",
	"no_value": "—",
}

var _presets: Array = []
var _selected_index := 0
var _maps: Array[Dictionary] = []

var _list_buttons: Array[Button] = []
var _detail_labels: Dictionary = {}
var _difficulty_option: OptionButton
var _map_option: OptionButton
var _name_label: Label
var _play_button: Button
var _back_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_presets = DataRegistry.challenge_list()
	_maps = DataRegistry.map_list()
	_build_ui()
	_select_preset(0, false)
	call_deferred("_focus_default")


## Вызывается роутером после add_child.
func setup(params: Dictionary) -> void:
	if params.has("map_id"):
		_select_map_option(String(params["map_id"]))
	if params.has("difficulty"):
		_select_difficulty_option(String(params["difficulty"]))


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

	body.add_child(_build_list_column())
	body.add_child(_build_detail_column())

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


func _build_list_column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(296.0, 0.0)
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)

	column.add_child(UITheme.make_label(_t("presets"), 13, UITheme.TEXT))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	if _presets.is_empty():
		var empty := UITheme.make_label(_t("none"), 12, UITheme.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(empty)
		return column

	for i in _presets.size():
		var raw: Variant = _presets[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var preset: Dictionary = raw
		var button := Button.new()
		button.name = "Challenge_%d" % i
		button.text = "%s\n%s  ·  %s" % [
			String(preset.get("name", "Challenge")),
			String(preset.get("difficulty", "easy")).capitalize(),
			_objective_text(preset.get("objective")),
		]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0.0, 46.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_size_override("font_size", 12)
		button.tooltip_text = _preset_tooltip(preset)
		UITheme.style_button(button)
		button.pressed.connect(_on_preset_pressed.bind(i))
		list.add_child(button)
		_list_buttons.append(button)
	return column


func _build_detail_column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 6)
	scroll.add_child(details)

	_name_label = UITheme.make_label("", 20, UITheme.ACCENT)
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_label.custom_minimum_size = Vector2(0.0, 28.0)
	details.add_child(_name_label)

	_difficulty_option = OptionButton.new()
	_difficulty_option.custom_minimum_size = Vector2(0.0, 30.0)
	_difficulty_option.focus_mode = Control.FOCUS_ALL
	for i in DIFFICULTIES.size():
		var label := DIFFICULTY_LABELS[i]
		if DIFFICULTIES[i] == "extreme" and not SaveGame.is_unlocked("extreme"):
			label += " (locked)"
		_difficulty_option.add_item(label, i)
	_difficulty_option.set_item_disabled(
		DIFFICULTIES.size() - 1, not SaveGame.is_unlocked("extreme")
	)
	UITheme.style_option(_difficulty_option)
	_add_option_row(details, _t("difficulty"), _difficulty_option)

	_map_option = OptionButton.new()
	_map_option.custom_minimum_size = Vector2(0.0, 30.0)
	_map_option.focus_mode = Control.FOCUS_ALL
	for i in _maps.size():
		var map_id := String(_maps[i].get("id", ""))
		_map_option.add_item(String(_maps[i].get("name", map_id)), i)
		_map_option.set_item_metadata(i, map_id)
	_map_option.select(0)
	UITheme.style_option(_map_option)
	_add_option_row(details, _t("map"), _map_option)

	details.add_child(HSeparator.new())

	_detail_labels["objective"] = _add_detail_row(details, _t("objective"))
	_detail_labels["cash"] = _add_detail_row(details, _t("cash"))
	_detail_labels["time_limit"] = _add_detail_row(details, _t("time_limit"))
	_detail_labels["turret_limit"] = _add_detail_row(details, _t("turret_limit"))
	_detail_labels["wave_size"] = _add_detail_row(details, _t("wave_size"))
	_detail_labels["wave_speed"] = _add_detail_row(details, _t("wave_speed"))

	_play_button = Button.new()
	_play_button.text = _t("play")
	_play_button.custom_minimum_size = Vector2(0.0, 38.0)
	_play_button.focus_mode = Control.FOCUS_ALL
	_play_button.add_theme_font_size_override("font_size", 15)
	UITheme.style_button(_play_button, "primary")
	_play_button.disabled = _presets.is_empty()
	_play_button.pressed.connect(_on_play_pressed)
	column.add_child(_play_button)
	return column


func _add_detail_row(parent: Control, caption: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var label := UITheme.make_label(caption, 12, UITheme.MUTED)
	label.custom_minimum_size = Vector2(94.0, 0.0)
	row.add_child(label)

	var value := UITheme.make_label(_t("no_value"), 13, UITheme.TEXT)
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)

	parent.add_child(row)
	return value


func _add_option_row(parent: Control, caption: String, option: OptionButton) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var label := UITheme.make_label(caption, 12, UITheme.MUTED)
	label.custom_minimum_size = Vector2(94.0, 0.0)
	row.add_child(label)

	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(option)
	parent.add_child(row)


## ---------------------------------------------------------------- selection ---

func _select_preset(index: int, focus_list: bool = true) -> void:
	if _presets.is_empty():
		return
	_selected_index = clampi(index, 0, _presets.size() - 1)
	_apply_selected_style()
	_refresh_details()
	if focus_list:
		_focus_preset(_selected_index)


func _apply_selected_style() -> void:
	for i in _list_buttons.size():
		var button := _list_buttons[i]
		if not is_instance_valid(button):
			continue
		UITheme.style_button(button, "selected" if i == _selected_index else "default")


func _refresh_details() -> void:
	if _presets.is_empty() or _selected_index < 0 or _selected_index >= _presets.size():
		return
	var raw: Variant = _presets[_selected_index]
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var preset: Dictionary = raw

	_name_label.text = String(preset.get("name", "Challenge"))
	_select_difficulty_option(String(preset.get("difficulty", "easy")))

	_detail_labels["objective"].text = _objective_text(preset.get("objective"))
	_detail_labels["cash"].text = "$%d" % int(preset.get("cash", 0))
	_detail_labels["time_limit"].text = _format_time_limit(preset.get("timelimit"))
	_detail_labels["turret_limit"].text = _format_turret_limit(preset.get("turretlimit"))
	_detail_labels["wave_size"].text = _wave_size_text(preset.get("wavesize"))
	_detail_labels["wave_speed"].text = _wave_speed_text(preset.get("wavespeed"))


func _on_preset_pressed(index: int) -> void:
	_select_preset(index, false)


func _select_difficulty_option(difficulty: String) -> void:
	if _difficulty_option == null:
		return
	var index := DIFFICULTIES.find(difficulty)
	if index < 0 or _difficulty_option.is_item_disabled(index):
		index = 0
	_difficulty_option.select(index)


func _select_map_option(map_id: String) -> void:
	if _map_option == null:
		return
	for i in _maps.size():
		if String(_maps[i].get("id", "")) == map_id:
			_map_option.select(i)
			return


## ------------------------------------------------------------------ actions ---

func _on_play_pressed() -> void:
	if _presets.is_empty() or _selected_index < 0 or _selected_index >= _presets.size():
		return
	var raw: Variant = _presets[_selected_index]
	if typeof(raw) != TYPE_DICTIONARY:
		return

	var challenge: Dictionary = (raw as Dictionary).duplicate(true)
	challenge["difficulty"] = _selected_difficulty()
	Events.screen_requested.emit("game", _challenge_params(challenge))


func _challenge_params(challenge: Dictionary) -> Dictionary:
	var difficulty := String(challenge.get("difficulty", "easy"))
	var params := {
		"mode": "challenge",
		"difficulty": difficulty,
		"map_id": _selected_map_id(),
		"challenge": challenge,
		"cash": int(challenge.get("cash", DataRegistry.starting_cash(difficulty))),
	}
	if challenge.get("timelimit") != null:
		params["time_limit"] = float(challenge["timelimit"])
	if challenge.get("turretlimit") != null:
		params["turret_limit"] = int(challenge["turretlimit"])

	## Оригинальный формат цели: "k,1000" (убийства) или "w,100" (волны).
	var objective := String(challenge.get("objective", ""))
	if objective.begins_with("k,"):
		params["kill_target"] = int(objective.substr(2))
	elif objective.begins_with("w,"):
		params["wave_limit"] = int(objective.substr(2))
	return params


func _go_back() -> void:
	Events.screen_requested.emit("menu", {})


## ------------------------------------------------------------------ helpers ---

func _selected_difficulty() -> String:
	if _difficulty_option == null:
		return "easy"
	var index := _difficulty_option.selected
	if index < 0 or index >= DIFFICULTIES.size():
		return "easy"
	if _difficulty_option.is_item_disabled(index):
		return "easy"
	return DIFFICULTIES[index]


func _selected_map_id() -> String:
	if _map_option == null:
		return "map1"
	var index := _map_option.selected
	if index < 0:
		return "map1"
	var meta: Variant = _map_option.get_item_metadata(index)
	if meta == null:
		return "map1"
	return String(meta)


func _objective_text(value: Variant) -> String:
	if value == null:
		return _t("objective_survive")
	var text := String(value)
	if text.begins_with("k,") and text.substr(2).is_valid_int():
		return _t("objective_kills") % int(text.substr(2))
	if text.begins_with("w,") and text.substr(2).is_valid_int():
		return _t("objective_waves") % int(text.substr(2))
	return text


func _preset_tooltip(preset: Dictionary) -> String:
	return "%s\n%s: %s\n$%d" % [
		String(preset.get("name", "Challenge")),
		_t("objective"),
		_objective_text(preset.get("objective")),
		int(preset.get("cash", 0)),
	]


func _format_time_limit(value: Variant) -> String:
	if value == null:
		return _t("unlimited")
	var seconds := int(round(float(value)))
	if seconds <= 0:
		return _t("unlimited")
	return "%d:%02d" % [int(seconds / 60.0), seconds % 60]


func _format_turret_limit(value: Variant) -> String:
	if value == null:
		return _t("unlimited")
	var amount := int(value)
	if amount <= 0:
		return _t("unlimited")
	return "%d" % amount


func _wave_size_text(value: Variant) -> String:
	if value == null:
		return _t("no_value")
	var raw := String(value)
	if raw.contains(","):
		return "Cycle (%s)" % raw
	return "Size (%s)" % raw


func _wave_speed_text(value: Variant) -> String:
	if value == null:
		return _t("no_value")
	var raw := String(value)
	if raw.contains(","):
		return "Cycle (%s)" % raw
	return "Speed (%s)" % raw


func _focus_default() -> void:
	if _selected_index >= 0 and _selected_index < _list_buttons.size():
		_focus_preset(_selected_index)
	elif is_instance_valid(_play_button) and not _play_button.disabled:
		_play_button.grab_focus()
	elif is_instance_valid(_back_button):
		_back_button.grab_focus()


func _focus_preset(index: int) -> void:
	if index < 0 or index >= _list_buttons.size():
		return
	var button := _list_buttons[index]
	if is_instance_valid(button) and button.is_inside_tree():
		button.grab_focus()


func _t(key: String) -> String:
	return tr(String(TEXT.get(key, key)))
