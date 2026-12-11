class_name WaveDirector
extends Node
## Волны (AttackerManager.as + WaveManager.as) в упрощённом виде.
##
## Волна — это N атакующих с общим запасом здоровья/скоростью/наградой.
## Спавн идёт с интервалом, следующая волна начинается только после того,
## как все юниты текущей волны отправлены и зачищены.

var wave_num := 0
## Сколько юнитов текущей волны ещё не отправлено.
var spawn_left := 0
var wave_size := 10
var spawn_interval := 0.7
var interwave_delay := 3.0
## Здоровье (энергия) юнитов текущей волны.
var wave_hp := 10.0
var wave_bounty := 1
var wave_speed := 60.0
var type_index := 0
## Списки челленджей (wavesize/wavespeed через запятую) — цикл по волнам.
var wave_size_list: Array = []
var speed_list: Array = []
var _wave_size_cursor := 0
var _speed_cursor := 0

var _world: Node = null
var _difficulty := "easy"
var _config: Dictionary = {}
var _scaling: Dictionary = {}
var _spawn_timer := 0.0
var _interwave_timer := 0.0
var _started := false

## Резервная таблица HP, если DataRegistry ещё не загружен (как в DataRegistry).
const FALLBACK_SCALING := {
	"1": 1.3, "10": 1.2, "30": 1.15, "40": 1.1, "60": 1.09,
	"80": 1.05, "100": 1.04, "120": 1.03, "200": 1.02,
}


func setup(p_world: Node, p_difficulty: String, p_config: Dictionary = {}) -> void:
	_world = p_world
	_difficulty = p_difficulty
	_config = p_config.duplicate(true) if typeof(p_config) == TYPE_DICTIONARY else {}

	var registry := get_node_or_null("/root/DataRegistry")
	# Дефолты берём из DataRegistry (он уже учитывает активный мод M7);
	# конфиг челленджа/мира по-прежнему перекрывает их выше.
	var default_size := 10
	var default_hp := 10.0
	var default_spacing := 0.7
	var default_speed := _default_speed(p_difficulty)
	if registry != null:
		default_size = DataRegistry.wave_size()
		default_hp = DataRegistry.attacker_energy()
		default_spacing = DataRegistry.attacker_spacing()
		default_speed = DataRegistry.difficulty_speed(p_difficulty)

	wave_size_list = _config.get("wave_size_list", []) if typeof(_config.get("wave_size_list")) == TYPE_ARRAY else []
	speed_list = _config.get("speed_list", []) if typeof(_config.get("speed_list")) == TYPE_ARRAY else []
	_wave_size_cursor = 0
	_speed_cursor = 0
	wave_size = int(_config.get("wave_size", default_size))
	spawn_interval = float(_config.get("spawn_interval", default_spacing))
	interwave_delay = float(_config.get("interwave", 3.0))
	wave_hp = float(_config.get("hp", _config.get("energy", default_hp)))
	wave_bounty = int(_config.get("bounty", 1))
	wave_speed = float(_config.get("speed", default_speed))
	if not wave_size_list.is_empty():
		wave_size = int(wave_size_list[0])
	if not speed_list.is_empty():
		wave_speed = float(speed_list[0])
	if registry != null and registry.has_method("enemy_scaling"):
		_scaling = registry.enemy_scaling(p_difficulty)
	else:
		_scaling = FALLBACK_SCALING.duplicate(true)

	wave_num = 1
	type_index = 0
	spawn_left = maxi(wave_size, 0)
	_spawn_timer = 0.0
	_interwave_timer = interwave_delay
	_started = true

	GameState.set_wave(wave_num)
	Events.wave_started.emit(wave_num)


func simulate(dt: float) -> void:
	if not _started or GameState.game_over:
		return
	if dt <= 0.0:
		return

	if spawn_left > 0:
		# Интервальный спавн; первый юнит выходит сразу (таймер 0).
		_spawn_timer -= dt
		# Цикл ограничен spawn_left, поэтому всегда завершается.
		while spawn_left > 0 and _spawn_timer <= 0.0:
			_spawn_one()
			_spawn_timer += maxf(spawn_interval, 0.0)
		return

	# Все отправлены: ждём зачистки и выдерживаем паузу между волнами.
	if _enemy_count() > 0:
		_interwave_timer = interwave_delay
		return
	_interwave_timer -= dt
	if _interwave_timer <= 0.0:
		_advance_wave()


func _spawn_one() -> void:
	spawn_left = maxi(spawn_left - 1, 0)
	if _world != null and _world.has_method("spawn_enemy"):
		_world.spawn_enemy(type_index, wave_hp, wave_speed, wave_bounty)


func _enemy_count() -> int:
	if _world != null and _world.has_method("enemy_count"):
		return int(_world.enemy_count())
	return 0


func _advance_wave() -> void:
	wave_num += 1
	# Челленджи: список размеров/скоростей циклится по волнам.
	if not wave_size_list.is_empty():
		_wave_size_cursor = (_wave_size_cursor + 1) % wave_size_list.size()
		wave_size = int(wave_size_list[_wave_size_cursor])
	if not speed_list.is_empty():
		_speed_cursor = (_speed_cursor + 1) % speed_list.size()
		wave_speed = float(speed_list[_speed_cursor])
	# Повышение HP по таблице сложности (AttackerManager._waveNext).
	var key := str(wave_num)
	if _scaling.has(key):
		wave_hp *= float(_scaling[key])
	elif _scaling.has(wave_num):
		wave_hp *= float(_scaling[wave_num])
	wave_bounty = wave_num
	type_index = (wave_num - 1) % 9
	spawn_left = maxi(wave_size, 0)
	_spawn_timer = 0.0
	_interwave_timer = interwave_delay

	GameState.set_wave(wave_num)
	Events.wave_started.emit(wave_num)


func _default_speed(difficulty: String) -> float:
	match difficulty:
		"hard", "extreme":
			return 80.0
		_:
			return 60.0
