extends "res://scripts/ui/expedition_overlay_base.gd"

# --- modular modules ---
const ExpeditionScreens := preload("res://scripts/ui/expedition_screens.gd")


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 60

func _ready() -> void:
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_resized):
		vp.size_changed.connect(_on_resized)

func is_open() -> bool:
	return visible

func close() -> void:
	visible = false
	_confirm_replace = false

func open_setup(store, preserve: bool = false) -> void:
	_store = store
	screen = "setup"
	_confirm_replace = false
	if not preserve:
		_selected_factions = []
		_selected_vows = []
		_focused_vow = ""
		selected_mirror = false
	_status = ""
	_blocked_reason = ""
	_pending_offer_id = ""
	_selected_offer_id = ""
	_open()

func open_route(store) -> void:
	_store = store
	screen = "route"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_open()

func open_supply(store) -> void:
	_store = store
	screen = "supply"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_pending_offer_id = ""
	_selected_offer_id = ""
	_open()

func open_mirror(store) -> void:
	_store = store
	screen = "mirror"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_open()

func open_result(store) -> void:
	_store = store
	screen = "result"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_open()

func show_message(text: String) -> void:
	_blocked_reason = text
	if visible:
		_rebuild()

func back() -> void:
	if _confirm_replace:
		_confirm_replace = false
		_rebuild()
		return
	menu_requested.emit()

func _open() -> void:
	visible = true
	_rebuild()
	if is_inside_tree():
		move_to_front()

func _on_resized() -> void:
	if visible:
		_rebuild()

func _clear() -> void:
	if _root != null and is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_root = null
	_faction_buttons.clear()
	_vow_buttons.clear()
	_status_label = null
	_start_button = null
	_continue_button = null

func _safe_insets(viewport_size: Vector2) -> Dictionary:
	var out := {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
	if not OS.has_feature("mobile"):
		return out
	var win_size := DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return out
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return out
	var sx: float = viewport_size.x / float(win_size.x)
	var sy: float = viewport_size.y / float(win_size.y)
	out["left"] = maxf(0.0, float(safe.position.x) * sx)
	out["top"] = maxf(0.0, float(safe.position.y) * sy)
	out["right"] = maxf(0.0, float(win_size.x - safe.end.x) * sx)
	out["bottom"] = maxf(0.0, float(win_size.y - safe.end.y) * sy)
	return out

func _rebuild() -> void:
	_clear()
	var viewport_size := size if size.x >= 2.0 and size.y >= 2.0 else (get_viewport_rect().size if is_inside_tree() else Vector2(1152, 648))
	if viewport_size.x < 2.0 or viewport_size.y < 2.0:
		viewport_size = Vector2(1152, 648)
	var inset := _safe_insets(viewport_size)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.055, 0.047, 0.97)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	# The backdrop is replaced together with the logical root on the next rebuild.
	_root = VBoxContainer.new()
	_root.name = "ExpeditionRoot"
	_root.add_theme_constant_override("separation", 10)
	var left_margin: float = 24.0 + float(inset["left"])
	var right_margin: float = 24.0 + float(inset["right"])
	var top_margin: float = 20.0 + float(inset["top"])
	var bottom_margin: float = 20.0 + float(inset["bottom"])
	_root.position = Vector2(left_margin, top_margin)
	_root.size = Vector2(maxf(280.0, viewport_size.x - left_margin - right_margin),
		maxf(300.0, viewport_size.y - top_margin - bottom_margin))
	add_child(_root)
	# Keep exactly one full-screen backdrop behind the newly allocated root.
	for child in get_children():
		if child is ColorRect and child != backdrop:
			child.queue_free()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Kit.panel_style(false, 560.0))
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	if _confirm_replace:
		_build_replace_confirmation(content)
	elif screen == "route":
		_build_route(content)
	elif screen == "supply":
		_build_supply(content)
	elif screen == "mirror":
		_build_mirror(content)
	elif screen == "result":
		_build_result(content)
	else:
		_build_setup(content)
	for node in _root.find_children("*", "Button", true, false):
		if node is Button:
			(node as Button).focus_mode = Control.FOCUS_ALL

func _vow_accessibility(vow: Dictionary) -> String:
	var id := String(vow["id"])
	var states: Array[String] = []
	if _selected_vows.has(id):
		states.append("взята")
	if _store != null and (_store.profile.get("won_vows", []) as Array).has(id):
		states.append("пройдена")
	return "%s. %s %s" % [String(vow["title"]), String(vow["desc"]), ", ".join(states)]

func _toggle_faction(id: String) -> void:
	_status = ""
	if _selected_factions.has(id):
		_selected_factions.erase(id)
	elif _selected_factions.size() < 3:
		_selected_factions.append(id)
	else:
		_status = "Можно выбрать не более трёх фракций."
	_rebuild()

func _toggle_vow(id: String) -> void:
	_status = ""
	_focused_vow = id
	if _selected_vows.has(id):
		_selected_vows.erase(id)
	else:
		_selected_vows.append(id)
	_rebuild()

func _toggle_all_vows() -> void:
	var was_full := _selected_vows.size() == Catalog.vows().size()
	_selected_vows.clear()
	if not was_full:
		for vow in Catalog.vows():
			_selected_vows.append(String(vow["id"]))
	_rebuild()

func _validation_text() -> String:
	if _blocked_reason != "":
		return _blocked_reason
	if _status != "":
		return _status
	if _selected_factions.is_empty():
		return "Выберите 1–3 фракции."
	if _selected_factions.size() > 3:
		return "Не более трёх фракций."
	if _selected_vows.has("loyalty") and _selected_factions.size() != 1:
		return "Обет верности: оставьте ровно одну фракцию."
	if _selected_factions == ["chrono"]:
		return "Хроно: нужна фракция с атакующей башней."
	if _store != null and _store.profile.get("next_supply") != null:
		var gift_id: String = String(_store.profile["next_supply"])
		if not SupplyCatalog.supply_allowed(gift_id, _selected_vows):
			var titles: Array[String] = []
			for excluded in SupplyCatalog.supply(gift_id).get("exclude", []):
				titles.append(String(Catalog.vow(String(excluded)).get("title", excluded)))
			return "Дорожный подарок несовместим с веригой «%s»: выберите другой или откажитесь." % (", ".join(titles) if not titles.is_empty() else "выбранной")
	return ""

func _request_start() -> void:
	if _validation_text() != "":
		return
	if _store != null and _store.run != null and _store.run.state in ["prepare", "battle", "route"]:
		_confirm_replace = true
		_rebuild()
		return
	start_requested.emit(_selected_factions.duplicate(), _selected_vows.duplicate())

func _supply_title(id: String) -> String:
	return String(SupplyCatalog.supply(id).get("title", id))

func _supply_icon(id: String, size_px: float = 130.0) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = load("res://assets/expedition/relics/%s.png" % id)
	icon.custom_minimum_size = Vector2(size_px, size_px)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

func _map_name(id: String) -> String:
	return String(Maps.resolve(id).get("name", id))

func _vow_names(ids: Array) -> String:
	if ids.is_empty():
		return "нет"
	var names: Array[String] = []
	for vow in Catalog.vows():
		if ids.has(String(vow["id"])):
			names.append(String(vow["title"]))
	return ", ".join(names)

# --- delegation wrappers ---
func _heading(parent: VBoxContainer, text: String, subtitle: String = "") -> void: return ExpeditionScreens._heading(self, parent, text, subtitle)
func _build_setup(parent: VBoxContainer) -> void: return ExpeditionScreens._build_setup(self, parent)
func _build_replace_confirmation(parent: VBoxContainer) -> void: return ExpeditionScreens._build_replace_confirmation(self, parent)
func _build_route(parent: VBoxContainer) -> void: return ExpeditionScreens._build_route(self, parent)
func _build_supply(parent: VBoxContainer) -> void: return ExpeditionScreens._build_supply(self, parent)
func _build_mirror(parent: VBoxContainer) -> void: return ExpeditionScreens._build_mirror(self, parent)
func _build_result(parent: VBoxContainer) -> void: return ExpeditionScreens._build_result(self, parent)
