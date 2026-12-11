class_name WeaponSniperBullet
extends Projectile
## BulletSniper.as: выстрел снайперки — мгновенное попадание (hitscan).
##
## В AS2 BulletSniper.onLoad сразу вызывает bullet_target.attackerHit(...)
## и оставляет на экране тонкий трассер (цвет 0x777733), который снимается
## через setInterval(..., 32). Отдельной скорости/impact_range у BulletSniper
## нет — снаряд не летит. Поэтому здесь нет путевого снаряда: урон наносится
## в _on_setup, а узел нужен только для визуализации трассера.

## RailLaser/BulletSniper снимают визуал через 32 мс.
const TRACER_LIFETIME := 0.032
const TRACER_COLOR := Color("777733")
const TRACER_ALPHA := 0.75

var _life := TRACER_LIFETIME
var _start := Vector2.ZERO
var _end := Vector2.ZERO


func is_instant() -> bool:
	return true


func _on_setup(_p_def: Dictionary) -> void:
	_life = TRACER_LIFETIME
	if target == null or not is_instance_valid(target):
		alive = false
		return

	var to_target: Vector2 = target.global_position - global_position
	# BulletSniper рисует случайный отрезок трассы (0..0.5 и +0.1..0.6 длины).
	var f0 := randf() * 0.5
	var f1 := f0 + randf() * 0.5 + 0.1
	_start = to_target * f0
	_end = to_target * f1

	target.take_damage(damage)


func simulate(dt: float) -> void:
	if not alive:
		return
	_life -= maxf(dt, 0.0)
	modulate.a = clampf(_life / TRACER_LIFETIME, 0.0, 1.0)
	if _life <= 0.0:
		alive = false


func _draw() -> void:
	draw_line(_start, _end, Color(TRACER_COLOR.r, TRACER_COLOR.g, TRACER_COLOR.b, TRACER_ALPHA), 1.0, true)
