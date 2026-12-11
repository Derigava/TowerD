extends Control
## Экран модов: выбор item, редактирование JSON, импорт/экспорт полного мода.
## Визуально проще оригинала, но покрывает весь формат ModManager.modAsObject.

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const MODS_PATH := "res://data/mods.json"

var _mods_data: Dictionary = {}
var _item_list: ItemList
var _item_title: Label
var _item_edit: TextEdit
var _mod_edit: TextEdit
var _name_edit: LineEdit
var _status: Label
var _current_item := ""
var _overrides: Dictionary = {}


func _ready() -> void:
	_load_data()
	_build_ui()
	_load_active_mod()
	_populate_items()


func setup(_params: Dictionary) -> void:
	pass


func _load_data() -> void:
	if not FileAccess.file_exists(MODS_PATH):
		return
	var file := FileAccess.open(MODS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		_mods_data = parsed


func _load_active_mod() -> void:
	_overrides = {}
	if Mods.is_active():
		var active: Dictionary = Mods.get_mod()
		var deltas: Variant = active.get("deltas", {})
		if typeof(deltas) == TYPE_DICTIONARY:
			_overrides = (deltas as Dictionary).duplicate(true)
		if _name_edit != null:
			_name_edit.text = String(active.get("name", "custom"))
	_sync_mod_edit()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = UITheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	var title := UITheme.make_label("Mods", 20, UITheme.TEXT)
	root.add_child(title)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)

	_item_list = ItemList.new()
	_item_list.custom_minimum_size = Vector2(210, 0)
	_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_item_list.item_selected.connect(_on_item_selected)
	body.add_child(_item_list)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	body.add_child(right)

	_item_title = UITheme.make_label("Select an item", 14, UITheme.ACCENT)
	right.add_child(_item_title)

	_item_edit = TextEdit.new()
	_item_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_item_edit.placeholder_text = "JSON оверрайдов для выбранного item"
	right.add_child(_item_edit)

	var item_buttons := HBoxContainer.new()
	item_buttons.add_theme_constant_override("separation", 6)
	right.add_child(item_buttons)
	item_buttons.add_child(_button("Apply item", _on_apply_item))
	item_buttons.add_child(_button("Reset item", _on_reset_item, "danger"))

	var mod_label := UITheme.make_label("Full mod JSON (export / import)", 11, UITheme.MUTED)
	right.add_child(mod_label)
	_mod_edit = TextEdit.new()
	_mod_edit.custom_minimum_size = Vector2(0, 92)
	_mod_edit.placeholder_text = "Полный JSON мода для импорта/экспорта"
	right.add_child(_mod_edit)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 6)
	root.add_child(bottom)

	var name_label := UITheme.make_label("Name:", 12, UITheme.MUTED)
	bottom.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.text = "custom"
	_name_edit.custom_minimum_size = Vector2(110, 0)
	bottom.add_child(_name_edit)
	bottom.add_child(_button("Apply mod", _on_apply_mod, "primary"))
	bottom.add_child(_button("Clear", _on_clear, "danger"))
	bottom.add_child(_button("Export", _on_export))
	bottom.add_child(_button("Import", _on_import))
	bottom.add_child(_button("Back", _on_back))

	_status = UITheme.make_label("", 10, UITheme.MUTED)
	root.add_child(_status)


func _button(text_value: String, callback: Callable, variant: String = "default") -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_ALL
	UITheme.style_button(button, variant)
	button.pressed.connect(callback)
	return button


func _populate_items() -> void:
	_item_list.clear()
	var item_library: Dictionary = _mods_data.get("item_library", {})
	var items: Array = item_library.keys()
	items.sort_custom(func(a, b): return String(item_library[a]) < String(item_library[b]))
	for item in items:
		var index := _item_list.add_item(String(item_library[item]))
		_item_list.set_item_metadata(index, String(item))
	if _item_list.item_count > 0:
		_item_list.select(0)
		_on_item_selected(0)


func _on_item_selected(index: int) -> void:
	_current_item = String(_item_list.get_item_metadata(index))
	_item_title.text = String(_mods_data.get("item_library", {}).get(_current_item, _current_item))
	var values := {}
	var assets: Dictionary = _mods_data.get("mod_assets", {}).get(_current_item, {})
	for asset in assets.keys():
		values[String(asset)] = _value_for(_current_item, String(asset))
	_item_edit.text = JSON.stringify(values, "\t")
	_status.text = "Editing: %s" % _current_item


func _asset_default(item: String, asset: String) -> Variant:
	var defaults: Dictionary = _mods_data.get("defaults", {})
	if typeof(defaults.get(item)) == TYPE_DICTIONARY and (defaults[item] as Dictionary).has(asset):
		return (defaults[item] as Dictionary)[asset]
	if item.begins_with("Combo_"):
		var combo_name := item.substr(6)
		var combos: Dictionary = _mods_data.get("combo_defaults", {})
		if typeof(combos.get(combo_name)) == TYPE_DICTIONARY:
			return (combos[combo_name] as Dictionary).get(asset, null)
	return null


func _value_for(item: String, asset: String) -> Variant:
	if typeof(_overrides.get(item)) == TYPE_DICTIONARY and (_overrides[item] as Dictionary).has(asset):
		return (_overrides[item] as Dictionary)[asset]
	return _asset_default(item, asset)


func _on_apply_item() -> void:
	if _current_item == "":
		return
	var text := _item_edit.text.strip_edges()
	if text == "":
		text = "{}"
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_status.text = "ERROR: item JSON must be an object"
		return
	var assets: Dictionary = _mods_data.get("mod_assets", {}).get(_current_item, {})
	var entry := {}
	for asset in parsed.keys():
		if assets.has(String(asset)):
			entry[String(asset)] = parsed[asset]
	if entry.is_empty():
		_overrides.erase(_current_item)
	else:
		_overrides[_current_item] = entry
	_status.text = "Item prepared: %s (%d overrides)" % [_current_item, entry.size()]


func _on_reset_item() -> void:
	if _current_item != "":
		_overrides.erase(_current_item)
		_on_item_selected(_item_list.get_selected_items()[0] if not _item_list.get_selected_items().is_empty() else 0)
		_status.text = "Item reset"


func _commit_mod() -> bool:
	if _overrides.is_empty():
		Mods.clear_mod()
		_sync_mod_edit()
		return true
	var ok: bool = Mods.set_mod(_overrides, _name_edit.text.strip_edges() if _name_edit.text.strip_edges() != "" else "custom")
	if not ok:
		_status.text = "ERROR: mod validation failed (see console)"
	_sync_mod_edit()
	return ok


func _on_apply_mod() -> void:
	_on_apply_item()
	if _commit_mod():
		_status.text = "Applied mod: %s" % (Mods.active_name if Mods.is_active() else "cleared")


func _on_clear() -> void:
	_overrides.clear()
	Mods.clear_mod()
	_sync_mod_edit()
	if _current_item != "" and not _item_list.get_selected_items().is_empty():
		_on_item_selected(_item_list.get_selected_items()[0])
	_status.text = "Mods cleared"


func _on_export() -> void:
	var text: String = Mods.mod_to_json() if Mods.is_active() else JSON.stringify(_overrides, "\t")
	_mod_edit.text = text
	DisplayServer.clipboard_set(text)
	_status.text = "Exported to JSON (also copied)"


func _on_import() -> void:
	if Mods.set_mod_from_json(_mod_edit.text):
		_load_active_mod()
		if _current_item != "" and not _item_list.get_selected_items().is_empty():
			_on_item_selected(_item_list.get_selected_items()[0])
		_status.text = "Imported mod: %s" % Mods.active_name
	else:
		_status.text = "ERROR: import failed (invalid JSON/values)"


func _sync_mod_edit() -> void:
	if _mod_edit != null:
		_mod_edit.text = Mods.mod_to_json() if Mods.is_active() else ""


func _on_back() -> void:
	Events.screen_requested.emit("menu", {})
