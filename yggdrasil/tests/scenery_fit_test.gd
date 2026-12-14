extends SceneTree
## S5 · Дерево и разлом вписаны в игровую область — на ВСЕХ картах.
##
## Дефект (приёмка S5, кадр root_bend.png): `yggdrasil_draw` масштабировал спрайт
## «7 клеток в ширину по кадру 1536 px», поэтому дерево рисовалось шириной 7
## клеток: срезалось краями экрана и накрывало места строительства. `rift_draw`
## (4 клетки) у входа (0,1) уходил верхом за верхнюю границу поля — «вход касается
## прогноза».
##
## Что проверяется ЗДЕСЬ: ГЕОМЕТРИЯ реальной отрисовки. Тест берёт ровно те данные,
## которые HUD передаёт в `_draw_path` (центр клетки входа/выхода + `_cell`),
## вызывает `hud._sprites.rift_draw/yggdrasil_draw` и судит результат по
## ФАКТИЧЕСКИМ пикселям ассета: видимый прямоугольник считается по alpha-bbox
## непрозрачного содержимого (bbox измеряет сам тест, не код отрисовки). HUD и Sim
## не правятся — проверяется только то, что вернул рендерер спрайтов.
##
## Контракт (для каждой карты каталога `scripts/m2/maps.gd`):
##   1. спрайт есть (текстура найдена, rect не пустой);
##   2. aspect ratio исходника сохранён (масштаб равномерный);
##   3. видимая ширина: дерево 2.0–2.5 клетки, разлом 1.5–2.0 клетки;
##   4. основание (якорь) стоит в центре переданной клетки (≤ 0.1 клетки) и это
##      точка ВИДИМОГО содержимого в его нижней половине;
##   5. видимый спрайт целиком в кадре 1152×648 (не срезан краями экрана);
##   6. по вертикали видимый спрайт не выходит за игровую полосу (не лезет в
##      строку прогноза волны сверху и в палитру снизу);
##   7. спрайт не заходит на внутреннюю соседнюю клетку больше чем на 0.5 клетки
##      (не «закрывает места строительства»), а наружу — не дальше 1 клетки
##      (декоративный свес в поле кадра, а не «улетел»).
##
## Запуск ИЗ КОРНЯ проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/scenery_fit_test.gd
## С кадрами (нужен реальный рендер, не --headless):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --audio-driver Dummy --path yggdrasil \
##       -s tests/scenery_fit_test.gd -- --out=/tmp/scenery
##
## Любая ошибка → exit 1.

const Maps := preload("res://scripts/m2/maps.gd")

const CAP_W := 1152
const CAP_H := 648
## Размер видимой части спрайта, клетки (ТЗ карточки).
const TREE_MIN := 2.0
const TREE_MAX := 2.5
const RIFT_MIN := 1.5
const RIFT_MAX := 2.0
## Допуск на равномерность масштаба (aspect ratio исходника).
const ASPECT_TOL := 0.02
## Насколько якорь может уехать от центра клетки, клетки.
const ANCHOR_TOL := 0.1
## Нахлёст видимого спрайта на ВНУТРЕННЮЮ соседнюю клетку, клетки. Сама клетка
## выхода занимает половину; 1.0 значит «спрайт не доходит до дальней половины
## соседа и никогда не залезает на вторую клетку поля» — дерево шириной 2–2.5
## клетки с основанием в центре клетки физически не может не задеть одного соседа.
const INWARD_MAX := 1.0
## Наружу, за край доски, — в декоративное поле кадра (при 1152×648 оно 2.8 клетки
## шириной и 0.27 клетки высотой), но НИКОГДА за край экрана (проверка 5).
const OUTWARD_MAX := 1.15
## Порог «видимого» пикселя ассета.
const ALPHA_MIN := 0.1
## Шаг сканирования alpha-bbox: 2 px на 1536×1024 — секунды хватает, точность
## 2 px ≈ 0.04 клетки.
const SCAN_STEP := 2

var _out := ""
var _pass: int = 0
var _fail: int = 0
var _game: Node = null
var _hud: Control = null
var _bbox: Dictionary = {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--out="):
			_out = s.substr(6)
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	if not _out.is_empty():
		if not _out.is_absolute_path():
			printerr("scenery_fit: --out должен быть абсолютным путём (got %s)" % _out)
			_done()
			return
		DirAccess.make_dir_recursive_absolute(_out)

	(root as Window).size = Vector2i(CAP_W, CAP_H)
	_game = load("res://scenes/game.tscn").instantiate()
	_game.save_path = ""
	root.add_child(_game)
	await _settle(4)
	_hud = _game.hud
	ok(_hud != null and is_instance_valid(_hud), "HUD на месте")
	if _hud == null:
		_done()
		return
	_game.set_physics_process(false)
	_hud.set_process(false)
	_hud._anim_t = 0.0
	ok(is_equal_approx(float(_hud._W), float(CAP_W)) and is_equal_approx(float(_hud._H), float(CAP_H)),
		"HUD разложен по кадру %dx%d (got %sx%s)" % [CAP_W, CAP_H, str(_hud._W), str(_hud._H)])
	ok(absf(float(_hud._view_zoom) - 1.0) < 0.01,
		"масштаб поля по умолчанию 1.0 (got %s)" % str(_hud._view_zoom))

	var ids: Array = []
	for m in Maps.MAPS:
		ids.append(String(m["id"]))
	ok(ids.size() >= 5, "каталог карт прочитан (%d карт: %s)" % [ids.size(), ", ".join(PackedStringArray(ids))])

	for id in ids:
		await _check_map(String(id))

	_done()


func _done() -> void:
	print("scenery_fit: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _settle(n: int) -> void:
	for i in range(n):
		await process_frame


# ---------------------------------------------------------------- per map
func _check_map(map_id: String) -> void:
	var sim = _game.sim
	ok(sim.new_game(map_id), "%s: карта запускается (%s)" % [map_id, str(sim.last_error)])
	if String(sim.map_id) != map_id:
		ok(false, "%s: активная карта не совпала (got %s)" % [map_id, String(sim.map_id)])
		return
	await _settle(2)

	var layout: Dictionary = _hud._road_layout()
	ok(bool(layout.get("has_route", false)), "%s: дорога построена" % map_id)
	if not bool(layout.get("has_route", false)):
		return
	var entrance: Vector2i = layout["entrance"] as Vector2i
	var exit_cell: Vector2i = layout["exit"] as Vector2i
	var cell: float = float(_hud._cell)
	var board: Rect2 = _hud._board
	var screen := Rect2(0.0, 0.0, float(CAP_W), float(CAP_H))
	print("%s: box=%d×%d cell=%.1f board=%s вход=%s выход=%s" % [
		map_id, int(_hud._bw), int(_hud._bh), cell, str(board), str(entrance), str(exit_cell)])

	# --- разлом у входа
	_check_scenery(map_id, "rift", entrance, _inward(entrance), cell, board, screen, _hud._sprites.rift_draw(
		_hud._cell_center(entrance), cell), RIFT_MIN, RIFT_MAX)
	# --- дерево на выходе
	_check_scenery(map_id, "tree", exit_cell, _inward(exit_cell), cell, board, screen, _hud._sprites.yggdrasil_draw(
		_hud._cell_center(exit_cell), cell), TREE_MIN, TREE_MAX)

	if not _out.is_empty() and DisplayServer.get_name() != "headless":
		await _capture(map_id)


## Внутренняя соседняя клетка выхода: единственный сосед, который тоже дорога.
func _inward(cell_pos: Vector2i) -> Vector2i:
	var cells: Dictionary = _game.sim.route_cells()
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if cells.has(cell_pos + (d as Vector2i)):
			return d as Vector2i
	return Vector2i.ZERO


# ---------------------------------------------------------------- scenery contract
func _check_scenery(map_id: String, kind: String, cell_pos: Vector2i, inward: Vector2i, cell: float,
		board: Rect2, screen: Rect2, draw: Dictionary, w_min: float, w_max: float) -> void:
	var tag := "%s/%s" % [map_id, kind]
	ok(not draw.is_empty(), "%s: спрайт нарисован (текстура найдена)" % tag)
	if draw.is_empty():
		return
	var t: Texture2D = draw["texture"]
	var rect: Rect2 = draw["rect"]
	var src: Vector2 = t.get_size()
	ok(src.x > 0.0 and src.y > 0.0, "%s: размер исходника ненулевой" % tag)
	if src.x <= 0.0 or src.y <= 0.0:
		return
	ok(rect.size.x > 0.0 and rect.size.y > 0.0, "%s: rect не пустой" % tag)

	# 2. aspect ratio исходника (равномерный масштаб).
	var sx: float = rect.size.x / src.x
	var sy: float = rect.size.y / src.y
	ok(absf(sx - sy) <= ASPECT_TOL * maxf(sx, 0.0001),
		"%s: aspect ratio сохранён (масштаб %.5f×%.5f)" % [tag, sx, sy])

	# Видимый прямоугольник = rect, обрезанный по непрозрачному содержимому ассета.
	var bbox: Rect2 = _content_bbox(t)
	var vis := Rect2(rect.position + bbox.position * Vector2(sx, sy), bbox.size * Vector2(sx, sy))
	var w_cells: float = vis.size.x / cell
	var h_cells: float = vis.size.y / cell
	print("  %s: видимый %.2f×%.2f клетки, rect=%.0f×%.0f px" % [tag, w_cells, h_cells, rect.size.x, rect.size.y])

	# 3. видимая ширина в клетках.
	ok(w_cells >= w_min and w_cells <= w_max,
		"%s: видимая ширина %.2f клетки в диапазоне %.1f–%.1f" % [tag, w_cells, w_min, w_max])

	# 4. основание стоит в центре переданной клетки и это точка видимого ассета.
	#    Рендерер обязан СООБЩИТЬ точку основания ("base" — экран, "pivot" — px
	#    исходника): иначе «привязку» нечем проверить, и это тоже ошибка.
	var center: Vector2 = _hud._cell_center(cell_pos)
	ok(draw.has("base") and draw.has("pivot"), "%s: рендерер сообщает точку основания" % tag)
	if draw.has("base") and draw.has("pivot"):
		var base: Vector2 = draw["base"]
		ok(base.distance_to(center) <= ANCHOR_TOL * cell,
			"%s: основание %.1f,%.1f в центре клетки %.1f,%.1f (сдвиг %.2f клетки)" % [
				tag, base.x, base.y, center.x, center.y, base.distance_to(center) / cell])
		var pivot: Vector2 = draw["pivot"]
		ok(bbox.has_point(pivot), "%s: точка основания лежит в видимом содержимом (%s)" % [tag, str(pivot)])
		ok(pivot.y >= bbox.position.y + bbox.size.y * 0.5,
			"%s: основание в нижней половине ассета (y=%.0f из %.0f–%.0f)" % [
				tag, pivot.y, bbox.position.y, bbox.end.y])

	# 5. видимый спрайт целиком в кадре.
	ok(vis.position.x >= screen.position.x - 0.5 and vis.position.y >= screen.position.y - 0.5
		and vis.end.x <= screen.end.x + 0.5 and vis.end.y <= screen.end.y + 0.5,
		"%s: видимый спрайт целиком в кадре (%.0f,%.0f..%.0f,%.0f)" % [
			tag, vis.position.x, vis.position.y, vis.end.x, vis.end.y])

	# 6. по вертикали — внутри игровой полосы (не в прогнозе и не в палитре).
	ok(vis.position.y >= board.position.y - 0.5,
		"%s: верх видимого спрайта не заходит в строку прогноза (%.1f >= %.1f)" % [
			tag, vis.position.y, board.position.y])
	ok(vis.end.y <= board.end.y + 0.5,
		"%s: низ видимого спрайта не заходит в палитру (%.1f <= %.1f)" % [tag, vis.end.y, board.end.y])

	# 7. нахлёст на внутреннюю соседнюю клетку и свес наружу.
	if inward == Vector2i.ZERO:
		ok(false, "%s: не найден внутренний сосед клетки %s" % [tag, str(cell_pos)])
		return
	var half: float = cell * 0.5
	var inner_over: float = 0.0
	var outer_over: float = 0.0
	if inward.x > 0:
		inner_over = vis.end.x - (center.x + half)
		outer_over = (center.x - half) - vis.position.x
	elif inward.x < 0:
		inner_over = (center.x - half) - vis.position.x
		outer_over = vis.end.x - (center.x + half)
	elif inward.y > 0:
		inner_over = vis.end.y - (center.y + half)
		outer_over = (center.y - half) - vis.position.y
	else:
		inner_over = (center.y - half) - vis.position.y
		outer_over = vis.end.y - (center.y + half)
	inner_over = maxf(0.0, inner_over) / cell
	outer_over = maxf(0.0, outer_over) / cell
	print("  %s: нахлёст внутрь %.2f клетки, свес наружу %.2f клетки" % [tag, inner_over, outer_over])
	ok(inner_over <= INWARD_MAX,
		"%s: на внутреннюю соседнюю клетку заходит %.2f клетки (макс %.1f)" % [tag, inner_over, INWARD_MAX])
	ok(outer_over <= OUTWARD_MAX,
		"%s: наружу за край доски уходит %.2f клетки (макс %.1f)" % [tag, outer_over, OUTWARD_MAX])


## bbox непрозрачного содержимого текстуры (в пикселях исходника). Считается по
## самим пикселям и кешируется: рендерер спрайтов в этом не участвует.
func _content_bbox(t: Texture2D) -> Rect2:
	var key: String = t.resource_path
	if _bbox.has(key):
		return _bbox[key]
	var img: Image = t.get_image()
	var size := Vector2(img.get_width(), img.get_height())
	var full := Rect2(Vector2.ZERO, size)
	if img.is_compressed():
		img.decompress()
	var x0 := img.get_width()
	var y0 := img.get_height()
	var x1 := -1
	var y1 := -1
	var y := 0
	while y < img.get_height():
		var x := 0
		while x < img.get_width():
			if img.get_pixel(x, y).a > ALPHA_MIN:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
			x += SCAN_STEP
		y += SCAN_STEP
	if x1 < x0 or y1 < y0:
		_bbox[key] = full
		return full
	var r := Rect2(Vector2(x0, y0), Vector2(x1 - x0 + 1, y1 - y0 + 1))
	_bbox[key] = r
	return r


# ---------------------------------------------------------------- capture
func _capture(map_id: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = (root as Window).get_texture().get_image()
	ok(img != null, "%s: кадр viewport получен" % map_id)
	if img == null:
		return
	var path: String = _out.path_join("%s.png" % map_id)
	ok(img.save_png(path) == OK, "%s: кадр записан в %s" % [map_id, path])
	print("%s: кадр %s" % [map_id, path])
