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
	_sync_weapon()
	queue_redraw()


func _sync_weapon() -> void:
	weapon_script = WeaponFactoryScript.script_for(String(def.get("weapon_type", "Bullet")))


## Эффективные статы. def хранит текущие значения (как weapon_damage в AS2),
## поэтому апгрейд просто перезаписывает поле.
func get_effective_damage() -> float:
	return float(def.get("damage", 0.0))


func get_effective_range() -> float:
	return float(def.get("range", 0.0))


func get_effective_rate() -> float:
	return float(def.get("rate", 0.0))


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
	cooldown -= dt

	if _world == null or not _world.has_method("find_target"):
		return

	target = _world.find_target(global_position, get_effective_range(), target)

	if target != null and is_instance_valid(target) and target.alive:
		angle = (target.global_position - global_position).angle()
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
	# Радиус действия — только у выбранной башни.
	if selected:
		var range := get_effective_range()
		if range > 0.0:
			var fill := Color(_base_color.r, _base_color.g, _base_color.b, 0.15)
			draw_circle(Vector2.ZERO, range, fill)
			draw_arc(Vector2.ZERO, range, 0.0, TAU, 64, Color(_base_color.r, _base_color.g, _base_color.b, 0.55), 1.5, true)

	# Основание.
	draw_circle(Vector2.ZERO, 12.0, _base_color)
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color(0.05, 0.05, 0.07, 0.9), 2.0, true)
	draw_circle(Vector2.ZERO, 4.0, _base_color.lightened(0.35))
	# Ствол смотрит по локальной оси +X, узел повёрнут на angle.
	draw_line(Vector2.ZERO, Vector2(18.0, 0.0), _barrel_color, 4.0, true)
