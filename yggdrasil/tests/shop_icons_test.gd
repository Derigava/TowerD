extends SceneTree
## S5 · Магазин: настоящие иконки Luna у всех 18 типов (6 фракций × 3 карты).
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/shop_icons_test.gd
##
## Кадры магазина для человеческого глаза (нужен оконный прогон, headless не рисует):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --path yggdrasil \
##       -s tests/shop_icons_test.gd -- --capture-dir=$TMPDIR/shop_shots
##
## Что проверяется (и почему именно так):
##  * 18 файлов assets/shop/<фракция>/<id>.png — 128×128 с настоящей альфой,
##    фон прозрачный, содержимое обрезано по видимому и вписано в 120×120 так,
##    что бо́льшая сторона ровно 120 (пропорции сохранены), а в 128×128 оно
##    стоит по центру. Ничего не срезано: в рамке 2 px нет ни одного пикселя.
##  * В палитре HUD у каждой из 18 карт видна ИКОНКА ~40×40, глиф скрыт,
##    но остаётся в дереве как fallback; название и цена на месте и не
##    пересекаются ни с иконкой, ни с соседней картой — при 1152×648 и 960×540.
##  * Карта кликабельна (кнопка STOP, картинка/подписи IGNORE), жест drag
##    по-прежнему начинается с нажатия на карту, в том числе на иконку.
##  * Недоступная текстура имитируется ЯВНО (в кеш кладётся null, как будто
##    файла нет): карта обязана показать глиф с буквой, сохранить название,
##    цену и кликабельность; после возврата кеша иконка снова на месте.
##    Никаких «у чужих фракций картинок нет» — иконки есть у всех шести.
##  * Смена фракций туда-обратно возвращает иконки, и текстуры берутся из кеша
##    (тот же экземпляр), а не перезагружаются на каждый кадр/пересчёт раскладки.

const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")

const SIZES: Array = [Vector2(1152, 648), Vector2(960, 540)]
const SHOP_DIR := "res://assets/shop/"
const CANVAS_PX := 128        ## итоговый размер файла
const ICON_MAX_PX := 120.0    ## вписывание содержимого (design px)
const SHOWN_MIN := 36.0       ## «примерно 40×40» на кнопке палитры
const SHOWN_MAX := 44.0
const CAP_W := 1152           ## кадр магазина для человеческого глаза
const CAP_H := 648

## Шесть фракций и их 18 типов — ровно то, что отдаёт sim.FACTIONS.
const ICON_GROUPS: Array = [
	{"key": "legion", "ids": ["turret", "laser", "rocket"]},
	{"key": "cult", "ids": ["tentacles", "link", "curse"]},
	{"key": "elements", "ids": ["fire", "cold", "electric"]},
	{"key": "chrono", "ids": ["slow", "portal", "haste"]},
	{"key": "nature", "ids": ["roots", "seeds", "collector"]},
	{"key": "alchemy", "ids": ["poison", "expander", "transmute"]},
]

var _pass: int = 0
var _fail: int = 0
var _cfg_idx: int = 0

func _initialize() -> void:
	# сторож: любой скриптовый сбой не должен вешать прогон навсегда
	var t := create_timer(420.0)
	t.timeout.connect(func() -> void:
		printerr("SHOP_ICONS: watchdog timeout, %d passed, %d failed" % [_pass, _fail])
		quit(1))
	call_deferred("_run")

func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func _cfg() -> String:
	_cfg_idx += 1
	return "user://shop_icons_%d.cfg" % _cfg_idx

func _mk_hud(s, w: float, h: float) -> Control:
	var holder := Control.new()
	holder.size = Vector2(w, h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	hud.settings_path = _cfg()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	return hud


# ==========================================================================
# helpers: список типов и фракция каждого
# ==========================================================================
func _all_ids() -> Array:
	var out: Array = []
	for g in ICON_GROUPS:
		for sid in g["ids"]:
			out.append(String(sid))
	return out

func _group_of(sid: String) -> String:
	for g in ICON_GROUPS:
		if (g["ids"] as Array).has(sid):
			return String(g["key"])
	return ""

func _icon_path(sid: String) -> String:
	return String(Hud.SHOP_ICONS.get(sid, ""))


# ==========================================================================
# 1. файлы иконок
# ==========================================================================
func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)

## bbox непрозрачного содержимого [x,y,w,h] (порог alpha > 0.03, чтобы ореол
## сглаживания не считался «содержимым»).
func _content_bbox(img: Image) -> Rect2i:
	var min_x := img.get_width()
	var min_y := img.get_height()
	var max_x := -1
	var max_y := -1
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.03:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	if max_x < 0:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)

func _check_icon_file(sid: String) -> void:
	var path := _icon_path(sid)
	ok(path != "", "%s: тип привязан к картинке в SHOP_ICONS" % sid)
	var group := _group_of(sid)
	eq(path, SHOP_DIR + group + "/" + sid + ".png", "%s: путь картинки во фракции %s" % [sid, group])
	ok(FileAccess.file_exists(_abs(path)), "%s: файл существует (%s)" % [sid, path])
	var img := Image.load_from_file(_abs(path))
	ok(img != null and not img.is_empty(), "%s: PNG читается" % sid)
	if img == null or img.is_empty():
		return
	eq(img.get_width(), CANVAS_PX, "%s: ширина канвы" % sid)
	eq(img.get_height(), CANVAS_PX, "%s: высота канвы" % sid)
	ok(img.get_format() == Image.FORMAT_RGBA8, "%s: RGBA8 (настоящая альфа)" % sid)
	var bbox := _content_bbox(img)
	ok(bbox.size.x > 8 and bbox.size.y > 8, "%s: видимое содержимое не пустое (%s)" % [sid, str(bbox.size)])
	# вписано в 120×120 с сохранением пропорций: бо́льшая сторона = 120
	var long_side := maxi(bbox.size.x, bbox.size.y)
	ok(absi(long_side - int(ICON_MAX_PX)) <= 1, "%s: вписано в %d px (бо́льшая сторона %d)" % [sid, int(ICON_MAX_PX), long_side])
	ok(bbox.size.x <= int(ICON_MAX_PX) and bbox.size.y <= int(ICON_MAX_PX), "%s: обе стороны <= %d" % [sid, int(ICON_MAX_PX)])
	# по центру: поля слева/справа и сверху/снизу равны (допуск 2 px)
	var left := bbox.position.x
	var right := CANVAS_PX - (bbox.position.x + bbox.size.x)
	var top := bbox.position.y
	var bottom := CANVAS_PX - (bbox.position.y + bbox.size.y)
	ok(absi(left - right) <= 2, "%s: по центру по X (поля %d/%d)" % [sid, left, right])
	ok(absi(top - bottom) <= 2, "%s: по центру по Y (поля %d/%d)" % [sid, top, bottom])
	# прозрачный фон: все четыре угла и рамка 2 px пустые
	for c in [Vector2i(0, 0), Vector2i(CANVAS_PX - 1, 0), Vector2i(0, CANVAS_PX - 1), Vector2i(CANVAS_PX - 1, CANVAS_PX - 1)]:
		ok(img.get_pixel(c.x, c.y).a == 0.0, "%s: угол %s прозрачен" % [sid, str(c)])
	var edge_dirty := 0
	for y in range(CANVAS_PX):
		for x in range(CANVAS_PX):
			if x >= 2 and x < CANVAS_PX - 2 and y >= 2 and y < CANVAS_PX - 2:
				continue
			if img.get_pixel(x, y).a > 0.03:
				edge_dirty += 1
	eq(edge_dirty, 0, "%s: рамка 2 px прозрачна (содержимое не срезано)" % sid)


# ==========================================================================
# 2. палитра HUD
# ==========================================================================
func _icon_of(btn: Control) -> TextureRect:
	for c in btn.get_children():
		if c is TextureRect and c.name!="Etching":
			return c
	return null

func _pal(hud) -> Dictionary:
	var out := {}
	for d in hud._palette:
		out[String(d["id"])] = d
	return out

func _type_info(hud, sid: String) -> Dictionary:
	return (hud._types() as Dictionary).get(sid, {})

func _check_card(hud, d: Dictionary, sid: String, w: float, h: float, expect_icon: bool) -> void:
	var btn: Button = d["button"]
	var br := Rect2(btn.position, btn.size)      # карта в системе HUD
	var bl := Rect2(Vector2.ZERO, btn.size)      # локальная система карты (дети)
	# карта внутри полосы палитры и внутри экрана
	ok(br.position.y >= h - hud.PALETTE_H - 1.0, "%s: карта не залезает над палитрой (y=%.1f)" % [sid, br.position.y])
	ok(br.end.y <= h + 1.0, "%s: карта не выходит за низ экрана (bottom=%.1f)" % [sid, br.end.y])
	ok(br.position.x >= hud.PAD - 1.0 and br.end.x <= w - hud.PAD + 1.0, "%s: карта в пределах ширины" % sid)

	var gl: Label = d["glyph"]
	var icon := _icon_of(btn)
	if expect_icon:
		ok(icon != null, "%s: у карты есть TextureRect" % sid)
		if icon != null:
			ok(icon.texture != null, "%s: текстура иконки загружена" % sid)
			ok(icon.size.x >= SHOWN_MIN and icon.size.x <= SHOWN_MAX, "%s: ширина иконки ~40 (%.1f)" % [sid, icon.size.x])
			ok(icon.size.y >= SHOWN_MIN and icon.size.y <= SHOWN_MAX, "%s: высота иконки ~40 (%.1f)" % [sid, icon.size.y])
			var ir := Rect2(icon.position, icon.size)
			ok(bl.encloses(ir), "%s: иконка целиком внутри карты (%s vs %s)" % [sid, str(ir), str(bl)])
			var dy_top := ir.position.y
			var dy_bottom := bl.end.y - ir.end.y
			ok(absf(dy_top - dy_bottom) <= 3.0, "%s: иконка по центру по вертикали (%.1f/%.1f)" % [sid, dy_top, dy_bottom])
			eq(icon.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s: иконка не перехватывает клик" % sid)
		# глиф сохранён как fallback, но спрятан
		ok(gl != null, "%s: глиф остался в дереве (fallback)" % sid)
		if gl != null:
			ok(not gl.visible, "%s: глиф спрятан, вместо него иконка" % sid)
			ok(gl.text != "" and gl.text != "?", "%s: у глифа есть буква для fallback" % sid)
			eq(gl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s: глиф не перехватывает клик" % sid)
	else:
		# явная имитация недоступной текстуры: картинки нет, буква обязательна
		ok(icon == null, "%s: без текстуры TextureRect не создан" % sid)
		ok(gl != null, "%s: глиф есть в дереве" % sid)
		if gl != null:
			ok(gl.visible, "%s: без картинки глиф виден" % sid)
			ok(gl.text != "" and gl.text != "?", "%s: глиф — настоящая буква" % sid)
			eq(gl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s: глиф не перехватывает клик" % sid)
			var gr := Rect2(gl.position, gl.size)
			ok(bl.encloses(gr), "%s: глиф внутри карты (%s)" % [sid, str(gr)])

	# название и цена на месте
	var info := _type_info(hud, sid)
	var nl: Label = d["name_label"]
	var cl: Label = d["cost_label"]
	eq(nl.text, String(info.get("name", sid)), "%s: название сохранено" % sid)
	ok(cl.text.contains(str(int(info.get("cost", 0)))), "%s: цена сохранена (%s)" % [sid, cl.text])
	ok(cl.text.contains("материи"), "%s: цена подписана" % sid)
	var nr := Rect2(nl.position, nl.size)
	var cr := Rect2(cl.position, cl.size)
	ok(bl.encloses(nr), "%s: название внутри карты (%s)" % [sid, str(nr)])
	ok(bl.encloses(cr), "%s: цена внутри карты (%s)" % [sid, str(cr)])
	ok(not nr.intersects(cr), "%s: название и цена не пересекаются" % sid)
	if icon != null and icon.visible:
		var ir2 := Rect2(icon.position, icon.size)
		ok(not ir2.intersects(nr), "%s: иконка и название не пересекаются" % sid)
		ok(not ir2.intersects(cr), "%s: иконка и цена не пересекаются" % sid)
	if gl != null and gl.visible:
		var gr2 := Rect2(gl.position, gl.size)
		# глиф стоит над подписью (порядок чтения) и не лезет в цену
		ok(gr2.position.y <= nr.position.y, "%s: глиф над названием (%.1f/%.1f)" % [sid, gr2.position.y, nr.position.y])
		ok(not gr2.intersects(cr), "%s: глиф и цена не пересекаются" % sid)

	# кликабельность
	eq(btn.mouse_filter, Control.MOUSE_FILTER_STOP, "%s: кнопка принимает клик" % sid)
	eq(nl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s: подпись не перехватывает клик" % sid)
	eq(cl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s: цена не перехватывает клик" % sid)
	ok(not btn.pressed.get_connections().is_empty(), "%s: к клику подключён обработчик" % sid)

## Нажатие на карту выбирает тип (как у игрока), без всякой возни с мышью.
func _check_click(hud, sid: String) -> void:
	hud._build_type = ""
	hud._suppress_palette_tap = false
	hud._on_palette(sid)
	eq(hud._build_type, sid, "%s: клик выбирает тип постройки" % sid)
	ok(hud._notice.contains(String(_type_info(hud, sid).get("name", sid))), "%s: клик пишет подсказку" % sid)

## Жест drag: нажатие на карту + движение дальше TAP_SLOP поднимает перетаскивание.
func _check_drag(hud, sid: String, d: Dictionary) -> void:
	var btn: Button = d["button"]
	hud._build_type = ""
	hud._drag_type = ""
	hud._drag_on = false
	hud._pal_drag_pressed = false
	btn.emit_signal("pressed") # не должно «купить»: это не жест
	var start := btn.position + btn.size * 0.5
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = start
	hud._on_palette_gui(press, sid, btn)
	ok(hud._pal_drag_pressed, "%s: нажатие на карту взято" % sid)
	var move := InputEventMouseMotion.new()
	move.position = start + Vector2(0, -(hud.TAP_SLOP + 10.0))
	hud._on_palette_gui(move, sid, btn)
	ok(hud._drag_on, "%s: drag начался после TAP_SLOP" % sid)
	eq(hud._drag_type, sid, "%s: перетаскивается именно эта карта" % sid)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = start + Vector2(0, -(hud.TAP_SLOP + 10.0))
	hud._on_palette_gui(rel, sid, btn)
	ok(not hud._drag_on and hud._drag_type == "", "%s: drag корректно завершён" % sid)


# ==========================================================================
# 3. явная имитация недоступной текстуры
# ==========================================================================
## Кладём в кеш null — ровно то, что произойдёт с нечитаемым/отсутствующим
## файлом. Карта обязана откатиться на букву, а не остаться пустой.
func _check_missing_texture(hud, sid: String, w: float, h: float) -> void:
	var path := _icon_path(sid)
	ok(path != "", "%s: у типа есть путь картинки" % sid)
	if path == "":
		return
	var was_cached: bool = hud._shop_icon_cache.has(path)
	var was: Variant = hud._shop_icon_cache.get(path, null)
	hud._shop_icon_cache[path] = null
	hud._rebuild_tower_buttons()
	hud._relayout()
	var pal := _pal(hud)
	ok(pal.has(sid), "%s: карта осталась в палитре без текстуры" % sid)
	if pal.has(sid):
		_check_card(hud, pal[sid], sid, w, h, false)
		_check_click(hud, sid)
		_check_drag(hud, sid, pal[sid])
	# возвращаем кеш на место: иконка снова обязана появиться
	if was_cached:
		hud._shop_icon_cache[path] = was
	else:
		hud._shop_icon_cache.erase(path)
	hud._rebuild_tower_buttons()
	hud._relayout()
	var back := _pal(hud)
	ok(back.has(sid), "%s: карта вернулась после восстановления кеша" % sid)
	if back.has(sid):
		var ic := _icon_of(back[sid]["button"])
		ok(ic != null and ic.texture != null, "%s: иконка снова на месте" % sid)
		ok(not (back[sid]["glyph"] as Label).visible, "%s: глиф снова спрятан" % sid)


# ==========================================================================
# 4. кадры магазина для человеческого глаза
# ==========================================================================
func _capture_dir() -> String:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--capture-dir="):
			return s.substr(14)
	return ""

func _grab() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return (root as Window).get_texture().get_image()

## Сколько разных цветов в полосе палитры (шаг 3 px — снимок, а не палитра).
func _palette_colours(img: Image) -> int:
	var seen := {}
	var y0 := img.get_height() - int(Hud.PALETTE_H)
	for y in range(y0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			seen[img.get_pixel(x, y).to_rgba32()] = true
	return seen.size()

## Сколько сэмплов полосы палитры отличаются между двумя кадрами фракций.
func _palette_diff(a: Image, b: Image) -> int:
	if a == null or b == null:
		return 0
	var n := 0
	var y0 := a.get_height() - int(Hud.PALETTE_H)
	for y in range(y0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			if a.get_pixel(x, y).to_rgba32() != b.get_pixel(x, y).to_rgba32():
				n += 1
	return n

func _capture_frames() -> void:
	var out_dir := _capture_dir()
	if out_dir == "":
		return
	if DisplayServer.get_name() == "headless":
		printerr("SHOP_ICONS_CAPTURE: пропущено — headless не рисует; нужен оконный прогон")
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sim = Sim.new()
	var hud := _mk_hud(sim, float(CAP_W), float(CAP_H))
	ok(hud._factions.size() == 6, "съёмка: шесть фракций в палитре (got %d)" % hud._factions.size())
	var prev: Image = null
	var prev_name := ""
	for i in range(hud._factions.size()):
		var fname := String(hud._factions[i]["name"])
		var key := _group_of(String((hud._factions[i]["ids"] as Array)[0]))
		hud._select_faction(i)
		hud._relayout()
		hud.refresh()
		var img: Image = await _grab()
		var tag := "кадр %d/%d (%s)" % [i + 1, hud._factions.size(), fname]
		ok(img != null, "%s: viewport отдал кадр" % tag)
		if img == null:
			continue
		eq(img.get_width(), CAP_W, "%s: ширина кадра" % tag)
		eq(img.get_height(), CAP_H, "%s: высота кадра" % tag)
		var path := out_dir.path_join("shop_%d_%s.png" % [i + 1, key])
		eq(img.save_png(path), OK, "%s: PNG записан (%s)" % [tag, path])
		ok(FileAccess.file_exists(path), "%s: файл существует" % tag)
		ok(FileAccess.get_file_as_bytes(path).size() > 20000, "%s: кадр не пустой" % tag)
		var colours: int = _palette_colours(img)
		ok(colours >= 24, "%s: магазин действительно нарисован (%d цветов в полосе)" % [tag, colours])
		if prev != null:
			var diff: int = _palette_diff(prev, img)
			ok(diff >= 200, "%s: карточки отличаются от кадра «%s» (%d сэмплов)" % [tag, prev_name, diff])
		print("SHOP_ICONS_CAPTURE: %s -> %s" % [tag, path])
		prev = img
		prev_name = fname
	hud.get_parent().queue_free()


# ==========================================================================
# прогон
# ==========================================================================
func _run() -> void:
	# --- 1. файлы иконок (все 18, Legion не тронут) -------------------------
	var ids := _all_ids()
	eq(ids.size(), 18, "всего типов с картинками")
	eq(Hud.SHOP_ICONS.size(), 18, "SHOP_ICONS описывает ровно 18 типов")
	for sid in ids:
		_check_icon_file(sid)

	# --- 2. палитра на двух размерах экрана --------------------------------
	for size_v in SIZES:
		var w: float = size_v.x
		var h: float = size_v.y
		var sim = Sim.new()
		var hud := _mk_hud(sim, w, h)
		eq(hud._factions.size(), ICON_GROUPS.size(), "%dx%d: шесть фракций" % [int(w), int(h)])
		var seen_ids: Array = []
		for fi in range(hud._factions.size()):
			var fname := String(hud._factions[fi]["name"])
			hud._select_faction(fi)
			eq(hud._active_faction, fi, "%dx%d: фракция %s активна" % [int(w), int(h), fname])
			var pal := _pal(hud)
			var fids: Array = hud._factions[fi]["ids"]
			eq(pal.size(), 3, "%dx%d: у фракции %s ровно три карты" % [int(w), int(h), fname])
			# все три типа фракции — из одной группы картинок
			var gkey := _group_of(String(fids[0]))
			ok(gkey != "", "%dx%d: фракция %s известна по картинкам" % [int(w), int(h), fname])
			for sid in fids:
				eq(_group_of(String(sid)), gkey, "%dx%d: %s в группе %s" % [int(w), int(h), String(sid), gkey])
				ok(pal.has(String(sid)), "%dx%d: карта %s есть в палитре" % [int(w), int(h), String(sid)])
				if not seen_ids.has(String(sid)):
					seen_ids.append(String(sid))
				if not pal.has(String(sid)):
					continue
				_check_card(hud, pal[String(sid)], String(sid), w, h, true)
				_check_click(hud, String(sid))
				_check_drag(hud, String(sid), pal[String(sid)])
			# карты не перекрывают друг друга
			var keys: Array = pal.keys()
			for i in range(keys.size()):
				for j in range(i + 1, keys.size()):
					var a: Button = pal[keys[i]]["button"]
					var b: Button = pal[keys[j]]["button"]
					ok(not Rect2(a.position, a.size).intersects(Rect2(b.position, b.size)),
						"%dx%d: карты %s и %s не перекрываются" % [int(w), int(h), keys[i], keys[j]])
			# настоящая кнопка (сигнал, а не только прямой вызов) выбирает тип
			var first := String(fids[0])
			var tb: Button = pal[first]["button"]
			hud._build_type = ""
			hud._suppress_palette_tap = false
			tb.emit_signal("pressed")
			eq(hud._build_type, first, "%dx%d: pressed карты %s выбирает тип" % [int(w), int(h), first])
		eq(seen_ids.size(), 18, "%dx%d: в шести фракциях встретились все 18 карт" % [int(w), int(h)])

		# --- 3. кеш текстур: 18 записей, кадры и раскладка ничего не грузят --
		eq(hud._shop_icon_cache.size(), 18, "кеш иконок содержит все 18 текстур")
		var first_tex := {}
		for sid in ids:
			first_tex[sid] = hud._shop_icon_cache.get(_icon_path(String(sid)), null)
			ok(first_tex[sid] != null, "%s: текстура в кеше не null" % sid)
		for i in range(3):
			hud._relayout()
			hud.refresh()
			await process_frame
		for fi in range(hud._factions.size()):
			hud._select_faction(fi)
			var pal2 := _pal(hud)
			for sid in hud._factions[fi]["ids"]:
				var ic2 := _icon_of(pal2[String(sid)]["button"])
				ok(ic2 != null and ic2.texture == first_tex[String(sid)],
					"%s: текстура та же после кадров (без перезагрузки)" % String(sid))
		eq(hud._shop_icon_cache.size(), 18, "кеш не вырос (нет повторных загрузок)")
		var cached_before: int = hud._shop_icon_cache.size()
		for sid in ids:
			ok(hud._shop_icon(_icon_path(String(sid))) == first_tex[sid],
				"%s: повторный запрос отдаёт ту же текстуру" % sid)
		eq(hud._shop_icon_cache.size(), cached_before, "повторные запросы не добавили записей в кеш")

		# --- 4. имитация недоступной текстуры: глиф обязателен ---------------
		for sid in ["turret", "fire", "curse", "haste", "collector", "transmute"]:
			hud._select_faction(_faction_of(hud, sid))
			_check_missing_texture(hud, sid, w, h)

		# --- 5. смена фракций туда-обратно возвращает иконки ----------------
		hud._select_faction(0)
		var back := _pal(hud)
		for sid in ICON_GROUPS[0]["ids"]:
			var bic := _icon_of(back[String(sid)]["button"])
			ok(bic != null and bic.texture != null, "%s: иконка вернулась после смены фракции" % sid)
			ok(not (back[String(sid)]["glyph"] as Label).visible, "%s: глиф снова спрятан" % sid)

		# --- 6. верхняя панель и дороги не тронуты --------------------------
		var rects := []
		for n in [hud._lbl_mat, hud._lbl_wave, hud._btn_menu]:
			if n != null:
				rects.append(Rect2(n.position, n.size))
		for r in rects:
			ok(r.end.y <= hud.TOPBAR_H + 1.0, "верхняя панель осталась в своей полосе (%s)" % str(r))
		ok(hud._board_viewport().size.x > 1.0, "полоса поля осталась валидной")

		# убираем HUD, чтобы следующий размер строился с нуля
		hud.get_parent().queue_free()

	# --- 7. шесть реальных кадров магазина (оконный прогон) ----------------
	if _capture_dir() != "":
		if DisplayServer.get_name() == "headless":
			printerr("SHOP_ICONS_CAPTURE: пропущено — headless не рисует; нужен оконный прогон")
		else:
			await _capture_frames()

	_reset_cleanup()
	print("SHOP_ICONS: %d passed, %d failed" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


func _faction_of(hud, sid: String) -> int:
	for i in range(hud._factions.size()):
		if (hud._factions[i]["ids"] as Array).has(sid):
			return i
	return 0


func _reset_cleanup() -> void:
	for i in range(1, _cfg_idx + 1):
		DirAccess.remove_absolute("user://shop_icons_%d.cfg" % i)
