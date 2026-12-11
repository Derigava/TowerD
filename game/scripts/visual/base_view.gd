extends AnimatedSprite2D
## Визуал базы игрока (символ PlayerBase).

const SpriteLibraryScript := preload("res://scripts/visual/sprite_library.gd")

@export var symbol: String = "PlayerBase"


func _ready() -> void:
	_apply_symbol()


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
		push_warning("BaseView: неизвестный символ: " + symbol)
		return
	symbol = resolved
	sprite_frames = SpriteLibraryScript.get_frames(resolved)
	play_idle()
