extends Node2D
## Витрина визуальных префабов: сетка базовых турелей, всех врагов, базы
## игрока, снаряда и большого взрыва. Нужна для быстрой визуальной проверки
## и скриншотов; в headless просто строится и не падает.
##
## Запуск из редактора: открыть res://scenes/visual/PreviewBoard.tscn.
## Из кода: add_child(preload("res://scenes/visual/PreviewBoard.tscn").instantiate()).

const SpriteLibraryScript := preload("res://scripts/visual/sprite_library.gd")
const EnemyViewScene := preload("res://scenes/visual/EnemyView.tscn")
const TurretViewScene := preload("res://scenes/visual/TurretView.tscn")
const ProjectileViewScene := preload("res://scenes/visual/ProjectileView.tscn")
const BaseViewScene := preload("res://scenes/visual/BaseView.tscn")

const COLUMNS := 4
const CELL := Vector2(165.0, 120.0)
const ORIGIN := Vector2(30.0, 26.0)
const SPRITE_CENTER_Y := 48.0
const CAPTION_Y := 100.0

var _items: Array = []


func _ready() -> void:
	_items = _build_items()
	_add_title()
	_populate()
	queue_redraw()


func _build_items() -> Array:
	var items: Array = []
	for symbol in ["TurretBlue", "TurretGreen", "TurretRed", "TurretYellow"]:
		items.append({"kind": "turret", "symbol": symbol, "scale": 1.0})
	for index in 9:
		items.append({"kind": "enemy", "symbol": "Attacker%d" % index, "scale": 1.0})
	items.append({"kind": "base", "symbol": "PlayerBase", "scale": 1.0})
	items.append({"kind": "projectile", "symbol": "Bullet", "scale": 3.0})
	items.append({"kind": "projectile", "symbol": "BlastLarge", "scale": 0.68})
	return items


func _populate() -> void:
	for index in _items.size():
		var item: Dictionary = _items[index]
		var symbol := String(item.get("symbol", ""))
		var view := _instantiate_view(String(item.get("kind", "")))
		if view == null:
			push_warning("PreviewBoard: неизвестный тип префаба: " + str(item.get("kind")))
			continue

		view.name = symbol
		view.position = _cell_center(index)
		var factor := float(item.get("scale", 1.0))
		view.scale = Vector2(factor, factor)
		add_child(view)

		if view.has_method("set_symbol"):
			view.call("set_symbol", symbol)
		if view.has_method("play_idle"):
			view.call("play_idle")

		_add_caption(symbol, index)


func _instantiate_view(kind: String) -> Node2D:
	match kind:
		"enemy":
			return EnemyViewScene.instantiate() as Node2D
		"turret":
			return TurretViewScene.instantiate() as Node2D
		"projectile":
			return ProjectileViewScene.instantiate() as Node2D
		"base":
			return BaseViewScene.instantiate() as Node2D
		_:
			return null


func _cell_origin(index: int) -> Vector2:
	var column := index % COLUMNS
	var row := int(floor(float(index) / float(COLUMNS)))
	return ORIGIN + Vector2(float(column) * CELL.x, float(row) * CELL.y)


func _cell_center(index: int) -> Vector2:
	return _cell_origin(index) + Vector2(CELL.x * 0.5, SPRITE_CENTER_Y)


func _add_caption(symbol: String, index: int) -> void:
	var caption := Label.new()
	caption.name = "Caption_" + symbol
	caption.text = symbol
	caption.position = _cell_origin(index) + Vector2(0.0, CAPTION_Y)
	caption.size = Vector2(CELL.x, 16.0)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 11)
	caption.add_theme_color_override("font_color", Color(0.76, 0.8, 0.88))
	add_child(caption)


func _add_title() -> void:
	var title := Label.new()
	title.name = "Title"
	title.text = "Sprite Library — %d символов, %d кадров" % [
		SpriteLibraryScript.get_sprite_count(),
		SpriteLibraryScript.get_frame_total(),
	]
	title.position = Vector2(30.0, 2.0)
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	add_child(title)


func _draw() -> void:
	if _items.is_empty():
		return
	for index in _items.size():
		var rect := Rect2(_cell_origin(index), CELL)
		draw_rect(rect, Color(0.075, 0.085, 0.105, 1.0), true)
		draw_rect(rect, Color(0.19, 0.22, 0.28, 1.0), false, 1.0)
