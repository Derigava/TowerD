class_name Turret
extends Node2D
## Башня (Turret.as + TurretBlue/Green/Red/Yellow.as):
## поиск цели в радиусе, поворот ствола, выстрел с интервалом 60/rate секунд.
##
## Прогрессия 1:1 с AS2:
##   - upgradeGetAmount/upgradeGetCost берут элемент массива по текущему уровню;
##   - upgrade* ЗАМЕНЯЕТ стат значением из массива (это не прибавка!), затем
##     увеличивает уровень (см. Turret.as:551-640);
##   - upgradeAsPercent = floor(level / count * 100);
##   - cash_value начинается со стоимости постройки и растёт на цену апгрейдов;
##   - продажа = ceil(cash_value * 0.7) (TurretManager.turretSell).
## Мир (GameWorld) передаётся снаружи и предоставляет find_target/fire_weapon
## (устаревший путь spawn_projectile поддерживается как fallback).

## Ссылка на скрипт оружия по weapon_type.
const WeaponFactoryScript := preload("res://scripts/weapons/weapon_factory.gd")
const CompositeViewScript := preload("res://scripts/visual/turret_composite_view.gd")

signal upgraded(upgrade_type: String, level: int)
signal sold(value: int)

const UPGRADE_TYPES := ["damage", "range", "rate"]
## TurretManager.turret_resale = 0.7.
const RESALE := 0.7
const DEFAULT_FIRE_INTERVAL := 60.0

var def: Dictionary = {}
## Угол ствола в радианах (совпадает с rotation узла).
var angle := 0.0
## Цель не типизирована: мир может вернуть любой узел с alive/global_position
## (так тестовые двойники подменяют Enemy без наследования).
var target = null
var cooldown := 0.0
## Показывать радиус действия (выбор башни в UI).
var selected := false

## Уровни апгрейдов: новые башни начинают с 0.
var damage_level := 0
var range_level := 0
var rate_level := 0
## Вложенные в башню деньги (стоимость постройки + апгрейды).
var cash_value := 0
## Скрипт оружия, выбранный по weapon_type (см. WeaponFactory).
var weapon_script: Script = null

var _world: Node = null
var _base_color := Color("#9aa4b2")
var _barrel_color := Color("#e8e8e8")
var _composite = null

## Freakout (Turret.freakout* в AS2): после уровней апгрейдов турель
## периодически усиливается на freak_length мс.
var _sim_time := 0.0
var freak_available := false
var freak_active := false
var _freak_next := 0.0
var _freak_until := 0.0
var _freak_cfg: Dictionary = {}

## Fusion (TurretFusion.as): копит урон от Green/Yellow и стреляет им.
var _store_damage := 0.0
var _store_time := 6.0
var _fusion_ready := 6.0
var _fusion_mult := 1.15

## Аура модификаторов (TurretModify.as).
## Ключ — instance_id источника, значение — {"source": Object, "stats": Dictionary}.
## stats использует ключи damage_add/damage_mult/range_add/range_mult/rate_add/rate_mult;
## *_mult — это ДОБАВКА к множителю (в AS2 modify_*_mult начинается с 1,
## а modifyGain прибавляет к нему), поэтому итог = (стат + add) * max(1 + sum(mult), 0.2).
var _modifier_sources: Dictionary = {}
## Турели, которые сейчас получают ауру от этой (если это модификатор).
var _modifier_targets: Array = []
var _mod_damage_add := 0.0
var _mod_damage_mult := 0.0
var _mod_range_add := 0.0
var _mod_range_mult := 0.0
var _mod_rate_add := 0.0
var _mod_rate_mult := 0.0

## Turret.as: modifyStat отсекает множитель снизу на 0.2.
const MODIFIER_MULT_MIN := 0.2

## Join (TurretTargeter/TurretJoiner): до 3 турелей в небольшом радиусе.
@export var join_range := 70.0
@export var join_max := 3
## Combonly (TurretCombonly): скан цветов и перезарядка комбо.
@export var combo_scan_interval := 0.2
var combo_range := 70.0
## Результат последнего comboScan: Blue/Green/Red/Yellow -> количество.
var combo_counts: Dictionary = {"Blue": 0, "Green": 0, "Red": 0, "Yellow": 0}
## Выбранный тип комбо ("none", если набора нет).
var combo_type := "none"
## Локальные часы комбо в секундах (не GameClock: тесты симулируют вручную).
var combo_next := 0.0

## Связи Targeter -> турели. joined_by — обратная ссылка у связанной турели.
var joined: Array[Turret] = []
var joined_by: Turret = null

var _combo_clock := 0.0
var _combo_scan_timer := 0.0
var _combo_rate_msec := 8000


func setup(p_def: Dictionary, p_world: Node) -> void:
	def = p_def.duplicate(true) if typeof(p_def) == TYPE_DICTIONARY else {}
	_world = p_world
	cooldown = 0.0
	target = null
	angle = 0.0
	rotation = 0.0
	damage_level = 0
	range_level = 0
	rate_level = 0
	cash_value = int(def.get("cost", 0))
	_base_color = _parse_color(def.get("color", "#9aa4b2"), Color("#9aa4b2"))
	_barrel_color = _base_color.lightened(0.45)
	_modifier_sources.clear()
	_modifier_targets.clear()

	var params := _parameters()
	join_max = int(params.get("join_max", join_max))
	combo_range = float(params.get("combo_range", combo_range))
	_combo_rate_msec = int(params.get("combo_rate_msec", _combo_rate_msec))
	joined.clear()
	joined_by = null
	combo_type = "none"
	combo_counts = {"Blue": 0, "Green": 0, "Red": 0, "Yellow": 0}
	_combo_clock = 0.0
	combo_next = 0.0
	# Первый simulate сразу сканирует цвета, не дожидаясь 200 мс.
	_combo_scan_timer = combo_scan_interval

	_recompute_modifiers()
	_apply_composite()
	_sync_weapon()
	_init_freakout()
	_init_fusion()
	queue_redraw()


func _init_fusion() -> void:
	_store_damage = 0.0
	_store_time = 6.0
	_fusion_ready = _store_time
	var params: Dictionary = def.get("parameters", {}) if typeof(def.get("parameters")) == TYPE_DICTIONARY else {}
	_fusion_mult = float(params.get("fusion_mult_damage", def.get("fusion_mult_damage", 1.15)))
	if params.has("store_time"):
		_store_time = float(params.get("store_time")) / 1000.0


func _init_freakout() -> void:
	_freak_cfg = def.get("freakout", {}) if typeof(def.get("freakout")) == TYPE_DICTIONARY else {}
	_sim_time = 0.0
	freak_available = false
	freak_active = false
	_freak_next = 0.0
	_freak_until = 0.0


func _freak_value(key: String, fallback: float) -> float:
	return float(_freak_cfg.get(key, def.get(key, fallback)))


func _update_freakout(dt: float) -> void:
	_sim_time += maxf(dt, 0.0)
	if not bool(_freak_cfg.get("freak_capable", false)):
		return
	var need_damage := int(_freak_value("freak_level_damage", 0.0))
	var need_range := int(_freak_value("freak_level_range", 0.0))
	var need_rate := int(_freak_value("freak_level_rate", 0.0))
	if damage_level >= need_damage and range_level >= need_range and rate_level >= need_rate:
		if not freak_available:
			freak_available = true
			if _freak_next <= 0.0:
				_freak_next = _sim_time + 60.0
	if not freak_available:
		return
	var length := _freak_value("freak_length", 5000.0) / 1000.0
	var space := _freak_value("freak_space", 80000.0) / 1000.0
	if not freak_active and _sim_time >= _freak_next:
		freak_active = true
		_freak_until = _sim_time + length
	elif freak_active and _sim_time >= _freak_until:
		freak_active = false
		_freak_next = _sim_time + space


func get_freakout_remaining() -> float:
	return maxf(_freak_until - _sim_time, 0.0) if freak_active else 0.0


## Композитный спрайт (база/тело/ноги/ствол). Если ассетов нет — процедурный.
func _apply_composite() -> void:
	var id := String(def.get("id", ""))
	if id == "":
		return
	var view = CompositeViewScript.new()
	add_child(view)
	if view.setup(id):
		_composite = view
		view.set_aim(angle)
		view.set_selected(selected)
	else:
		view.queue_free()


func _sync_weapon() -> void:
	weapon_script = WeaponFactoryScript.script_for(String(def.get("weapon_type", "Bullet")))


## Эффективные статы. def хранит текущие значения (как weapon_damage в AS2),
## поэтому апгрейд просто перезаписывает поле.
## Формула AS2 Turret.modifyStat: (amount + added) * max(mult, 0.2).
func _effective_stat(key: String, added: float, mult_delta: float) -> float:
	var base_value := float(def.get(key, 0.0))
	var mult := maxf(1.0 + mult_delta, MODIFIER_MULT_MIN)
	var value := maxf((base_value + added) * mult, 0.0)
	if freak_active:
		match key:
			"damage":
				value *= _freak_value("freak_damage_mult", 1.0)
			"rate":
				value *= _freak_value("freak_rate_mult", 1.0)
			"range":
				value *= 1.0 + _freak_value("freak_range_mult", 0.0)
	return maxf(value, 0.0)


func get_effective_damage() -> float:
	return _effective_stat("damage", _mod_damage_add, _mod_damage_mult)


func get_effective_range() -> float:
	return _effective_stat("range", _mod_range_add, _mod_range_mult)


func get_effective_rate() -> float:
	return _effective_stat("rate", _mod_rate_add, _mod_rate_mult)


## --- Модификаторы (TurretModify.as) ---------------------------------------

## true для аурных башен (DamageUp/RangeUp/RateUp и их Exchange-версий).
func is_modifier() -> bool:
	return String(def.get("turret_subtype", "")) == "modifier"


func _parameters() -> Dictionary:
	var params: Variant = def.get("parameters", {})
	return params if typeof(params) == TYPE_DICTIONARY else {}


func _turret_type() -> String:
	return String(def.get("turret_type", def.get("id", "")))


func is_targeter() -> bool:
	return _turret_type() == "Targeter"


func is_combonly() -> bool:
	return _turret_type() == "Combonly"


## flags.join_possible; для базовых турелей без flags считаем join доступным.
func is_join_possible() -> bool:
	var flags: Variant = def.get("flags", {})
	if typeof(flags) == TYPE_DICTIONARY and (flags as Dictionary).has("join_possible"):
		return bool((flags as Dictionary).get("join_possible", false))
	return not is_modifier() and not is_targeter()


## --- Join (TurretTargeter / TurretJoiner) --------------------------------

## Пересобрать список связанных турелей Targeter'а (до join_max).
func _update_joins() -> void:
	if _world == null:
		_release_joined()
		return
	var all_turrets: Variant = _world.get("turrets")
	if typeof(all_turrets) != TYPE_ARRAY:
		_release_joined()
		return

	var candidates: Array[Turret] = []
	for node in all_turrets:
		if node == self or not is_instance_valid(node) or not (node is Turret):
			continue
		var other := node as Turret
		if other.is_modifier() or other.is_targeter():
			continue
		if not other.is_join_possible():
			continue
		if global_position.distance_to(other.global_position) > join_range:
			continue
		# Одна турель может быть связана только с одним Targeter.
		if other.joined_by != null and other.joined_by != self and is_instance_valid(other.joined_by):
			continue
		candidates.append(other)

	# Сначала сохраняем уже установленные связи, затем добираем ближайших.
	var new_joined: Array[Turret] = []
	for old in joined:
		if is_instance_valid(old) and candidates.has(old) and new_joined.size() < join_max:
			new_joined.append(old)
	var rest: Array[Turret] = []
	for other in candidates:
		if not new_joined.has(other):
			rest.append(other)
	rest.sort_custom(func(a: Turret, b: Turret) -> bool:
		return global_position.distance_squared_to(a.global_position) \
			< global_position.distance_squared_to(b.global_position))

	for other in rest:
		if new_joined.size() >= join_max:
			break
		new_joined.append(other)

	# Отпускаем тех, кто вышел из радиуса или не влез в лимит.
	for old in joined:
		if is_instance_valid(old) and not new_joined.has(old) and old.joined_by == self:
			old.joined_by = null
	joined = new_joined
	for other in joined:
		other.joined_by = self
	queue_redraw()


func _release_joined() -> void:
	for other in joined:
		if is_instance_valid(other) and other.joined_by == self:
			other.joined_by = null
	joined.clear()
	queue_redraw()


func _remove_join(other: Turret) -> void:
	joined.erase(other)
	if is_instance_valid(other) and other.joined_by == self:
		other.joined_by = null
	queue_redraw()


func _detach_from_leader() -> void:
	if joined_by != null and is_instance_valid(joined_by):
		joined_by._remove_join(self)
	joined_by = null


## --- Combonly (TurretCombonly) -------------------------------------------

## Скан цветов базовых турелей в combo_range и выбор комбо по таблице.
func _scan_combos() -> void:
	var counts := {"Blue": 0, "Green": 0, "Red": 0, "Yellow": 0}
	if _world != null:
		var all_turrets: Variant = _world.get("turrets")
		if typeof(all_turrets) == TYPE_ARRAY:
			for node in all_turrets:
				if node == self or not is_instance_valid(node) or not (node is Turret):
					continue
				var other := node as Turret
				if other.is_modifier() or other.is_targeter():
					continue
				var colour := other._turret_type()
				if not counts.has(colour):
					continue
				if global_position.distance_to(other.global_position) <= combo_range:
					counts[colour] = int(counts[colour]) + 1
	combo_counts = counts
	combo_type = _choose_combo(counts)


## Приоритетная таблица первого этапа. Порядок важен: более специфичные
## наборы проверяются раньше общих (clusterbomb/landmine).
## Отклонение от списка задачи: red+2blue и 2red+blue неразличимы по составу;
## принята AS2-семантика 2 red + 1 blue -> big_clusterbomb, поэтому
## 2 blue + 1 red -> clusterbomb (как в docs/design/combos.md и тестах).
func _choose_combo(counts: Dictionary) -> String:
	var blue := int(counts.get("Blue", 0))
	var green := int(counts.get("Green", 0))
	var red := int(counts.get("Red", 0))
	var yellow := int(counts.get("Yellow", 0))

	# Приоритет — из docs/design/combos.md (один победитель на срез).
	if red >= 2 and blue >= 2 and green >= 1:
		return "big_laser_cluster_landmine"
	if red >= 2 and blue >= 2:
		return "big_cluster_landmine"
	if red >= 2 and green >= 1 and blue >= 1:
		return "big_laser_clusterbomb"
	if red >= 2 and yellow >= 1 and blue >= 1:
		return "napalm"
	if yellow >= 2 and green >= 1 and blue >= 1:
		return "shockwave"
	if red >= 1 and green >= 1 and blue >= 1:
		return "laser_clusterbomb"
	if red >= 1 and yellow >= 1 and blue >= 1:
		return "tazer_bfg"
	if yellow >= 3 and green >= 1:
		return "blackhole"
	if red >= 2 and blue >= 1:
		return "big_clusterbomb"
	if blue >= 2 and red >= 1:
		return "nuke"
	if blue >= 2 and yellow >= 1:
		return "sparky_landmine"
	if blue >= 2:
		return "landmine"
	if red >= 1 and blue >= 1:
		return "clusterbomb"
	if green >= 1 and red >= 1:
		return "laser_rocket"
	if yellow >= 1 and red >= 1:
		return "tazer_rocket"
	return "none"

func _combo_recharge_seconds() -> float:
	var entries: Dictionary = DataRegistry.combo_defs()
	var data: Variant = entries.get(combo_type, {})
	if typeof(data) == TYPE_DICTIONARY:
		return maxf(float((data as Dictionary).get("recharge", _combo_rate_msec)) / 1000.0, 0.0)
	return maxf(float(_combo_rate_msec) / 1000.0, 0.0)


func _simulate_targeter(dt: float) -> void:
	if _world != null and _world.has_method("find_target"):
		target = _world.find_target(global_position, get_effective_range(), target)
	else:
		target = null
	_update_joins()
	if target != null and is_instance_valid(target) and target.alive:
		angle = (target.global_position - global_position).angle()
		if _composite != null:
			_composite.set_aim(angle)
		else:
			rotation = angle
	else:
		target = null
	queue_redraw()
	if dt <= 0.0:
		return


func _simulate_combonly(dt: float) -> void:
	_combo_clock += maxf(dt, 0.0)
	_combo_scan_timer += maxf(dt, 0.0)
	if _combo_scan_timer >= combo_scan_interval:
		_combo_scan_timer = 0.0
		_scan_combos()

	if _world != null and _world.has_method("find_target"):
		target = _world.find_target(global_position, get_effective_range(), target)
	else:
		target = null

	if target != null and is_instance_valid(target) and target.alive:
		angle = (target.global_position - global_position).angle()
		if _composite != null:
			_composite.set_aim(angle)
		else:
			rotation = angle
	else:
		target = null
		return

	if combo_type == "none" or _combo_clock < combo_next:
		return
	combo_next = _combo_clock + _combo_recharge_seconds()
	if _world != null and _world.has_method("fire_combo"):
		_world.fire_combo(combo_type, global_position, target)


## Может ли эта турель принимать ауру (flags.modify_possible в AS2).
func can_be_modified() -> bool:
	var flags: Variant = def.get("flags", {})
	if typeof(flags) == TYPE_DICTIONARY and bool((flags as Dictionary).get("modify_possible", false)):
		return true
	return bool(def.get("modify_possible", false))


## Добавить/заменить вклад источника. Вызывается аурой каждый simulate.
func apply_modifier(source: Object, stats: Dictionary) -> void:
	if source == null or not is_instance_valid(source):
		return
	_modifier_sources[source.get_instance_id()] = {
		"source": source,
		"stats": stats.duplicate(true),
	}
	_recompute_modifiers()


## Убрать вклад конкретного источника (продажа/выход из радиуса).
func remove_modifier(source: Object) -> void:
	if source == null:
		return
	var key := source.get_instance_id()
	if _modifier_sources.erase(key):
		_recompute_modifiers()


## Убрать все ауры, наложенные источником (используется при его удалении).
func remove_all_modifiers_from(source: Object) -> void:
	remove_modifier(source)


func _recompute_modifiers() -> void:
	_mod_damage_add = 0.0
	_mod_damage_mult = 0.0
	_mod_range_add = 0.0
	_mod_range_mult = 0.0
	_mod_rate_add = 0.0
	_mod_rate_mult = 0.0
	for key in _modifier_sources.keys():
		var entry: Variant = _modifier_sources[key]
		if typeof(entry) != TYPE_DICTIONARY:
			_modifier_sources.erase(key)
			continue
		var src: Variant = (entry as Dictionary).get("source", null)
		if src == null or not is_instance_valid(src):
			_modifier_sources.erase(key)
			continue
		var stats: Variant = (entry as Dictionary).get("stats", {})
		if typeof(stats) != TYPE_DICTIONARY:
			continue
		_mod_damage_add += float((stats as Dictionary).get("damage_add", 0.0))
		_mod_damage_mult += float((stats as Dictionary).get("damage_mult", 0.0))
		_mod_range_add += float((stats as Dictionary).get("range_add", 0.0))
		_mod_range_mult += float((stats as Dictionary).get("range_mult", 0.0))
		_mod_rate_add += float((stats as Dictionary).get("rate_add", 0.0))
		_mod_rate_mult += float((stats as Dictionary).get("rate_mult", 0.0))


## Снимок действующих бонусов (для отладки/тестов).
func get_modifier_bonus() -> Dictionary:
	return {
		"damage_add": _mod_damage_add, "damage_mult": _mod_damage_mult,
		"range_add": _mod_range_add, "range_mult": _mod_range_mult,
		"rate_add": _mod_rate_add, "rate_mult": _mod_rate_mult,
	}


## Статы ауры из data (TurretDamageUp/RangeUp/RateUp и Exchange-версии).
## extract_data кладёт их в parameters, но поддерживаем и плоский вид.
func _modifier_stats() -> Dictionary:
	var params: Variant = def.get("parameters", {})
	var source: Dictionary = params if typeof(params) == TYPE_DICTIONARY else {}
	var result := {}
	for key in ["damage", "range", "rate"]:
		result[key + "_add"] = float(source.get("modify_up_" + key,
			def.get("modify_up_" + key, 0.0)))
	for key in ["damage", "range", "rate"]:
		result[key + "_mult"] = float(source.get("modify_up_" + key + "_mult",
			def.get("modify_up_" + key + "_mult", 0.0)))
	return result


## Пересчёт ауры: найти турели в радиусе, наложить/снять модификатор.
func _simulate_modifier() -> void:
	if _world == null:
		_release_modifier_targets()
		return
	var all_turrets: Variant = _world.get("turrets")
	if typeof(all_turrets) != TYPE_ARRAY:
		_release_modifier_targets()
		return

	var stats := _modifier_stats()
	var radius := get_effective_range()
	var new_targets: Array = []
	for candidate in all_turrets:
		if candidate == self or not is_instance_valid(candidate):
			continue
		if not (candidate is Turret):
			continue
		var other := candidate as Turret
		if other.is_modifier() or not other.can_be_modified():
			continue
		if global_position.distance_to(other.global_position) > radius:
			continue
		other.apply_modifier(self, stats)
		new_targets.append(other)

	# Снять ауру с тех, кто вышел из радиуса или был удалён.
	for old_target in _modifier_targets:
		if is_instance_valid(old_target) and not new_targets.has(old_target):
			(old_target as Turret).remove_modifier(self)
	_modifier_targets = new_targets


func _release_modifier_targets() -> void:
	for old_target in _modifier_targets:
		if is_instance_valid(old_target):
			(old_target as Turret).remove_modifier(self)
	_modifier_targets.clear()


## Вызывается GameWorld при продаже/удалении (до queue_free).
func on_removed() -> void:
	_release_modifier_targets()
	if is_targeter():
		_release_joined()
	_detach_from_leader()


func _exit_tree() -> void:
	_release_modifier_targets()
	if is_targeter():
		_release_joined()
	_detach_from_leader()


## Интервал между выстрелами в секундах: AS2 weapon_rate_msec = 1000 / (rate / 60).
func get_fire_interval() -> float:
	var rate := get_effective_rate()
	if rate <= 0.0:
		return DEFAULT_FIRE_INTERVAL
	return 60.0 / rate


func get_upgrade_level(upgrade_type: String) -> int:
	match upgrade_type:
		"damage":
			return damage_level
		"range":
			return range_level
		"rate":
			return rate_level
	return 0


func _upgrade_array(upgrade_type: String, key: String) -> Array:
	var upgrades: Variant = def.get("upgrades", {})
	if typeof(upgrades) != TYPE_DICTIONARY:
		return []
	var entry: Variant = (upgrades as Dictionary).get(upgrade_type, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return []
	var values: Variant = (entry as Dictionary).get(key, [])
	return values if typeof(values) == TYPE_ARRAY else []


## Значение стата на следующем уровне или -1.0, если максимум достигнут
## (в AS2 upgradeGetAmount возвращает false).
func get_upgrade_amount(upgrade_type: String) -> float:
	var amounts := _upgrade_array(upgrade_type, "amount")
	var level := get_upgrade_level(upgrade_type)
	if level < 0 or level >= amounts.size():
		return -1.0
	return float(amounts[level])


## Цена следующего уровня или -1, если максимум достигнут.
func get_upgrade_cost(upgrade_type: String) -> int:
	var costs := _upgrade_array(upgrade_type, "cost")
	var level := get_upgrade_level(upgrade_type)
	if level < 0 or level >= costs.size():
		return -1
	return int(costs[level])


func get_upgrade_max_level(upgrade_type: String) -> int:
	return _upgrade_array(upgrade_type, "amount").size()


func can_upgrade(upgrade_type: String) -> bool:
	if GameState.game_over:
		return false
	return get_upgrade_cost(upgrade_type) >= 0 and GameState.can_afford(get_upgrade_cost(upgrade_type))


func upgrade_as_percent(upgrade_type: String) -> int:
	var amounts := _upgrade_array(upgrade_type, "amount")
	if amounts.is_empty():
		return 0
	return int(floor(float(get_upgrade_level(upgrade_type)) / float(amounts.size()) * 100.0))


## Покупка следующего уровня. Деньги списываются только при успехе.
func upgrade(upgrade_type: String) -> bool:
	if not UPGRADE_TYPES.has(upgrade_type):
		return false
	if GameState.game_over:
		return false

	var cost := get_upgrade_cost(upgrade_type)
	var amount := get_upgrade_amount(upgrade_type)
	if cost < 0 or amount < 0.0:
		return false
	if not GameState.spend(cost):
		return false

	# AS2: weapon_* = значение из массива (замена), затем level++.
	match upgrade_type:
		"damage":
			def["damage"] = amount
			damage_level += 1
		"range":
			def["range"] = amount
			range_level += 1
		"rate":
			def["rate"] = amount
			rate_level += 1
	cash_value += cost

	# TurretBlue/Red: onUpgrade -> weapon_type = upgrade_bullet[upgrade_damage_level].
	if upgrade_type == "damage":
		_apply_upgrade_bullet()

	queue_redraw()
	upgraded.emit(upgrade_type, get_upgrade_level(upgrade_type))
	return true


## Цепочка снарядов по уровням урона (extra_arrays.upgrade_bullet).
func _apply_upgrade_bullet() -> void:
	var chain: Variant = def.get("upgrade_bullet", [])
	if typeof(chain) != TYPE_ARRAY or (chain as Array).is_empty():
		return
	if damage_level < 0 or damage_level >= (chain as Array).size():
		return
	var next_type := String((chain as Array)[damage_level])
	if next_type.is_empty():
		return
	def["weapon_type"] = next_type
	_sync_weapon()


## Продажа: ceil(cash_value * 0.7), как Math.ceil в TurretManager.turretSell.
func get_sell_value() -> int:
	return int(ceil(float(cash_value) * RESALE))


## Снимок статов для будущей панели TurretInfo (HUD не трогаем).
func get_stats_snapshot() -> Dictionary:
	var costs: Dictionary = {}
	var amounts: Dictionary = {}
	var levels: Dictionary = {}
	var max_levels: Dictionary = {}
	var percents: Dictionary = {}
	for upgrade_type in UPGRADE_TYPES:
		levels[upgrade_type] = get_upgrade_level(upgrade_type)
		costs[upgrade_type] = get_upgrade_cost(upgrade_type)
		amounts[upgrade_type] = get_upgrade_amount(upgrade_type)
		max_levels[upgrade_type] = get_upgrade_max_level(upgrade_type)
		percents[upgrade_type] = upgrade_as_percent(upgrade_type)
	return {
		"id": String(def.get("id", "")),
		"display_name": String(def.get("display_name", "")),
		"weapon_type": String(def.get("weapon_type", "Bullet")),
		"damage": get_effective_damage(),
		"range": get_effective_range(),
		"rate": get_effective_rate(),
		"fire_interval": get_fire_interval(),
		"levels": levels,
		"max_levels": max_levels,
		"upgrade_amounts": amounts,
		"upgrade_costs": costs,
		"upgrade_percent": percents,
		"cash_value": cash_value,
		"sell_value": get_sell_value(),
	}


func simulate(dt: float) -> void:
	if dt <= 0.0:
		return

	_update_freakout(dt)

	# Аура модификатора: не стреляет, а пересчитывает соседние турели.
	if is_modifier():
		_simulate_modifier()
		return

	# Targeter не стреляет: назначает цель и связи, Combonly запускает комбо.
	if is_targeter():
		_simulate_targeter(dt)
		return
	if is_combonly():
		_simulate_combonly(dt)
		return
	if is_fusion():
		_simulate_fusion(dt)
		return

	cooldown -= dt

	if _world == null or not _world.has_method("find_target"):
		return

	target = _world.find_target(global_position, get_effective_range(), target)

	# Связанная турель использует цель Targeter'а, если своей цели нет
	# (find_target уже отбрасывает цель вне радиуса).
	if target == null and joined_by != null and is_instance_valid(joined_by) \
			and joined_by.is_targeter():
		var shared = joined_by.target
		if shared != null and is_instance_valid(shared) and shared.alive:
			target = shared

	if target != null and is_instance_valid(target) and target.alive:
		angle = (target.global_position - global_position).angle()
		if _composite != null:
			_composite.set_aim(angle)
		else:
			rotation = angle
	else:
		target = null

	if cooldown <= 0.0:
		cooldown = get_fire_interval()
		if target != null:
			_fire(target)
		elif is_fusion_feeder():
			_feed_fusion()


## Выстрел: мир сам решает, снаряд это или мгновенный эффект.
func _fire(the_target) -> void:
	if _world == null:
		return
	# Green/Yellow рядом с Fusion заряжают его вместо обычного выстрела.
	if is_fusion_feeder() and _feed_fusion():
		return
	var shot_damage := get_effective_damage()
	if _world.has_method("fire_weapon"):
		_world.fire_weapon(self, the_target, shot_damage, def, weapon_script)
	elif _world.has_method("spawn_projectile"):
		_world.spawn_projectile(self, the_target, shot_damage, def)


func is_fusion() -> bool:
	return _turret_type() == "Fusion"


func is_fusion_feeder() -> bool:
	var flags: Dictionary = def.get("flags", {}) if typeof(def.get("flags")) == TYPE_DICTIONARY else {}
	return bool(flags.get("fusion_capable", false))


func add_fusion_charge(amount: float) -> void:
	_store_damage += maxf(amount, 0.0) * _fusion_mult


## Передать выстрел в ближайшую Fusion в радиусе; true — выстрел потрачен.
func _feed_fusion() -> bool:
	if _world == null:
		return false
	var list: Variant = _world.get("turrets")
	if typeof(list) != TYPE_ARRAY:
		return false
	for node in list:
		if node == self or not is_instance_valid(node) or not (node is Turret):
			continue
		var fusion := node as Turret
		if not fusion.is_fusion():
			continue
		if global_position.distance_to(fusion.global_position) > fusion.get_effective_range():
			continue
		fusion.add_fusion_charge(get_effective_damage())
		if _world.has_method("spawn_beam"):
			_world.spawn_beam(global_position, fusion.global_position, Color("#7fd1c8"), 0.1, 2.0)
		return true
	return false


## Fusion стреляет накопленным уроном: min(effective, store) + effective.
func _simulate_fusion(dt: float) -> void:
	cooldown -= dt
	if _world != null and _world.has_method("find_target"):
		target = _world.find_target(global_position, get_effective_range(), target)
	if target != null and is_instance_valid(target) and target.alive:
		angle = (target.global_position - global_position).angle()
		if _composite != null:
			_composite.set_aim(angle)
		else:
			rotation = angle
	else:
		target = null
		return
	if _sim_time < _fusion_ready:
		return
	var effective := get_effective_damage()
	var used := minf(effective, _store_damage)
	var shot := used + effective
	_store_damage = maxf(_store_damage - used, 0.0)
	_fusion_ready = _sim_time + maxf(_store_time, get_fire_interval())
	if _world != null and _world.has_method("fire_weapon"):
		_world.fire_weapon(self, target, shot, def, weapon_script)


func _parse_color(value: Variant, fallback: Color) -> Color:
	if typeof(value) == TYPE_COLOR:
		return value
	if typeof(value) == TYPE_STRING:
		return Color(value)
	return fallback


func _draw() -> void:
	if _composite != null:
		_composite.set_selected(selected)

	# Радиус действия — только у выбранной башни.
	if selected:
		var range := get_effective_range()
		if range > 0.0:
			var fill := Color(_base_color.r, _base_color.g, _base_color.b, 0.15)
			draw_circle(Vector2.ZERO, range, fill)
			draw_arc(Vector2.ZERO, range, 0.0, TAU, 64, Color(_base_color.r, _base_color.g, _base_color.b, 0.55), 1.5, true)

	# Targeter: линии к связанным турелям (TurretTargeter.joinShow).
	if is_targeter():
		for other in joined:
			if is_instance_valid(other):
				draw_line(Vector2.ZERO, to_local(other.global_position),
					Color("#ffb020"), 2.0, true)

	if _composite != null:
		# Индикатор уровней: три точки (damage/range/rate).
		var levels := [damage_level, range_level, rate_level]
		for i in levels.size():
			var dot := Color("#e0a33e") if int(levels[i]) > 0 else Color(1, 1, 1, 0.25)
			draw_circle(Vector2(-8.0 + i * 8.0, 18.0), 2.0, dot)
		return

	# Fallback без ассетов: процедурная турель.
	draw_circle(Vector2.ZERO, 12.0, _base_color)
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color(0.05, 0.05, 0.07, 0.9), 2.0, true)
	draw_circle(Vector2.ZERO, 4.0, _base_color.lightened(0.35))
	draw_line(Vector2.ZERO, Vector2(18.0, 0.0), _barrel_color, 4.0, true)

	# Индикатор уровней: три точки (damage/range/rate).
	var levels := [damage_level, range_level, rate_level]
	for i in levels.size():
		var color := Color("#e0a33e") if int(levels[i]) > 0 else Color(1, 1, 1, 0.25)
		draw_circle(Vector2(-8.0 + i * 8.0, 16.0), 2.0, color)
