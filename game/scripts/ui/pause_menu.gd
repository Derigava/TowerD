extends Control
## Внутриигровое меню паузы и настройки.
##
## Одна панель, две страницы (без отдельных экранов):
##   MainPage     — Resume / Restart / Settings / Main Menu;
##   SettingsPage — Sound, Volume, Announce wave, Smoke, Quality, Speed, Back.
## Переключение страниц — кнопка Settings и Back; настройки применяются сразу
## и пишутся в SaveGame (Audio.apply_settings подхватывает громкость/мьют).
##
## Строится кодом (как HUD/TurretInfo), PauseMenu.tscn — только корневой Control.
## Корень прозрачен для мыши (IGNORE), затемняющий ColorRect и PanelContainer
## перехватывают клики (STOP), поэтому пауза не пропускает их в мир.
## Скрипт не обрабатывает Esc — это делает Game.gd, чтобы порядок приоритетов
## (панель турели → пауза → открыть меню) был в одном месте.

const UITheme = preload("res://scripts/ui/ui_theme.gd")

const QUALITIES: Array[String] = ["low", "medium", "high"]
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]

signal resume_requested
signal restart_requested
signal menu_requested

var _built := false
var _applying := false

var _main_page: VBoxContainer
var _settings_page: VBoxContainer

var _resume_button: Button
var _settings_button: Button
var _menu_button: Button
var _back_button: Button

var _sound_check: CheckBox
var _volume_slider: HSlider
var _volume_value: Label
var _announce_check: CheckBox
var _smoke_check: CheckBox
var _quality_option: OptionButton
var _speed_option: OptionButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_built()


## --------------------------------------------------------------- public API ---

## Открыть меню на главной странице и поставить фокус на Resume.
func open() -> void:
	_ensure_built()
	show_main_page()
	refresh_from_settings()
	visible = true
	move_to_front()
	call_deferred("_focus_resume")


## Закрыть меню и снять фокус, чтобы он не остался на скрытых кнопках.
func close() -> void:
	visible = false
	_release_focus()


func is_open() -> bool:
	return visible


func is_on_settings_page() -> bool:
	return _settings_page != null and _settings_page.visible


func show_main_page() -> void:
	_ensure_built()
	_main_page.visible = true
	_settings_page.visible = false


## Возврат со страницы настроек в паузу (Esc/Back) с фокусом на Settings.
func back_to_pause() -> void:
	show_main_page()
	call_deferred("_focus_settings_button")


## Перечитать настройки из SaveGame/GameClock (при открытии меню).
func refresh_from_settings() -> void:
	_ensure_built()
	_applying = true

	var sound_enabled := bool(SaveGame.get_setting("sound", true))
	_sound_check.set_pressed_no_signal(sound_enabled)

	var volume := clampf(float(SaveGame.get_setting("sound_volume", 80)), 0.0, 100.0)
	_volume_slider.set_value_no_signal(volume)
	_volume_slider.editable = sound_enabled
	_volume_value.text = "%d%%" % int(round(volume))

	_announce_check.set_pressed_no_signal(bool(SaveGame.get_setting("sound_announce_wave", true)))
	_smoke_check.set_pressed_no_signal(bool(SaveGame.get_setting("smoke", true)))

	var quality := String(SaveGame.get_setting("quality", "high")).to_lower()
	var quality_index := QUALITIES.find(quality)
	_quality_option.select(maxi(0, quality_index))

	_speed_option.select(_speed_index(GameClock.speed))

	_applying = false


## ------------------------------------------------------------------- build ---

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_dim()
	_build_panel()
	_setup_focus_neighbors()


func _build_dim() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)


func _build_panel() -> void:
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(430.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(
		"panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 1, 12, 22)
	)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 8)
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(content)

	_main_page = _build_main_page()
	content.add_child(_main_page)

	_settings_page = _build_settings_page()
	_settings_page.visible = false
	content.add_child(_settings_page)


func _build_main_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "MainPage"
	page.add_theme_constant_override("separation", 8)
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	var title := UITheme.make_label(tr("Paused"), 28, UITheme.TEXT)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(title)

	var subtitle := UITheme.make_label(tr("The match is frozen while this menu is open."), 11, UITheme.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(subtitle)

	page.add_child(HSeparator.new())

	_resume_button = _make_button(tr("Resume"), "ResumeButton", "primary", 40.0)
	_resume_button.tooltip_text = tr("Continue the match (Esc)")
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	page.add_child(_resume_button)

	var restart := _make_button(tr("Restart"), "RestartButton")
	restart.tooltip_text = tr("Restart the current match with the same settings")
	restart.pressed.connect(func() -> void: restart_requested.emit())
	page.add_child(restart)

	_settings_button = _make_button(tr("Settings"), "SettingsButton")
	_settings_button.tooltip_text = tr("Sound, effects, quality and speed")
	_settings_button.pressed.connect(_on_settings_pressed)
	page.add_child(_settings_button)

	_menu_button = _make_button(tr("Main Menu"), "MenuButton", "danger")
	_menu_button.tooltip_text = tr("Abandon this match and return to the main menu")
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	page.add_child(_menu_button)

	var hint := UITheme.make_label(tr("Esc: resume • Space: resume"), 11, UITheme.MUTED)
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(hint)

	return page


func _build_settings_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "SettingsPage"
	page.add_theme_constant_override("separation", 8)
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	var title := UITheme.make_label(tr("Settings"), 22, UITheme.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(title)

	var subtitle := UITheme.make_label(tr("Changes apply immediately and are saved."), 11, UITheme.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(subtitle)

	page.add_child(HSeparator.new())

	_sound_check = _make_check(tr("Sound"), "SoundCheck")
	_sound_check.tooltip_text = tr("Mute or enable all game audio")
	_sound_check.toggled.connect(_on_sound_toggled)
	page.add_child(_sound_check)

	page.add_child(_build_volume_row())

	_announce_check = _make_check(tr("Announce wave"), "AnnounceCheck")
	_announce_check.tooltip_text = tr("Show and speak the wave number")
	_announce_check.toggled.connect(_on_announce_toggled)
	page.add_child(_announce_check)

	_smoke_check = _make_check(tr("Smoke effects"), "SmokeCheck")
	_smoke_check.tooltip_text = tr("Enable smoke and impact particles")
	_smoke_check.toggled.connect(_on_smoke_toggled)
	page.add_child(_smoke_check)

	page.add_child(_build_quality_row())
	page.add_child(_build_speed_row())

	page.add_child(HSeparator.new())

	_back_button = _make_button(tr("Back"), "BackButton", "primary")
	_back_button.tooltip_text = tr("Back to the pause menu (Esc)")
	_back_button.pressed.connect(func() -> void: back_to_pause())
	page.add_child(_back_button)

	var hint := UITheme.make_label(tr("Esc: back to pause menu"), 11, UITheme.MUTED)
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(hint)

	return page


func _build_volume_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "VolumeRow"
	row.add_theme_constant_override("separation", 10)

	var caption := UITheme.make_label(tr("Volume"), 14, UITheme.TEXT)
	caption.custom_minimum_size = Vector2(118.0, 0.0)
	row.add_child(caption)

	_volume_slider = HSlider.new()
	_volume_slider.name = "VolumeSlider"
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 100.0
	_volume_slider.step = 1.0
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume_slider.focus_mode = Control.FOCUS_ALL
	_volume_slider.tooltip_text = tr("Master volume, 0-100")
	UITheme.style_slider(_volume_slider)
	_volume_slider.value_changed.connect(_on_volume_changed)
	row.add_child(_volume_slider)

	_volume_value = UITheme.make_label("80%", 13, UITheme.TEXT)
	_volume_value.name = "VolumeValue"
	_volume_value.custom_minimum_size = Vector2(46.0, 0.0)
	_volume_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_volume_value)

	return row


func _build_quality_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "QualityRow"
	row.add_theme_constant_override("separation", 10)

	var caption := UITheme.make_label(tr("Quality"), 14, UITheme.TEXT)
	caption.custom_minimum_size = Vector2(118.0, 0.0)
	row.add_child(caption)

	_quality_option = OptionButton.new()
	_quality_option.name = "QualityOption"
	_quality_option.custom_minimum_size = Vector2(0.0, 32.0)
	_quality_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quality_option.focus_mode = Control.FOCUS_ALL
	_quality_option.tooltip_text = tr("Visual effects quality (does not affect gameplay)")
	for quality in QUALITIES:
		_quality_option.add_item(tr(String(quality).capitalize()))
	UITheme.style_option(_quality_option)
	_quality_option.item_selected.connect(_on_quality_selected)
	row.add_child(_quality_option)

	return row


func _build_speed_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "SpeedRow"
	row.add_theme_constant_override("separation", 10)

	var caption := UITheme.make_label(tr("Speed"), 14, UITheme.TEXT)
	caption.custom_minimum_size = Vector2(118.0, 0.0)
	row.add_child(caption)

	_speed_option = OptionButton.new()
	_speed_option.name = "SpeedOption"
	_speed_option.custom_minimum_size = Vector2(0.0, 32.0)
	_speed_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_option.focus_mode = Control.FOCUS_ALL
	_speed_option.tooltip_text = tr("Simulation speed when the match resumes")
	for speed in SPEEDS:
		_speed_option.add_item("%dx" % int(speed))
	UITheme.style_option(_speed_option)
	_speed_option.item_selected.connect(_on_speed_selected)
	row.add_child(_speed_option)

	return row


func _make_button(text_value: String, node_name: String, variant: String = "default", min_height: float = 36.0) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text_value
	button.custom_minimum_size = Vector2(0.0, min_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	# Активация по нажатию: иначе release Space, которым открыли паузу,
	# сразу активирует сфокусированный Resume и мгновенно снимает паузу.
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	UITheme.style_button(button, variant)
	return button


func _make_check(text_value: String, node_name: String) -> CheckBox:
	var check := CheckBox.new()
	check.name = node_name
	check.text = text_value
	check.focus_mode = Control.FOCUS_ALL
	UITheme.style_check_box(check)
	return check


## ------------------------------------------------------------------ handlers ---

func _on_settings_pressed() -> void:
	_main_page.visible = false
	_settings_page.visible = true
	call_deferred("_focus_first_setting")


func _on_sound_toggled(enabled: bool) -> void:
	if _applying:
		return
	SaveGame.set_setting("sound", enabled)
	if _volume_slider != null:
		_volume_slider.editable = enabled
	_apply_audio()


func _on_volume_changed(value: float) -> void:
	if _applying:
		return
	if _volume_value != null:
		_volume_value.text = "%d%%" % int(round(value))
	SaveGame.set_setting("sound_volume", int(round(value)))
	_apply_audio()


func _on_announce_toggled(enabled: bool) -> void:
	if _applying:
		return
	SaveGame.set_setting("sound_announce_wave", enabled)


func _on_smoke_toggled(enabled: bool) -> void:
	if _applying:
		return
	SaveGame.set_setting("smoke", enabled)


func _on_quality_selected(index: int) -> void:
	if _applying:
		return
	if index >= 0 and index < QUALITIES.size():
		SaveGame.set_setting("quality", QUALITIES[index])


func _on_speed_selected(index: int) -> void:
	if _applying:
		return
	var speed := SPEEDS[clampi(index, 0, SPEEDS.size() - 1)]
	GameClock.set_speed(speed)
	SaveGame.set_setting("time_scale", speed)


## Audio.apply_settings сам читает SaveGame; иначе — прямой фолбэк на мастер-шину.
func _apply_audio() -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("apply_settings"):
		audio.apply_settings()
		return

	var enabled := bool(SaveGame.get_setting("sound", true))
	var volume := clampf(float(SaveGame.get_setting("sound_volume", 80)), 0.0, 100.0)
	AudioServer.set_bus_mute(0, not enabled or volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume / 100.0, 0.0001)))


## -------------------------------------------------------------------- focus ---

## Явная циклическая навигация: Tab/стик не уходят на HUD за панелью.
func _setup_focus_neighbors() -> void:
	if _resume_button == null or _menu_button == null:
		return
	_resume_button.focus_neighbor_top = _resume_button.get_path_to(_menu_button)
	_resume_button.focus_previous = _resume_button.get_path_to(_menu_button)
	_menu_button.focus_neighbor_bottom = _menu_button.get_path_to(_resume_button)
	_menu_button.focus_next = _menu_button.get_path_to(_resume_button)

	if _sound_check == null or _back_button == null:
		return
	_sound_check.focus_neighbor_top = _sound_check.get_path_to(_back_button)
	_sound_check.focus_previous = _sound_check.get_path_to(_back_button)
	_back_button.focus_neighbor_bottom = _back_button.get_path_to(_sound_check)
	_back_button.focus_next = _back_button.get_path_to(_sound_check)


func _focus_resume() -> void:
	if visible and _main_page != null and _main_page.visible and is_instance_valid(_resume_button):
		_resume_button.grab_focus()


func _focus_settings_button() -> void:
	if visible and _main_page != null and _main_page.visible and is_instance_valid(_settings_button):
		_settings_button.grab_focus()


func _focus_first_setting() -> void:
	if visible and _settings_page != null and _settings_page.visible and is_instance_valid(_sound_check):
		_sound_check.grab_focus()


func _release_focus() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null and (focus_owner == self or is_ancestor_of(focus_owner)):
		focus_owner.release_focus()


func _speed_index(value: float) -> int:
	for index in SPEEDS.size():
		if is_equal_approx(SPEEDS[index], value):
			return index
	return 0
