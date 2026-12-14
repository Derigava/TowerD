extends RefCounted
## Persistent player settings, shared by the game controller, the settings screen
## and the HUD (graphics / effects / interface / controls / audio + camera prefs).
##
## One ConfigFile -> user://yggdrasil_settings.cfg. Every key has a sane default
## and the values are CLAMPED on read, so a hand-edited or damaged file can never
## break the game. The file is written atomically (tmp + rename).

const PATH := "user://yggdrasil_settings.cfg"

# section -> key -> {default, type, min, max, step, label, help, group}
const SPEC: Dictionary = {
	"graphics": {
		"effects_level": {"default": 2, "type": "int", "min": 0, "max": 2,
			"label": "Плотность эффектов", "help": "Полные / умеренные / минимальные эффекты боя",
			"options": ["Минимальные", "Умеренные", "Полные"]},
		"show_grid": {"default": false, "type": "bool", "label": "Сетка клеток",
			"help": "Рисовать линии сетки на поле"},
		"show_fps": {"default": false, "type": "bool", "label": "Счётчик кадров",
			"help": "Показывать FPS в левом нижнем углу"},
		"fog_outside": {"default": true, "type": "bool", "label": "Затемнять края",
			"help": "Затемнять область за пределами карты"},
	},
	"interface": {
		"ui_scale": {"default": 1.0, "type": "float", "min": 0.8, "max": 1.35, "step": 0.05,
			"label": "Масштаб интерфейса", "help": "Размер панелей и шрифтов"},
		"compact_right": {"default": false, "type": "bool", "label": "Компактная правая панель",
			"help": "Уже панель башни, меньше текста — для узких экранов"},
		"show_wave_strip": {"default": true, "type": "bool", "label": "Строка волны",
			"help": "Текстовая строка с составом волны под верхней панелью"},
		"notices": {"default": true, "type": "bool", "label": "Подсказки-уведомления",
			"help": "Всплывающие сообщения о действиях"},
		"language": {"default": 0, "type": "int", "min": 0, "max": 0, "label": "Язык",
			"help": "Русский", "options": ["Русский"]},
		"onboarding_seen": {"default": false, "type": "bool", "label": "Обучение пройдено",
			"help": "Показывать краткое обучение при первой новой игре"},
	},
	"controls": {
		"invert_pan": {"default": false, "type": "bool", "label": "Инвертировать перетаскивание",
			"help": "Поле двигается в сторону указателя"},
		"edge_scroll": {"default": false, "type": "bool", "label": "Прокрутка у края экрана",
			"help": "Двигать камеру, когда курсор у края поля"},
		"zoom_step": {"default": 1.15, "type": "float", "min": 1.05, "max": 1.4, "step": 0.05,
			"label": "Шаг колеса", "help": "Насколько меняется масштаб за щелчок колеса"},
		"zoom_min": {"default": 1.0, "type": "float", "min": 0.6, "max": 1.5, "step": 0.05,
			"label": "Минимальный масштаб", "help": "1.0 — карта целиком в ширину окна"},
		"zoom_max": {"default": 3.0, "type": "float", "min": 1.5, "max": 5.0, "step": 0.25,
			"label": "Максимальный масштаб", "help": "Предел увеличения карты"},
		"auto_pause_menu": {"default": true, "type": "bool", "label": "Пауза при открытии меню",
			"help": "Игра замирает, пока открыто главное меню"},
	},
	"effects": {
		"shot_effects": {"default": true, "type": "bool", "label": "Эффекты выстрелов",
			"help": "Лучи, взрывы и вспышки атак"},
		"screen_shake": {"default": false, "type": "bool", "label": "Дрожание экрана",
			"help": "Лёгкий сдвиг камеры при прорыве врага"},
		"range_hint": {"default": true, "type": "bool", "label": "Радиус при наведении",
			"help": "Показывать радиус башни до постройки"},
	},
	"audio": {
		"master": {"default": 0.8, "type": "float", "min": 0.0, "max": 1.0, "step": 0.05,
			"label": "Общая громкость", "help": "Применяется сразу"},
		"sfx": {"default": 0.9, "type": "float", "min": 0.0, "max": 1.0, "step": 0.05,
			"label": "Эффекты", "help": "Звуки боя и интерфейса"},
		"ui_sounds": {"default": true, "type": "bool", "label": "Звуки интерфейса",
			"help": "Щелчки кнопок и панелей"},
		"music": {"default": 0.5, "type": "float", "min": 0.0, "max": 1.0, "step": 0.05,
			"label": "Музыка", "help": "Фоновая музыка"},
	},
}

## Section captions for the settings screen.
const GROUP_LABELS: Dictionary = {
	"graphics": "Графика",
	"interface": "Интерфейс",
	"controls": "Управление камерой",
	"effects": "Отображение эффектов",
	"audio": "Звук",
}

var path: String = PATH
var _cfg: ConfigFile = ConfigFile.new()
var _dirty: bool = false

func _init(custom_path: String = "") -> void:
	if custom_path != "":
		path = custom_path
	load_file()

func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		_cfg = cf

func save_file() -> bool:
	_dir()
	var tmp := path + ".tmp"
	if _cfg.save(tmp) != OK:
		return false
	var d := DirAccess.open(path.get_base_dir())
	if d == null:
		return false
	if d.file_exists(path.get_file()):
		d.remove(path.get_file())
	return d.rename(tmp.get_file(), path.get_file()) == OK

func _dir() -> void:
	var d := path.get_base_dir()
	if not d.is_empty():
		DirAccess.make_dir_recursive_absolute(d)

## Raw access (used for keys not in SPEC, e.g. camera memories).
func get_value(section: String, key: String, default):
	return _cfg.get_value(section, key, default)

func set_value(section: String, key: String, value) -> void:
	_cfg.set_value(section, key, value)
	_dirty = true

func spec_value(section: String, key: String):
	var sp: Dictionary = (SPEC.get(section, {}) as Dictionary).get(key, {})
	if sp.is_empty():
		return null
	var v = _cfg.get_value(section, key, sp["default"])
	return _clamp(sp, v)

func _clamp(sp: Dictionary, v):
	match String(sp["type"]):
		"int":
			if not (v is int or v is float):
				return int(sp["default"])
			return clampi(int(v), int(sp.get("min", -2147483648)), int(sp.get("max", 2147483647)))
		"float":
			if not (v is int or v is float):
				return float(sp["default"])
			return clampf(float(v), float(sp.get("min", -1e9)), float(sp.get("max", 1e9)))
		"bool":
			return bool(v) if (v is bool or v is int) else bool(sp["default"])
	return v

## Typed getter for a known key: settings.bool("graphics", "show_grid").
func get_bool(section: String, key: String) -> bool:
	return bool(spec_value(section, key))

func get_int(section: String, key: String) -> int:
	return int(spec_value(section, key))

func get_float(section: String, key: String) -> float:
	return float(spec_value(section, key))

func set_key(section: String, key: String, value) -> void:
	_cfg.set_value(section, key, value)
	_dirty = true

## Change one keyed setting, persist and report whether the value changed.
func apply(section: String, key: String, value) -> bool:
	var sp: Dictionary = (SPEC.get(section, {}) as Dictionary).get(key, {})
	if sp.is_empty():
		return false
	var clamped = _clamp(sp, value)
	if clamped == spec_value(section, key):
		return false
	_cfg.set_value(section, key, clamped)
	_dirty = true
	save_file()
	return true

func reset_defaults() -> void:
	for section in SPEC:
		for key in SPEC[section]:
			_cfg.set_value(section, key, SPEC[section][key]["default"])
	_dirty = true
	save_file()

## Every row the settings screen draws: [{section, key, label, help, options, type}]
func rows() -> Array:
	var out: Array = []
	for section in SPEC:
		for key in SPEC[section]:
			var sp: Dictionary = SPEC[section][key]
			out.append({
				"section": section, "key": key,
				"label": String(sp["label"]), "help": String(sp.get("help", "")),
				"type": String(sp["type"]), "options": sp.get("options", []),
				"min": sp.get("min", 0), "max": sp.get("max", 1), "step": sp.get("step", 0.05),
				"value": spec_value(section, key),
			})
	return out

## Joypad/keyboard dead-zone style camera memory: the last board camera of each map.
func camera_for(map_id: String) -> Dictionary:
	var v = _cfg.get_value("camera", map_id, {})
	return v if v is Dictionary else {}

func store_camera(map_id: String, zoom: float, center: Vector2) -> void:
	_cfg.set_value("camera", map_id, {"zoom": zoom, "cx": center.x, "cy": center.y})
	_dirty = true

func flush() -> void:
	if _dirty:
		save_file()
		_dirty = false
