extends Node2D
## Визуал турели. Сейчас база и ствол — единый спрайт из манифеста
## (TurretBlue/TurretGreen/TurretRed/TurretYellow). Отдельного ствола пока
## нет: set_rotation_deg поворачивает весь спрайт, чтобы API был готов к
## разделению базы/ствола на следующем шаге.
##
## Использование:
##   var view := TurretViewScene.instantiate()
##   view.set_symbol("TurretRed")
##   view.set_selected(true)
##   view.position = turret.global_position

const SpriteLibraryScript := preload("res://scripts/visual/sprite_library.gd")

@export var symbol: String = "TurretBlue"
## Тёплый tint для выбранной турели (не влияет на данные/логику).
@export var selected_tint: Color = Color(1.0, 0.9, 0.55)

var _sprite: AnimatedSprite2D = null
var _rotation_deg := 0.0
var _selected := false


func _ready() -> void:
	_sprite = get_node_or_null("Sprite") as AnimatedSprite2D
	if _sprite == null:
		push_warning("TurretView: не найден дочерний узел AnimatedSprite2D 'Sprite'")
		return
	_apply_symbol()
	_apply_rotation()
	_apply_selected()


func set_symbol(p_symbol: String) -> void:
	symbol = p_symbol
	_apply_symbol()


## Угол "ствола" в градусах. Пока вращается единый спрайт.
func set_rotation_deg(deg: float) -> void:
	_rotation_deg = deg
	_apply_rotation()


## Выделение — только modulate, без изменения сцены/логики.
func set_selected(value: bool) -> void:
	_selected = value
	_apply_selected()


func play_idle() -> void:
	if _sprite == null:
		return
	if _sprite.sprite_frames == null or not _sprite.sprite_frames.has_animation("default"):
		return
	_sprite.play("default")


func _apply_symbol() -> void:
	if _sprite == null:
		return
	var resolved: String = SpriteLibraryScript.find_symbol(symbol)
	if resolved.is_empty():
		push_warning("TurretView: неизвестный символ: " + symbol)
		return
	symbol = resolved
	_sprite.sprite_frames = SpriteLibraryScript.get_frames(resolved)
	play_idle()


func _apply_rotation() -> void:
	if _sprite != null:
		_sprite.rotation = deg_to_rad(_rotation_deg)


func _apply_selected() -> void:
	if _sprite != null:
		_sprite.modulate = selected_tint if _selected else Color.WHITE
