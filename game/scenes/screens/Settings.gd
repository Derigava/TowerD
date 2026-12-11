extends Control
## Экран настроек. Пишет значения в SaveGame и сразу применяет громкость.

const UITheme = preload("res://scripts/ui/ui_theme.gd")

const QUALITIES: Array[String] = ["low", "medium", "high"]

var _sound_check: CheckBox
var _volume_slider: HSlider
var _volume_value: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_apply_audio()
	call_deferred("_focus_default")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = UITheme.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500.0, 0.0)
	panel.add_theme_stylebox_override("panel", UITheme.panel_box(UITheme.PANEL, UITheme.BORDER, 1, 12, 24))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := UITheme.make_label("Settings", 30, UITheme.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var subtitle := UITheme.make_label("Preferences are saved automatically.", 12, UITheme.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	box.add_child(HSeparator.new())

	_sound_check = _add_check(box, "Sound", "sound", true)
	box.add_child(_build_volume_row())
	_add_check(box, "Announce wave", "sound_announce_wave", true)
	_add_check(box, "Smoke effects", "smoke", true)
	_add_check(box, "Follow wave", "wave_follow", false)
	box.add_child(_build_quality_row())

	var note := UITheme.make_label(
		"Quality affects visual effects only; gameplay stays deterministic.",
		11,
		UITheme.MUTED
	)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)

	box.add_child(HSeparator.new())

	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(0.0, 36.0)
	back.focus_mode = Control.FOCUS_ALL
	UITheme.style_button(back, "primary")
	back.pressed.connect(_go_back)
	box.add_child(back)

	var hint := UITheme.make_label("Esc: back", 11, UITheme.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _build_volume_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var caption := UITheme.make_label("Volume", 14, UITheme.TEXT)
	caption.custom_minimum_size = Vector2(140.0, 0.0)
	row.add_child(caption)

	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 100.0
	_volume_slider.step = 1.0
	_volume_slider.value = clampf(float(SaveGame.get_setting("sound_volume", 80)), 0.0, 100.0)
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume_slider.focus_mode = Control.FOCUS_ALL
	_volume_slider.editable = bool(SaveGame.get_setting("sound", true))
	UITheme.style_slider(_volume_slider)
	row.add_child(_volume_slider)

	_volume_value = UITheme.make_label("%d%%" % int(round(_volume_slider.value)), 13, UITheme.TEXT)
	_volume_value.custom_minimum_size = Vector2(48.0, 0.0)
	_volume_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_volume_value)

	_volume_slider.value_changed.connect(_on_volume_changed)
	return row


func _build_quality_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var caption := UITheme.make_label("Quality", 14, UITheme.TEXT)
	caption.custom_minimum_size = Vector2(140.0, 0.0)
	row.add_child(caption)

	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(0.0, 32.0)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.focus_mode = Control.FOCUS_ALL
	for quality in QUALITIES:
		option.add_item(String(quality).capitalize())
	var current := String(SaveGame.get_setting("quality", "high")).to_lower()
	var current_index := QUALITIES.find(current)
	option.select(maxi(0, current_index))
	UITheme.style_option(option)
	option.item_selected.connect(func(index: int) -> void:
		if index >= 0 and index < QUALITIES.size():
			SaveGame.set_setting("quality", QUALITIES[index])
	)
	row.add_child(option)
	return row


func _add_check(parent: Control, text_value: String, key: String, fallback: bool) -> CheckBox:
	var check := CheckBox.new()
	check.text = text_value
	check.button_pressed = bool(SaveGame.get_setting(key, fallback))
	check.focus_mode = Control.FOCUS_ALL
	UITheme.style_check_box(check)
	check.toggled.connect(func(enabled: bool) -> void:
		SaveGame.set_setting(key, enabled)
		if key == "sound":
			_on_sound_toggled(enabled)
	)
	parent.add_child(check)
	return check


func _on_sound_toggled(enabled: bool) -> void:
	if _volume_slider != null:
		_volume_slider.editable = enabled
	_apply_audio()


func _on_volume_changed(value: float) -> void:
	if _volume_value != null:
		_volume_value.text = "%d%%" % int(round(value))
	SaveGame.set_setting("sound_volume", int(round(value)))
	_apply_audio()


func _apply_audio() -> void:
	var enabled := bool(SaveGame.get_setting("sound", true))
	var volume := clampf(float(SaveGame.get_setting("sound_volume", 80)), 0.0, 100.0)
	AudioServer.set_bus_mute(0, not enabled or volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume / 100.0, 0.0001)))


func _focus_default() -> void:
	if is_instance_valid(_sound_check) and _sound_check.is_inside_tree():
		_sound_check.grab_focus()


func _go_back() -> void:
	SaveGame.save_game()
	Events.screen_requested.emit("menu", {})
