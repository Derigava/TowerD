extends Node2D
## Игровой мир: дорога, база, враги, турели, снаряды и волны.
## Владеет сущностями и вызывает их simulate(dt) по тику GameClock.

const RoadScript := preload("res://scripts/core/road.gd")
const WaveDirectorScript := preload("res://scripts/core/wave_director.gd")
const EnemyScript := preload("res://scripts/entities/enemy.gd")
const TurretScript := preload("res://scripts/entities/turret.gd")
const ProjectileScript := preload("res://scripts/entities/projectile.gd")
const BeamEffectScript := preload("res://scripts/weapons/beam_effect.gd")
const WeaponFactoryScript := preload("res://scripts/weapons/weapon_factory.gd")
const ComboBlastScript := preload("res://scripts/weapons/combo/combo_blast.gd")
const ComboBlackHoleScript := preload("res://scripts/weapons/combo/combo_blackhole.gd")

const MAP_RECT := Rect2(8.0, 8.0, 704.0, 464.0)
const MIN_ROAD_DISTANCE := 20.0
const MIN_TURRET_DISTANCE := 26.0
const MIN_BASE_DISTANCE := 34.0

var map_id := "map1"
var map_name := ""
var base_position := Vector2.ZERO
var waypoints := PackedVector2Array()

var enemies: Array = []
var turrets: Array = []
var projectiles: Array = []
## Мгновенные визуалы (луч/искра): урон уже нанесён, узлы гаснут сами.
var effects: Array = []

var _road: RoadPath
var _wave: WaveDirector
var _enemy_layer: Node2D
var _turret_layer: Node2D
var _projectile_layer: Node2D
var _effect_layer: Node2D
var _base_sprite: AnimatedSprite2D = null


func _ready() -> void:
	_road = RoadScript.new()
	_road.name = "Road"
	_road.z_index = 0
	add_child(_road)

	_turret_layer = Node2D.new()
	_turret_layer.name = "Turrets"
	_turret_layer.z_index = 10
	add_child(_turret_layer)

	_enemy_layer = Node2D.new()
	_enemy_layer.name = "Enemies"
	_enemy_layer.z_index = 20
	add_child(_enemy_layer)

	_projectile_layer = Node2D.new()
	_projectile_layer.name = "Projectiles"
	_projectile_layer.z_index = 30
	add_child(_projectile_layer)

	_effect_layer = Node2D.new()
	_effect_layer.name = "Effects"
	_effect_layer.z_index = 32
	add_child(_effect_layer)

	_wave = WaveDirectorScript.new()
	_wave.name = "WaveDirector"
	add_child(_wave)


func setup(params: Dictionary = {}) -> void:
	assert(is_node_ready(), "GameWorld.setup() должен вызываться после add_child()")
	if not enemies.is_empty() or not turrets.is_empty() or not projectiles.is_empty():
		for node in enemies + turrets + projectiles:
			if is_instance_valid(node):
				node.queue_free()
		enemies.clear()
		turrets.clear()
		projectiles.clear()

	map_id = String(params.get("map_id", GameState.map_id))
	var map: Dictionary = DataRegistry.get_map(map_id)
	map_name = String(map.get("name", map_id))
	var base: Variant = map.get("base", {})
	if typeof(base) == TYPE_DICTIONARY:
		base_position = Vector2(float(base.get("x", 360.0)), float(base.get("y", 240.0)))

	var points: Variant = map.get("waypoints", [])
	waypoints = _parse_points(points)
	_road.setup(waypoints, 28.0, Color("#b2855b"))
	_apply_base_sprite()
	queue_redraw()

	var wave_config := _wave_config(params)
	_wave.setup(self, GameState.difficulty, wave_config)


func _parse_points(source: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if typeof(source) != TYPE_ARRAY:
		return out
	for item in source:
		if typeof(item) == TYPE_DICTIONARY:
			out.append(Vector2(float(item.get("x", 0.0)), float(item.get("y", 0.0))))
		elif typeof(item) == TYPE_VECTOR2:
			out.append(item)
	return out


## Спрайт базы игрока (PlayerBase) поверх процедурного маркера.
func _apply_base_sprite() -> void:
	var frames: SpriteFrames = SpriteLibrary.get_frames("PlayerBase")
	if frames == null or frames.get_frame_count("default") == 0:
		return
	if _base_sprite == null:
		_base_sprite = AnimatedSprite2D.new()
		_base_sprite.name = "BaseSprite"
		_base_sprite.centered = true
		_base_sprite.z_index = 5
		add_child(_base_sprite)
	_base_sprite.sprite_frames = frames
	_base_sprite.global_position = base_position
	_base_sprite.play("default")


## Параметры волн для челленджей (wavesize/wavespeed) или обычной игры.
func _wave_config(_params: Dictionary) -> Dictionary:
	var config: Dictionary = {}
	var challenge := GameState.challenge
	if typeof(challenge) == TYPE_DICTIONARY and not challenge.is_empty():
		var sizes := _int_list(String(challenge.get("wavesize", "")))
		if not sizes.is_empty():
			config["wave_size"] = sizes[0]
			if sizes.size() > 1:
				config["wave_size_list"] = sizes
		var speeds := _int_list(String(challenge.get("wavespeed", "")))
		if not speeds.is_empty():
			config["speed"] = float(speeds[0])
			if speeds.size() > 1:
				config["speed_list"] = speeds
	return config


func _int_list(text: String) -> Array:
	var out: Array = []
	for part in text.split(","):
		var value := part.strip_edges()
		if value.is_valid_int():
			out.append(int(value))
	return out


func _first_int(text: String, fallback: int) -> int:
	var first := text.split(",")[0].strip_edges()
	return int(first) if first.is_valid_int() else fallback


func simulate(dt: float) -> void:
	if GameState.game_over:
		return
	if dt <= 0.0:
		return

	_wave.simulate(dt)

	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.alive:
			enemy.simulate(dt)

	for turret in turrets:
		if is_instance_valid(turret):
			turret.simulate(dt)

	for projectile in projectiles:
		if is_instance_valid(projectile) and projectile.alive:
			projectile.simulate(dt)

	for effect in effects:
		if is_instance_valid(effect) and effect.alive:
			effect.simulate(dt)

	GameState.tick(dt)
	_prune_dead()

	# Победа по лимиту волн — только когда последняя волна уже полностью
	# отправлена и поле зачищено (иначе засчитается до первого спавна).
	if GameState.wave_limit_reached() and _wave.spawn_left == 0 and enemy_count() == 0:
		GameState.finish_match(true)


func _prune_dead() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var enemy = enemies[i]
		if not is_instance_valid(enemy) or not enemy.alive:
			enemies.remove_at(i)
			if is_instance_valid(enemy):
				enemy.queue_free()

	for i in range(projectiles.size() - 1, -1, -1):
		var projectile = projectiles[i]
		if not is_instance_valid(projectile) or not projectile.alive:
			projectiles.remove_at(i)
			if is_instance_valid(projectile):
				projectile.queue_free()

	for i in range(effects.size() - 1, -1, -1):
		var effect = effects[i]
		if not is_instance_valid(effect) or not effect.alive:
			effects.remove_at(i)
			if is_instance_valid(effect):
				effect.queue_free()


func enemy_count() -> int:
	var count := 0
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.alive:
			count += 1
	return count


func spawn_enemy(type_index: int, hp: float, speed: float, bounty: int) -> Enemy:
	var enemy: Enemy = EnemyScript.new()
	_enemy_layer.add_child(enemy)
	enemy.setup(type_index, hp, speed, bounty, waypoints)
	enemy.died.connect(_on_enemy_died)
	enemy.reached_base.connect(_on_enemy_reached_base)
	enemies.append(enemy)
	return enemy


func _on_enemy_died(enemy) -> void:
	Audio.play("AttackerDead", enemy.global_position)
	GameState.register_kill(int(enemy.bounty))


func _on_enemy_reached_base(enemy) -> void:
	Audio.play("BaseHit", enemy.global_position)
	GameState.lose_life(1)
	enemy.alive = false


func find_target(position: Vector2, range: float, current: Enemy = null):
	var range_sq := range * range

	# Пока цель жива и в радиусе — держим её (targetAvailableOrAcquire).
	if current != null and is_instance_valid(current) and current.alive:
		if position.distance_squared_to(current.global_position) <= range_sq:
			return current

	var best: Enemy = null
	var best_dist := INF
	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		var dist := position.distance_squared_to(enemy.global_position)
		if dist <= range_sq and dist < best_dist:
			best_dist = dist
			best = enemy
	return best


## Выстрел башни. Мгновенное оружие (лазер/искра) наносит урон в setup()
## и живёт в effects; остальное летит в projectiles.
func fire_weapon(turret, target, damage: float, def: Dictionary, weapon_script: Script = null) -> Projectile:
	var script: Script = weapon_script
	if script == null:
		script = WeaponFactoryScript.script_for(String(def.get("weapon_type", "Bullet")))
	var weapon := script.new() as Projectile
	if weapon == null:
		push_error("GameWorld.fire_weapon: некорректный скрипт оружия")
		return null

	var layer: Node2D = _effect_layer if weapon.is_instant() else _projectile_layer
	if layer == null:
		layer = self
	layer.add_child(weapon)
	# RailLaser бьёт всех врагов на линии — ему нужен доступ к списку врагов.
	if weapon.has_method("set_world"):
		weapon.set_world(self)
	weapon.setup(turret.global_position, target, damage, def)
	if weapon.is_instant():
		effects.append(weapon)
	else:
		projectiles.append(weapon)
	return weapon


## Устаревший путь: сохранён для совместимости с внешним кодом и тестами.
func spawn_projectile(turret, target, damage: float, def: Dictionary) -> void:
	fire_weapon(turret, target, damage, def)


## Продажа башни: возвращает cash (ceil 70% от вложенного) и удаляет её.
func sell_turret(turret) -> int:
	if not is_instance_valid(turret):
		return 0
	var index := turrets.find(turret)
	if index < 0:
		return 0

	var value: int = turret.get_sell_value() if turret.has_method("get_sell_value") else 0
	# Снять ауру модификатора до удаления (в AS2 TurretModify.onSell).
	if turret.has_method("on_removed"):
		turret.on_removed()
	turrets.remove_at(index)
	GameState.unregister_turret()
	GameState.add_cash(value)
	Audio.play("Sell", turret.global_position)
	if turret.has_signal("sold"):
		turret.sold.emit(value)
	turret.selected = false
	turret.queue_free()
	return value


## Луч для мгновенного оружия (Laser/Spark/Rail).
func spawn_beam(from: Vector2, to: Vector2, color: Color, duration: float = 0.12, width: float = 3.0) -> void:
	var beam := BeamEffectScript.new()
	_effect_layer.add_child(beam)
	beam.setup(from, to, color, duration, width)


# ------------------------------------------------------------------ combos ---

## Урон всем живым врагам в радиусе (для AoE/комбо).
func damage_enemies_in_radius(position: Vector2, radius: float, damage: float) -> int:
	var hit := 0
	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		if position.distance_to(enemy.global_position) <= radius:
			enemy.take_damage(damage)
			hit += 1
	return hit


## AoE-комбо: урон один раз + визуальный взрыв.
func spawn_combo_blast(position: Vector2, radius: float, damage: float, kind: String = "") -> Node:
	damage_enemies_in_radius(position, radius, damage)
	var blast := ComboBlastScript.new()
	_effect_layer.add_child(blast)
	blast.setup(position, radius, kind)
	effects.append(blast)
	return blast


func spawn_combo_blackhole(position: Vector2, radius: float, duration: float, damage: float) -> Node:
	var hole := ComboBlackHoleScript.new()
	_effect_layer.add_child(hole)
	hole.setup(self, position, radius, duration, damage)
	effects.append(hole)
	return hole


## Запуск комбо Combonly. Числа — из combo_defaults.
func fire_combo(type: String, origin: Vector2, target) -> Node:
	var data: Dictionary = DataRegistry.combo_defs().get(type, {})
	var target_position := origin
	if target != null and is_instance_valid(target):
		target_position = target.global_position
	var blast_damage := float(data.get("blast_damage", 0.0))
	if blast_damage <= 0.0:
		blast_damage = float(data.get("bullet_damage", 0.0))
	var kind := type

	if type == "blackhole":
		var radius := float(data.get("blackhole_radius", 120.0))
		var duration := float(data.get("blackhole_duration", 3000.0)) / 1000.0
		return spawn_combo_blackhole(target_position, radius, duration, 0.0)

	if type == "shockwave":
		return spawn_combo_blast(origin, 100.0, blast_damage, kind)

	var radius := 70.0
	match type:
		"nuke":
			radius = 120.0
		"bfg", "rocket_bfg":
			radius = 100.0
		"napalm":
			radius = 90.0
		"big_laser_clusterbomb", "big_laser_cluster_landmine", "big_cluster_landmine":
			radius = 100.0
	return spawn_combo_blast(target_position, radius, blast_damage, kind)


func can_place(position: Vector2) -> bool:
	if not MAP_RECT.has_point(position):
		return false
	if _road != null and _road.get_total_length() > 0.0:
		if _road.distance_to_path(position) < MIN_ROAD_DISTANCE:
			return false
	if base_position.distance_to(position) < MIN_BASE_DISTANCE:
		return false
	for turret in turrets:
		if is_instance_valid(turret) and turret.global_position.distance_to(position) < MIN_TURRET_DISTANCE:
			return false
	return true


func build_turret(id: String, position: Vector2) -> bool:
	if GameState.has_method("is_turret_available") and not GameState.is_turret_available(id):
		Events.toast_requested.emit("Turret is locked")
		return false
	var def: Dictionary = DataRegistry.get_turret(id)
	if def.is_empty():
		return false
	if GameState.turret_limit > 0 and GameState.turret_count >= GameState.turret_limit:
		Events.toast_requested.emit("Turret limit reached")
		return false
	if not can_place(position):
		Events.toast_requested.emit("Cannot build here")
		return false
	if not GameState.can_afford(int(def.get("cost", 0))):
		Events.toast_requested.emit("Not enough cash")
		return false
	if not GameState.spend(int(def.get("cost", 0))):
		return false

	var turret: Turret = TurretScript.new()
	_turret_layer.add_child(turret)
	turret.global_position = position
	turret.setup(def, self)
	turrets.append(turret)
	GameState.register_turret()
	Audio.play("Build", position)
	return true


func select_turret(turret) -> void:
	for other in turrets:
		if is_instance_valid(other):
			other.selected = false
			other.queue_redraw()
	if is_instance_valid(turret):
		turret.selected = true
		turret.queue_redraw()


func clear_selection() -> void:
	for turret in turrets:
		if is_instance_valid(turret):
			turret.selected = false
			turret.queue_redraw()


func _draw() -> void:
	# База игрока: простая площадка с кольцом.
	if base_position == Vector2.ZERO:
		return
	var base_color := Color("#7fd1c8")
	draw_circle(base_position, 22.0, Color(base_color.r, base_color.g, base_color.b, 0.18))
	draw_arc(base_position, 22.0, 0.0, TAU, 32, base_color, 2.0, true)
	draw_circle(base_position, 6.0, base_color)
	draw_string(ThemeDB.fallback_font, base_position + Vector2(-14.0, 36.0), "BASE",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, base_color)
