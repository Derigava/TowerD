extends Node
## Пул аудиоканалов. Маппинг sound class -> файлы берётся из data/sounds.json,
## сами файлы появятся после tools/build_assets.py (game/assets/sounds/).

const MAX_CHANNELS := 16
const FALLBACK_VIEWPORT_WIDTH := 720.0

var library: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _last_used: Array[int] = []
var _next_channel := 0


func _ready() -> void:
	_build_library()
	for i in MAX_CHANNELS:
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_players.append(player)
		_last_used.append(0)


func _build_library() -> void:
	library.clear()
	var manifest_path := "res://assets/sounds/manifest.json"
	if FileAccess.file_exists(manifest_path):
		var file := FileAccess.open(manifest_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				var entries: Variant = parsed.get("sounds", [])
				if typeof(entries) == TYPE_ARRAY:
					for entry in entries:
						if typeof(entry) != TYPE_DICTIONARY:
							continue
						var ogg := String(entry.get("ogg", ""))
						if ogg == "":
							continue
						var path := "res://assets/" + ogg
						if not ResourceLoader.exists(path):
							continue
						var stream: AudioStream = load(path)
						var classes: Variant = entry.get("sound_classes", [])
						if typeof(classes) != TYPE_ARRAY:
							continue
						for sound_class in classes:
							var key := String(sound_class)
							if not library.has(key):
								library[key] = []
							library[key].append(stream)
		if not library.is_empty():
			return

	# Резерв: sounds.json (класс -> имена файлов).
	var source: Variant = DataRegistry.sounds
	if typeof(source) == TYPE_DICTIONARY and source.has("library"):
		source = source["library"]
	if typeof(source) != TYPE_DICTIONARY:
		return
	for sound_class in source.keys():
		var entry: Variant = source[sound_class]
		var files: Array = []
		if typeof(entry) == TYPE_ARRAY:
			files = entry
		elif typeof(entry) == TYPE_DICTIONARY:
			files = entry.get("files", entry.get("tracks", []))
		var streams: Array[AudioStream] = []
		for file_name in files:
			var candidate := "res://assets/sounds/%s.ogg" % String(file_name).get_file().get_basename()
			if ResourceLoader.exists(candidate):
				streams.append(load(candidate))
		if not streams.is_empty():
			library[String(sound_class)] = streams


func _viewport_width() -> float:
	var viewport := get_viewport()
	if viewport == null:
		return FALLBACK_VIEWPORT_WIDTH
	var size := viewport.get_visible_rect().size
	return size.x if size.x > 0.0 else FALLBACK_VIEWPORT_WIDTH


func _free_channel() -> int:
	for i in _players.size():
		if not _players[i].playing:
			return i
	# Все заняты — переиспользуем самый старый.
	var oldest := 0
	for i in _last_used.size():
		if _last_used[i] < _last_used[oldest]:
			oldest = i
	return oldest


func play(sound_class: String, position: Vector2 = Vector2(-1, -1), volume_db: float = 0.0) -> void:
	if not bool(SaveGame.get_setting("sound", true)):
		return
	var streams: Variant = library.get(sound_class, null)
	if typeof(streams) != TYPE_ARRAY or streams.is_empty():
		return

	var channel := _free_channel()
	var player := _players[channel]
	_last_used[channel] = Time.get_ticks_msec()
	player.stream = streams[randi() % streams.size()]

	var user_volume := clampf(float(SaveGame.get_setting("sound_volume", 80)), 0.0, 100.0)
	if user_volume <= 0.0:
		return
	player.volume_db = volume_db + linear_to_db(user_volume / 100.0)

	if position.x >= 0.0:
		var width := _viewport_width()
		var pan_strength := float(SaveGame.get_setting("sound_pan", 1.6))
		var normalized := clampf(position.x / width, 0.0, 1.0)
		player.panning = clampf((normalized * 2.0 - 1.0) * pan_strength, -1.0, 1.0)
	else:
		player.panning = 0.0
	player.play()
