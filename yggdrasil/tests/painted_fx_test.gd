extends SceneTree
## S7 · Рисованная анимация атак: атласы, очередь событий и геометрия.
##
## Проверяет ровно то, что видит игрок:
##   * оба атласа на месте, 4x4, нарезка по round(i*1254/4), кадры не пустые;
##   * настоящие sim.shots (ttl 0.09) ловятся ОДИН раз на событие: повторный
##     кадр того же выстрела не плодит анимацию, а исчезновение из sim.shots
##     не убивает уже начатую анимацию;
##   * очередь ограничена, пауза замораживает, смена матча сбрасывает;
##   * ракета летит 0.20-0.30 с дугой с ориентацией по касательной, затем
##     вспышка/дым 0.28 с; щупальце закреплено основанием у башни, повёрнуто
##     к реальной цели, растянуто и возвращается за ~0.45 с;
##   * зоны рисуются текстурой реального радиуса (огонь — тёплый оттенок);
##   * HUD больше не рисует старую геометрию для заменённых видов.

const Sim := preload("res://scripts/sim.gd")
const Hud := preload("res://scripts/hud.gd")
const PFX := preload("res://scripts/ui/painted_fx.gd")

const PAINTED: Array = ["rocket", "tentacles", "turret", "poison", "fire", "cold", "curse"]
const LEGACY: Array = ["electric", "portal", "resonance", "seeds", "roots", "recipe_roots"]

var _pass: int = 0
var _fail: int = 0
var _out: String = ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--out="):
			_out = String(a).substr(6)
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _shot(kind: String, from: Vector2 = Vector2(2.0, 2.0), to: Vector2 = Vector2(5.0, 2.0),
		radius: float = 0.0) -> Dictionary:
	var s: Dictionary = {"from": from, "to": to, "kind": kind, "ttl": Sim.SHOT_TTL}
	if radius > 0.0:
		s["radius"] = radius
	return s


func _run() -> void:
	(root as Window).size = Vector2i(960, 540)
	test_atlas_layout()
	test_frame_cache()
	test_observe_once()
	test_survives_expiry()
	test_queue_cap()
	test_pause_and_reset()
	test_flight_geometry()
	test_rocket_timeline()
	test_tentacle_timeline()
	test_kind_mapping()
	test_zones()
	test_reduced()
	test_hud_wiring()
	if _out != "":
		await _capture(_out)
	print("painted_fx_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## --- 1. атласы: оба файла, 4x4, нарезка по round(i*1254/4) -------------------
func test_atlas_layout() -> void:
	for book in [PFX.FLIGHT, PFX.LASH]:
		var img: Image = PFX.image(book)
		ok(img != null and not img.is_empty(), "%s.png прочитан с диска (Image.load_from_file)" % book)
		if img == null:
			continue
		ok(img.get_width() == 1254 and img.get_height() == 1254,
			"%s: размер 1254x1254 (получено %dx%d)" % [book, img.get_width(), img.get_height()])
		ok(PFX.EDGES.size() == 5, "границы кадров объявлены")
		ok(int(PFX.EDGES[1]) == 314 and int(PFX.EDGES[2]) == 627
			and int(PFX.EDGES[3]) == 941 and int(PFX.EDGES[4]) == 1254,
			"нарезка по round(i*1254/4): %s" % str(PFX.EDGES))
		var visible := 0
		for row in range(4):
			for col in range(4):
				var part: Image = PFX.slice(book, row, col)
				ok(part != null, "%s: кадр %d/%d вырезан" % [book, row, col])
				if part == null:
					continue
				var w: int = int(PFX.EDGES[col + 1]) - int(PFX.EDGES[col])
				var h: int = int(PFX.EDGES[row + 1]) - int(PFX.EDGES[row])
				ok(part.get_width() == w and part.get_height() == h,
					"%s: кадр %d/%d размером %dx%d" % [book, row, col, w, h])
				if _opaque_ratio(part) > 0.005:
					visible += 1
		ok(visible == 16, "%s: все 16 кадров содержат видимый рисунок (%d)" % [book, visible])
		# Ряды — разные анимации: один и тот же столбец в разных рядах различается.
		var base: int = _digest(PFX.slice(book, 0, 0))
		var distinct := true
		for row in range(1, 4):
			if _digest(PFX.slice(book, row, 0)) == base:
				distinct = false
		ok(distinct, "%s: ряды — разные анимации" % book)


## Устойчивая сводка пикселей кадра (без встроенного hash у PackedByteArray).
func _digest(img: Image) -> int:
	var h: int = 0
	var step: int = maxi(1, img.get_width() / 32)
	for y in range(0, img.get_height(), step):
		for x in range(0, img.get_width(), step):
			var c: Color = img.get_pixel(x, y)
			h = int((h * 131 + int(c.r * 255.0) * 7 + int(c.g * 255.0) * 13
				+ int(c.b * 255.0) * 29 + int(c.a * 255.0) * 37) % 1000000007)
	return h


func _opaque_ratio(img: Image) -> float:
	var n: int = 0
	var tot: int = 0
	for y in range(0, img.get_height(), 5):
		for x in range(0, img.get_width(), 5):
			tot += 1
			if img.get_pixel(x, y).a >= 0.25:
				n += 1
	return float(n) / float(maxi(1, tot))


## --- 2. кэш текстур: один кадр — одна текстура ------------------------------
func test_frame_cache() -> void:
	var a: Texture2D = PFX.frame_texture(PFX.FLIGHT, PFX.R_ROCKET, 0)
	var b: Texture2D = PFX.frame_texture(PFX.FLIGHT, PFX.R_ROCKET, 0)
	ok(a != null and a == b, "кадр атласа кэшируется (одна текстура на кадр)")
	ok(a != null and a.get_width() == int(PFX.EDGES[1]) - int(PFX.EDGES[0]),
		"текстура кадра имеет ширину кадра")


## --- 3. один выстрел ловится один раз --------------------------------------
func test_observe_once() -> void:
	var fx = PFX.new()
	for tick in 20:
		fx.advance(1.0/60)
		fx.observe([_shot("laser",Vector2(2,2),Vector2(3+tick*0.05,3))])
	ok(fx.events.size()==1, "движущаяся цель не размножает лучи")
	ok(fx.events[0].to.is_equal_approx(Vector2(3.95,3)), "луч ведёт текущую цель")
	fx.advance(0.2)
	ok(fx.events.is_empty(), "луч гаснет после потери цели")
	for kind in PFX.PROJECTILE_SIZE:
		fx.observe([_shot(kind)])
		var ev = fx.events.back()
		ev.age = ev.flight * 0.5
		ok(fx.flight_pose(ev,{"cell":64}).pos.is_equal_approx(Vector2(224,128)),kind+" · прямой полёт")
		ok(fx.draw_list({"cell":64}).back().size.x <= 34,kind+" · размер")
	fx.reset()
	var shots: Array = [_shot("rocket")]
	var cell := {"cell": 64.0, "origin": Vector2.ZERO, "max_shots": 64}
	ok(fx.observe(shots, cell) == 1, "новый выстрел создаёт одно событие")
	# Тот же выстрел живёт в sim.shots несколько кадров (ttl 0.09) — дублей нет.
	for i in range(5):
		fx.advance(1.0 / 60.0)
		ok(fx.observe(shots, cell) == 0, "повторный кадр того же выстрела не дублируется")
	ok(fx.events.size() == 1, "в очереди ровно одно событие (%d)" % fx.events.size())
	# Два щупальца из одной башни в один кадр (area-атака) — тоже одно событие.
	var lash: Array = [_shot("tentacles", Vector2(3, 3), Vector2(3, 3)),
		_shot("tentacles", Vector2(3, 3), Vector2(3, 3))]
	var fx2 = PFX.new()
	fx2.observe(lash, cell)
	ok(fx2.events.size() == 1,
		"атака по площади не штампует несколько щупалец из одной точки (%d)" % fx2.events.size())
	# Новый выстрел после паузы в окне дедупликации — уже новое событие.
	fx.reset()
	fx.observe(shots, cell)
	fx.advance(0.4)
	ok(fx.observe(shots, cell) == 1, "следующая атака той же башни — новое событие")


## --- 4. анимация переживает исчезновение события из sim.shots ---------------
func test_survives_expiry() -> void:
	var fx = PFX.new()
	var cell := {"cell": 64.0, "origin": Vector2.ZERO, "max_shots": 64}
	fx.observe([_shot("rocket")], cell)
	# sim удалил событие на следующем шаге (ttl истёк) — анимация продолжается.
	ok(fx.observe([], cell) == 0, "пустой sim.shots не создаёт событий")
	var life: float = float(fx.events[0]["life"])
	fx.advance(life * 0.5)
	ok(fx.events.size() == 1, "анимация живёт после исчезновения события (%.2f c)" % life)
	ok(fx.draw_list(cell).size() > 0, "полёт ракеты виден в середине жизни")
	fx.advance(life)
	ok(fx.events.is_empty(), "по истечении жизни событие снимается")


## --- 5. очередь ограничена --------------------------------------------------
func test_queue_cap() -> void:
	var fx = PFX.new()
	var cell := {"cell": 48.0, "origin": Vector2.ZERO, "max_shots": 200}
	for i in range(200):
		fx.observe([_shot("turret", Vector2(float(i % 20), 1.0), Vector2(float(i % 20), 6.0))], cell)
		fx.advance(0.02)
	ok(fx.events.size() <= PFX.MAX_EVENTS,
		"очередь ограничена (%d <= %d)" % [fx.events.size(), PFX.MAX_EVENTS])
	var draws: Array = fx.draw_list(cell)
	ok(draws.size() <= PFX.MAX_EVENTS * 3, "кадр ограничен по числу спрайтов (%d)" % draws.size())


## --- 6. пауза замораживает, смена матча сбрасывает ---------------------------
func test_pause_and_reset() -> void:
	var s := Sim.new()
	s.material = 100000
	var hud: Control = _hud(s)
	# Реальный бой, чтобы в очереди появились настоящие события.
	var path: Array = s.path
	var pc: Vector2i = path[mini(3, path.size() - 2)]
	for off in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		if s.build(pc + (off as Vector2i), "turret"):
			break
	s.start_wave()
	var guard := 0
	while hud._painted_fx.events.is_empty() and guard < 900:
		s.step(1.0 / 60.0)
		hud._tick_painted(1.0 / 60.0)
		guard += 1
	ok(not hud._painted_fx.events.is_empty(), "HUD ловит настоящие sim.shots в бою")
	if hud._painted_fx.events.is_empty():
		hud.queue_free()
		return
	var age_before: float = float(hud._painted_fx.events[0]["age"])
	var clock_before: float = float(hud._painted_fx.clock)
	s.paused = true
	for i in range(10):
		hud._tick_painted(1.0 / 60.0)
	ok(is_equal_approx(float(hud._painted_fx.clock), clock_before),
		"на паузе часы анимации стоят")
	ok(is_equal_approx(float(hud._painted_fx.events[0]["age"]), age_before),
		"на паузе кадр эффекта не меняется")
	s.paused = false
	hud._tick_painted(1.0 / 60.0)
	ok(float(hud._painted_fx.clock) > clock_before, "после паузы анимация продолжается")
	# Сброс матча: sim.reset() переводит фазу в prep — эффекты снимаются.
	s.reset()
	hud._tick_painted(1.0 / 60.0)
	ok(hud._painted_fx.events.is_empty(), "смена матча сбрасывает очередь эффектов")
	hud.queue_free()


## --- 7. геометрия полёта: дуга и касательная --------------------------------
func test_flight_geometry() -> void:
	var fx = PFX.new()
	var cell := {"cell": 64.0, "origin": Vector2.ZERO, "max_shots": 64}
	fx.observe([_shot("rocket", Vector2(2, 2), Vector2(6, 2))], cell)
	var ev: Dictionary = fx.events[0]
	var a: Vector2 = Vector2(2, 2) * 64.0
	var b: Vector2 = Vector2(6, 2) * 64.0
	var p0: Dictionary = fx.flight_pose(ev, cell)
	ok(p0["pos"].distance_to(a) < 2.0, "старт полёта у башни")
	ok(absf(float(p0["angle"])) < 0.25, "в начале нос смотрит на цель (угол %.2f)" % float(p0["angle"]))
	fx.advance(PFX.FLIGHT_TIME * 0.5)
	var mid: Dictionary = fx.flight_pose(fx.events[0], cell)
	var straight: Vector2 = a.lerp(b, 0.5)
	var dev: float = (mid["pos"] as Vector2).distance_to(straight)
	ok(dev > 4.0, "середина пути идёт дугой, а не по прямой (отклонение %.1f px)" % dev)
	fx.advance(float(ev["flight"]) * 0.99 - float(fx.events[0]["age"]))
	var end: Dictionary = fx.flight_pose(fx.events[0], cell)
	ok((end["pos"] as Vector2).distance_to(b) < 6.0, "в конце полёта ракета у цели")


## --- 8. таймлайн ракеты: 0.20-0.30 с полёт, затем 0.28 с вспышка/дым --------
func test_rocket_timeline() -> void:
	var fx = PFX.new()
	var cell := {"cell": 64.0, "origin": Vector2.ZERO, "max_shots": 64}
	fx.observe([_shot("rocket", Vector2(2, 2), Vector2(3, 2))], cell)
	var ev: Dictionary = fx.events[0]
	var flight: float = float(ev["flight"])
	var boom: float = float(ev["boom"])
	ok(flight >= 0.20 and flight <= 0.30, "полёт ракеты 0.20-0.30 с (%.3f)" % flight)
	ok(is_equal_approx(boom, 0.28), "вспышка/дым ракеты 0.28 с (%.3f)" % boom)
	ok(is_equal_approx(float(ev["life"]), flight + boom), "жизнь анимации = полёт + вспышка")
	# Пламя меняется: кадры ракеты в полёте идут по порядку.
	var cols := {}
	for i in range(4):
		fx.events[0]["age"] = flight * (0.12 + 0.22 * float(i))
		var d: Dictionary = _first(fx.draw_list(cell), "rocket")
		ok(not d.is_empty(), "в полёте рисуется спрайт ракеты")
		if not d.is_empty():
			cols[int(d["row"]) * 4 + int(d["col"])] = true
	ok(cols.size() >= 3, "пламя/кадры ракеты меняются в полёте (%d разных)" % cols.size())
	# Длина ракеты 0.35-0.48 клетки.
	fx.events[0]["age"] = flight * 0.5
	var rd: Dictionary = _first(fx.draw_list(cell), "rocket")
	var size_px: float = float((rd.get("size", Vector2.ZERO) as Vector2).x)
	# Ракета в кадре занимает ~82 % ширины, поэтому видимая длина = 0.82 * кадр.
	var visible_px: float = size_px * 0.82
	ok(visible_px >= 64.0 * 0.35 and visible_px <= 64.0 * 0.48,
		"видимая длина ракеты 0.35-0.48 клетки (%.0f px)" % visible_px)
	# После полёта — вспышка/дым, и она растёт.
	fx.events[0]["age"] = flight + boom * 0.2
	var e1: Dictionary = _first(fx.draw_list(cell), "boom")
	fx.events[0]["age"] = flight + boom * 0.7
	var e2: Dictionary = _first(fx.draw_list(cell), "boom")
	ok(not e1.is_empty() and not e2.is_empty(), "после полёта рисуется вспышка/дым")
	if not e1.is_empty() and not e2.is_empty():
		ok(float((e2["size"] as Vector2).x) > float((e1["size"] as Vector2).x),
			"вспышка расширяется")
		ok(float(e1["alpha"]) >= float(e2["alpha"]), "вспышка затухает")


## --- 9. щупальце: основание у башни, поворот к цели, растяжение, возврат ----
func test_tentacle_timeline() -> void:
	var fx = PFX.new()
	var cell := {"cell": 64.0, "origin": Vector2(10.0, 20.0), "max_shots": 64}
	var from := Vector2(3.0, 4.0)
	var to := Vector2(3.0, 6.0)
	fx.observe([_shot("tentacles", from, to)], cell)
	ok(fx.events.size() == 1, "щупальце создаёт одно событие")
	var ev: Dictionary = fx.events[0]
	ok(is_equal_approx(float(ev["life"]), PFX.LASH_TIME), "щупальце живёт ~0.45 с (%.3f)" % float(ev["life"]))
	var pose: Dictionary = fx.tentacle_pose(ev, cell)
	var anchor: Vector2 = Vector2(10.0, 20.0) + from * 64.0
	ok((pose["base"] as Vector2).distance_to(anchor) < 1.0,
		"основание щупальца закреплено у башни")
	var want_angle: float = ((to - from) * 64.0).angle()
	ok(absf(angle_difference(want_angle, float(pose["angle"]))) < 0.3,
		"щупальце повёрнуто к реальной цели (%.2f vs %.2f)" % [float(pose["angle"]), want_angle])
	# Растяжение: в замахе короче, в ударе достаёт цель.
	fx.events[0]["age"] = PFX.LASH_TIME * 0.08
	var wind: Dictionary = fx.tentacle_pose(fx.events[0], cell)
	fx.events[0]["age"] = PFX.LASH_TIME * 0.45
	var hit: Dictionary = fx.tentacle_pose(fx.events[0], cell)
	var dist: float = ((to - from) * 64.0).length()
	ok(float(wind["length"]) < float(hit["length"]), "в замахе щупальце короче удара")
	ok(float(hit["length"]) >= dist * 0.9,
		"в ударе щупальце дотягивается до цели (%.0f >= %.0f)" % [float(hit["length"]), dist])
	# Всплеск в точке цели на ударе и возврат к концу.
	fx.events[0]["age"] = PFX.LASH_TIME * 0.55
	var splash: Dictionary = _first(fx.draw_list(cell), "splash")
	ok(not splash.is_empty(), "на ударе есть всплеск у цели")
	if not splash.is_empty():
		ok((splash["center"] as Vector2).distance_to(Vector2(10.0, 20.0) + to * 64.0) < 64.0,
			"всплеск стоит в точке попадания")
	fx.events[0]["age"] = PFX.LASH_TIME * 0.95
	var back: Dictionary = fx.tentacle_pose(fx.events[0], cell)
	ok(float(back["length"]) < float(hit["length"]), "к концу щупальце возвращается")


## --- 10. раскладка видов: у каждого свой источник/удар ----------------------
func test_kind_mapping() -> void:
	for kind in PAINTED:
		ok(PFX.is_painted(kind), "%s рисуется текстурной анимацией" % kind)
	for kind in LEGACY:
		ok(not PFX.is_painted(kind), "%s сохраняет старый спец-эффект" % kind)
	ok(PFX.is_stream("laser"), "лазер — непрерывный источник (стрим)")
	ok(not PFX.is_stream("rocket"), "ракета — разовое событие")
	var cell := {"cell": 64.0, "origin": Vector2.ZERO, "max_shots": 64}
	var seen := {}
	for kind in PAINTED:
		var fx = PFX.new()
		fx.observe([_shot(kind, Vector2(2, 2), Vector2(4, 2))], cell)
		ok(fx.events.size() == 1, "%s: одно событие" % kind)
		if fx.events.is_empty():
			continue
		fx.events[0]["age"] = float(fx.events[0]["life"]) * 0.45
		var d: Array = fx.draw_list(cell)
		ok(d.size() > 0, "%s: в середине анимации есть спрайт" % kind)
		for p in d:
			seen["%s:%d" % [String(p["book"]), int(p["row"])]] = true
	ok(seen.size() >= 5, "виды используют разные ряды атласов (%d)" % seen.size())


## --- 11. зоны: реальный радиус и тёплый оттенок огня ------------------------
func test_zones() -> void:
	var towers := {Vector2i(2, 2): {"id": "fire"}}
	var z: Dictionary = {"pos": Vector2(2.0, 2.0), "radius": 1.4, "ttl": 2.0,
		"dps": 3.0, "cell": Vector2i(2, 2), "recipe": false}
	var fzz = PFX.new()
	var v: Dictionary = fzz.zone_visual(z, towers, 64.0, Vector2.ZERO, 0.35, false)
	ok(not v.is_empty(), "зона огня получает текстуру")
	var size_px: float = float((v["size"] as Vector2).x)
	ok(is_equal_approx(size_px, 2.0 * 1.4 * 64.0), "зона рисуется реального радиуса (%.0f px)" % size_px)
	var tint: Color = v["tint"]
	ok(tint.r > tint.b and tint.r >= tint.g, "у огня тёплый оттенок (%s)" % str(tint))
	var zr: Dictionary = {"pos": Vector2(2.0, 2.0), "radius": 1.2, "ttl": 2.0,
		"dps": 2.0, "cell": Vector2i(2, 2), "recipe": false}
	var vr: Dictionary = fzz.zone_visual(zr, {Vector2i(2, 2): {"id": "roots"}}, 64.0, Vector2.ZERO, 0.35, false)
	ok(not vr.is_empty(), "зона корней получает текстуру")
	ok(vr.rooted, "корни отрисовываются единой сетью")
	zr.lifetime = 4.0
	for left in [4.0,3.94,3.0,1.0,0.06,0.0]:
		zr.ttl = left
		var footprint := fzz.zone_visual(zr,{Vector2i(2,2):{"id":"roots"}},64.0,Vector2.ZERO,4.0-left)
		if left>=3.94 or left<=0.06:
			ok(footprint.alpha<0.1,"плавное появление и угасание корней")
		else:
			ok(is_equal_approx(footprint.alpha,1.0),"устойчивая яркость между атаками")
	var tr: Color = vr["tint"]
	ok(tr.g > tr.r and tr.g > tr.b, "корни — зелёная аура (%s)" % str(tr))
	var zp: Dictionary = {"pos": Vector2(2.0, 2.0), "radius": 1.6, "ttl": 2.0,
		"dps": 2.0, "cell": Vector2i(2, 2), "recipe": true}
	var vp: Dictionary = fzz.zone_visual(zp, {}, 64.0, Vector2.ZERO, 0.35, false)
	ok(not vp.is_empty(), "руническая аура действующей поддержки (рецепт) рисуется")
	var tp: Color = vp["tint"]
	ok(tp.g > tp.r and tp.g > tp.b, "аура поддержки зелёно-бирюзовая (%s)" % str(tp))
	var cols := {}
	for i in range(12):
		var vv: Dictionary = fzz.zone_visual(z, towers, 64.0, Vector2.ZERO, 0.35 + 0.1 * float(i), false)
		cols[int(vv["col"])] = true
	ok(cols.size() >= 2, "аура зоны анимируется (кадры меняются)")


## --- 12. reduced-режим: эффект остаётся, но проще ---------------------------
func test_reduced() -> void:
	var fx = PFX.new()
	var cell := {"cell": 64.0, "origin": Vector2.ZERO, "max_shots": 64}
	fx.observe([_shot("rocket", Vector2(2, 2), Vector2(4, 2))], cell)
	fx.advance(PFX.FLIGHT_TIME + 0.12)
	var normal: Array = fx.draw_list(cell)
	var red: Array = fx.draw_list({"cell": 64.0, "origin": Vector2.ZERO,
		"max_shots": 64, "reduced": true})
	ok(red.size() > 0, "reduced-режим сохраняет сам эффект")
	ok(red.size() <= normal.size(), "reduced-режим не рисует лишнего (%d <= %d)" % [red.size(), normal.size()])


## --- 13. HUD: текстуры вместо старой геометрии, HP поверх --------------------
func test_hud_wiring() -> void:
	var s := Sim.new()
	var hud: Control = _hud(s)
	for kind in PAINTED:
		ok(bool(hud._painted_kind(kind)), "HUD знает, что %s рисуется текстурой" % kind)
		ok(not bool(hud._should_draw_legacy_marker({"kind": kind, "from": Vector2.ZERO, "to": Vector2.ONE})),
			"HUD не рисует старую геометрию для %s" % kind)
	for kind in ["roots","recipe_roots"]:
		ok(not hud._should_draw_legacy_marker({"kind":kind}),"без вспышки при обновлении корней")
	ok(bool(hud._should_draw_legacy_marker({"kind": "portal", "from": Vector2.ZERO, "to": Vector2.ONE})),
		"HUD сохраняет старый спец-эффект портала")
	ok(bool(hud._should_draw_legacy_marker({"kind": "resonance", "from": Vector2.ZERO, "to": Vector2.ONE})),
		"HUD сохраняет особый эффект резонансного лазера")
	ok(hud.has_method("_draw_painted_fx"), "HUD объявляет слой рисованных анимаций")
	ok(hud.has_method("_draw_painted_zones"), "HUD объявляет рисованные зоны")
	# Порядок слоёв: эффекты поверх врагов, HP поверх эффектов, полосы сверху.
	var f := FileAccess.open("res://scripts/hud.gd", FileAccess.READ)
	ok(f != null, "hud.gd читается")
	if f != null:
		var src := f.get_as_text()
		f.close()
		var i_enemy := src.find("\n\t\t_draw_enemies()")
		var i_shots := src.find("\n\t\t_draw_shots()")
		var i_hp := src.find("\n\t\t_draw_enemy_hp_over_fx()")
		var i_bars := src.find("\n\t\t_draw_bars(")
		if i_bars < 0:
			i_bars = src.find("\n\t_draw_bars(")
		ok(i_enemy > 0 and i_shots > i_enemy, "эффекты атак остаются поверх врагов")
		ok(i_hp > i_shots, "HP врагов перерисовывается поверх эффектов")
		ok(i_bars > i_hp, "полосы HUD остаются самым верхним слоем")
		ok(src.find("_draw_shot_marker(s)") < 0 or src.find("_draw_legacy_shot(s)") >= 0,
			"старый маркер вызывается только для неперекрашенных видов")
	hud.queue_free()


## --- 14. кадры работающей игры: ракета, щупальце, зоны -------------------
## Снимаем НАСТОЯЩИЕ анимации: sim.speed=0 замораживает бой, HUD не тикает сам
## (set_process(false)), поэтому фазы задаёт _painted_seek по живым событиям.
func _capture(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	await _settle(6)
	var hud = game.hud
	var s = game.sim
	s.speed = 0
	s.material = 100000
	hud.set_reduced_effects(false)
	hud.set_process(false)
	await _shoot_kind(hud, s, "rocket", out_dir, ["rocket_windup", "rocket_flight", "rocket_boom", "rocket_smoke"],
		[0.12, 0.40, 0.62, 0.88])
	await _shoot_kind(hud, s, "tentacles", out_dir, ["lash_windup", "lash_strike", "lash_splash"],
		[0.10, 0.45, 0.62])
	await _shoot_kind(hud, s, "fire", out_dir, ["fire_flight", "fire_zone"], [0.30, 0.75])
	await _shoot_kind(hud, s, "cold", out_dir, ["cold_impact"], [0.80])
	s.speed = 1


## Один вид: ставим башню у дороги, ждём РЕАЛЬНОЕ событие sim.shots, затем снимаем
## заданные доли жизни анимации.
func _shoot_kind(hud, s, kind: String, out_dir: String, names: Array, fracs: Array) -> void:
	hud._painted_fx.reset()
	var path: Array = s.path
	var placed := false
	for i in range(2, path.size() - 2):
		var pc: Vector2i = path[i]
		for off in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			if s.build(pc + (off as Vector2i), kind):
				placed = true
				break
		if placed:
			break
	if not placed:
		ok(false, "не удалось поставить башню %s для съёмки" % kind)
		return
	if s.enemies.is_empty():
		s.start_wave()
	var guard := 0
	while hud._painted_fx.events.is_empty() and guard < 1200:
		s.step(1.0 / 60.0)
		hud._tick_painted(1.0 / 60.0)
		guard += 1
	ok(not hud._painted_fx.events.is_empty(), "съёмка %s: поймано реальное событие атаки" % kind)
	if hud._painted_fx.events.is_empty():
		return
	for i in range(mini(names.size(), fracs.size())):
		hud._painted_seek(float(fracs[i]))
		hud.queue_redraw()
		await _save_frame("%s/%s" % [out_dir, String(names[i])])


func _settle(n: int) -> void:
	for i in range(n):
		await process_frame


func _save_frame(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	var path := "%s.png" % name
	if img.save_png(path) != OK:
		printerr("screenshot failed: ", name)
		return
	print("shot: ", path)


func _hud(s) -> Control:
	var holder := Control.new()
	holder.size = Vector2(960, 540)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	holder.add_child(hud)
	hud.bind(s)
	return hud


func _first(draws: Array, tag: String) -> Dictionary:
	for d in draws:
		if String(d.get("tag", "")) == tag:
			return d
	return {}
