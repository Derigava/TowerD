class_name TurretCompositeView
extends Node2D
## Композитный визуал турели: база + корпус + ноги + вращающийся ствол.
##
## Собран из восстановленных ассетов:
## - shapes/png/818.png — общая серая база;
## - shapes/png/{819,853,900,919}.png — цветной корпус (Blue/Green/Red/Yellow);
## - спрайты CannonLegs/ElectricLegs — ноги;
## - спрайты Cannon/Laser/MissileLauncher/SparkGun — оружие.
##
## Shape-PNG восстановлены с raster_scale = 2, поэтому Base/Body рисуются
## с масштабом 0.5. Origin фигуры совпадает с центром её PNG
## (818: 32,32 в 64x64; 819/853/900/919: 33,33 в 66x66).
##
## Оружие в SWF-символе турели лежит с матрицей rot −90 (Blue/Green/Red),
## у Yellow — rot 0. Поэтому:
##   Все турели: weapon.rotation = angle (0 — вправо).
##
## Порядок отрисовки: Base (0) → Body (1) → Legs (2) → Weapon (3).
##
## API интеграции (Turret.gd):
##   var view := TurretCompositeViewScene.instantiate()
##   if view.setup(turret_id):      # совместимость; внутри set_turret()
##       view.set_aim(angle)
##       view.set_selected(selected)
##   view.play_idle()
##   view.set_tint(color)
##
## Части создаются в setup()/set_turret(), поэтому сцена — только корень.

const SpriteLibraryScript := preload("res://scripts/visual/sprite_library.gd")
const SHAPE_PATH := "res://assets/shapes/png/%s.png"
const SHAPE_SCALE := 0.5  # shapes/png восстановлены в 2×.

## Маппинг турелей. weapon_offset — сдвиг текстуры (centered = false),
## чтобы пивот вращения попал в левый центр PNG оружия.
## TODO: уточнить offset у Laser/MissileLauncher/SparkGun по эталону (±1–2 px).
const TURRETS := {
	"Blue": {
		"base": "818", "body": "819", "legs": "CannonLegs",
		"weapon": "Cannon", "aim_offset": 0.0,
		"weapon_offset": Vector2(0.0, -5.5),
	},
	"Green": {
		"base": "818", "body": "853", "legs": "",
		"weapon": "Laser", "aim_offset": 0.0,
		"weapon_offset": Vector2(0.0, -11.5),
	},
	"Red": {
		"base": "818", "body": "900", "legs": "",
		"weapon": "MissileLauncher", "aim_offset": 0.0,
		"weapon_offset": Vector2(0.0, -13.0),
	},
	"Yellow": {
		"base": "818", "body": "919", "legs": "ElectricLegs",
		"weapon": "SparkGun", "aim_offset": 0.0,
		"weapon_offset": Vector2(0.0, -8.5),
	},
}

var turret_id := ""
var weapon: AnimatedSprite2D = null
var selected := false

var _parts: Dictionary = {}
var _ok := false
var _aim := 0.0
var _base_tint := Color.WHITE
var _selected_tint := Color(1.25, 1.15, 0.85)


## Совместимость с Turret.gd: собрать композит, вернуть true при успехе.
func setup(p_turret_id: String) -> bool:
	set_turret(p_turret_id)
	return _ok


## Переключить турель по короткому id: "Blue"/"Green"/"Red"/"Yellow".
func set_turret(id: String) -> void:
	turret_id = id
	_clear_parts()
	_ok = false

	var config: Variant = TURRETS.get(turret_id, null)
	if typeof(config) != TYPE_DICTIONARY:
		# Продвинутые турели (Sniper/Railgun/модификаторы/Fusion/...) пока
		# рисуются процедурным fallback в Turret.gd — без спама в логе.
		return

	var cfg: Dictionary = config
	_add_shape("Base", String(cfg.get("base", "818")), 0)
	_add_shape("Body", String(cfg.get("body", "")), 1)

	var legs_symbol := String(cfg.get("legs", ""))
	if not legs_symbol.is_empty():
		_add_sprite("Legs", legs_symbol, 2, false)

	var weapon_symbol := String(cfg.get("weapon", ""))
	if not weapon_symbol.is_empty():
		_add_sprite("Weapon", weapon_symbol, 3, true)
		weapon = _parts.get("Weapon", null) as AnimatedSprite2D
		if weapon != null:
			weapon.offset = cfg.get("weapon_offset", Vector2.ZERO)

	_ok = _parts.has("Base") and _parts.has("Body")
	play_idle()
	_apply_aim()
	_apply_color()


func is_ready() -> bool:
	return _ok


## Угол прицеливания в радианах (0 — вправо, как в Godot).
func set_aim(angle: float) -> void:
	_aim = angle
	_apply_aim()


func get_aim() -> float:
	return _aim


## Выделение — только modulate, без влияния на логику.
func set_selected(value: bool) -> void:
	selected = value
	_apply_color()


func is_selected() -> bool:
	return selected


## Базовый цвет всех частей.
func set_tint(color: Color) -> void:
	_base_tint = color
	_apply_color()


func get_tint() -> Color:
	return _base_tint


## Запустить idle-анимации всех спрайтовых частей.
func play_idle() -> void:
	for part in _parts.values():
		if part is AnimatedSprite2D:
			var anim := part as AnimatedSprite2D
			if anim.sprite_frames != null and anim.sprite_frames.has_animation("default"):
				anim.play("default")


func _clear_parts() -> void:
	weapon = null
	_parts.clear()
	for child in get_children():
		remove_child(child)
		child.free()


func _add_shape(part_name: String, shape_id: String, z: int) -> void:
	if shape_id.is_empty():
		return
	var path := SHAPE_PATH % shape_id
	if not ResourceLoader.exists(path):
		push_warning("TurretCompositeView: нет shape " + path)
		return
	var texture := load(path) as Texture2D
	if texture == null:
		return
	var sprite := Sprite2D.new()
	sprite.name = part_name
	sprite.texture = texture
	sprite.centered = true
	sprite.scale = Vector2(SHAPE_SCALE, SHAPE_SCALE)
	sprite.z_index = z
	add_child(sprite)
	_parts[part_name] = sprite


## pivot_left_center = true для оружия: origin PNG у левого центра,
## чтобы ствол «рос» из центра турели при повороте.
func _add_sprite(part_name: String, symbol: String, z: int, pivot_left_center: bool) -> void:
	var frames: SpriteFrames = SpriteLibraryScript.get_frames(symbol)
	if frames == null or frames.get_frame_count("default") == 0:
		push_warning("TurretCompositeView: нет спрайта " + symbol)
		return
	var sprite := AnimatedSprite2D.new()
	sprite.name = part_name
	sprite.sprite_frames = frames
	sprite.centered = not pivot_left_center
	sprite.z_index = z
	add_child(sprite)
	if pivot_left_center:
		var texture := frames.get_frame_texture("default", 0)
		if texture != null:
			sprite.offset = Vector2(0.0, -texture.get_height() * 0.5)
	sprite.play("default")
	_parts[part_name] = sprite


func _apply_aim() -> void:
	if weapon == null:
		return
	var aim_offset := 0.0
	var cfg: Variant = TURRETS.get(turret_id, null)
	if typeof(cfg) == TYPE_DICTIONARY:
		aim_offset = float((cfg as Dictionary).get("aim_offset", 0.0))
	weapon.rotation = _aim + aim_offset


func _apply_color() -> void:
	var color := _base_tint
	if selected:
		color = color.lerp(_selected_tint, 0.6)
	modulate = color
