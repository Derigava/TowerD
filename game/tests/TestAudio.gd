extends Node
## Автотесты аудио-подсистемы (headless).
## Запуск: godot --headless --path game res://tests/TestAudio.tscn
##
## В headless-режиме звук не слышен, поэтому проверяем состояние:
## библиотеку классов, наличие шин, маршрутизацию и занятость каналов.

const EXPECTED_CLASSES := ["Cannon", "BlastLarge", "NextWave", "BaseHit"]

var _passed := 0
var _failed := 0


func _ready() -> void:
	print("=== TestAudio ===")

	# Детерминированные настройки: тест не должен зависеть от user://save.json.
	SaveGame.set_setting("sound", true)
	SaveGame.set_setting("sound_volume", 80)
	SaveGame.set_setting("sound_pan", 1.6)
	Audio.apply_settings()

	_test_buses()
	_test_library()
	_test_play_sfx()
	_test_play_ui()

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])

	# Аккуратно отпускаем потоки, чтобы headless-выход не ругался на утечки.
	Audio.stop_all()
	for player in Audio._players:
		player.stream = null
	for player in Audio._ui_players:
		player.stream = null
	Audio.clear_stream_cache()
	await get_tree().process_frame
	get_tree().quit(0 if _failed == 0 else 1)


func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else "  (" + detail + ")"
		print("FAIL: " + title + suffix)


func _test_buses() -> void:
	for bus_name in ["Master", "Music", "SFX", "UI", "Ambience"]:
		var bus_index := AudioServer.get_bus_index(bus_name)
		_check("bus '%s' exists" % bus_name, bus_index >= 0, "index=%d" % bus_index)

	for bus_name in ["Music", "SFX", "UI", "Ambience"]:
		var bus_index := AudioServer.get_bus_index(bus_name)
		if bus_index < 0:
			continue
		var send := String(AudioServer.get_bus_send(bus_index))
		_check("bus '%s' sends to Master" % bus_name, send == "Master", "send=%s" % send)

	var sfx_index := AudioServer.get_bus_index("SFX")
	if sfx_index >= 0:
		var expected_db := linear_to_db(0.8)
		var actual_db := AudioServer.get_bus_volume_db(sfx_index)
		_check(
			"SFX volume applied on bus (80%)",
			is_equal_approx(actual_db, expected_db),
			"expected %.2f dB, got %.2f dB" % [expected_db, actual_db]
		)


func _test_library() -> void:
	_check("Audio.library is not empty", not Audio.library.is_empty(), "size=%d" % Audio.library.size())

	var known: Array = Audio.known_classes()
	var known_text := str(known)
	for sound_class in EXPECTED_CLASSES:
		var present := Audio.has_sound(sound_class)
		_check(
			"class '%s' has streams" % sound_class,
			present,
			"known classes: " + known_text if not present else ""
		)


func _test_play_sfx() -> void:
	_check("pool size is 16", Audio._players.size() == 16, "size=%d" % Audio._players.size())

	var used_before := _assigned_sfx_channels()
	Audio.play("Cannon", Vector2(360, 267))
	var used_after := _assigned_sfx_channels()

	_check(
		"play('Cannon') does not crash and takes a channel",
		used_after > used_before,
		"assigned %d -> %d, last=%s bus=%s" % [used_before, used_after, Audio.last_played_class, Audio.last_played_bus]
	)
	_check(
		"play('Cannon') routes to SFX",
		Audio.last_played_class == "Cannon" and Audio.last_played_bus == "SFX",
		"last=%s bus=%s" % [Audio.last_played_class, Audio.last_played_bus]
	)

	# Громкость пользователя применена к шине, а не продублирована в player.volume_db.
	var cannon_player: AudioStreamPlayer2D = null
	for i in Audio._players.size():
		if Audio._channel_class[i] == "Cannon":
			cannon_player = Audio._players[i]
			break
	if cannon_player != null:
		_check(
			"player volume_db is offset only (0 dB)",
			is_equal_approx(cannon_player.volume_db, 0.0),
			"volume_db=%.2f" % cannon_player.volume_db
		)
		_check(
			"panning uses viewport x",
			is_equal_approx(cannon_player.global_position.x, 360.0),
			"x=%.1f" % cannon_player.global_position.x
		)
	else:
		_check("Cannon channel is tracked", false, "no channel class Cannon")


func _test_play_ui() -> void:
	var used_before := _assigned_ui_channels()
	Audio.play_ui("ClickButton")
	var used_after := _assigned_ui_channels()

	_check(
		"play_ui('ClickButton') does not crash and takes a UI channel",
		used_after > used_before,
		"assigned %d -> %d, last=%s bus=%s" % [used_before, used_after, Audio.last_played_class, Audio.last_played_bus]
	)
	_check(
		"play_ui('ClickButton') routes to UI",
		Audio.last_played_class == "ClickButton" and Audio.last_played_bus == "UI",
		"last=%s bus=%s" % [Audio.last_played_class, Audio.last_played_bus]
	)

	# play() сам отправляет UI-классы в UI-шину.
	if not Audio._ui_players.is_empty():
		Audio._ui_players[0].stream = null
	Audio.play("ClickButton")
	_check(
		"play('ClickButton') auto-routes to UI",
		Audio.last_played_class == "ClickButton" and Audio.last_played_bus == "UI",
		"last=%s bus=%s" % [Audio.last_played_class, Audio.last_played_bus]
	)


func _assigned_sfx_channels() -> int:
	var count := 0
	for player in Audio._players:
		if player.stream != null:
			count += 1
	return count


func _assigned_ui_channels() -> int:
	var count := 0
	for player in Audio._ui_players:
		if player.stream != null:
			count += 1
	return count
