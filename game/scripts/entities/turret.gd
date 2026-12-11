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
	_recompute_modifiers()
	_apply_composite()
	_sync_weapon()
	queue_redraw()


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
	return maxf((base_value + added) * mult, 0.0)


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


func _exit_tree() -> void:
	_release_modifier_targets()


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

	# Аура модификатора: не стреляет, а пересчитывает соседние турели.
	if is_modifier():
		_simulate_modifier()
		return

	cooldown -= dt

	if _world == null or not _world.has_method("find_target"):
		return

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

	if cooldown <= 0.0:
		cooldown = get_fire_interval()
		_fire(target)


## Выстрел: мир сам решает, снаряд это или мгновенный эффект.
func _fire(the_target) -> void:
	if _world == null:
		return
	var shot_damage := get_effective_damage()
	if _world.has_method("fire_weapon"):
		_world.fire_weapon(self, the_target, shot_damage, def, weapon_script)
	elif _world.has_method("spawn_projectile"):
		_world.spawn_projectile(self, the_target, shot_damage, def)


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
