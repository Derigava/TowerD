extends Node
## Автотест меню паузы и настроек (headless).
##
## Запуск:
##   tools/godot.sh --headless --path game res://tests/TestPauseMenu.tscn
##
## Проверяется только UI/ввод: PauseMenu внутри Game.tscn, Esc-приоритеты,
## Space, запись настроек в SaveGame и события Restart/Main Menu.
## Игровая логика мира не меняется — турель строится штатным build_turret().

const GAME_SCENE := preload("res://scenes/Game.tscn")
const PARAMS := {"mode": "normal", "difficulty": "easy", "map_id": "map1"}

var _passed := 0
var _failed := 0

var _game: Node = null
var _menu: Control = null
var _requests: Array = []


func _ready() -> void:
	print("=== TestPauseMenu ===")
	await _run_all()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	if Audio.has_method("stop_all"):
		Audio.stop_all()
	await get_tree().process_frame
	get_tree().quit(0 if _failed == 0 else 1)


func _run_all() -> void:
	var backup := _backup_settings()
	Events.screen_requested.connect(_on_screen_requested)

	_game = GAME_SCENE.instantiate()
	add_child(_game)
	_game.setup(PARAMS.duplicate(true))
	GameClock.set_paused(false)
	await get_tree().process_frame

	_menu = _game.get_node_or_null("PauseLayer/PauseMenu")
	_check("scene: PauseMenu instance exists", _menu != null)
	if _menu == null:
		await _finish(backup)
		return

	var ui_layer: CanvasLayer = _game.get_node("UI")
	var pause_layer: CanvasLayer = _game.get_node("PauseLayer")
	_check("scene: pause layer above HUD", pause_layer.layer > ui_layer.layer,
		"pause=%d hud=%d" % [pause_layer.layer, ui_layer.layer])
	_check("scene: hidden by default", not _menu.visible)
	_check("scene: clock is running", not GameClock.paused)
	_check("scene: root ignores mouse", _menu.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	_check("scene: dim blocks mouse", _mouse_filter(_menu, "Dim") == Control.MOUSE_FILTER_STOP)
	_check("scene: panel blocks mouse", _mouse_filter(_menu, "Panel") == Control.MOUSE_FILTER_STOP)

	# --- Esc открывает паузу ------------------------------------------------
	_send_key(KEY_ESCAPE)
	await get_tree().process_frame
	_check("esc: menu visible", _menu.visible)
	_check("esc: clock paused", GameClock.paused)
	_check("esc: Game.is_pause_open()", _game.is_pause_open())
	_check("esc: main page shown", _is_main_page_visible())
	_check("esc: settings page hidden", not _menu.is_on_settings_page())

	for pair in [["ResumeButton", "Resume"], ["RestartButton", "Restart"],
			["SettingsButton", "Settings"], ["MenuButton", "Main Menu"]]:
		var button := _find_button(String(pair[0]))
		_check("button: %s exists and visible" % String(pair[1]),
			button != null and button.is_visible_in_tree(),
			"" if button != null else "missing " + String(pair[0]))
		if button != null:
			_check("button: %s text" % String(pair[1]), button.text == String(pair[1]),
				button.text)
	_check("title: Paused", _find_label_text("Title") == "Paused", _find_label_text("Title"))

	# --- Страница настроек --------------------------------------------------
	var settings_button := _find_button("SettingsButton")
	if settings_button != null:
		settings_button.pressed.emit()
		await get_tree().process_frame
	_check("settings: page visible", _menu.is_on_settings_page())
	_check("settings: main page hidden", not _is_main_page_visible())

	var slider := _find_node("VolumeSlider") as HSlider
	_check("settings: volume slider exists", slider != null)
	if slider != null:
		_check("settings: volume range 0-100",
			is_equal_approx(slider.min_value, 0.0) and is_equal_approx(slider.max_value, 100.0))
		slider.value = 37.0
		_check("settings: slider writes SaveGame.sound_volume",
			int(SaveGame.get_setting("sound_volume", -1)) == 37,
			str(SaveGame.get_setting("sound_volume", -1)))
		_check("settings: volume label follows slider",
			_label_text("VolumeValue") == "37%", _label_text("VolumeValue"))

	var sound_check := _find_node("SoundCheck") as CheckBox
	var announce_check := _find_node("AnnounceCheck") as CheckBox
	var smoke_check := _find_node("SmokeCheck") as CheckBox
	_check("settings: Sound checkbox", sound_check != null)
	_check("settings: Announce wave checkbox", announce_check != null)
	_check("settings: Smoke checkbox", smoke_check != null)

	var quality := _find_node("QualityOption") as OptionButton
	_check("settings: quality option exists", quality != null)
	if quality != null:
		_check("settings: quality has low/medium/high", quality.item_count == 3,
			str(quality.item_count))

	var speed := _find_node("SpeedOption") as OptionButton
	_check("settings: speed option exists", speed != null)
	if speed != null:
		_check("settings: speed has 1x/2x/4x", speed.item_count == 3, str(speed.item_count))
		speed.item_selected.emit(1)
		_check("settings: speed 2x applied", is_equal_approx(GameClock.speed, 2.0),
			str(GameClock.speed))
		_check("settings: speed saved as time_scale",
			is_equal_approx(float(SaveGame.get_setting("time_scale", 1.0)), 2.0))
		speed.item_selected.emit(0)
		_check("settings: speed back to 1x", is_equal_approx(GameClock.speed, 1.0),
			str(GameClock.speed))

	# --- Back возвращает на главную страницу --------------------------------
	var back := _find_button("BackButton")
	if back != null:
		back.pressed.emit()
		await get_tree().process_frame
	_check("back: main page visible", _is_main_page_visible())
	_check("back: settings page hidden", not _menu.is_on_settings_page())

	# --- Resume -------------------------------------------------------------
	var resume := _find_button("ResumeButton")
	if resume != null:
		resume.pressed.emit()
		await get_tree().process_frame
	_check("resume: menu hidden", not _menu.visible)
	_check("resume: clock running", not GameClock.paused)
	_check("resume: Game.is_pause_open() false", not _game.is_pause_open())

	# --- Space без меню = обычная пауза, меню не открывается ----------------
	get_viewport().gui_release_focus()
	_send_key(KEY_SPACE)
	await get_tree().process_frame
	_check("space: pauses match without menu", GameClock.paused and not _menu.visible,
		"paused=%s visible=%s" % [str(GameClock.paused), str(_menu.visible)])
	_send_key(KEY_SPACE)
	await get_tree().process_frame
	_check("space: resumes match", not GameClock.paused and not _menu.visible,
		"paused=%s visible=%s" % [str(GameClock.paused), str(_menu.visible)])

	# --- Esc: панель турели имеет приоритет над паузой ----------------------
	var turret = _build_test_turret()
	_check("turret: built for panel test", turret != null)
	if turret != null:
		_game.hud.show_turret_info(turret)
		await get_tree().process_frame
		_check("turret: panel open before esc", _game.hud.has_turret_info())
		_send_key(KEY_ESCAPE)
		await get_tree().process_frame
		_check("esc: closes turret panel first", not _game.hud.has_turret_info())
		_check("esc: pause not opened by first esc", not _menu.visible)

		# Открытие паузы через API прячет панель турели.
		_game.hud.show_turret_info(turret)
		await get_tree().process_frame
		_game.open_pause()
		await get_tree().process_frame
		_check("open_pause: menu visible", _menu.visible and GameClock.paused)
		_check("open_pause: turret panel hidden", not _game.hud.has_turret_info())
		_check("open_pause: focus inside menu", _focus_inside_menu())
		var resume_button := _find_button("ResumeButton")
		_check("pause buttons activate on press (Space release safe)",
			resume_button != null and resume_button.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS)

		# Space с главной страницы возвращает в матч.
		get_viewport().gui_release_focus()
		_send_key(KEY_SPACE)
		await get_tree().process_frame
		_check("pause: space resumes from main page", not _menu.visible and not GameClock.paused)

	# --- Esc: настройки -> назад, а не Resume -------------------------------
	_game.open_pause()
	await get_tree().process_frame
	_find_button("SettingsButton").pressed.emit()
	await get_tree().process_frame
	_send_key(KEY_ESCAPE)
	await get_tree().process_frame
	_check("esc on settings: back to main page, stay paused",
		_menu.visible and GameClock.paused and not _menu.is_on_settings_page())
	_send_key(KEY_ESCAPE)
	await get_tree().process_frame
	_check("esc on main page: resume", not _menu.visible and not GameClock.paused)

	# --- match_finished: паузу открыть нельзя ------------------------------
	GameState.game_over = true
	_game.open_pause()
	_check("game over: open_pause is ignored", not _menu.visible)
	GameState.game_over = false

	# --- Restart ------------------------------------------------------------
	_game.open_pause()
	await get_tree().process_frame
	_requests.clear()
	var restart := _find_button("RestartButton")
	if restart != null:
		restart.pressed.emit()
	await get_tree().process_frame
	_check("restart: emits one screen_requested", _requests.size() == 1, str(_requests))
	if _requests.size() == 1:
		var request: Array = _requests[0]
		_check("restart: screen == game", request[0] == "game", str(request[0]))
		_check("restart: params preserved", request[1] == PARAMS, str(request[1]))
	_check("restart: menu closed", not _menu.visible)
	_check("restart: clock unpaused", not GameClock.paused)

	# --- Main Menu ----------------------------------------------------------
	_game.open_pause()
	await get_tree().process_frame
	_requests.clear()
	var menu_button := _find_button("MenuButton")
	if menu_button != null:
		menu_button.pressed.emit()
	await get_tree().process_frame
	_check("menu: emits one screen_requested", _requests.size() == 1, str(_requests))
	if _requests.size() == 1:
		_check("menu: screen == menu", _requests[0][0] == "menu", str(_requests[0][0]))
	_check("menu: pause menu closed", not _menu.visible)

	await _finish(backup)


func _finish(backup: Dictionary) -> void:
	if Events.screen_requested.is_connected(_on_screen_requested):
		Events.screen_requested.disconnect(_on_screen_requested)
	if is_instance_valid(_game):
		_game.queue_free()
		_game = null
		_menu = null
		await get_tree().process_frame
		await get_tree().process_frame
	_restore_settings(backup)
	GameClock.reset()
	GameState.running = false


## --------------------------------------------------------------- utilities ---

func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else "  (" + detail + ")"
		print("FAIL: " + title + suffix)


func _find_node(node_name: String) -> Node:
	if _menu == null:
		return null
	return _menu.find_child(node_name, true, false)


func _find_button(node_name: String) -> Button:
	return _find_node(node_name) as Button


func _label_text(node_name: String) -> String:
	var label := _find_node(node_name) as Label
	return label.text if label != null else ""


func _find_label_text(node_name: String) -> String:
	return _label_text(node_name)


func _mouse_filter(root: Node, node_name: String) -> int:
	var control := root.find_child(node_name, true, false) as Control
	return control.mouse_filter if control != null else -1


func _is_main_page_visible() -> bool:
	var page := _find_node("MainPage") as Control
	return page != null and page.visible


func _focus_inside_menu() -> bool:
	var owner := get_viewport().gui_get_focus_owner()
	return owner != null and _menu != null and _menu.is_ancestor_of(owner)


func _send_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	get_viewport().push_input(event)


## Строит Blue в штатной точке (та же, что в TestGameFlow/TestTurretInfo).
func _build_test_turret():
	var world = _game.get_node("World")
	if not world.build_turret("Blue", Vector2(250.0, 300.0)):
		return null
	if world.turrets.is_empty():
		return null
	return world.turrets[world.turrets.size() - 1]


func _backup_settings() -> Dictionary:
	var keys := ["sound", "sound_volume", "sound_announce_wave", "smoke", "quality", "time_scale"]
	var backup := {}
	for key in keys:
		backup[key] = SaveGame.get_setting(key, null)
	return backup


func _restore_settings(backup: Dictionary) -> void:
	for key in backup.keys():
		if backup[key] != null:
			SaveGame.set_setting(String(key), backup[key])
	if SaveGame.has_method("save_game"):
		SaveGame.save_game()


func _on_screen_requested(screen_name: String, params: Dictionary) -> void:
	_requests.append([screen_name, params.duplicate(true)])
