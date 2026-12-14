extends SceneTree
## S5 · Текстуры дороги (повороты, крестовина, прямые).
##
## Проверяется РЕАЛЬНЫЙ `SpriteRenderer.road_draw` — тот же вызов, что делает HUD:
## для каждого поддерживаемого направления и угла возвращается ФАКТИЧЕСКИЙ путь
## нужной текстуры из `AssetGallery.SPRITES`, а неизвестный ключ по-прежнему
## отдаёт пустой словарь, чтобы HUD нарисовал процедурную заглушку.
##
## Причина теста: геометрия (`RoadLayout`) называет клетки `turn_NE`/`cross_4`, а
## галерея хранит `road.turn_ne`/`road.cross`. Пока `road_draw` склеивал ключ
## напрямую (`"road." + kind`), повороты и крестовина молча теряли текстуру и на
## боевом поле вместо углов появлялись бирюзовые квадраты-заглушки.
##
## Тест сверяет не только путь ресурса, но и то, что левый верхний угол тайла и
## его размер соответствуют клетке, а буквы угла (N/E/S/W) — фактическим сторонам
## клетки: перепутанные буквы дали бы визуально повёрнутый угол.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/road_texture_test.gd

const Renderer := preload("res://scripts/ui/sprite_renderer.gd")
const Gallery := preload("res://scripts/ui/asset_gallery.gd")
const RoadLayout := preload("res://scripts/ui/road_layout.gd")

const CELL := 64.0
const CENTER := Vector2(320.0, 240.0)

## kind в терминах RoadLayout -> id в AssetGallery.SPRITES.
const EXPECTED: Dictionary = {
	"horizontal": "road.horizontal",
	"vertical": "road.vertical",
	"turn_NE": "road.turn_ne",
	"turn_NW": "road.turn_nw",
	"turn_SE": "road.turn_se",
	"turn_SW": "road.turn_sw",
	"cross_4": "road.cross",
}

## Один и тот же угол в разных написаниях: регистр, дефис, пробел, префикс id.
const TURN_SPELLINGS: Dictionary = {
	"turn_ne": ["turn_NE", "turn_ne", "TURN_NE", "Turn_Ne", "turn-NE", "turn NE", "road.turn_ne", " road.turn_NE "],
	"turn_nw": ["turn_NW", "turn_nw", "TURN_NW", "Turn_Nw", "turn-NW", "turn NW", "road.turn_nw"],
	"turn_se": ["turn_SE", "turn_se", "TURN_SE", "Turn_Se", "turn-SE", "turn SE", "road.turn_se"],
	"turn_sw": ["turn_SW", "turn_sw", "TURN_SW", "Turn_Sw", "turn-SW", "turn SW", "road.turn_sw"],
}

## Прямые и крестовина: `cross_4` — единственное имя файла, `cross` — ключ галереи.
const OTHER_SPELLINGS: Dictionary = {
	"horizontal": ["horizontal", "HORIZONTAL", "road.horizontal"],
	"vertical": ["vertical", "VERTICAL", "road.vertical"],
	"cross": ["cross_4", "cross", "CROSS_4", "cross-4", "road.cross_4", "road.cross"],
}

## Ключи, для которых текстуры нет и быть не должно (T-стык собирается HUD-ом из
## прямой плитки + отвода), плюс заведомо чужие идентификаторы.
const UNKNOWN: Array = ["t_junction", "bogus_lane", "", "turn_NX", "cross_5", "portal_gate"]

## Единичные направления: N, E, S, W.
const DIRS: Array = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var _pass: int = 0
var _fail: int = 0
var _r = Renderer.new()

func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	test_every_supported_kind_has_its_texture()
	test_turn_spellings()
	test_straight_and_cross_spellings()
	test_tile_geometry()
	test_unknown_key_keeps_fallback()
	test_road_kind_matches_corner_sides()
	test_every_gallery_road_key_is_reachable()
	print("road_texture_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## Путь фактической текстуры, которую road_draw отдал HUD-у ("" = нет текстуры).
func _path(kind: String) -> String:
	var d: Dictionary = _r.road_draw(kind, CENTER, CELL)
	var t = d.get("texture", null)
	if t == null:
		return ""
	return String((t as Texture2D).resource_path)


func _want(key: String) -> String:
	return String(Gallery.SPRITES.get("road." + key, ""))


## Каждая клетка, которую умеет выдавать RoadLayout, рисуется своей текстурой.
func test_every_supported_kind_has_its_texture() -> void:
	for kind in EXPECTED.keys():
		var want := String(Gallery.SPRITES[String(EXPECTED[kind])])
		var got := _path(String(kind))
		ok(want != "", "%s: путь в галерее задан" % kind)
		ok(got == want, "%s: ожидалась текстура '%s', получено '%s'" % [kind, want, got])
	# ни одна реальная дорожная клетка из RoadLayout не осталась без ожидания
	for kind in RoadLayout.KINDS:
		var k := String(kind)
		if k == "t_junction":
			continue  # спрайта нет: HUD рисует прямую + отвод
		ok(EXPECTED.has(k), "RoadLayout.KINDS '%s' покрыт проверкой текстуры" % k)


## Любое написание угла даёт один и тот же спрайт (регистр, дефис, пробел, id).
func test_turn_spellings() -> void:
	for key in TURN_SPELLINGS.keys():
		var want := _want(String(key))
		ok(want != "", "%s: путь в галерее задан" % key)
		for spelling in TURN_SPELLINGS[key]:
			var got := _path(String(spelling))
			ok(got == want, "угол '%s' -> '%s', получено '%s'" % [spelling, want, got])


## Прямые и крестовина: `cross_4` из RoadLayout и `cross` из галереи — один файл.
func test_straight_and_cross_spellings() -> void:
	for key in OTHER_SPELLINGS.keys():
		var want := _want(String(key))
		ok(want != "", "%s: путь в галерее задан" % key)
		for spelling in OTHER_SPELLINGS[key]:
			var got := _path(String(spelling))
			ok(got == want, "'%s' -> '%s', получено '%s'" % [spelling, want, got])
	ok(_want("cross").ends_with("road_cross_4.png"),
		"ключ галереи cross ведёт на road_cross_4.png")


## Тайл ровно на клетку и отцентрован: иначе угол «съедет» на полклетки.
func test_tile_geometry() -> void:
	for kind in EXPECTED.keys():
		var d: Dictionary = _r.road_draw(String(kind), CENTER, CELL)
		ok(d.has("texture") and d.has("rect"), "%s: отданы texture и rect" % kind)
		if not d.has("rect"):
			continue
		var rect: Rect2 = d["rect"]
		ok(is_equal_approx(rect.size.x, CELL) and is_equal_approx(rect.size.y, CELL),
			"%s: тайл ровно %s px (получено %s)" % [kind, CELL, rect.size])
		var c := rect.position + rect.size * 0.5
		ok(c.is_equal_approx(CENTER), "%s: тайл отцентрован в %s (получено %s)" % [kind, CENTER, c])


## Неизвестный ключ не подменяется чужой текстурой: HUD получает fallback.
func test_unknown_key_keeps_fallback() -> void:
	for kind in UNKNOWN:
		var k := String(kind)
		var d: Dictionary = _r.road_draw(k, CENTER, CELL)
		ok(d.is_empty(), "неизвестный ключ '%s' -> пустой словарь (fallback), получено %s" % [k, d.keys()])
		ok(_path(k) == "", "неизвестный ключ '%s' не рисует чужую текстуру" % k)
		ok(not Gallery.SPRITES.has("road." + k), "'%s' отсутствует в галерее (fallback законен)" % k)


## road_kind: буквы угла соответствуют фактическим сторонам клетки, а результат
## всегда разрешается в готовую текстуру (иначе дорога снова станет квадратами).
func test_road_kind_matches_corner_sides() -> void:
	for din in DIRS:
		for dout in DIRS:
			if dout == -din:
				continue  # разворот на месте — не клетка дороги
			var kind: String = _r.road_kind(din, dout)
			var pair := "%s->%s" % [din, dout]
			ok(kind != "", "road_kind(%s) определён" % pair)
			if kind == "":
				continue
			ok(RoadLayout.KINDS.has(kind), "road_kind(%s) = '%s' — известный вид клетки" % [pair, kind])
			ok(_path(kind) != "", "road_kind(%s) = '%s' рисуется текстурой" % [pair, kind])
			if din == dout:
				var straight := "horizontal" if din.x != 0 else "vertical"
				ok(kind == straight, "road_kind(%s): прямая '%s', получено '%s'" % [pair, straight, kind])
			else:
				var expected := "turn_" + _sides(-din, dout)
				ok(kind == expected, "road_kind(%s): угол '%s', получено '%s'" % [pair, expected, kind])


## Стороны клетки (наружу), в порядке N, S, E, W — как в именах road_turn_*.
func _sides(a: Vector2i, b: Vector2i) -> String:
	var s := ""
	if a == Vector2i(0, -1) or b == Vector2i(0, -1):
		s += "N"
	if a == Vector2i(0, 1) or b == Vector2i(0, 1):
		s += "S"
	if a == Vector2i(1, 0) or b == Vector2i(1, 0):
		s += "E"
	if a == Vector2i(-1, 0) or b == Vector2i(-1, 0):
		s += "W"
	return s


## Каждый дорожный спрайт галереи достижим через road_draw: в манифесте не
## остаётся «мёртвых» текстур, которые рисует только галерея.
func test_every_gallery_road_key_is_reachable() -> void:
	var n := 0
	for id in Gallery.SPRITES.keys():
		var key := String(id)
		if not key.begins_with("road."):
			continue
		n += 1
		var suffix := key.substr(5)
		var d: Dictionary = _r.road_draw(suffix, CENTER, CELL)
		ok(d.has("texture") and d["texture"] != null,
			"ключ галереи '%s' достижим через road_draw('%s')" % [key, suffix])
		ok(_path(suffix) == String(Gallery.SPRITES[id]),
			"'%s' рисует именно '%s' (получено '%s')" % [key, String(Gallery.SPRITES[id]), _path(suffix)])
	ok(n == 7, "в галерее 7 дорожных текстур (получено %d)" % n)
