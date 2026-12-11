extends Control
## Редактор карт (M6).
##
## Поле 720x480 повторяет игровую область, панель инструментов — верхние 55 px
## (итого 720x535). Документ и вся логика — в scripts/editor/map_document.gd,
## рисование/ввод — в scripts/editor/map_canvas.gd. Здесь только UI и сохранение.
##
## TODO(M6+): mine points (клик по сегменту) и Share (HTTP) — см. MappingShare.as.

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const MapDocument = preload("res://scripts/editor/map_document.gd")
const MapCanvasScript = preload("res://scripts/editor/map_canvas.gd")

const TOOLBAR_HEIGHT := 55.0
const FIELD_WIDTH := 720.0
const FIELD_HEIGHT := 480.0

const TOOLS := [
	{"id": "add", "label": "Add", "hint": "Add: click to append a waypoint at the end of the road."},
	{"id": "insert", "label": "Insert", "hint": "Insert: click on the road line to add a waypoint between two points."},
	{"id": "erase", "label": "Erase", "hint": "Erase: click a waypoint (or the base) to remove it."},
	{"id": "move", "label": "Move", "hint": "Move: drag a waypoint or the base."},
	{"id": "base", "label": "Base", "hint": "Base: click to place the enemy target base."},
]

const TOOLBAR_HINT := "LMB acts on the field • Ctrl+Z undo • Ctrl+S save"

var _doc = MapDocument.new()
var _canvas: Control = null

var _name_edit: LineEdit
var _load_option: OptionButton
var _load_button: Button
var _delete_button: Button
var _status_label: Label
var _tool_buttons: Dictionary = {}

var _dirty := false
var _delete_armed_until := 0
var _suppress_name_changed := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_load_list()
	_update_summary()
	_select_tool("add")
	call_deferred("_focus_default")


## Вызывается Main после instantiate.
func setup(params: Dictionary) -> void:
	var map_id := String(params.get("map_id", ""))
	if not map_id.is_empty():
		load_map(map_id)


## --------------------------------------------------------------- building ---

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = UITheme.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var toolbar := PanelContainer.new()
	toolbar.anchor_right = 1.0
	toolbar.offset_bottom = TOOLBAR_HEIGHT
	toolbar.add_theme_stylebox_override("panel",
		UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 1, 0, 4, 2))
	add_child(toolbar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	toolbar.add_child(margin)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	margin.add_child(rows)
	rows.add_child(_build_file_row())
	rows.add_child(_build_tool_row())

	_canvas = MapCanvasScript.new()
	_canvas.name = "MapCanvas"
	_canvas.position = Vector2(0.0, TOOLBAR_HEIGHT)
	_canvas.custom_minimum_size = Vector2(FIELD_WIDTH, FIELD_HEIGHT)
	_canvas.size = Vector2(FIELD_WIDTH, FIELD_HEIGHT)
	_canvas.setup(_doc)
	_canvas.changed.connect(_on_map_changed)
	_canvas.message.connect(_on_canvas_message)
	add_child(_canvas)


func _build_file_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Map name"
	_name_edit.custom_minimum_size = Vector2(150.0, 22.0)
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.size_flags_stretch_ratio = 1.4
	_name_edit.max_length = 40
	_name_edit.text_changed.connect(_on_name_changed)
	_style_line_edit(_name_edit)
	row.add_child(_name_edit)

	row.add_child(_make_button("New", _on_new_pressed, "default", 46.0))
	row.add_child(_make_button("Save", _on_save_pressed, "primary", 50.0))
	row.add_child(_make_button("Save As", _on_save_as_pressed, "default", 62.0))

	_load_option = OptionButton.new()
	_load_option.custom_minimum_size = Vector2(96.0, 22.0)
	_load_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_option.size_flags_stretch_ratio = 1.1
	_load_option.focus_mode = Control.FOCUS_ALL
	_load_option.tooltip_text = "Load a custom map from SaveGame."
	UITheme.style_option(_load_option)
	_load_option.get_popup().about_to_popup.connect(_refresh_load_list)
	row.add_child(_load_option)

	_load_button = _make_button("Load", _on_load_pressed, "default", 46.0)
	row.add_child(_load_button)

	_delete_button = _make_button("Delete", _on_delete_pressed, "danger", 54.0)
	row.add_child(_delete_button)

	row.add_child(_make_button("Play Test", _on_play_pressed, "primary", 68.0))
	row.add_child(_make_button("Back", _on_back_pressed, "default", 44.0))
	return row


func _build_tool_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)

	var group := ButtonGroup.new()
	for tool_def in TOOLS:
		var tool_id := String(tool_def["id"])
		var button := _make_button(String(tool_def["label"]), func() -> void: _select_tool(tool_id),
			"default", 46.0)
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = String(tool_def["hint"])
		row.add_child(button)
		_tool_buttons[tool_id] = button

	var snap := CheckBox.new()
	snap.text = "Snap 20"
	snap.custom_minimum_size = Vector2(72.0, 22.0)
	snap.focus_mode = Control.FOCUS_ALL
	snap.tooltip_text = "Snap new and dragged points to a 20 px grid."
	UITheme.style_check_box(snap)
	snap.add_theme_font_size_override("font_size", 11)
	snap.toggled.connect(_on_snap_toggled)
	row.add_child(snap)

	row.add_child(_make_button("Undo", _on_undo_pressed, "default", 46.0))
	row.add_child(_make_button("Clear", _on_clear_pressed, "danger", 46.0))

	_status_label = UITheme.make_label("", 10, UITheme.MUTED)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_status_label)
	return row


func _make_button(text_value: String, callback: Callable, variant: String, min_width: float) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(min_width, 22.0)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 11)
	UITheme.style_button(button, variant, 5, 0)
	button.pressed.connect(callback)
	return button


func _style_line_edit(edit: LineEdit) -> void:
	edit.add_theme_font_size_override("font_size", 11)
	edit.add_theme_color_override("font_color", UITheme.TEXT)
	edit.add_theme_color_override("font_placeholder_color", UITheme.MUTED)
	edit.add_theme_color_override("caret_color", UITheme.ACCENT)
	edit.add_theme_color_override("selection_color", Color(UITheme.ACCENT.r, UITheme.ACCENT.g, UITheme.ACCENT.b, 0.35))
	edit.add_theme_stylebox_override("normal", UITheme.panel_box(UITheme.PANEL_ALT, UITheme.BORDER, 1, 5, 5))
	edit.add_theme_stylebox_override("focus", UITheme.panel_box(UITheme.PANEL_ALT, UITheme.ACCENT, 1, 5, 5))


func _focus_default() -> void:
	if is_instance_valid(_name_edit) and _name_edit.is_inside_tree():
		_name_edit.grab_focus()


## ------------------------------------------------------------------ tools ---

func _select_tool(tool_id: String) -> void:
	if not _tool_buttons.has(tool_id):
		return
	for id in _tool_buttons.keys():
		var button: Button = _tool_buttons[id]
		button.set_pressed_no_signal(id == tool_id)
		UITheme.style_button(button, "primary" if id == tool_id else "default", 5, 0)
	if _canvas != null:
		_canvas.set_tool(tool_id)
	_set_status(_tool_hint(tool_id), false)


func _tool_hint(tool_id: String) -> String:
	for tool_def in TOOLS:
		if String(tool_def["id"]) == tool_id:
			return String(tool_def["hint"])
	return ""


func _on_snap_toggled(enabled: bool) -> void:
	if _canvas != null:
		_canvas.set_snap(enabled)


## ----------------------------------------------------------------- actions ---

func _on_name_changed(new_text: String) -> void:
	if not _suppress_name_changed:
		_doc.name = new_text
		_dirty = true


func _on_new_pressed() -> void:
	new_map()
	_set_status("New map. Add at least 2 waypoints, then set the base.", false)


func _on_save_pressed() -> void:
	save_map()


func _on_save_as_pressed() -> void:
	save_map_as()


func _on_load_pressed() -> void:
	var index := _load_option.selected
	if index < 0:
		_set_status("No saved maps to load.", true)
		return
	var map_id := _option_map_id(index)
	if map_id.is_empty():
		_set_status("No saved maps to load.", true)
		return
	load_map(map_id)


func _on_delete_pressed() -> void:
	if _doc.id.is_empty():
		_set_status("Nothing to delete: save or load a map first.", true)
		return
	var now := Time.get_ticks_msec()
	if now <= _delete_armed_until:
		_delete_armed_until = 0
		_delete_button.text = "Delete"
		delete_map(_doc.id)
		return
	_delete_armed_until = now + 3000
	_delete_button.text = "Sure?"
	_set_status("Press Delete again within 3 s to remove '%s'." % _doc.name, true)


func _on_play_pressed() -> void:
	play_test()


func _on_back_pressed() -> void:
	Events.screen_requested.emit("menu", {})


func _on_undo_pressed() -> void:
	undo()


func _on_clear_pressed() -> void:
	clear_map()


func _on_map_changed() -> void:
	_dirty = true
	_update_summary()


func _on_canvas_message(text_value: String, is_error: bool) -> void:
	_set_status(text_value, is_error)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	if key.ctrl_pressed and key.keycode == KEY_Z:
		undo()
		get_viewport().set_input_as_handled()
	elif key.ctrl_pressed and key.shift_pressed and key.keycode == KEY_S:
		save_map_as()
		get_viewport().set_input_as_handled()
	elif key.ctrl_pressed and key.keycode == KEY_S:
		save_map()
		get_viewport().set_input_as_handled()


## ------------------------------------------------------- public map editor ---
## Публичный API используется UI и тестом TestMapEditor.

func add_waypoint(point: Vector2) -> bool:
	var index: int = _doc.add_waypoint(point)
	if index < 0:
		_set_status("A waypoint already exists there.", true)
		return false
	_after_change()
	return true


func insert_waypoint(index: int, point: Vector2) -> bool:
	var at: int = _doc.insert_waypoint(index, point)
	if at < 0:
		_set_status("Could not insert a waypoint there.", true)
		return false
	_after_change()
	return true


func remove_waypoint(index: int) -> bool:
	if not _doc.remove_waypoint(index):
		_set_status("A map needs at least 2 waypoints.", true)
		return false
	_after_change()
	return true


func set_base_point(point: Vector2) -> void:
	_doc.set_base(point)
	_after_change()


func undo() -> bool:
	if not _doc.undo():
		_set_status("Nothing to undo.", true)
		return false
	_after_change()
	_set_status("Undo.", false)
	return true


func clear_map() -> void:
	_doc.clear_geometry()
	_after_change()
	_set_status("Field cleared. Base is unset.", false)


func new_map(map_name: String = "") -> void:
	_doc.reset()
	_doc.name = map_name
	_suppress_name_changed = true
	_name_edit.text = map_name
	_suppress_name_changed = false
	_dirty = false
	_delete_armed_until = 0
	_delete_button.text = "Delete"
	if _canvas != null:
		_canvas.setup(_doc)
		_canvas.queue_redraw()
	_refresh_load_list()
	_update_summary()


func set_map_name(map_name: String) -> void:
	_doc.name = map_name
	_suppress_name_changed = true
	_name_edit.text = map_name
	_suppress_name_changed = false
	_dirty = true
	_update_summary()


func get_current_id() -> String:
	return _doc.id


func get_current_name() -> String:
	return _doc.name


func get_waypoint_count() -> int:
	return _doc.waypoints.size()


func get_waypoints() -> PackedVector2Array:
	return _doc.waypoints.duplicate()


func get_base_point() -> Vector2:
	return _doc.base


func has_base() -> bool:
	return _doc.has_base


func get_map_data() -> Dictionary:
	return _doc.to_dict()


func validate() -> PackedStringArray:
	return _doc.validate()


func load_map(map_id: String) -> bool:
	var stored := SaveGame.get_custom_map(map_id)
	if stored.is_empty():
		_set_status("Map '%s' was not found." % map_id, true)
		return false

	_doc.load_dict(stored)
	_suppress_name_changed = true
	_name_edit.text = _doc.name
	_suppress_name_changed = false
	_dirty = false
	_delete_armed_until = 0
	_delete_button.text = "Delete"
	if _canvas != null:
		_canvas.setup(_doc)
		_canvas.queue_redraw()
	_refresh_load_list(map_id)
	_set_status("Loaded '%s' (%d waypoints)." % [_doc.name, _doc.waypoints.size()], false)
	return true


## Сохраняет под текущим id или создаёт id, если карта новая.
func save_map() -> String:
	var errors := validate()
	if not errors.is_empty():
		_set_status(String(errors[0]), true)
		return ""

	_ensure_map_name()
	if _doc.id.is_empty():
		_doc.id = _unique_id(_slugify(_doc.name))
	SaveGame.save_custom_map(_doc.id, _doc.to_dict())
	DataRegistry.register_custom_map(_doc.id, _doc.to_dict())
	_dirty = false
	_delete_armed_until = 0
	_delete_button.text = "Delete"
	_refresh_load_list(_doc.id)
	_set_status("Saved '%s' as %s." % [_doc.name, _doc.id], false)
	return _doc.id


## Всегда создаёт новую карту (id из имени с суффиксом при совпадении).
func save_map_as() -> String:
	var errors := validate()
	if not errors.is_empty():
		_set_status(String(errors[0]), true)
		return ""

	_ensure_map_name()
	_doc.id = _unique_id(_slugify(_doc.name))
	SaveGame.save_custom_map(_doc.id, _doc.to_dict())
	DataRegistry.register_custom_map(_doc.id, _doc.to_dict())
	_dirty = false
	_delete_armed_until = 0
	_delete_button.text = "Delete"
	_refresh_load_list(_doc.id)
	_set_status("Saved as '%s' (%s)." % [_doc.name, _doc.id], false)
	return _doc.id


func delete_map(map_id: String) -> bool:
	if map_id.is_empty() or SaveGame.get_custom_map(map_id).is_empty():
		_set_status("Map '%s' was not found." % map_id, true)
		return false
	SaveGame.delete_custom_map(map_id)
	DataRegistry.unregister_custom_map(map_id)
	if _doc.id == map_id:
		_doc.id = ""
	_dirty = false
	_refresh_load_list()
	_set_status("Map '%s' deleted." % map_id, false)
	return true


func play_test() -> void:
	# Валидная карта сохраняется и запускается как обычный матч.
	var map_id := save_map()
	if map_id.is_empty():
		return
	Events.screen_requested.emit("game", {
		"mode": "normal",
		"difficulty": "easy",
		"map_id": map_id,
		"cash": 30,
	})
	_set_status("Launching test match on '%s'..." % map_id, false)


## ------------------------------------------------------------- persistence ---

func _ensure_map_name() -> void:
	if _doc.name.strip_edges().is_empty():
		_doc.name = "Untitled Map"
		_suppress_name_changed = true
		_name_edit.text = _doc.name
		_suppress_name_changed = false


func _slugify(value: String) -> String:
	var translit := {
		"а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "e",
		"ж": "zh", "з": "z", "и": "i", "й": "y", "к": "k", "л": "l", "м": "m",
		"н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
		"ф": "f", "х": "h", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "sch",
		"ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya",
	}
	var slug := ""
	var last_dash := true
	for i in value.length():
		var ch := value.substr(i, 1).to_lower()
		var mapped: String = translit.get(ch, ch)
		var is_word := (mapped >= "a" and mapped <= "z") or (mapped >= "0" and mapped <= "9")
		if is_word:
			slug += mapped
			last_dash = false
		elif not last_dash:
			slug += "-"
			last_dash = true
	slug = slug.trim_prefix("-").trim_suffix("-")
	if slug.is_empty():
		slug = "map-%d" % Time.get_unix_time_from_system()
	return slug.left(40)


func _unique_id(base_slug: String) -> String:
	var candidate := base_slug if not base_slug.is_empty() else "map"
	var suffix := 2
	while _id_taken(candidate):
		candidate = "%s-%d" % [base_slug, suffix]
		suffix += 1
	return candidate


func _id_taken(map_id: String) -> bool:
	if not SaveGame.get_custom_map(map_id).is_empty():
		return true
	for entry in DataRegistry.map_list():
		if String(entry.get("id", "")) == map_id:
			return true
	return false


func _refresh_load_list(select_id: String = "") -> void:
	if _load_option == null:
		return
	var previous := select_id
	if previous.is_empty():
		var index := _load_option.selected
		if index >= 0:
			previous = _option_map_id(index)

	_load_option.clear()
	var maps: Array = SaveGame.list_custom_maps()
	if maps.is_empty():
		_load_option.add_item("— no maps —")
		_load_option.set_item_disabled(0, true)
		_load_button.disabled = true
		return
	_load_button.disabled = false
	var select_index := 0
	for i in maps.size():
		var map_id := String(maps[i].get("id", ""))
		var map_name := String(maps[i].get("name", map_id))
		_load_option.add_item(map_name)
		_load_option.set_item_metadata(i, map_id)
		if map_id == previous:
			select_index = i
	_load_option.select(select_index)


func _option_map_id(index: int) -> String:
	if _load_option == null or index < 0 or index >= _load_option.item_count:
		return ""
	var meta: Variant = _load_option.get_item_metadata(index)
	return "" if meta == null else String(meta)


## ----------------------------------------------------------------- feedback ---

func _after_change() -> void:
	_dirty = true
	if _canvas != null:
		_canvas.queue_redraw()
	_update_summary()


func _update_summary() -> void:
	var count: int = int(_doc.waypoints.size())
	var base_state := "set" if _doc.has_base else "unset"
	var errors := validate()
	if errors.is_empty():
		_set_status("Ready • %d waypoints • base %s" % [count, base_state], false)
	else:
		var color_ok: bool = count >= MapDocument.MIN_WAYPOINTS
		_set_status("Waypoints %d/%d • base %s" % [count, MapDocument.MIN_WAYPOINTS, base_state],
			not color_ok)


func _set_status(text_value: String, is_error: bool) -> void:
	if _status_label == null:
		return
	_status_label.text = text_value
	_status_label.tooltip_text = text_value
	_status_label.add_theme_color_override("font_color", UITheme.DANGER if is_error else UITheme.MUTED)
