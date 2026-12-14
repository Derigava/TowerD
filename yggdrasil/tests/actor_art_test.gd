extends SceneTree
## S6 · Приёмка выразительности силуэтов врагов и башен (actor art).
##
## Воспроизведение дефекта: на кадре `fork.png` у обычных мобов читается только
## HP-полоска — тело на дороге мелкое и низко-контрастное, градация
## small/medium/large не видна, у башен нет опоры (контактной тени) и признака
## фракции на основании.
##
## Тест проверяет ТОЛЬКО чистые данные отрисовки (`scripts/ui/actor_art.gd`),
## которыми пользуется HUD, и сверяет их с ФАКТИЧЕСКИМИ пикселями арта:
##   * объявленный bbox видимого тела (ENEMY_CONTENT) обязан совпадать с
##     непрозрачной областью кадров ходьбы (иначе масштаб «по кадру с полями»
##     снова вернётся — это и был дефект);
##   * видимая ширина тела задана в клетках и строго растёт small < medium <
##     large с явным шагом, и не меньше чем в 1.4× от старой (кадровой) ширины;
##   * pivot (ноги, 128,220) остаётся точкой привязки к центру клетки;
##   * HP-полоска вынесена НАД телом и не пересекается с ним;
##   * контур силуэта: ≥6 смещений, тёплый коралловый модулятор (>1, r>g>b);
##   * тень под мобом и башней — мягкая (низкая альфа, сплюснутый эллипс,
##     площадь заметно меньше клетки: «не залить кругами»);
##   * свет на основании башни отличим по фракции: 18 id → 6 фракций,
##     цвета фракций попарно разведены;
##   * HUD реально использует этот модуль в `_draw_towers` и `_draw_enemies`
##     (иначе зелёный набор тестов ничего не значит).
##
## Запуск (headless достаточно — рисуем не мы, а проверяем данные):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/actor_art_test.gd
##
## Тест независим: общий runner не правится, своих зависимостей от других
## карточек нет, баланс/симуляция не читаются.

const ART_PATH := "res://scripts/ui/actor_art.gd"
const HUD_PATH := "res://scripts/hud.gd"
const FRAME := 256
const CELL := 60.0          ## клетка поля в px (1152×648: 15×7 → ~60 px)
const CENTER := Vector2(420, 300)
const ENEMY_SHEETS := {
	"small": "res://assets/sprites/enemies/chaos_basic_small_motion.png",
	"medium": "res://assets/sprites/enemies/chaos_basic_medium_motion.png",
	"large": "res://assets/sprites/enemies/chaos_basic_large_motion.png",
}
const ALL_IDS := [
	"turret", "laser", "rocket",
	"tentacles", "link", "curse",
	"fire", "cold", "electric",
	"slow", "portal", "haste",
	"roots", "seeds", "collector",
	"poison", "expander", "transmute",
]

var _pass := 0
var _fail := 0
var _art = null


func _initialize() -> void:
	if ResourceLoader.exists(ART_PATH):
		_art = load(ART_PATH)
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func near(a: float, b: float, tol: float, msg: String) -> void:
	ok(absf(a - b) <= tol, "%s (%.2f vs %.2f ±%.2f)" % [msg, a, b, tol])


## Непрозрачная область строки ходьбы (row 0) одного листа движения: объединение
## used_rect кадров. Ровно то, что видно игроку, без полей кадра.
func _measure_row(path: String, row: int) -> Rect2i:
	var abs_path := ProjectSettings.globalize_path(path)
	ok(FileAccess.file_exists(abs_path), "лист движения существует: " + path)
	if not FileAccess.file_exists(abs_path):
		return Rect2i()
	var img := Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		ok(false, "лист движения читается: " + path)
		return Rect2i()
	# Максимум по шести кадрам и общий bbox ВНУТРИ кадра (кадры не сшиваются:
	# иначе «ширина» была бы шириной всего ряда листа).
	var max_w := 0
	var max_h := 0
	var min_x := FRAME
	var min_y := FRAME
	var max_x := 0
	var max_y := 0
	for i in range(6):
		var f := img.get_region(Rect2i(i * FRAME, row * FRAME, FRAME, FRAME))
		var u := f.get_used_rect()
		if u.size.x <= 0 or u.size.y <= 0:
			continue
		max_w = maxi(max_w, u.size.x)
		max_h = maxi(max_h, u.size.y)
		min_x = mini(min_x, u.position.x)
		min_y = mini(min_y, u.position.y)
		max_x = maxi(max_x, u.position.x + u.size.x)
		max_y = maxi(max_y, u.position.y + u.size.y)
	if max_w <= 0:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x, max_y - min_y)


func _art_content(form: String) -> Rect2:
	var c: Dictionary = _art.ENEMY_CONTENT
	return c.get(form, Rect2())


func _run() -> void:
	ok(_art != null, "модуль отрисовки силуэтов существует: " + ART_PATH)
	if _art == null:
		print("\nactor_art: PASS=%d FAIL=%d" % [_pass, _fail])
		quit(1)
		return

	# --- 1. объявленный bbox == фактический арт (без «кадровых» полей) -------
	for form in ["small", "medium", "large"]:
		var measured := _measure_row(String(ENEMY_SHEETS[form]), 0)
		var declared := _art_content(form)
		near(declared.size.x, float(measured.size.x), 6.0, "%s: ширина тела из арта" % form)
		near(declared.size.y, float(measured.size.y), 6.0, "%s: высота тела из арта" % form)
		near(declared.position.x, float(measured.position.x), 8.0, "%s: bbox.x из арта" % form)
		near(declared.position.y, float(measured.position.y), 8.0, "%s: bbox.y из арта" % form)
		# ноги (pivot) лежат на нижней кромке тела — иначе моб «висит» над дорогой
		near(float(_art.ENEMY_PIVOT.y), declared.end.y, 6.0, "%s: pivot по низу тела" % form)

	# --- 2. градация small/medium/large и рост против старой отрисовки -------
	var prev := 0.0
	for form in ["small", "medium", "large"]:
		var cells := float(_art.enemy_visible_cells(form))
		var old_w := _art_content(form).size.x * (CELL / float(FRAME))
		var new_w := cells * CELL
		ok(cells > prev, "%s: видимая ширина больше предыдущей формы (%.2f > %.2f)" % [form, cells, prev])
		if prev > 0.0:
			ok(cells * CELL - prev * CELL >= 0.15 * CELL,
				"%s: явный шаг градации ≥0.15 клетки (%.2f)" % [form, cells * CELL - prev * CELL])
		ok(cells <= 1.45, "%s: форма не вылезает за 1.45 клетки (%.2f)" % [form, cells])
		ok(cells >= 0.60, "%s: тело не мельче 0.60 клетки" % form)
		ok(new_w / old_w >= 1.40,
			"%s: видимое тело крупнее старого (×%.2f, нужно ≥1.40)" % [form, new_w / old_w])
		prev = cells

	# --- 3. pivot сохранён: тело стоит на центре клетки ----------------------
	for form in ["small", "medium", "large"]:
		var scale := float(_art.enemy_scale(form, CELL))
		var rect: Rect2 = _art.enemy_rect(form, CENTER, CELL)
		var body: Rect2 = _art.enemy_body_rect(form, CENTER, CELL)
		var pivot: Vector2 = _art.ENEMY_PIVOT
		near(rect.position.x + pivot.x * scale, CENTER.x, 0.5, "%s: pivot.x на центре клетки" % form)
		near(rect.position.y + pivot.y * scale, CENTER.y, 0.5, "%s: pivot.y на центре клетки" % form)
		# тело целиком видно в пределах разумного (не улетело за клетку вверх)
		ok(body.position.y > rect.position.y, "%s: тело внутри кадра" % form)
		near(body.size.x, float(_art.enemy_visible_cells(form)) * CELL, 0.6,
			"%s: видимая ширина тела = объявленной" % form)
		# HP-полоска НАД телом и не перекрывает его
		var hp: Rect2 = _art.enemy_hp_rect(form, CENTER, CELL)
		ok(hp.end.y <= body.position.y - 2.0,
			"%s: HP-полоска не перекрывает тело (hp.y2=%.1f, body.y=%.1f)" % [form, hp.end.y, body.position.y])
		ok(hp.size.x >= CELL * 0.45, "%s: HP-полоска читаема (%.1f px)" % [form, hp.size.x])
		ok(hp.size.y <= 5.0, "%s: HP-полоска тонкая" % form)

	# --- 4. контур силуэта: смещения + тёплый коралловый свет ----------------
	var offs: Array = _art.enemy_rim_offsets(CELL)
	ok(offs.size() >= 6, "контур силуэта: ≥6 смещений (есть %d)" % offs.size())
	var max_len := 0.0
	var unique := {}
	for o in offs:
		var v: Vector2 = o
		max_len = maxf(max_len, v.length())
		unique["%s_%s" % [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]] = true
	ok(unique.size() == offs.size(), "контур силуэта: смещения не дублируются")
	ok(max_len >= 1.2 and max_len <= CELL * 0.10,
		"контур силуэта: толщина %.2f px в разумных пределах" % max_len)
	var rim: Color = _art.rim_modulate()
	ok(rim.r > 1.4, "контур: светлый тёплый (r=%.2f > 1)" % rim.r)
	ok(rim.r > rim.g and rim.g > rim.b, "контур: коралловый (r>g>b)")
	ok(rim.a > 0.2, "контур: видимый (a=%.2f)" % rim.a)

	# --- 5. тень моба: мягкая, сплюснутая, не заливает клетку ---------------
	for form in ["small", "medium", "large"]:
		var sh: Dictionary = _art.enemy_shadow(form, CENTER, CELL)
		var rx := float(sh.get("rx", 0.0))
		var ry := float(sh.get("ry", 0.0))
		var col: Color = sh.get("color", Color(0, 0, 0, 0))
		ok(rx > 0.0 and ry > 0.0, "%s: тень есть" % form)
		ok(col.a > 0.10 and col.a < 0.45, "%s: тень мягкая (a=%.2f)" % [form, col.a])
		ok(ry < rx * 0.45, "%s: тень сплюснута (ry=%.1f < rx=%.1f)" % [form, ry, rx])
		ok(PI * rx * ry <= 0.40 * CELL * CELL, "%s: тень не заливает клетку" % form)
		near(float(sh.get("center", Vector2.ZERO).x), CENTER.x, 0.5, "%s: тень по центру" % form)

	# --- 6. глаз/акцент: яркий и смещён по направлению ---------------------
	var eye_e: Vector2 = _art.enemy_eye("medium", CENTER, CELL, "e")
	var eye_w: Vector2 = _art.enemy_eye("medium", CENTER, CELL, "w")
	ok(eye_e.distance_to(eye_w) >= CELL * 0.2, "акцент смещается по направлению взгляда")
	var eye_col: Color = _art.ENEMY_ACCENT
	ok(eye_col.get_luminance() > 0.5, "акцент яркий (lum=%.2f)" % eye_col.get_luminance())

	# --- 7. башни: тень + свет по фракции, 6 различимых цветов --------------
	var faction_of: Dictionary = _art.FACTION_OF
	var light: Dictionary = _art.FACTION_LIGHT
	var seen := {}
	for id in ALL_IDS:
		var f := String(faction_of.get(id, ""))
		ok(f != "", "башня %s: фракция определена" % id)
		ok(light.has(f), "башня %s: цвет фракции %s задан" % [id, f])
		seen[f] = true
	ok(seen.size() == 6, "шесть фракций покрывают 18 башен (есть %d)" % seen.size())
	var keys := light.keys()
	for i in range(keys.size()):
		for j in range(i + 1, keys.size()):
			var a: Color = light[keys[i]]
			var b: Color = light[keys[j]]
			var d := Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
			ok(d >= 0.20, "цвета фракций %s/%s различимы (Δ=%.2f)" % [keys[i], keys[j], d])
	for f in keys:
		var c: Color = light[f]
		ok(c.get_luminance() >= 0.35, "свет фракции %s светлый (lum=%.2f)" % [f, c.get_luminance()])

	var t_shadow: Array = _art.tower_shadow(CENTER, CELL)
	ok(t_shadow.size() >= 1, "башня: контактная тень есть")
	var widest := 0.0
	for s in t_shadow:
		var rx := float(s.get("rx", 0.0))
		var ry := float(s.get("ry", 0.0))
		var col: Color = s.get("color", Color(0, 0, 0, 0))
		widest = maxf(widest, rx)
		ok(ry < rx * 0.5, "башня: тень сплюснута (ry=%.1f)" % ry)
		ok(col.a > 0.05 and col.a < 0.45, "башня: тень мягкая (a=%.2f)" % col.a)
		ok(PI * rx * ry <= 0.45 * CELL * CELL, "башня: тень не заливает клетку")
	ok(widest <= CELL * 0.55, "башня: тень не шире клетки (%.1f px)" % widest)

	for id in ["turret", "fire", "slow", "roots", "poison", "curse"]:
		var glow: Dictionary = _art.tower_glow(id, CENTER, CELL)
		var gcol: Color = glow.get("color", Color(0, 0, 0, 0))
		var grx := float(glow.get("rx", 0.0))
		var gry := float(glow.get("ry", 0.0))
		ok(gcol.is_equal_approx(light[faction_of[id]]), "свет башни %s = цвет фракции" % id)
		ok(grx > 0.0 and gry > 0.0 and gry < grx, "свет башни %s: сплюснутый у основания" % id)
		ok(grx <= CELL * 0.42, "свет башни %s не шире 0.42 клетки (%.1f)" % [id, grx])
		var arc: PackedVector2Array = glow.get("arc", PackedVector2Array())
		ok(arc.size() >= 5, "свет башни %s: дуга у основания (точек %d)" % [id, arc.size()])
		var max_dev := 0.0
		var gc: Vector2 = glow.get("center", CENTER)
		for p in arc:
			var d := (p as Vector2) - gc
			max_dev = maxf(max_dev, absf((d.x * d.x) / (grx * grx) + (d.y * d.y) / (gry * gry) - 1.0))
		ok(max_dev < 0.35, "свет башни %s: дуга лежит на эллипсе" % id)
		ok(glow.get("alpha", 0.0) <= 0.5, "свет башни %s: не заливка" % id)

	# --- 8. HUD реально пользуется модулем ---------------------------------
	var src := _read(HUD_PATH)
	ok(src.contains("actor_art.gd"), "HUD подключает модуль силуэтов по пути")
	ok(_func_body(src,"_draw_towers").contains("Actors.draw_towers(self)"), "HUD передаёт отрисовку башен")
	ok(_func_body(src,"_draw_enemies").contains("Actors.draw_enemies(self)"), "HUD передаёт отрисовку врагов")
	var actors := _read("res://scripts/ui/board_actors.gd").replace("static func ","func ")
	var tw := _func_body(actors, "draw_towers")
	var en := _func_body(actors, "draw_enemies")
	ok(tw.contains("ActorArt."), "_draw_towers использует данные силуэтов")
	ok(en.contains("ActorArt."), "_draw_enemies использует данные силуэтов")
	ok(en.contains("ActorArt.enemy_hp_rect"), "_draw_enemies ставит HP по геометрии тела")
	ok(en.contains("ActorArt.enemy_rect") and en.contains("rim_modulate"),
		"_draw_enemies рисует тело по bbox и контур силуэта")
	ok(tw.contains("Parts.shadow("), "_draw_towers рисует контактную тень")
	ok(tw.contains("tower_glow"), "_draw_towers рисует свет фракции на основании")

	print("\nactor_art: PASS=%d FAIL=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text()
	f.close()
	return s


## Тело функции верхнего уровня: от `func NAME(` до следующего `func ` на нулевой
## колонке. Нужен, чтобы гейт смотрел именно в _draw_towers/_draw_enemies.
func _func_body(src: String, name: String) -> String:
	var start := src.find("func " + name + "(")
	if start < 0:
		return ""
	var nxt := src.find("\nfunc ", start + 1)
	return src.substr(start, (nxt - start) if nxt > start else -1)
