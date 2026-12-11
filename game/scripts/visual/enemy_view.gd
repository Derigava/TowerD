extends AnimatedSprite2D
## Визуал врага (Attacker0..Attacker8). Без игровой логики — только выбор
## символа и проигрывание анимации "default".
##
## Использование:
##   var view := EnemyViewScene.instantiate()
##   view.set_symbol("Attacker3")
##   view.position = enemy.global_position

const SpriteLibraryScript := preload("res://scripts/visual/sprite_library.gd")

@export var symbol: String = "Attacker0"


func _ready() -> void:
	_apply_symbol()


## Имя символа в манифесте ("Attacker0".."Attacker8" или class_linkage).
func set_symbol(p_symbol: String) -> void:
	symbol = p_symbol
	_apply_symbol()


func play_idle() -> void:
	if sprite_frames == null or not sprite_frames.has_animation("default"):
		return
	play("default")


func _apply_symbol() -> void:
	var resolved: String = SpriteLibraryScript.find_symbol(symbol)
	if resolved.is_empty():
		push_warning("EnemyView: неизвестный символ: " + symbol)
		return
	symbol = resolved
	sprite_frames = SpriteLibraryScript.get_frames(resolved)
	play_idle()
