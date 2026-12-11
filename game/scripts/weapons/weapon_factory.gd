class_name WeaponFactory
extends RefCounted
## Выбор скрипта оружия по строке weapon_type из данных башни.
##
## Соответствие из AS2 (Object.registerClass):
##   Bullet*, BulletSniper -> ShellEngine
##   Rocket*, BFG*         -> RocketEngine
##   LaserBeam, RailLaser  -> LaserEngine
##   Spark, Fusion         -> SparkEngine
## Сопоставление по префиксу, потому что upgrade_bullet заменяет тип
## (Bullet -> Bullet2 -> ... , Rocket -> Rocket2 -> ...).

const BULLET := preload("res://scripts/weapons/bullet.gd")
const ROCKET := preload("res://scripts/weapons/rocket.gd")
const LASER := preload("res://scripts/weapons/laser_beam.gd")
const SPARK := preload("res://scripts/weapons/spark.gd")
const SNIPER := preload("res://scripts/weapons/sniper_bullet.gd")
const RAIL := preload("res://scripts/weapons/rail_beam.gd")

const KIND_BULLET := "bullet"
const KIND_ROCKET := "rocket"
const KIND_LASER := "laser"
const KIND_SPARK := "spark"
const KIND_RAIL := "rail"


static func kind_for(weapon_type: String) -> String:
	var kind := weapon_type.strip_edges()
	if kind.begins_with("Rocket") or kind.begins_with("BFG"):
		return KIND_ROCKET
	if kind == "RailLaser":
		return KIND_RAIL
	if kind == "LaserBeam":
		return KIND_LASER
	if kind == "Spark" or kind.begins_with("Fusion"):
		return KIND_SPARK
	return KIND_BULLET


static func script_for(weapon_type: String) -> Script:
	var kind := weapon_type.strip_edges()
	# BulletSniper — отдельное hitscan-поведение (BulletSniper.as), но
	# WeaponFactory относит его к bullet-семейству (префикс Bullet).
	if kind.begins_with("BulletSniper"):
		return SNIPER
	if kind == "RailLaser":
		return RAIL
	match kind_for(kind):
		KIND_ROCKET:
			return ROCKET
		KIND_LASER:
			return LASER
		KIND_SPARK:
			return SPARK
		_:
			return BULLET


## Мгновенное оружие не создаёт летящего снаряда (LaserEngine/SparkEngine,
## а также hitscan BulletSniper и пробивающий RailLaser).
static func is_instant(weapon_type: String) -> bool:
	var kind := kind_for(weapon_type)
	if weapon_type.begins_with("BulletSniper"):
		return true
	return kind == KIND_LASER or kind == KIND_SPARK or kind == KIND_RAIL
