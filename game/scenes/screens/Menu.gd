extends Control
## Главное меню. UI строится кодом, чтобы не зависеть от импортированных ассетов.

const UITheme = preload("res://scripts/ui/ui_theme.gd")

const DIFFICULTIES: Array[String] = ["easy", "medium", "hard", "extreme"]
const DIFFICULTY_LABELS: Array[String] = ["Easy", "Medium", "Hard", "Extreme"]

var _difficulty_option: OptionButton
var _map_option: OptionButton
var _info_label: Label
var _campaign_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	if not Events.toast_requested.is_connected(_on_toast):
		Events.toast_requested.connect(_on_toast)
	call_deferred("_focus_default")


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = UITheme.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	## Тонкая акцентная полоса сверху — оживляет полностью тёмный фон.
	var accent_strip := ColorRect.new()
	accent_strip.color = Color(UITheme.ACCENT.r, UITheme.ACCENT.g, UITheme.ACCENT.b, 0.65)
	accent_strip.anchor_right = 1.0
	accent_strip.offset_bottom = 3.0
	accent_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(accent_strip)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(572.0, 0.0)
	panel.add_theme_stylebox_override("panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 1, 12, 20))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	panel.add_child(box)

	var title := UITheme.make_label("ONSLAUGHT 2 — TowerD", 32, UITheme.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var subtitle := UITheme.make_label("Godot 4.8 port", 13, UITheme.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	var progress := UITheme.make_label(_progress_text(), 11, UITheme.MUTED)
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	progress.custom_minimum_size = Vector2(0.0, 28.0)
	box.add_child(progress)

	box.add_child(_build_difficulty_row())
	box.add_child(_build_map_row())

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)

	_campaign_button = _make_action_button("Campaign", _on_campaign, "primary")
	grid.add_child(_campaign_button)
	grid.add_child(_make_action_button("Challenges", _on_challenges))
	grid.add_child(_make_action_button("Sandbox", _on_sandbox))
	grid.add_child(_make_action_button("Tutorial", _on_tutorial))
	grid.add_child(_make_action_button("Map Editor", _on_map_editor))
	grid.add_child(_make_action_button("Mods", _on_mods))
	grid.add_child(_make_action_button("Settings", _on_settings))
	grid.add_child(_make_action_button("Quit", _on_quit, "danger"))

	_info_label = UITheme.make_label("", 12, UITheme.ACCENT)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.custom_minimum_size = Vector2(0.0, 18.0)
	box.add_child(_info_label)

	var hint := UITheme.make_label(
		"Mouse or keyboard: Tab/Arrows to navigate, Enter to activate",
		11,
		UITheme.MUTED
	)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _build_difficulty_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var caption := UITheme.make_label("Difficulty", 14, UITheme.TEXT)
	caption.custom_minimum_size = Vector2(100.0, 0.0)
	row.add_child(caption)

	_difficulty_option = OptionButton.new()
	_difficulty_option.custom_minimum_size = Vector2(0.0, 32.0)
	_difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_option.focus_mode = Control.FOCUS_ALL
	var extreme_unlocked := SaveGame.is_unlocked("extreme")
	for i in DIFFICULTIES.size():
		var label := DIFFICULTY_LABELS[i]
		if i == DIFFICULTIES.size() - 1 and not extreme_unlocked:
			label += " (locked)"
		_difficulty_option.add_item(label, i)
	_difficulty_option.set_item_disabled(DIFFICULTIES.size() - 1, not extreme_unlocked)
	if not extreme_unlocked:
		_difficulty_option.tooltip_text = "Make 2000 kills on any difficulty to unlock Extreme."
	_difficulty_option.select(0)
	UITheme.style_option(_difficulty_option)
	row.add_child(_difficulty_option)
	return row


func _build_map_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var caption := UITheme.make_label("Map", 14, UITheme.TEXT)
	caption.custom_minimum_size = Vector2(100.0, 0.0)
	row.add_child(caption)

	_map_option = OptionButton.new()
	_map_option.custom_minimum_size = Vector2(0.0, 32.0)
	_map_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_option.focus_mode = Control.FOCUS_ALL
	var maps := DataRegistry.map_list()
	var default_index := 0
	for i in maps.size():
		var map_id := String(maps[i].get("id", "map%d" % (i + 1)))
		var map_name := String(maps[i].get("name", map_id))
		_map_option.add_item(map_name, i)
		_map_option.set_item_metadata(i, map_id)
		if map_id == "map1":
			default_index = i
	_map_option.select(default_index)
	UITheme.style_option(_map_option)
	row.add_child(_map_option)
	return row


func _make_action_button(text_value: String, callback: Callable, variant: String = "default") -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(0.0, 34.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 15)
	UITheme.style_button(button, variant)
	button.pressed.connect(callback)
	return button


func _focus_default() -> void:
	if is_instance_valid(_campaign_button) and _campaign_button.is_inside_tree():
		_campaign_button.grab_focus()


func _selected_difficulty() -> String:
	if _difficulty_option == null:
		return "easy"
	var index := _difficulty_option.selected
	if index < 0 or index >= DIFFICULTIES.size():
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


## ---------------------------------------------------------------- actions ---

func _on_campaign() -> void:
	_clear_info()
	Events.screen_requested.emit("game", {
		"mode": "normal",
		"difficulty": _selected_difficulty(),
		"map_id": _selected_map_id(),
	})


func _on_challenges() -> void:
	var challenges: Array = DataRegistry.challenge_list() if DataRegistry.has_method("challenge_list") else DataRegistry.challenges
	if challenges.is_empty():
		_show_info("Challenges are not available yet — starting Campaign instead.")
		Events.toast_requested.emit("Challenges unavailable, starting Campaign")
		_on_campaign()
		return

	var raw: Variant = challenges[0]
	if typeof(raw) != TYPE_DICTIONARY:
		_show_info("Challenge data is invalid — starting Campaign instead.")
		Events.toast_requested.emit("Invalid challenge data, starting Campaign")
		_on_campaign()
		return

	var challenge: Dictionary = (raw as Dictionary).duplicate(true)
	_clear_info()
	Events.screen_requested.emit("game", _challenge_params(challenge))


func _challenge_params(challenge: Dictionary) -> Dictionary:
	var params := {
		"mode": "challenge",
		"difficulty": String(challenge.get("difficulty", _selected_difficulty())),
		"map_id": _selected_map_id(),
		"challenge": challenge,
		"cash": int(challenge.get("cash", 30)),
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


func _on_sandbox() -> void:
	_clear_info()
	Events.screen_requested.emit("game", {
		"mode": "sandbox",
		"difficulty": _selected_difficulty(),
		"map_id": _selected_map_id(),
		"cash": 100000,
	})


func _on_tutorial() -> void:
	_clear_info()
	Events.screen_requested.emit("game", {
		"mode": "tutorial",
		"difficulty": "easy",
		"map_id": "tutorial",
		"cash": 30,
	})


func _on_map_editor() -> void:
	_show_info("Map Editor is coming in milestone M6.")


func _on_mods() -> void:
	_show_info("Mods are coming in milestone M7.")


func _on_settings() -> void:
	_clear_info()
	Events.screen_requested.emit("settings", {})


func _on_quit() -> void:
	get_tree().quit()


## --------------------------------------------------------------- feedback ---

func _show_info(message: String) -> void:
	if _info_label != null:
		_info_label.text = message


func _clear_info() -> void:
	if _info_label != null:
		_info_label.text = ""


func _on_toast(message: String) -> void:
	_show_info(message)


func _progress_text() -> String:
	var unlocks: Dictionary = SaveGame.data.get("unlocks", {})
	var completed: Dictionary = SaveGame.data.get("completed", {})

	var unlocked := PackedStringArray()
	if bool(unlocks.get("extreme", false)):
		unlocked.append("Extreme")
	if bool(unlocks.get("sandbox", false)):
		unlocked.append("Sandbox")
	if bool(unlocks.get("challenge", false)):
		unlocked.append("Challenges")
	if bool(unlocks.get("modding", false)):
		unlocked.append("Mods")
	if bool(unlocks.get("tutorial_done", false)):
		unlocked.append("Tutorial")

	var line := "Unlocks: "
	if unlocked.is_empty():
		line += "none yet"
	else:
		line += ", ".join(unlocked)

	var done := PackedStringArray()
	for difficulty in ["easy", "medium", "hard"]:
		if bool(completed.get(difficulty, false)):
			done.append(String(difficulty).capitalize())
	if not done.is_empty():
		line += "   •   Completed: " + ", ".join(done)
	return line
