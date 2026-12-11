extends Node
## Пул аудиоканалов TowerD.
##
## Классы звуков (Cannon, BlastLarge, NextWave…) -> файлы OGG берутся из
## game/assets/sounds/manifest.json. Если класса там нет, пробуем data/sounds.json
## (classes/library) и префиксное совпадение по именам файлов.
##
## Шины заданы в game/default_bus_layout.tres:
##   Master <- Music, SFX, UI, Ambience
## Игровые звуки идут в SFX, клики/меню — в UI. Пользовательская громкость
## применяется к шинам (в dB), а volume_db аргумента play() — это только
## дополнительный оффсет на конкретном плеере.

const MAX_CHANNELS := 16
const UI_CHANNELS := 4
## Сколько копий одного класса может звучать одновременно. Защита от
## «пулемётного» наложения при частых выстрелах.
const MAX_SAME_CLASS := 3

const FALLBACK_VIEWPORT_WIDTH := 720.0
const FALLBACK_VIEWPORT_HEIGHT := 535.0
const SILENT_DB := -80.0

const SFX_BUS := &"SFX"
const UI_BUS := &"UI"
const SOUNDS_DIR := "res://assets/sounds"
const MANIFEST_PATH := "res://assets/sounds/manifest.json"

## Классы, которые логичнее отправлять в UI-шину. Всё остальное — SFX.
## Префикс "Click" также покрывается отдельно в _is_ui_class().
const UI_CLASSES := {
	"Click": true,
	"Click01": true,
	"ClickBuild": true,
	"ClickButton": true,
	"ClickButton01": true,
	"ClickLeft": true,
	"ClickLeft01": true,
	"ClickMax": true,
	"ClickMin": true,
	"ClickRight": true,
	"ClickRight01": true,
	"ClickTab": true,
	"ClickTab01": true,
	"ClickUpgrade": true,
	"ClickUpgrade01": true,
	"RackNext": true,
	"RackNext01": true,
	"RackPrev": true,
	"RackPrev01": true,
	"Pause": true,
	"UnPause": true,
	"TurretSelect": true,
	"UpgradeNo": true,
}

## class -> Array[String] путей res:// к OGG. Потоки грузятся лениво и кешируются.
var library: Dictionary = {}
var _stream_cache: Dictionary = {}  # path -> AudioStream | null

var _players: Array[AudioStreamPlayer2D] = []
var _last_used: Array[int] = []
var _channel_class: Array[String] = []

var _ui_players: Array[AudioStreamPlayer] = []
var _ui_last_used: Array[int] = []
var _ui_channel_class: Array[String] = []

var _clock := 0
var _settings_enabled := true
var _settings_volume := 80.0
var _applied_enabled := true
var _applied_volume := -1.0

## Для отладки/тестов: последний принятый вызов.
var last_played_class := ""
var last_played_bus := ""


func _ready() -> void:
	# Аудио-автолоад должен принимать вызовы и при get_tree().paused = true,
	# иначе нельзя проиграть клик по кнопке паузы/меню. Плееры SFX при этом
	# остаются PAUSABLE и замирают вместе с игрой, а UI-плееры — ALWAYS.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_build_library()
	_create_pools()
	apply_settings()


func _create_pools() -> void:
	for i in MAX_CHANNELS:
		var player := AudioStreamPlayer2D.new()
		player.bus = SFX_BUS
		player.max_polyphony = 1
		# Панорама по x, без затухания по расстоянию: это экранный звук.
		player.attenuation = 0.0
		player.max_distance = 100000.0
		player.panning_strength = 1.0
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(player)
		_players.append(player)
		_last_used.append(0)
		_channel_class.append("")

	for i in UI_CHANNELS:
		var player := AudioStreamPlayer.new()
		player.bus = UI_BUS
		player.max_polyphony = 1
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_ui_players.append(player)
		_ui_last_used.append(0)
		_ui_channel_class.append("")


# ---------------------------------------------------------------------------
# Библиотека классов
# ---------------------------------------------------------------------------

func _build_library() -> void:
	library.clear()
	_load_manifest_library()
	_augment_from_sounds_json()


func _load_manifest_library() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH):
		push_warning("Audio: нет %s, работаем через sounds.json/файлы" % MANIFEST_PATH)
		return
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_warning("Audio: не удалось открыть %s" % MANIFEST_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Audio: manifest.json не разобран")
		return
	var entries: Variant = parsed.get("sounds", [])
	if typeof(entries) != TYPE_ARRAY:
		return

	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var ogg := String(entry.get("ogg", "")).strip_edges()
		if ogg.is_empty():
			continue
		var path := _path_from_manifest_ogg(ogg)
		if not ResourceLoader.exists(path):
			continue
		var classes: Variant = entry.get("sound_classes", [])
		if typeof(classes) != TYPE_ARRAY:
			continue
		for raw_class in classes:
			var sound_class := String(raw_class)
			if not sound_class.is_empty():
				_add_path(sound_class, path)


## Дополняет библиотеку из data/sounds.json: classes -> [id], library -> id -> original.
func _augment_from_sounds_json() -> void:
	var data: Variant = DataRegistry.sounds
	if typeof(data) != TYPE_DICTIONARY:
		return
	var classes: Variant = data.get("classes", {})
	var sound_library: Variant = data.get("library", {})
	if typeof(classes) != TYPE_DICTIONARY or typeof(sound_library) != TYPE_DICTIONARY:
		return

	for raw_class in classes.keys():
		var sound_class := String(raw_class)
		if library.has(sound_class) and not (library[sound_class] as Array).is_empty():
			continue
		var ids: Variant = classes[raw_class]
		if typeof(ids) != TYPE_ARRAY:
			continue
		for raw_id in ids:
			var path := _path_from_library_entry(sound_library, String(raw_id))
			if not path.is_empty() and ResourceLoader.exists(path):
				_add_path(sound_class, path)


func _path_from_library_entry(sound_library: Dictionary, sound_id: String) -> String:
	var original := String(sound_library.get(sound_id, ""))
	if original.is_empty():
		return ""
	return "%s/%s.ogg" % [SOUNDS_DIR, original.get_file().get_basename()]


func _path_from_manifest_ogg(ogg: String) -> String:
	var normalized := ogg.replace("\\", "/")
	if normalized.begins_with("res://"):
		return normalized
	if normalized.begins_with("sounds/"):
		return "res://assets/" + normalized
	return "%s/%s" % [SOUNDS_DIR, normalized.get_file()]


func _add_path(sound_class: String, path: String) -> void:
	if not library.has(sound_class):
		library[sound_class] = []
	var paths: Array = library[sound_class]
	if not paths.has(path):
		paths.append(path)


# ---------------------------------------------------------------------------
# Разрешение класса (manifest -> sounds.json -> префикс файла)
# ---------------------------------------------------------------------------

func _resolve_paths(sound_class: String) -> Array:
	if sound_class.is_empty():
		return []
	if library.has(sound_class):
		var cached: Array = library[sound_class]
		if not cached.is_empty():
			return cached

	# 1. Префикс по id в sounds.json (Cannon -> Cannon01/Cannon02).
	var by_id := _find_sounds_json_prefix(sound_class)
	if not by_id.is_empty():
		library[sound_class] = by_id
		return by_id

	# 2. Прямой файл с именем класса.
	var direct := "%s/%s.ogg" % [SOUNDS_DIR, sound_class]
	if ResourceLoader.exists(direct):
		var direct_paths: Array = [direct]
		library[sound_class] = direct_paths
		return direct_paths

	# 3. Префиксное совпадение по именам файлов (ONS2_cannon_3.ogg и т.п.).
	var by_file := _find_file_prefix(sound_class)
	if not by_file.is_empty():
		library[sound_class] = by_file
		return by_file

	return []


func _find_sounds_json_prefix(sound_class: String) -> Array:
	var data: Variant = DataRegistry.sounds
	if typeof(data) != TYPE_DICTIONARY:
		return []
	var sound_library: Variant = data.get("library", {})
	if typeof(sound_library) != TYPE_DICTIONARY:
		return []

	var needle := sound_class.to_lower()
	var out: Array = []
	for raw_id in sound_library.keys():
		if not String(raw_id).to_lower().begins_with(needle):
			continue
		var path := _path_from_library_entry(sound_library, String(raw_id))
		if not path.is_empty() and ResourceLoader.exists(path) and not out.has(path):
			out.append(path)
	out.sort()
	return out


func _find_file_prefix(sound_class: String) -> Array:
	var dir := DirAccess.open(SOUNDS_DIR)
	if dir == null:
		return []
	var needle := _normalize_sound_name(sound_class)
	var out: Array = []
	for file_name in dir.get_files():
		if not file_name.ends_with(".ogg"):
			continue
		var candidate := String(file_name).get_basename()
		var normalized := _normalize_sound_name(candidate)
		if normalized.begins_with(needle) or needle.begins_with(normalized):
			var path := "%s/%s" % [SOUNDS_DIR, file_name]
			if not out.has(path):
				out.append(path)
	out.sort()
	return out


func _normalize_sound_name(value: String) -> String:
	var normalized := value.to_lower().strip_edges()
	if normalized.begins_with("ons2_"):
		normalized = normalized.substr(5)
	return normalized


## Публичная проверка: найдётся ли звук для класса.
func has_sound(sound_class: String) -> bool:
	return not _resolve_paths(sound_class).is_empty()


## Отсортированный список известных классов (для отладки/тестов).
func known_classes() -> Array:
	var keys := library.keys()
	keys.sort()
	return keys


# ---------------------------------------------------------------------------
# Воспроизведение
# ---------------------------------------------------------------------------

## Игровой звук. position.x < 0 — играть без панорамы.
## UI-классы автоматически маршрутизируются в шину UI.
func play(sound_class: String, position: Vector2 = Vector2(-1, -1), volume_db: float = 0.0) -> void:
	if _is_ui_class(sound_class):
		play_ui(sound_class, volume_db)
		return
	_sync_user_settings()
	if not _settings_enabled:
		return

	var stream := _pick_stream(_resolve_paths(sound_class))
	if stream == null:
		return
	if _count_same_class(_players, _channel_class, sound_class) >= MAX_SAME_CLASS:
		return

	var channel := _acquire_channel(_players, _last_used)
	if channel < 0:
		return
	var player := _players[channel]
	_channel_class[channel] = sound_class
	_setup_player(player, stream, volume_db, true, position)
	player.play()
	last_played_class = sound_class
	last_played_bus = String(SFX_BUS)


## UI-звук: шина UI, без панорамы и позиции.
func play_ui(sound_class: String, volume_db: float = 0.0) -> void:
	_sync_user_settings()
	if not _settings_enabled:
		return

	var stream := _pick_stream(_resolve_paths(sound_class))
	if stream == null:
		return
	if _count_same_class(_ui_players, _ui_channel_class, sound_class) >= MAX_SAME_CLASS:
		return

	var channel := _acquire_channel(_ui_players, _ui_last_used)
	if channel < 0:
		return
	var player := _ui_players[channel]
	_ui_channel_class[channel] = sound_class
	_setup_player(player, stream, volume_db, false, Vector2.ZERO)
	player.play()
	last_played_class = sound_class
	last_played_bus = String(UI_BUS)


func _setup_player(player: Node, stream: AudioStream, volume_db: float, positional: bool, position: Vector2) -> void:
	player.set("stream", stream)
	player.set("volume_db", clampf(volume_db, SILENT_DB, 24.0))
	if positional:
		var player_2d := player as AudioStreamPlayer2D
		player_2d.pitch_scale = randf_range(0.96, 1.04)
		_apply_position(player_2d, position)
	else:
		var player_plain := player as AudioStreamPlayer
		player_plain.pitch_scale = randf_range(0.98, 1.02)


func _apply_position(player: AudioStreamPlayer2D, position: Vector2) -> void:
	var width := _viewport_width()
	var height := _viewport_height()
	if position.x < 0.0:
		player.global_position = Vector2(width * 0.5, height * 0.5)
		player.panning_strength = 0.0
		return
	# Слушатель AudioStreamPlayer2D по умолчанию — центр экрана, поэтому
	# x=0 даёт левый край, x=width — правый. Ширина вьюпорта = диапазон панорамы.
	var x := clampf(position.x, 0.0, width)
	player.global_position = Vector2(x, height * 0.5)
	player.panning_strength = clampf(float(SaveGame.get_setting("sound_pan", 1.6)), 0.0, 4.0)


func _pick_stream(paths: Array) -> AudioStream:
	if paths.is_empty():
		return null
	var start := randi() % paths.size()
	for offset in paths.size():
		var path := String(paths[(start + offset) % paths.size()])
		var stream := _load_stream(path)
		if stream != null:
			return stream
	return null


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var loaded: Variant = load(path)
		if loaded is AudioStream:
			stream = loaded
	if stream == null:
		push_warning("Audio: не удалось загрузить %s" % path)
	# Кешируем и null, чтобы не пытаться грузить битый файл каждый раз.
	_stream_cache[path] = stream
	return stream


func _is_ui_class(sound_class: String) -> bool:
	return UI_CLASSES.has(sound_class) or sound_class.begins_with("Click")


func _count_same_class(pool: Array, classes: Array[String], sound_class: String) -> int:
	var count := 0
	for i in pool.size():
		if classes[i] == sound_class and bool((pool[i] as Node).get("playing")):
			count += 1
	return count


func _acquire_channel(pool: Array, last_used: Array[int]) -> int:
	var size := pool.size()
	if size == 0:
		return -1
	# 1. Свободный канал — ничего не обрываем.
	for i in size:
		if not bool((pool[i] as Node).get("playing")):
			last_used[i] = _next_tick()
			return i
	# 2. Все заняты — забираем самый давний.
	var oldest := 0
	for i in size:
		if last_used[i] < last_used[oldest]:
			oldest = i
	last_used[oldest] = _next_tick()
	return oldest


func _next_tick() -> int:
	_clock += 1
	return _clock


# ---------------------------------------------------------------------------
# Громкость и настройки
# ---------------------------------------------------------------------------

## Перечитать sound/sound_volume из SaveGame и применить к шинам SFX/UI.
func apply_settings() -> void:
	_settings_enabled = bool(SaveGame.get_setting("sound", true))
	_settings_volume = clampf(float(SaveGame.get_setting("sound_volume", 80)), 0.0, 100.0)
	_applied_enabled = _settings_enabled
	_applied_volume = _settings_volume
	for bus_name in ["SFX", "UI"]:
		_apply_bus(StringName(bus_name), _settings_volume / 100.0, _settings_enabled)


## Настройки могли изменить в меню — подхватываем при следующем play(),
## без опроса каждый кадр.
func _sync_user_settings() -> void:
	var enabled := bool(SaveGame.get_setting("sound", true))
	var volume := clampf(float(SaveGame.get_setting("sound_volume", 80)), 0.0, 100.0)
	if enabled != _applied_enabled or not is_equal_approx(volume, _applied_volume):
		apply_settings()


func _apply_bus(bus_name: StringName, linear: float, enabled: bool) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		push_warning("Audio: шина %s не найдена (default_bus_layout.tres?)" % bus_name)
		return
	if not enabled or linear <= 0.0001:
		AudioServer.set_bus_mute(bus_index, true)
		AudioServer.set_bus_volume_db(bus_index, SILENT_DB)
	else:
		AudioServer.set_bus_mute(bus_index, false)
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(linear))


## Установить громкость шины линейно 0..1 (для ползунка настроек).
func set_bus_volume(bus_name: String, linear: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		push_warning("Audio: шина %s не найдена" % bus_name)
		return
	var volume := clampf(linear, 0.0, 1.0)
	if volume <= 0.0001:
		AudioServer.set_bus_mute(bus_index, true)
		AudioServer.set_bus_volume_db(bus_index, SILENT_DB)
	else:
		AudioServer.set_bus_mute(bus_index, false)
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(volume))


## Текущая громкость шины линейно 0..1 (для инициализации ползунка).
func get_bus_volume(bus_name: String) -> float:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0 or AudioServer.is_bus_mute(bus_index):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(bus_index))


func active_voice_count() -> int:
	var count := 0
	for player in _players:
		if player.playing:
			count += 1
	return count


func stop_all() -> void:
	for player in _players:
		player.stop()
		player.stream = null
	for player in _ui_players:
		player.stop()
		player.stream = null


## Освободить загруженные потоки (например, перед выходом/сменой сцены).
func clear_stream_cache() -> void:
	_stream_cache.clear()


func _notification(what: int) -> void:
	# Перед выходом отпускаем потоки, иначе Godot пишет
	# "resources still in use at exit" (headless/CI).
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop_all()
		clear_stream_cache()


# ---------------------------------------------------------------------------
# Вьюпорт
# ---------------------------------------------------------------------------

func _viewport_width() -> float:
	var viewport := get_viewport()
	if viewport != null:
		var size := viewport.get_visible_rect().size
		if size.x > 0.0:
			return size.x
	return float(ProjectSettings.get_setting("display/window/size/viewport_width", FALLBACK_VIEWPORT_WIDTH))


func _viewport_height() -> float:
	var viewport := get_viewport()
	if viewport != null:
		var size := viewport.get_visible_rect().size
		if size.y > 0.0:
			return size.y
	return float(ProjectSettings.get_setting("display/window/size/viewport_height", FALLBACK_VIEWPORT_HEIGHT))
