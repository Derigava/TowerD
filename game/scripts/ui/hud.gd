extends Control
## HUD матча: верхняя панель, панель турелей, экран результата.
## Весь UI строится кодом; сцена HUD.tscn — только корневой Control.

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const TurretInfoScene := preload("res://scenes/ui/TurretInfo.tscn")

signal turret_selected(id: String)
signal turret_info_closed
signal pause_toggled
signal speed_toggled
signal restart_requested
signal menu_requested

var _controller: Node = null
var _built := false
var _selected_turret := ""
var _map_name := ""
var _turret_info = null
var _info_turret = null

var _map_label: Label
var _cash_label: Label
var _lives_label: Label
var _wave_label: Label
var _kills_label: Label
var _speed_button: Button
var _pause_button: Button

var _turret_buttons: Dictionary = {}
var _turret_row: HBoxContainer = null

var _result_overlay: Control
var _result_title: Label
var _result_stats: Label
var _restart_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## ------------------------------------------------------------- public API ---

func setup(controller: Node) -> void:
	_controller = controller
	_map_name = String(DataRegistry.get_map(GameState.map_id).get("name", GameState.map_id))
	if not _built:
		_build_ui()
		_built = true
		_connect_game_signals()
	refresh()


func refresh() -> void:
	if not _built:
		return

	var map_name := _map_name
	_map_label.text = "Map: %s" % map_name
	_cash_label.text = "Cash: $%d" % GameState.cash
	_lives_label.text = "Lives: %d" % GameState.lives
	_wave_label.text = "Wave: %d" % GameState.wave
	_kills_label.text = "Kills: %d" % GameState.total_kills

	_speed_button.text = _format_speed(GameClock.speed)
	_pause_button.text = "Resume" if GameClock.paused else "Pause"

	refresh_turret_info()


## Панель выбранной турели. Инстанцируется один раз в _build_ui().
func show_turret_info(turret: Node) -> void:
	if not _built or _turret_info == null:
		return
	if not is_instance_valid(turret):
		hide_turret_info()
		return
	_info_turret = turret
	_turret_info.show_turret(turret)


func hide_turret_info() -> void:
	_info_turret = null
	if _turret_info != null:
		_turret_info.hide_info()


func refresh_turret_info() -> void:
	if _turret_info == null:
		return
	if _info_turret != null and is_instance_valid(_info_turret):
		_turret_info.refresh()
	else:
		_turret_info.hide_info()


func has_turret_info() -> bool:
	return _turret_info != null and _turret_info.has_turret()


func set_selected_turret(id: String) -> void:
	_selected_turret = id
	if not _built:
		return
	_style_turret_buttons()


func show_result(victory: bool) -> void:
	if not _built:
		return
	hide_turret_info()
	_result_title.text = "VICTORY" if victory else "GAME OVER"
	_result_title.add_theme_color_override("font_color", UITheme.ACCENT if victory else UITheme.DANGER)
	_result_stats.text = "Kills: %d\nWave: %d\nCash: $%d" % [
		GameState.total_kills,
		GameState.wave,
		GameState.cash,
	]
	_result_overlay.visible = true
	_result_overlay.move_to_front()
	call_deferred("_focus_button", _restart_button)


func hide_result() -> void:
	if _result_overlay != null:
		_result_overlay.visible = false


## ------------------------------------------------------------------- build ---

func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_bar()
	_build_bottom_bar()
	_build_turret_info()
	_build_result_overlay()


## Панель живёт под оверлеем результата: он перекрывает её при победе/поражении.
func _build_turret_info() -> void:
	_turret_info = TurretInfoScene.instantiate()
	_turret_info.name = "TurretInfo"
	add_child(_turret_info)
	_turret_info.setup(_resolve_world())
	if _turret_info.has_signal("closed"):
		_turret_info.closed.connect(_on_turret_info_closed)


## HUD получает controller (Game) или напрямую GameWorld (тесты).
func _resolve_world():
	if _controller == null:
		return null
	if _controller.has_method("sell_turret"):
		return _controller
	if "world" in _controller:
		return _controller.get("world")
	return null


func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	bar.anchor_right = 1.0
	bar.offset_left = 0.0
	bar.offset_top = 0.0
	bar.offset_right = 0.0
	bar.offset_bottom = 34.0
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_stylebox_override("panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 0, 0, 6))
	add_child(bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_child(row)

	_map_label = _stat_label("Map: —")
	_cash_label = _stat_label("Cash: $0")
	_lives_label = _stat_label("Lives: 0")
	_wave_label = _stat_label("Wave: 0")
	_kills_label = _stat_label("Kills: 0")
	for label in [_map_label, _cash_label, _lives_label, _wave_label, _kills_label]:
		row.add_child(label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	_speed_button = Button.new()
	_speed_button.text = "1x"
	_speed_button.custom_minimum_size = Vector2(46.0, 22.0)
	_speed_button.focus_mode = Control.FOCUS_ALL
	_speed_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_speed_button.tooltip_text = "Cycle game speed (1x / 2x / 4x)"
	_speed_button.add_theme_font_size_override("font_size", 12)
	UITheme.style_button(_speed_button, "default", 6, 2)
	_speed_button.pressed.connect(func() -> void: speed_toggled.emit())
	row.add_child(_speed_button)

	_pause_button = Button.new()
	_pause_button.text = "Pause"
	_pause_button.custom_minimum_size = Vector2(68.0, 22.0)
	_pause_button.focus_mode = Control.FOCUS_ALL
	_pause_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pause_button.tooltip_text = "Pause / resume (Space)"
	_pause_button.add_theme_font_size_override("font_size", 12)
	UITheme.style_button(_pause_button, "default", 6, 2)
	_pause_button.pressed.connect(func() -> void: pause_toggled.emit())
	row.add_child(_pause_button)


func _build_bottom_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "BuildBar"
	bar.anchor_top = 1.0
	bar.anchor_right = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 0.0
	bar.offset_top = -52.0
	bar.offset_right = 0.0
	bar.offset_bottom = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_stylebox_override("panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 0, 0, 8))
	add_child(bar)

	var scroll := ScrollContainer.new()
	scroll.name = "TurretScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_child(scroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(row)
	_turret_row = row

	# Подсказка не занимает место в магазине (иначе 16 турелей не влезают).
	var hint := UITheme.make_label(
		"Esc: cancel • Space: pause • 1-9: select turret",
		10,
		UITheme.MUTED
	)
	hint.name = "Hint"
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 8.0
	hint.offset_top = -68.0
	hint.offset_right = 400.0
	hint.offset_bottom = -54.0
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)

	_populate_turret_row()


## Пересобирает кнопки магазина из доступных турелей (учёт разблокировок).
func _populate_turret_row() -> void:
	if _turret_row == null:
		return
	for child in _turret_row.get_children():
		child.queue_free()
	_turret_buttons.clear()

	var ids: Array = GameState.available_turrets() if GameState.has_method("available_turrets") else DataRegistry.buildable_turrets()
	for id in ids:
		var turret_id := String(id)
		var definition := DataRegistry.get_turret(turret_id)
		var button := Button.new()
		button.name = "Turret_%s" % turret_id
		button.text = "%s (%d)" % [
			String(definition.get("display_name", turret_id)),
			int(definition.get("cost", 0)),
		]
		button.tooltip_text = "%s — $%d" % [
			String(definition.get("display_name", turret_id)),
			int(definition.get("cost", 0)),
		]
		button.custom_minimum_size = Vector2(84.0, 36.0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_size_override("font_size", 12)
		button.set_meta("turret_id", turret_id)
		UITheme.style_button(button)
		button.pressed.connect(_on_turret_pressed.bind(turret_id))
		_turret_row.add_child(button)
		_turret_buttons[turret_id] = button

	_style_turret_buttons()


func _build_result_overlay() -> void:
	_result_overlay = Control.new()
	_result_overlay.name = "ResultOverlay"
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	add_child(_result_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360.0, 0.0)
	panel.add_theme_stylebox_override("panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 1, 10, 24))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	_result_title = UITheme.make_label("GAME OVER", 32, UITheme.DANGER)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_title)

	_result_stats = UITheme.make_label("Kills: 0\nWave: 0\nCash: $0", 15, UITheme.TEXT)
	_result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_stats)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)

	_restart_button = Button.new()
	_restart_button.text = "Restart"
	_restart_button.custom_minimum_size = Vector2(0.0, 36.0)
	_restart_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_restart_button.focus_mode = Control.FOCUS_ALL
	UITheme.style_button(_restart_button, "primary")
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	buttons.add_child(_restart_button)

	var menu_button := Button.new()
	menu_button.text = "Menu"
	menu_button.custom_minimum_size = Vector2(0.0, 36.0)
	menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_button.focus_mode = Control.FOCUS_ALL
	UITheme.style_button(menu_button)
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	buttons.add_child(menu_button)


## ----------------------------------------------------------------- helpers ---

func _stat_label(text_value: String) -> Label:
	var label := UITheme.make_label(text_value, 12, UITheme.TEXT)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


func _format_speed(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return "%dx" % int(round(value))
	return "%.1fx" % value


func _on_turret_pressed(id: String) -> void:
	set_selected_turret(id)
	turret_selected.emit(id)


## Панель закрыта сама (крестик/Esc/продажа) — сообщаем Game, чтобы снять
## подсветку радиуса у турели.
func _on_turret_info_closed() -> void:
	_info_turret = null
	turret_info_closed.emit()


func _style_turret_buttons() -> void:
	for key in _turret_buttons.keys():
		var id := String(key)
		var button: Button = _turret_buttons[key]
		if not is_instance_valid(button):
			continue
		UITheme.style_button(button, "selected" if id == _selected_turret else "default")


func _focus_button(button: Button) -> void:
	if is_instance_valid(button) and button.is_visible_in_tree():
		button.grab_focus()


## ----------------------------------------------------------------- signals ---

func _connect_game_signals() -> void:
	if not GameState.cash_changed.is_connected(_on_int_state_changed):
		GameState.cash_changed.connect(_on_int_state_changed)
	if not GameState.lives_changed.is_connected(_on_int_state_changed):
		GameState.lives_changed.connect(_on_int_state_changed)
	if not GameState.wave_changed.is_connected(_on_int_state_changed):
		GameState.wave_changed.connect(_on_int_state_changed)
	if not GameState.kills_changed.is_connected(_on_int_state_changed):
		GameState.kills_changed.connect(_on_int_state_changed)
	if not GameClock.paused_changed.is_connected(_on_paused_changed):
		GameClock.paused_changed.connect(_on_paused_changed)
	if not GameClock.speed_changed.is_connected(_on_speed_changed):
		GameClock.speed_changed.connect(_on_speed_changed)
	if GameState.has_signal("turrets_changed") and not GameState.turrets_changed.is_connected(_on_turrets_changed):
		GameState.turrets_changed.connect(_on_turrets_changed)


func _on_turrets_changed() -> void:
	_populate_turret_row()
	refresh()


## Симметрично setup(): снимаем подписки с автолоадов до освобождения HUD,
## чтобы старый экран не получал сигналы нового матча.
func _exit_tree() -> void:
	if GameState.cash_changed.is_connected(_on_int_state_changed):
		GameState.cash_changed.disconnect(_on_int_state_changed)
	if GameState.lives_changed.is_connected(_on_int_state_changed):
		GameState.lives_changed.disconnect(_on_int_state_changed)
	if GameState.wave_changed.is_connected(_on_int_state_changed):
		GameState.wave_changed.disconnect(_on_int_state_changed)
	if GameState.kills_changed.is_connected(_on_int_state_changed):
		GameState.kills_changed.disconnect(_on_int_state_changed)
	if GameClock.paused_changed.is_connected(_on_paused_changed):
		GameClock.paused_changed.disconnect(_on_paused_changed)
	if GameClock.speed_changed.is_connected(_on_speed_changed):
		GameClock.speed_changed.disconnect(_on_speed_changed)
	if GameState.has_signal("turrets_changed") and GameState.turrets_changed.is_connected(_on_turrets_changed):
		GameState.turrets_changed.disconnect(_on_turrets_changed)


func _on_int_state_changed(_value: int) -> void:
	refresh()


func _on_match_finished(victory: bool) -> void:
	show_result(victory)


func _on_paused_changed(_paused: bool) -> void:
	refresh()


func _on_speed_changed(_speed: float) -> void:
	refresh()
