class_name SpriteLibrary
extends RefCounted
## Каталог нарезанных SWF-спрайтов Onslaught 2.
##
## Источник — `res://assets/sprites/manifest.json`, собранный
## `tools/build_assets.py`. Манифест содержит записи вида:
##   { name, folder, char_id, frame_count, width, height, fps, loop,
##     class_linkage, frames: ["sprites/<folder>/0001.png", ...] }
##
## Библиотека ленивая: SpriteFrames строится только для запрошенного символа,
## а готовые ресурсы кэшируются по имени. 1319 PNG заранее не грузятся.
##
## Все методы статические; экземпляр класса не нужен:
##   var frames := SpriteLibrary.get_frames("TurretBlue")

const MANIFEST_PATH := "res://assets/sprites/manifest.json"
## Префикс из манифеста ("sprites/...") превращается в "res://assets/sprites/...".
const ASSET_ROOT := "res://assets/"
const DEFAULT_ANIMATION := "default"
const DEFAULT_FPS := 31.0

static var _manifest: Dictionary = {}
static var _manifest_ready := false
static var _by_name: Dictionary = {}
static var _by_folder: Dictionary = {}
static var _by_char_id: Dictionary = {}
static var _by_class_linkage: Dictionary = {}
static var _resolve_cache: Dictionary = {}
static var _frames_cache: Dictionary = {}


## true, если манифест найден и успешно разобран.
static func is_manifest_loaded() -> bool:
	_ensure_manifest()
	return _manifest_ready


## Значение `sprite_count` из манифеста (832 для текущей сборки).
static func get_sprite_count() -> int:
	_ensure_manifest()
	return int(_manifest.get("sprite_count", 0))


## Значение `frame_total` из манифеста (1319 для текущей сборки).
static func get_frame_total() -> int:
	_ensure_manifest()
	return int(_manifest.get("frame_total", 0))


## Копия разобранного манифеста (для отладки/тестов).
static func get_manifest() -> Dictionary:
	_ensure_manifest()
	return _manifest


## SpriteFrames с единственной анимацией "default" (fps/loop из манифеста).
## Для неизвестного символа возвращает пустые SpriteFrames и пишет warning.
static func get_frames(symbol: String) -> SpriteFrames:
	var resolved := find_symbol(symbol)
	var reported_missing := false
	if resolved.is_empty():
		resolved = symbol.strip_edges()
		if not resolved.is_empty():
			push_warning("SpriteLibrary: символ не найден: " + symbol)
			reported_missing = true

	if not resolved.is_empty() and _frames_cache.has(resolved):
		return _frames_cache[resolved]

	var frames := SpriteFrames.new()
	if not frames.has_animation(DEFAULT_ANIMATION):
		frames.add_animation(DEFAULT_ANIMATION)
	frames.set_animation_speed(DEFAULT_ANIMATION, DEFAULT_FPS)
	frames.set_animation_loop(DEFAULT_ANIMATION, true)

	var entry: Dictionary = _by_name.get(resolved, {})
	if entry.is_empty():
		if not resolved.is_empty() and not reported_missing:
			push_warning("SpriteLibrary: нет записи в манифесте для: " + resolved)
	else:
		frames.set_animation_speed(DEFAULT_ANIMATION, float(entry.get("fps", DEFAULT_FPS)))
		frames.set_animation_loop(DEFAULT_ANIMATION, bool(entry.get("loop", true)))
		var loaded := _append_entry_frames(frames, entry)
		if loaded == 0:
			push_warning("SpriteLibrary: у символа нет загружаемых кадров: " + resolved)

	if not resolved.is_empty():
		_frames_cache[resolved] = frames
	return frames


## То же, но по SWF char_id. Для пустых package-записей пытается перейти
## к реальному символу по class_linkage.
static func get_frames_by_char_id(id: int) -> SpriteFrames:
	_ensure_manifest()
	var entry: Dictionary = _by_char_id.get(id, {})
	if entry.is_empty():
		push_warning("SpriteLibrary: char_id не найден: %d" % id)
		return _make_empty_frames()

	var symbol := _symbol_of(entry)
	if _frame_count(entry) <= 0:
		var linkage := _linkage_of(entry)
		if not linkage.is_empty():
			var replacement: Dictionary = _by_class_linkage.get(linkage, {})
			if not replacement.is_empty() and _frame_count(replacement) > 0:
				symbol = _symbol_of(replacement)

	if symbol.is_empty():
		push_warning("SpriteLibrary: у char_id %d нет имени символа" % id)
		return _make_empty_frames()
	return get_frames(symbol)


## width/height/frame_count/class_linkage (+ name/fps/loop) для символа.
## Пустой Dictionary, если символ не найден.
static func get_info(symbol: String) -> Dictionary:
	_ensure_manifest()
	var resolved := find_symbol(symbol)
	if resolved.is_empty():
		push_warning("SpriteLibrary.get_info: символ не найден: " + symbol)
		return {}

	var entry: Dictionary = _by_name.get(resolved, {})
	return {
		"name": resolved,
		"width": int(entry.get("width", 0)),
		"height": int(entry.get("height", 0)),
		"frame_count": _frame_count(entry),
		"class_linkage": _linkage_of(entry),
		"fps": float(entry.get("fps", DEFAULT_FPS)),
		"loop": bool(entry.get("loop", true)),
	}


## Разрешение имени: точное name → folder → class_linkage → хвост
## class_linkage после точки → регистронезависимый поиск по всем полям.
## Пример: "turrets.TurretBlue" → "TurretBlue".
static func find_symbol(query: String) -> String:
	_ensure_manifest()
	var q := query.strip_edges()
	if q.is_empty():
		return ""
	if _resolve_cache.has(q):
		return _resolve_cache[q]

	var found := _resolve_exact(q)
	if found.is_empty():
		var dot := q.rfind(".")
		if dot >= 0:
			found = _resolve_exact(q.substr(dot + 1))
	if found.is_empty():
		found = _resolve_case_insensitive(q)

	if not found.is_empty():
		_resolve_cache[q] = found
	return found


## Сброс только кэша SpriteFrames (манифест остаётся разобранным).
static func clear_frames_cache() -> void:
	_frames_cache.clear()


## ---------- внутреннее ----------

static func _ensure_manifest() -> void:
	if _manifest_ready or not _manifest.is_empty():
		return
	if not FileAccess.file_exists(MANIFEST_PATH):
		push_warning("SpriteLibrary: манифест не найден: " + MANIFEST_PATH)
		return

	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_warning("SpriteLibrary: не удалось открыть манифест: " + MANIFEST_PATH)
		return
	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_warning("SpriteLibrary: ошибка JSON в %s (строка %d): %s"
			% [MANIFEST_PATH, json.get_error_line(), json.get_error_message()])
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		push_warning("SpriteLibrary: корень манифеста должен быть объектом")
		return

	_manifest = json.data as Dictionary
	_manifest_ready = true
	_build_indexes()


static func _build_indexes() -> void:
	var sprites: Array = _manifest.get("sprites", [])
	for item in sprites:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item
		var symbol := _symbol_of(entry)
		if symbol.is_empty():
			continue

		_by_name[symbol] = entry

		var folder := _string_field(entry, "folder")
		if not folder.is_empty():
			_by_folder[folder] = entry

		var char_id := int(entry.get("char_id", -1))
		if char_id >= 0:
			_by_char_id[char_id] = entry

		var linkage := _linkage_of(entry)
		if not linkage.is_empty():
			var existing: Dictionary = _by_class_linkage.get(linkage, {})
			# Одно и то же linkage встречается у реального символа и у пустой
			# __Packages-заглушки — оставляем запись с кадрами.
			if existing.is_empty() or _frame_count(entry) > _frame_count(existing):
				_by_class_linkage[linkage] = entry


static func _resolve_exact(query: String) -> String:
	if _by_name.has(query):
		return _symbol_of(_by_name[query])
	if _by_folder.has(query):
		return _symbol_of(_by_folder[query])
	if _by_class_linkage.has(query):
		return _symbol_of(_by_class_linkage[query])

	# class_linkage ending: "something.TurretBlue" уже обработан выше,
	# здесь — суффикс для query вида "blasts.BlastLarge" с иным префиксом.
	for item in _manifest.get("sprites", []):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var linkage := _linkage_of(item)
		if not linkage.is_empty() and linkage.ends_with("." + query):
			return _symbol_of(item)
	return ""


static func _resolve_case_insensitive(query: String) -> String:
	var q := query.to_lower()
	for item in _manifest.get("sprites", []):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if _symbol_of(item).to_lower() == q:
			return _symbol_of(item)
		if _string_field(item, "folder").to_lower() == q:
			return _symbol_of(item)
		if _linkage_of(item).to_lower() == q:
			return _symbol_of(item)
	return ""


static func _append_entry_frames(frames: SpriteFrames, entry: Dictionary) -> int:
	var loaded := 0
	var paths = entry.get("frames", [])
	if typeof(paths) != TYPE_ARRAY:
		return loaded

	for rel in paths:
		var path := ASSET_ROOT + String(rel)
		if not ResourceLoader.exists(path):
			push_warning("SpriteLibrary: кадр не найден: " + path)
			continue
		var resource := ResourceLoader.load(path)
		if resource is Texture2D:
			frames.add_frame(DEFAULT_ANIMATION, resource)
			loaded += 1
		else:
			push_warning("SpriteLibrary: кадр не является Texture2D: " + path)
	return loaded


static func _make_empty_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	if not frames.has_animation(DEFAULT_ANIMATION):
		frames.add_animation(DEFAULT_ANIMATION)
	frames.set_animation_speed(DEFAULT_ANIMATION, DEFAULT_FPS)
	frames.set_animation_loop(DEFAULT_ANIMATION, true)
	return frames


static func _symbol_of(entry: Dictionary) -> String:
	return _string_field(entry, "name")


static func _linkage_of(entry: Dictionary) -> String:
	return _string_field(entry, "class_linkage")


static func _string_field(entry: Dictionary, key: String) -> String:
	var value = entry.get(key, "")
	return value if typeof(value) == TYPE_STRING else ""


static func _frame_count(entry: Dictionary) -> int:
	var declared := int(entry.get("frame_count", 0))
	if declared > 0:
		return declared
	var paths = entry.get("frames", [])
	if typeof(paths) == TYPE_ARRAY:
		return (paths as Array).size()
	return 0
