class_name TurretCompositeView
extends Node2D
## Композитный визуал турели: база + цветное тело + ноги + вращающийся ствол.
##
## Собран из восстановленных ассетов:
## - shapes/png/818.png — общая серая база;
## - shapes/png/{819,853,900,919}.png — цветное тело (Blue/Green/Red/Yellow);
## - спрайты CannonLegs/ElectricLegs — ноги;
## - спрайты Cannon/Laser/MissileLauncher/SparkGun — оружие.
## Оружие вращается вокруг левого центра (origin), поэтому ствол растёт
## из центра турели в сторону цели.

const SHAPE_SCALE := 0.5  # shapes/png восстановлены в 2×.

const TURRETS := {
	"Blue": {
		"base": "818", "body": "819", "legs": "CannonLegs",
		"weapon": "Cannon", "rest_angle": -PI / 2.0,
	},
	"Green": {
		"base": "818", "body": "853", "legs": "",
		"weapon": "Laser", "rest_angle": -PI / 2.0,
	},
	"Red": {
		"base": "818", "body": "900", "legs": "",
		"weapon": "MissileLauncher", "rest_angle": -PI / 2.0,
	},
	"Yellow": {
		"base": "818", "body": "919", "legs": "ElectricLegs",
		"weapon": "SparkGun", "rest_angle": 0.0,
	},
}

var turret_id := ""
var weapon: AnimatedSprite2D = null
var selected := false
var _ok := false
var _weapon_rest_angle := -PI / 2.0
var _parts: Dictionary = {}


func setup(p_turret_id: String) -> bool:
	turret_id = p_turret_id
	for child in get_children():
		child.queue_free()
	_parts.clear()
	weapon = null
	_ok = false

	var config: Variant = TURRETS.get(turret_id, null)
	if typeof(config) != TYPE_DICTIONARY:
		return false

	var cfg: Dictionary = config
	_add_shape("Base", String(cfg.get("base", "818")), 0)
	_add_shape("Body", String(cfg.get("body", "")), 1)

	var legs_symbol := String(cfg.get("legs", ""))
	if legs_symbol != "":
		_add_sprite("Legs", legs_symbol, 2)

	var weapon_symbol := String(cfg.get("weapon", ""))
	if weapon_symbol != "":
		_add_sprite("Weapon", weapon_symbol, 3)
		if _parts.has("Weapon"):
			weapon = _parts["Weapon"]
			_weapon_rest_angle = float(cfg.get("rest_angle", -PI / 2.0))
			weapon.rotation = _weapon_rest_angle

	_ok = _parts.has("Base") and _parts.has("Body")
	return _ok


func is_ready() -> bool:
	return _ok


func _add_shape(part_name: String, shape_id: String, z: int) -> void:
	if shape_id == "":
		return
	var path := "res://assets/shapes/png/%s.png" % shape_id
	if not ResourceLoader.exists(path):
		push_warning("TurretCompositeView: нет shape %s" % path)
		return
	var texture: Texture2D = load(path)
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


func _add_sprite(part_name: String, symbol: String, z: int) -> void:
	var frames: SpriteFrames = SpriteLibrary.get_frames(symbol)
	if frames == null or frames.get_frame_count("default") == 0:
		push_warning("TurretCompositeView: нет спрайта %s" % symbol)
		return
	var sprite := AnimatedSprite2D.new()
	sprite.name = part_name
	sprite.sprite_frames = frames
	sprite.centered = false
	sprite.z_index = z
	add_child(sprite)
	# Origin оружия/ног — левый центр, как в SWF (ствол растёт вправо).
	if part_name == "Weapon" or part_name == "Legs":
		var texture: Texture2D = frames.get_frame_texture("default", 0)
		if texture != null:
			sprite.offset = Vector2(0.0, -texture.get_height() * 0.5)
	sprite.play("default")
	_parts[part_name] = sprite


## Угол 0 — вправо. Ствол вращается вокруг левого центра.
func set_aim(angle: float) -> void:
	if weapon != null:
		weapon.rotation = angle


func set_selected(value: bool) -> void:
	selected = value
	var tint := Color(1.25, 1.15, 0.85) if value else Color.WHITE
	modulate = tint


func set_tint(color: Color) -> void:
	modulate = color


func play_idle() -> void:
	for part in _parts.values():
		if part is AnimatedSprite2D:
			(part as AnimatedSprite2D).play("default")
