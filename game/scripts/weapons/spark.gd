class_name WeaponSpark
extends Projectile
## Тесла-разряд (SparkEngine): мгновенный урон по цели, в AS2 цепи нет —
## только одна цель. Узел — визуальная ломаная (jitter 11 px), живёт 400 мс.

const PERSIST := 0.4
## Из SparkEngine: jitter_amount / jitter_seg_space.
const JITTER := 11.0
const SEG_SPACE := 11.0

var _life := PERSIST
var _points := PackedVector2Array()
var _width := 6.0


func is_instant() -> bool:
	return true


func _on_setup(_def: Dictionary) -> void:
	_life = PERSIST
	_points = PackedVector2Array()
	if target == null or not is_instance_valid(target):
		alive = false
		return
	_apply_tier(damage)
	_build_points(target.global_position - global_position)
	target.take_damage(damage)


## Палитра упрощена относительно огромной таблицы SparkEngine.sparkGetType,
## но границы диапазонов урона сохранены.
func _apply_tier(the_damage: float) -> void:
	if the_damage < 50.0:
		_color = Color("#7fd1c8")
		_width = 3.0
	elif the_damage < 125.0:
		_color = Color("#99aaff")
		_width = 6.0
	elif the_damage < 800.0:
		_color = Color("#ff3344")
		_width = 6.0
	elif the_damage < 3500.0:
		_color = Color("#33ff66")
		_width = 6.0
	else:
		_color = Color("#ffd45a")
		_width = 8.0


## Ломаная с шумом, как SparkEngine.sparkDraw.
func _build_points(offset: Vector2) -> void:
	var dist := offset.length()
	var segments := maxi(3, int(floor(dist / SEG_SPACE)))
	var count := segments + 3
	_points.append(Vector2.ZERO)
	for i in range(1, count):
		var t := float(i) / float(count)
		var point := offset * t
		point.x += randf() * JITTER - JITTER * 0.5
		point.y += randf() * JITTER - JITTER * 0.5
		_points.append(point)
	_points.append(offset)


func simulate(dt: float) -> void:
	if not alive:
		return
	_life -= maxf(dt, 0.0)
	modulate.a = clampf(_life / PERSIST, 0.0, 1.0)
	if _life <= 0.0:
		alive = false


func _draw() -> void:
	if _points.size() < 2:
		return
	draw_polyline(_points, Color(_color.r, _color.g, _color.b, 0.35), _width + 3.0, true)
	draw_polyline(_points, _color, _width, true)
	draw_circle(_points[_points.size() - 1], 3.0, Color(1.0, 1.0, 1.0, 0.85))
