extends Control
## Панель выбранной турели: имя/оружие, статы с прогрессом, апгрейды и продажа.
##
## Строится кодом (как HUD), TurretInfo.tscn — только корневой Control.
## Корень полностью прозрачен для мыши (IGNORE), перехватывает клики только
## PanelContainer (STOP) — клики по полю вне панели уходят в GameWorld.
##
## Все числа берутся из Turret.get_stats_snapshot(); панель ничего не считает
## сама, чтобы не дублировать правила AS2 (замена стата, ceil(70%) при продаже).

const UITheme = preload("res://scripts/ui/ui_theme.gd")

## Ширина панели в виртуальных пикселях (поле матча 720x535).
const PANEL_WIDTH := 212.0
const SCREEN_MARGIN := 8.0
## Верхняя панель HUD — 34 px, нижний магазин — 52 px; панель живёт между ними.
const TOP_OFFSET := 42.0

const STAT_KEYS := ["damage", "range", "rate"]

signal closed

var _world = null
var _turret = null
var _built := false

var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _close_button: Button
var _stat_values: Dictionary = {}
var _stat_levels: Dictionary = {}
var _stat_bars: Dictionary = {}
var _upgrade_buttons: Dictionary = {}
var _sell_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_built()
	_connect_game_signals()


## ------------------------------------------------------------------ public ---

## Ссылка на GameWorld — нужна только для продажи (world.sell_turret).
func setup(world) -> void:
	_world = world


func show_turret(turret) -> void:
	_ensure_built()
	_connect_game_signals()
	_disconnect_turret()

	_turret = turret
	if not _is_turret_valid():
		_turret = null
		hide_info()
		return

	if _turret.has_signal("upgraded"):
		_turret.upgraded.connect(_on_turret_upgraded)
	if _turret.has_signal("sold"):
		_turret.sold.connect(_on_turret_sold)

	visible = true
	refresh()
	call_deferred("_grab_initial_focus")


func hide_info() -> void:
	_disconnect_turret()
	_turret = null
	_release_focus()
	visible = false


func refresh() -> void:
	if not visible or not _is_turret_valid():
		return

	var snap: Dictionary = _turret.get_stats_snapshot()
	var levels: Dictionary = snap.get("levels", {})
	var max_levels: Dictionary = snap.get("max_levels", {})
	var amounts: Dictionary = snap.get("upgrade_amounts", {})
	var costs: Dictionary = snap.get("upgrade_costs", {})
	var percents: Dictionary = snap.get("upgrade_percent", {})

	_title.text = String(snap.get("display_name", ""))
	_subtitle.text = String(snap.get("weapon_type", ""))
	_subtitle.tooltip_text = "%s • %s" % [
		String(snap.get("weapon_type", "")),
		tr("Shot every %s s") % _format_number(float(snap.get("fire_interval", 0.0)), 2),
	]

	for stat_type in STAT_KEYS:
		var key := String(stat_type)
		var current := float(snap.get(key, 0.0))
		var value_label: Label = _stat_values[key]
		value_label.text = _format_number(current)
		value_label.tooltip_text = "%s: %s" % [tr(_stat_label(key)), _format_number(current)]

		var level := int(levels.get(key, 0))
		var max_level := int(max_levels.get(key, 0))
		var level_label: Label = _stat_levels[key]
		level_label.text = "Lv %d/%d" % [level, max_level]

		var bar: ProgressBar = _stat_bars[key]
		bar.value = float(int(percents.get(key, 0)))

		var button: Button = _upgrade_buttons[key]
		var cost := int(costs.get(key, -1))
		if cost < 0:
			button.text = "%s — MAX" % tr(_stat_label(key))
			button.tooltip_text = tr("Max level reached")
			button.disabled = true
		else:
			# Следующий уровень показываем как N+1 (в API уровни с нуля).
			button.text = "%s Lv %d — $%d" % [
				tr(_stat_label(key)),
				mini(level + 1, max_level),
				cost,
			]
			button.tooltip_text = "%s: %s → %s\n%s" % [
				tr(_stat_label(key)),
				_format_number(current),
				_format_number(float(amounts.get(key, 0.0))),
				tr("Cost: $%d") % cost,
			]
			button.disabled = not _turret.can_upgrade(key)

	_sell_button.text = "%s — $%d" % [tr("Sell"), int(snap.get("sell_value", 0))]
	_sell_button.tooltip_text = tr("Refund 70% of invested cash")


func has_turret() -> bool:
	return visible and _is_turret_valid()


## ------------------------------------------------------------------- build ---

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_panel()
	visible = false


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.offset_left = -PANEL_WIDTH - SCREEN_MARGIN
	_panel.offset_right = -SCREEN_MARGIN
	_panel.offset_top = TOP_OFFSET
	_panel.offset_bottom = TOP_OFFSET
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_END
	_panel.add_theme_stylebox_override(
		"panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 1, 8, 10, 10)
	)
	add_child(_panel)

	var box := VBoxContainer.new()
	box.name = "Content"
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_child(box)

	box.add_child(_build_header())
	box.add_child(_build_separator())

	for stat_type in STAT_KEYS:
		box.add_child(_build_stat_row(stat_type))

	box.add_child(_build_separator())

	for stat_type in STAT_KEYS:
		box.add_child(_build_upgrade_button(stat_type))

	box.add_child(_build_separator())
	box.add_child(_build_sell_button())


func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	header.mouse_filter = Control.MOUSE_FILTER_PASS

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(titles)

	_title = UITheme.make_label("", 15, UITheme.TEXT)
	_title.name = "Title"
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_title)

	_subtitle = UITheme.make_label("", 10, UITheme.MUTED)
	_subtitle.name = "WeaponType"
	_subtitle.clip_text = true
	titles.add_child(_subtitle)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "×"
	_close_button.tooltip_text = tr("Close (Esc)")
	_close_button.custom_minimum_size = Vector2(24.0, 22.0)
	_close_button.focus_mode = Control.FOCUS_ALL
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close_button.add_theme_font_size_override("font_size", 16)
	UITheme.style_button(_close_button, "default", 2, 0)
	_close_button.pressed.connect(_on_close_pressed)
	header.add_child(_close_button)

	return header


func _build_stat_row(stat_type: String) -> Control:
	var wrapper := VBoxContainer.new()
	wrapper.name = "Stat_%s" % stat_type.capitalize()
	wrapper.add_theme_constant_override("separation", 1)
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.add_child(row)

	var name_label := UITheme.make_label(tr(_stat_label(stat_type)), 11, UITheme.MUTED)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_label)

	var value_label := UITheme.make_label("0", 12, UITheme.TEXT)
	value_label.name = "%sValue" % stat_type.capitalize()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(value_label)
	_stat_values[stat_type] = value_label

	var level_label := UITheme.make_label("Lv 0/0", 10, UITheme.MUTED)
	level_label.name = "%sLevel" % stat_type.capitalize()
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level_label.custom_minimum_size = Vector2(42.0, 0.0)
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(level_label)
	_stat_levels[stat_type] = level_label

	var bar := ProgressBar.new()
	bar.name = "%sBar" % stat_type.capitalize()
	bar.show_percentage = false
	bar.max_value = 100.0
	bar.value = 0.0
	bar.custom_minimum_size = Vector2(0.0, 5.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override(
		"background", UITheme.panel_box(UITheme.PANEL_ALT, UITheme.BORDER, 1, 2, 0, 0)
	)
	bar.add_theme_stylebox_override(
		"fill", UITheme.panel_box(UITheme.ACCENT, UITheme.ACCENT, 0, 2, 0, 0)
	)
	wrapper.add_child(bar)
	_stat_bars[stat_type] = bar

	return wrapper


func _build_upgrade_button(stat_type: String) -> Button:
	var button := Button.new()
	button.name = "Upgrade%s" % stat_type.capitalize()
	button.text = tr(_stat_label(stat_type))
	button.custom_minimum_size = Vector2(0.0, 28.0)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 11)
	UITheme.style_button(button, "default", 6, 3)
	button.pressed.connect(_on_upgrade_pressed.bind(stat_type))
	_upgrade_buttons[stat_type] = button
	return button


func _build_sell_button() -> Button:
	_sell_button = Button.new()
	_sell_button.name = "SellButton"
	_sell_button.text = tr("Sell")
	_sell_button.custom_minimum_size = Vector2(0.0, 30.0)
	_sell_button.focus_mode = Control.FOCUS_ALL
	_sell_button.add_theme_font_size_override("font_size", 12)
	UITheme.style_button(_sell_button, "danger", 6, 3)
	_sell_button.pressed.connect(_on_sell_pressed)
	return _sell_button


func _build_separator() -> Control:
	var line := ColorRect.new()
	line.color = UITheme.BORDER
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## ---------------------------------------------------------------- handlers ---

func _on_upgrade_pressed(stat_type: String) -> void:
	if not _is_turret_valid():
		return
	if not _turret.can_upgrade(stat_type):
		return
	# upgraded -> _on_turret_upgraded обновит панель; refresh() здесь — на случай
	# турели без сигнала.
	if _turret.upgrade(stat_type):
		refresh()


func _on_sell_pressed() -> void:
	if not _is_turret_valid():
		return
	var turret = _turret
	if _world != null and _world.has_method("sell_turret"):
		# world.sell_turret эмитит turret.sold -> _on_turret_sold закроет панель.
		_world.sell_turret(turret)
	else:
		hide_info()


func _on_close_pressed() -> void:
	hide_info()
	closed.emit()


func _on_turret_upgraded(_upgrade_type: String, _level: int) -> void:
	refresh()


func _on_turret_sold(_value: int) -> void:
	hide_info()
	closed.emit()


func _on_cash_changed(_value: int) -> void:
	if visible:
		refresh()


## ---------------------------------------------------------------- helpers ---

func _is_turret_valid() -> bool:
	return _turret != null and is_instance_valid(_turret) and _turret.is_inside_tree()


func _disconnect_turret() -> void:
	if _turret == null or not is_instance_valid(_turret):
		return
	if _turret.has_signal("upgraded") and _turret.upgraded.is_connected(_on_turret_upgraded):
		_turret.upgraded.disconnect(_on_turret_upgraded)
	if _turret.has_signal("sold") and _turret.sold.is_connected(_on_turret_sold):
		_turret.sold.disconnect(_on_turret_sold)


func _connect_game_signals() -> void:
	if not GameState.cash_changed.is_connected(_on_cash_changed):
		GameState.cash_changed.connect(_on_cash_changed)


func _exit_tree() -> void:
	_disconnect_turret()
	if GameState.cash_changed.is_connected(_on_cash_changed):
		GameState.cash_changed.disconnect(_on_cash_changed)


func _grab_initial_focus() -> void:
	if not visible:
		return
	for stat_type in STAT_KEYS:
		var button: Button = _upgrade_buttons.get(stat_type)
		if button != null and is_instance_valid(button) and not button.disabled:
			button.grab_focus()
			return
	if is_instance_valid(_close_button):
		_close_button.grab_focus()


func _release_focus() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null and is_ancestor_of(focus_owner):
		focus_owner.release_focus()


func _stat_label(stat_type: String) -> String:
	match stat_type:
		"damage":
			return "Damage"
		"range":
			return "Range"
		"rate":
			return "Rate"
	return stat_type.capitalize()


func _format_number(value: float, decimals: int = 0) -> String:
	if decimals <= 0 and is_equal_approx(value, round(value)):
		return "%d" % int(round(value))
	if decimals > 0:
		return ("%." + str(decimals) + "f") % value
	return "%.1f" % value
