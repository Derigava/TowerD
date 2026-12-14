extends SceneTree
## S6 · Анимация атак и частицы — независимый тест.
## Проверяет контракт scripts/ui/attack_fx.gd (фазы, семейства, насыщение, reduced,
## исчезновение, неизменность sim, детерминизм) и то, как HUD его использует.
## Графический режим (сохраняет кадры фаз одной атаки и плотного залпа):
##   godot --audio-driver Dummy --path . -s tests/attack_fx_test.gd -- --out=<dir>
## Без --out тест работает headless и только проверяет числа/примитивы.

const Sim := preload("res://scripts/sim.gd")
const Hud := preload("res://scripts/hud.gd")
const FX := preload("res://scripts/ui/attack_fx.gd")

## Все виды событий, которые РЕАЛЬНО пишет sim.shots (M1 атакующие, M2 атакующие,
## портал временной петли, рецептный росток корней и резонансный лазер).
const REAL_KINDS: Array = ["turret", "laser", "tentacles", "poison", "rocket",
	"curse", "fire", "cold", "electric", "roots", "seeds", "portal",
	"recipe_roots", "resonance"]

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


func _shot(kind: String, frac: float = 0.5, radius: float = 0.0,
		from: Vector2 = Vector2(2.0, 2.0), to: Vector2 = Vector2(6.0, 2.0)) -> Dictionary:
	var s: Dictionary = {"from": from, "to": to, "kind": kind,
		"ttl": FX.DEFAULT_TTL * (1.0 - frac)}
	if radius > 0.0:
		s["radius"] = radius
	return s


func _count(prims: Array, key: String, value = null) -> int:
	var n: int = 0
	for p in prims:
		if not (p is Dictionary):
			continue
		if not p.has(key):
			continue
		if value == null or p[key] == value:
			n += 1
	return n


func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	test_family_map()
	test_phase_envelope()
	test_phase_geometry()
	test_families_visual()
	test_no_fake_attacks()
	test_saturation()
	test_reduced()
	test_deterministic_and_sim_untouched()
	await test_disappear_and_pause()
	test_real_battle_covers_families()
	test_hud_wiring()
	test_tower_glow_and_moving_core()
	test_no_static_line_for_turret()
	test_impact_beyond_silhouette()
	test_draw_layer_order()
	test_build_performance_1000()
	if _out != "":
		await _capture(_out)
	print("attack_fx_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## --- 1. семейства: реальные виды раскладываются по различимым группам ----------
func test_family_map() -> void:
	var want := {
		"turret": "queue", "tentacles": "queue",
		"laser": "laser", "rocket": "rocket",
		"fire": "elemental_fire", "cold": "elemental_cold",
		"electric": "elemental_electric",
		"poison": "poison", "seeds": "poison",
		"curse": "magic", "portal": "portal",
		"roots": "roots", "recipe_roots": "roots",
		"resonance": "resonance",
	}
	for kind in REAL_KINDS:
		var fam := FX.family(String(kind))
		ok(want.has(kind), "каждый реальный вид описан в ожиданиях теста: %s" % kind)
		ok(fam == String(want.get(kind, "")),
			"%s -> %s (получено %s)" % [kind, str(want.get(kind, "")), fam])
		ok(fam != "fallback", "реальный вид %s не уходит в fallback" % kind)
	# неизвестный вид остаётся безопасным fallback, а не выдуманной атакой
	ok(FX.family("mystery") == "fallback", "неизвестный вид -> fallback")
	# группы, которые карточка требует различать, действительно различаются
	var groups := ["queue", "laser", "rocket", "elemental_fire", "elemental_cold",
		"elemental_electric", "poison", "magic", "portal"]
	ok(groups.size() == _uniq(groups).size(), "требуемые группы уникальны")


func _uniq(a: Array) -> Array:
	var out: Array = []
	for v in a:
		if not out.has(v):
			out.append(v)
	return out


## --- 2. фазы по возрасту ttl ---------------------------------------------------
func test_phase_envelope() -> void:
	var e0: Dictionary = FX.envelope(0.0)
	var e5: Dictionary = FX.envelope(0.5)
	var e9: Dictionary = FX.envelope(0.95)
	var e1: Dictionary = FX.envelope(1.0)
	ok(float(e0["impulse"]) > 0.9, "в начале атаки импульс башни ярок")
	ok(float(e0["impact"]) < 0.01, "в начале атаки искр в точке попадания нет")
	ok(float(e0["trail"]) < 0.5, "в начале атаки следа почти нет")
	ok(float(e5["impulse"]) < 0.01, "к середине импульс погас")
	ok(float(e5["trail"]) > 0.3, "к середине виден направленный след")
	ok(float(e9["impact"]) > 0.2, "к концу появляются искры попадания")
	ok(float(e1["impulse"]) < 0.01 and float(e1["trail"]) < 0.01 and float(e1["impact"]) < 0.01,
		"на границе ttl=0 эффект полностью гаснет (без мигания)")
	# монотонность: импульс только убывает, искры только нарастают до конца
	var prev_imp := 2.0
	var prev_imp_hit := 0.0
	for i in range(0, 101):
		var f := float(i) / 100.0
		var en: Dictionary = FX.envelope(f)
		ok(float(en["impulse"]) <= prev_imp + 0.0001, "импульс не нарастает заново (frac %.2f)" % f)
		prev_imp = float(en["impulse"])
		if f <= 0.84:
			ok(float(en["impact"]) >= prev_imp_hit - 0.0001,
				"искры нарастают до пика (frac %.2f)" % f)
			prev_imp_hit = float(en["impact"])
	ok(FX.phase_of(0.05) == "impulse", "фаза начала = impulse")
	ok(FX.phase_of(0.3) == "trail", "средняя фаза = trail")
	ok(FX.phase_of(0.95) == "impact", "поздняя фаза = impact")


## --- 3. геометрия фаз: импульс у башни, след в середине, искры на попадании -----
func test_phase_geometry() -> void:
	var opts := {"cell": 64.0, "origin": Vector2(10.0, 20.0), "ttl_max": FX.DEFAULT_TTL}
	var early: Array = FX.build([_shot("turret", 0.05)], opts)
	var mid: Array = FX.build([_shot("turret", 0.35)], opts)
	var late: Array = FX.build([_shot("turret", 0.95)], opts)
	ok(early.size() > 0 and mid.size() > 0 and late.size() > 0, "все три фазы дают примитивы")
	ok(_count(early, "tag", "pulse") >= 1, "ранняя фаза рисует импульс")
	ok(_count(early, "tag", "impact") == 0, "ранняя фаза не рисует искры")
	ok(_count(late, "tag", "impact") >= 1, "поздняя фаза рисует искры попадания")
	ok(_count(late, "tag", "pulse") == 0, "поздняя фаза не рисует импульс")
	ok(_count(mid, "tag", "trail") >= 1, "средняя фаза рисует след")
	# импульс стоит у башни (from), искры — у точки попадания (to)
	var from_s := Vector2(10.0, 20.0) + Vector2(2.0, 2.0) * 64.0
	var to_s := Vector2(10.0, 20.0) + Vector2(6.0, 2.0) * 64.0
	for p in early:
		if String(p.get("tag", "")) == "pulse":
			var pp: Vector2 = p.get("p", p.get("a", Vector2.ZERO))
			ok(pp.distance_to(from_s) < 64.0, "импульс у верхушки атакующей башни")
	for p in late:
		if String(p.get("tag", "")) == "impact":
			var pp2: Vector2 = p.get("p", p.get("a", Vector2.ZERO))
			ok(pp2.distance_to(to_s) < 64.0, "искры в точке попадания")


## --- 4. разные семейства выглядят по-разному -----------------------------------
func test_families_visual() -> void:
	var opts := {"cell": 64.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL}
	var sig: Dictionary = {}
	for kind in REAL_KINDS:
		var prims: Array = FX.build([_shot(String(kind), 0.6, 1.2)], opts)
		ok(prims.size() > 0, "%s даёт примитивы" % kind)
		var types: Array = []
		for p in prims:
			types.append(String(p.get("t", "")))
		sig[kind] = ",".join(_uniq(types))
	var groups := {
		"queue": "turret", "laser": "laser", "rocket": "rocket",
		"elemental_fire": "fire", "elemental_cold": "cold",
		"elemental_electric": "electric", "poison": "poison",
		"magic": "curse", "portal": "portal",
	}
	var seen: Array = []
	for g in groups.keys():
		var k := String(groups[g])
		var s := String(sig.get(k, ""))
		ok(s != "", "у семейства %s есть геометрия (%s)" % [g, k])
		if not seen.has(s):
			seen.append(s)
	ok(seen.size() >= 6,
		"семейства различаются геометрией: %d уникальных подписей" % seen.size())
	# характерные признаки, по которым семейство читается
	var cold: Array = FX.build([_shot("cold", 0.6)], opts)
	var elec: Array = FX.build([_shot("electric", 0.6)], opts)
	var portal: Array = FX.build([_shot("portal", 0.6)], opts)
	var laser: Array = FX.build([_shot("laser", 0.6)], opts)
	var rocket: Array = FX.build([_shot("rocket", 0.6, 1.1)], opts)
	ok(_count(cold, "t", "tri") >= 1, "лёд = осколки (треугольники)")
	ok(_count(elec, "t", "poly") >= 1, "разряд = ломаная (poly)")
	ok(_count(portal, "dash", true) >= 1, "портал = пунктирный след")
	ok(_count(laser, "spark", true) == 0, "лазер — сплошной луч, без искр")
	ok(_count(rocket, "tag", "impact") >= 1, "ракета даёт вспышку попадания")
	# радиус из события (только если sim его реально передал) уважается
	var big: Array = FX.build([_shot("rocket", 0.8, 3.0)], opts)
	var small: Array = FX.build([_shot("rocket", 0.8, 0.6)], opts)
	var rb: float = _max_ring(big)
	var rs: float = _max_ring(small)
	ok(rb > rs, "радиус события увеличивает кольцо попадания (%.1f > %.1f)" % [rb, rs])


func _pulse_anchors(prims: Array) -> Dictionary:
	var seen := {}
	for p in prims:
		if String(p.get("tag", "")) != "pulse":
			continue
		var at: Vector2 = p.get("p", p.get("a", Vector2.ZERO))
		seen["%.1f,%.1f" % [at.x, at.y]] = true
	return seen


func _max_ring(prims: Array) -> float:
	var m: float = 0.0
	for p in prims:
		if String(p.get("t", "")) == "ring":
			m = maxf(m, float(p.get("r", 0.0)))
	return m


## --- 5. никаких фиктивных атак ------------------------------------------------
func test_no_fake_attacks() -> void:
	var opts := {"cell": 64.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL}
	ok(FX.build([], opts).is_empty(), "нет событий — нет эффектов")
	var dead: Array = [_shot("turret", 0.5)]
	dead[0]["ttl"] = 0.0
	ok(FX.build(dead, opts).is_empty(), "просроченное событие (ttl=0) не рисуется")
	ok(FX.build([{"from": Vector2.ZERO, "to": Vector2.ONE, "ttl": FX.DEFAULT_TTL}],
		opts).size() > 0, "событие без kind безопасно рисуется как fallback")
	var two: Array = [_shot("turret", 0.05, 0.0, Vector2(1, 1), Vector2(3, 1)),
		_shot("laser", 0.05, 0.0, Vector2(2, 4), Vector2(5, 4))]
	var prims: Array = FX.build(two, opts)
	ok(_pulse_anchors(prims).size() == 2, "один импульс на одно реальное событие")
	ok(_count(prims, "tag", "pulse") > 0 and _count(prims, "tag", "impact") == 0,
		"эффекты появляются только из переданных событий")


## --- 6. насыщение: ограничены и примитивы, и частицы --------------------------
func test_saturation() -> void:
	var many: Array = []
	for i in range(300):
		var kind := String(REAL_KINDS[i % REAL_KINDS.size()])
		many.append(_shot(kind, float(i % 10) / 11.0, 1.0,
			Vector2(float(i % 15), float(i % 7)), Vector2(float((i * 3) % 15), float((i * 5) % 7))))
	var opts := {"cell": 40.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL,
		"max_shots": 64}
	var prims: Array = FX.build(many, opts)
	ok(prims.size() <= FX.MAX_PRIMITIVES,
		"примитивы ограничены: %d <= %d" % [prims.size(), FX.MAX_PRIMITIVES])
	var sparks: int = _count(prims, "spark", true)
	ok(sparks <= FX.MAX_PARTICLES, "частицы ограничены: %d <= %d" % [sparks, FX.MAX_PARTICLES])
	# MAX_SHOT_VFX-эквивалент: в кадр попадают только самые свежие события
	ok(_pulse_anchors(prims).size() <= 64, "не больше max_shots импульсов")
	var first: Array = FX.build(many, {"cell": 40.0, "origin": Vector2.ZERO,
		"ttl_max": FX.DEFAULT_TTL, "max_shots": 8, "budget": 64, "particles": 8})
	ok(first.size() <= 64, "бюджет примитивов уважается")
	ok(_count(first, "spark", true) <= 8, "бюджет частиц уважается")
	# самые свежие события в приоритете: последний shot стоит в наборе
	var last_to: Vector2 = many[many.size() - 1]["to"]
	var hit := false
	for p in first:
		var pp: Vector2 = p.get("p", p.get("a", Vector2.ZERO))
		var pb: Vector2 = p.get("p", p.get("b", p.get("a", Vector2.ZERO)))
		if pp.distance_to(last_to * 40.0) < 80.0 or pb.distance_to(last_to * 40.0) < 80.0:
			hit = true
	ok(hit, "при насыщении первыми рисуются свежие события")


## --- 7. reduced: сокращённые эффекты без частиц -------------------------------
func test_reduced() -> void:
	var shots: Array = []
	for i in range(12):
		shots.append(_shot(String(REAL_KINDS[i % REAL_KINDS.size()]), 0.7,
			1.0, Vector2(i, 1), Vector2(i + 3, 4)))
	var base := {"cell": 48.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL}
	var normal: Array = FX.build(shots, base)
	var red_opts := base.duplicate()
	red_opts["reduced"] = true
	var red: Array = FX.build(shots, red_opts)
	ok(_count(normal, "spark", true) > 0, "обычный режим содержит частицы")
	ok(_count(red, "spark", true) == 0, "сокращённый режим без частиц")
	ok(red.size() > 0, "сокращённый режим всё же показывает эффект")
	ok(red.size() < normal.size(), "сокращённый режим легче обычного")
	ok(_pulse_anchors(red).size() == _pulse_anchors(normal).size(),
		"импульс атакующей башни сохраняется и в reduced")


## --- 8. детерминизм и неизменность sim ---------------------------------------
func _battle_sim():
	var s := Sim.new()
	s.material = 100000
	var path: Array = s.path
	var kinds := ["turret", "laser", "fire", "cold", "electric", "poison", "rocket", "curse"]
	for i in range(kinds.size()):
		var pc: Vector2i = path[mini(2 + i, path.size() - 2)]
		var offsets := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
		for off in offsets:
			if s.build(pc + (off as Vector2i), String(kinds[i])):
				break
	s.start_wave()
	return s


func test_deterministic_and_sim_untouched() -> void:
	var s = _battle_sim()
	for i in range(240):
		s.step(1.0 / 60.0)
	var before_shots := var_to_str(s.shots)
	var before_enemies := var_to_str(s.enemies)
	var before_towers := var_to_str(s.towers)
	var before_material := int(s.material)
	var opts := {"cell": 40.0, "origin": Vector2(4.0, 5.0), "ttl_max": FX.DEFAULT_TTL,
		"max_shots": 64}
	var a: Array = FX.build(s.shots, opts)
	var b: Array = FX.build(s.shots, opts)
	ok(var_to_str(a) == var_to_str(b), "один и тот же кадр даёт тот же эффект (без рандома)")
	ok(var_to_str(s.shots) == before_shots, "построение эффектов не меняет sim.shots")
	ok(var_to_str(s.enemies) == before_enemies, "построение эффектов не меняет врагов")
	ok(var_to_str(s.towers) == before_towers, "построение эффектов не меняет башни")
	ok(int(s.material) == before_material, "построение эффектов не меняет баланс/материал")


## --- 9. исчезновение и пауза --------------------------------------------------
func test_disappear_and_pause() -> void:
	var s = _battle_sim()
	var guard := 0
	while s.shots.is_empty() and guard < 600:
		s.step(1.0 / 60.0)
		guard += 1
	ok(not s.shots.is_empty(), "реальный бой породил события атак")
	var opts := {"cell": 40.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL}
	# пауза: игру не двигают (game.gd не зовёт step), а эффект считается только из
	# sim.shots, без времени движка — поэтому реальные кадры не старят и не мигают.
	s.paused = true
	var ttl_before := var_to_str(s.shots)
	var p1: Array = FX.build(s.shots, opts)
	await process_frame
	await process_frame
	await process_frame
	ok(var_to_str(s.shots) == ttl_before, "на паузе события не стареют")
	ok(var_to_str(FX.build(s.shots, opts)) == var_to_str(p1), "на паузе кадр не мигает")
	# исчезновение: после истечения ttl эффектов нет
	s.paused = false
	s.step(FX.DEFAULT_TTL * 3.0)
	var left := 0
	for sh in s.shots:
		if float(sh.get("ttl", 0.0)) > 0.0:
			left += 1
	ok(left == 0, "все события истекли (ttl)")
	ok(FX.build(s.shots, opts).is_empty(), "исчезнувшие события не рисуются")


## --- 10. семейства из реального боя ------------------------------------------
func test_real_battle_covers_families() -> void:
	var s = _battle_sim()
	var kinds := {}
	var fams := {}
	var guard := 0
	while guard < 900:
		s.step(1.0 / 60.0)
		guard += 1
		if not s.shots.is_empty():
			for sh in s.shots:
				var k := String(sh.get("kind", ""))
				if k == "":
					continue
				kinds[k] = true
				fams[FX.family(k)] = true
		if kinds.size() >= 3:
			break
	for k in kinds.keys():
		ok(REAL_KINDS.has(k), "семейство берётся из реально существующего события: %s" % k)
	ok(kinds.size() >= 3, "в бою реально появились разные виды атак: %s" % str(kinds.keys()))
	ok(fams.size() >= 2, "разные атаки дают разные семейства: %s" % str(fams.keys()))
	var prims: Array = FX.build(s.shots, {"cell": 40.0, "origin": Vector2.ZERO,
		"ttl_max": FX.DEFAULT_TTL})
	ok(prims.size() > 0, "живой кадр боя даёт эффекты")


## --- 11. связка с HUD ---------------------------------------------------------
func test_hud_wiring() -> void:
	var s = _battle_sim()
	for i in range(120):
		s.step(1.0 / 60.0)
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	holder.add_child(hud)
	hud.bind(s)
	var prims: Array = hud._shot_fx_primitives(s.shots)
	ok(prims.size() > 0, "HUD строит эффекты из sim.shots")
	ok(hud.MAX_SHOT_VFX >= 1, "лимит MAX_SHOT_VFX сохранён")
	var v: Dictionary = hud._shot_visual({"kind": "resonance", "from": Vector2.ZERO, "to": Vector2.ZERO})
	ok(String(v.get("style", "")) == "resonance", "старые особые маркеры (_shot_visual) сохранены")
	ok(is_equal_approx(hud._shot_ttl_max(), sim_shot_ttl(s)),
		"порог ttl берётся из sim.SHOT_TTL (%.3f)" % hud._shot_ttl_max())
	hud.set_reduced_effects(true)
	var red: Array = hud._shot_fx_primitives(s.shots)
	ok(_count(red, "spark", true) == 0, "HUD в reduced-режиме не рисует частицы")
	ok(red.size() > 0, "HUD в reduced-режиме оставляет сокращённый эффект")
	hud.set_reduced_effects(false)
	hud.queue_free()
	holder.queue_free()


func sim_shot_ttl(s) -> float:
	if s == null:
		return FX.DEFAULT_TTL
	var sc = s.get_script()
	if sc != null and sc.has_method("get_script_constant_map"):
		var map: Dictionary = sc.get_script_constant_map()
		if map.has("SHOT_TTL"):
			return float(map["SHOT_TTL"])
	return FX.DEFAULT_TTL


## --- 12. S6: сияние на вершине башни и яркое подвижное ядро ----------------
func _first_pos(prims: Array, tag: String) -> Vector2:
	for p in prims:
		if String(p.get("tag", "")) == tag:
			return p.get("p", p.get("a", Vector2.ZERO))
	return Vector2.ZERO


func test_tower_glow_and_moving_core() -> void:
	var opts := {"cell": 64.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL}
	var from_s := Vector2(2.0, 2.0) * 64.0
	var to_s := Vector2(6.0, 2.0) * 64.0
	var early: Array = FX.build([_shot("turret", 0.05)], opts)
	var mid: Array = FX.build([_shot("turret", 0.45)], opts)
	var late: Array = FX.build([_shot("turret", 0.9)], opts)
	ok(_count(early, "tag", "glow") >= 1, "атака начинается сиянием на вершине башни")
	var glow_ok := false
	for p in early:
		if String(p.get("tag", "")) != "glow":
			continue
		var gp: Vector2 = p.get("p", p.get("a", Vector2.ZERO))
		# вершина башни — над клеткой источника, а не на дороге у её основания
		if gp.distance_to(from_s) < 64.0 and gp.y < from_s.y:
			glow_ok = true
	ok(glow_ok, "сияние стоит на вершине башни (выше источника)")
	ok(_count(early, "tag", "core") >= 1, "у вершины есть яркое ядро снаряда")
	ok(_count(mid, "tag", "core") >= 1, "ядро видно в середине пути")
	var c0 := _first_pos(early, "core")
	var c1 := _first_pos(mid, "core")
	# Подвижное ядро: два кадра отличаются положением вдоль пути, иначе это
	# статичная линия, из-за которой кадры 10 % и 50 % были одинаковыми.
	ok(c0.distance_to(from_s) < 64.0, "ядро стартует у башни (%.0f px)" % c0.distance_to(from_s))
	ok(c1.distance_to(from_s) > c0.distance_to(from_s) + 32.0,
		"ядро уходит от башни вдоль пути (%.0f -> %.0f px)" % [c0.distance_to(from_s), c1.distance_to(from_s)])
	ok(c1.distance_to(to_s) < c0.distance_to(to_s), "ядро приближается к цели")
	var c1b := c1 - from_s
	var dirv := (to_s - from_s).normalized()
	ok(c1b.dot(dirv) > 0.0, "ядро летит в сторону цели, а не мимо")
	# reduced: ядро остаётся (главный читаемый элемент), частиц нет
	var red: Array = FX.build([_shot("turret", 0.45)],
		{"cell": 64.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL, "reduced": true})
	ok(_count(red, "tag", "core") >= 1, "reduced сохраняет подвижное ядро")
	ok(_count(red, "spark", true) == 0, "reduced без частиц")


## --- 13. у обычной турели нет постоянной линии ------------------------------
func test_no_static_line_for_turret() -> void:
	var opts := {"cell": 64.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL}
	var ab := Vector2(4.0, 0.0).length() * 64.0
	for frac in [0.1, 0.3, 0.5, 0.7]:
		var prims: Array = FX.build([_shot("turret", float(frac))], opts)
		for p in prims:
			if String(p.get("t", "")) != "line":
				continue
			var a: Vector2 = p.get("a", Vector2.ZERO)
			var b: Vector2 = p.get("b", Vector2.ZERO)
			ok(a.distance_to(b) <= ab * 0.6,
				"у турели нет линии во всю длину пути (frac %.1f)" % frac)
	var s = _battle_sim()
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	holder.add_child(hud)
	hud.bind(s)
	ok(hud.has_method("_uses_static_line"), "HUD объявляет правило статической линии")
	if hud.has_method("_uses_static_line"):
		ok(not bool(hud._uses_static_line({"kind": "turret", "from": Vector2.ZERO, "to": Vector2.ONE})),
			"обычная турель без постоянной линии")
		ok(bool(hud._uses_static_line({"kind": "resonance", "from": Vector2.ZERO, "to": Vector2.ONE})),
			"резонансный лазер сохраняет свой луч")
		ok(bool(hud._uses_static_line({"kind": "portal", "from": Vector2.ZERO, "to": Vector2.ONE})),
			"портал сохраняет свой пунктир")
	hud.queue_free()
	holder.queue_free()


## --- 14. брызги попадания выходят за силуэт цели ----------------------------
func test_impact_beyond_silhouette() -> void:
	var opts := {"cell": 64.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL}
	var to_s := Vector2(6.0, 2.0) * 64.0
	var late: Array = FX.build([_shot("turret", 0.9)], opts)
	var far: float = 0.0
	var n: int = 0
	for p in late:
		if String(p.get("tag", "")) != "impact":
			continue
		if String(p.get("t", "")) != "line":
			continue
		var b: Vector2 = p.get("b", Vector2.ZERO)
		far = maxf(far, b.distance_to(to_s))
		n += 1
	ok(n >= 4, "попадание даёт несколько брызг (%d)" % n)
	ok(far >= 64.0 * 0.55, "брызги выходят за силуэт цели (%.0f px)" % far)
	# в начале фазы попадания брызг нет — они не постоянная линия
	var early: Array = FX.build([_shot("turret", 0.1)], opts)
	ok(_count(early, "spark", true) == 0, "в начале атаки брызг попадания нет")


## --- 15. порядок слоёв: эффекты поверх врагов, HP поверх эффектов -----------
func test_draw_layer_order() -> void:
	var f := FileAccess.open("res://scripts/hud.gd", FileAccess.READ)
	ok(f != null, "hud.gd читается для проверки порядка слоёв")
	if f == null:
		return
	var src := f.get_as_text()
	f.close()
	var i_enemy := src.find("\n\t\t_draw_enemies()")
	var i_shots := src.find("\n\t\t_draw_shots()")
	var i_hp := src.find("\n\t\t_draw_enemy_hp_over_fx()")
	var i_bars := src.find("\n\t\t_draw_bars(")
	if i_bars < 0:
		i_bars = src.find("\n\t_draw_bars(")
	ok(i_enemy > 0 and i_shots > i_enemy, "эффекты атак рисуются ПОВЕРХ врагов")
	ok(i_hp > i_shots, "HP врагов перерисовывается поверх эффектов")
	ok(i_bars > i_hp, "полосы HUD остаются самым верхним слоем")


## --- 16. производительность: 1000 насыщенных кадров без рендера -----------
func test_build_performance_1000() -> void:
	var many: Array = []
	for i in range(320):
		many.append(_shot(String(REAL_KINDS[i % REAL_KINDS.size()]), float(i % 10) / 11.0, 1.0,
			Vector2(float(i % 15), float(i % 7)), Vector2(float((i * 3) % 15), float((i * 5) % 7))))
	var opts := {"cell": 40.0, "origin": Vector2.ZERO, "ttl_max": FX.DEFAULT_TTL, "max_shots": 64}
	var t0 := Time.get_ticks_usec()
	var total: int = 0
	var peak: int = 0
	for k in range(1000):
		var n: int = FX.build(many, opts).size()
		total += n
		peak = maxi(peak, n)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("build 1000 saturated FX frames: %.1f ms (avg %.1f prims, peak %d)" % [ms, float(total) / 1000.0, peak])
	ok(total > 0, "насыщенные кадры дают примитивы")
	ok(peak <= FX.MAX_PRIMITIVES, "пик примитивов в бюджете (%d <= %d)" % [peak, FX.MAX_PRIMITIVES])
	ok(ms < 2000.0, "1000 насыщенных кадров FX строятся быстрее 2 с (%.1f мс)" % ms)


# ============================================================================
# Графический режим: реальные кадры движка (--out=...)
# ============================================================================
func _capture(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	await _settle(8)
	var hud = game.hud
	var sim = game.sim
	hud.set_reduced_effects(false)
	# game.gd двигает sim из _physics_process; speed=0 замораживает бой, не включая
	# модальную паузу, поэтому кадр не несёт затемнения, а ttl не стареет между
	# снимками. Бой продвигаем сами через sim.step().
	sim.speed = 0
	sim.material = 100000
	# Одна башня над дорогой: одна читаемая атака за раз.
	var path: Array = sim.path
	var pc: Vector2i = path[mini(3, path.size() - 2)]
	var spot := Vector2i(pc.x, maxi(0, pc.y - 1))
	if not sim.build(spot, "turret"):
		sim.build(Vector2i(pc.x, pc.y + 1), "turret")
	sim.start_wave()
	# Ждём РЕАЛЬНОЕ событие атаки, затем снимаем его фазы.
	var guard := 0
	while sim.shots.is_empty() and guard < 900:
		sim.step(1.0 / 60.0)
		await process_frame
		guard += 1
	if sim.shots.is_empty():
		ok(false, "реальный бой не породил событие атаки для съёмки фаз")
	else:
		# game.gd не двигает sim в _process: кадр замирает сам, пауза не нужна
		# (иначе поверх поля рисуется модальное окно «Пауза» и кадр несёт затемнение).
		var ttl: float = hud._shot_ttl_max()
		var shot_from: Vector2 = hud._w2s(sim.shots[0]["from"])
		var shot_to: Vector2 = hud._w2s(sim.shots[0]["to"])
		for frac in [0.1, 0.5, 0.9]:
			for sh in sim.shots:
				sh["ttl"] = ttl * (1.0 - float(frac))
			var plist: Array = hud._shot_fx_primitives(sim.shots)
			print("phase %.1f: shots=%d prims=%d to=%s" % [float(frac), sim.shots.size(),
				plist.size(), str(shot_to)])
			await _save_frame("%s/attack_phase_%02d" % [out_dir, int(float(frac) * 100.0)])
		# Пиксельная проверка: кадры 10 % и 50 % ОБЯЗАНЫ отличаться в середине следа
		# (подвижное ядро ушло вперёд), а не совпадать, как было со статичной линией.
		var mid_rect := _box_around(shot_from.lerp(shot_to, 0.45), int(maxf(28.0, hud._cell * 0.8)))
		var d_trail := _diff_region("%s/attack_phase_10.png" % out_dir,
			"%s/attack_phase_50.png" % out_dir, mid_rect)
		ok(d_trail >= 20, "кадры 10 %% и 50 %% различаются пикселями в середине следа (%d px)" % d_trail)
		# Брызги за силуэтом: в фазе 90 в кольце вокруг цели появляются бирюзовые
		# пиксели атаки, которых нет в фазе 10.
		var early_px := _attack_pixels("%s/attack_phase_10.png" % out_dir, shot_to,
			hud._cell * 0.5, hud._cell * 1.25)
		var late_px := _attack_pixels("%s/attack_phase_90.png" % out_dir, shot_to,
			hud._cell * 0.5, hud._cell * 1.25)
		ok(late_px >= early_px + 20,
			"брызги попадания видны за силуэтом: %d -> %d пикселей атаки" % [early_px, late_px])
		# HP врагов остаётся поверх эффектов: зелёная полоса читается в кадре попадания.
		ok(_count_hp_pixels("%s/attack_phase_90.png" % out_dir) > 0,
			"полоса HP врага видна поверх эффектов")
	# Плотный залп: много башен вокруг дороги + идущая волна врагов.
	var kinds := ["laser", "fire", "cold", "electric", "poison", "rocket", "curse", "roots"]
	sim.material = 100000
	for i in range(kinds.size()):
		var q: Vector2i = path[mini(2 + i * 2, path.size() - 2)]
		for off in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			if sim.build(q + (off as Vector2i), String(kinds[i])):
				break
	sim.start_wave()
	# Плотный залп ставится на РЕАЛЬНОЙ модели: несколько целей в разных точках
	# пути и башни вокруг дороги. События атак пишет сам sim — тест их не подделывает,
	# он только двигает бой и читает sim.shots.
	sim.enemies.clear()
	for w in range(8):
		sim.enemies.append({
			"id": 100 + w, "progress": 1.0 + float(w) * 1.05, "hp": 5000.0,
			"max_hp": 5000.0, "kind": "normal", "poison": 0.0, "slow": 0.0,
			"speed_mult": 1.0, "reward": 0, "portal_used": false,
			"speed_base": 0.0, "wave": 1, "td_count": 1})
	sim.phase = "active"
	sim.active_waves = [{"wave": 1, "spawned": 0, "total": 0, "timer": 0.0,
		"cfg": {"speed": 0.0, "interval": 1.0, "hp": 5000.0, "healers": 0,
			"count": 0, "specials": {}, "reward": 0}, "plan": []}]
	guard = 0
	var taken := false
	var best_sources := 0
	while guard < 240:
		sim.step(1.0 / 60.0)
		await process_frame
		guard += 1
		var srcs := _shot_sources(sim.shots)
		best_sources = maxi(best_sources, srcs.size())
		if srcs.size() < 6:
			continue
		var ttl2: float = hud._shot_ttl_max()
		var spread := [0.12, 0.42, 0.7, 0.9, 0.28, 0.55, 0.8, 0.2]
		var sh_i := 0
		for sh in sim.shots:
			sh["ttl"] = ttl2 * (1.0 - float(spread[sh_i % spread.size()]))
			sh_i += 1
		await _save_frame("%s/volley_normal" % out_dir)
		hud.set_reduced_effects(true)
		await _settle(2)
		await _save_frame("%s/volley_reduced" % out_dir)
		hud.set_reduced_effects(false)
		var board: Rect2 = hud._board.grow(-4)
		var d_red := _diff_region("%s/volley_normal.png" % out_dir,
			"%s/volley_reduced.png" % out_dir,
			Rect2i(Vector2i(board.position), Vector2i(board.size)))
		ok(d_red > 0, "reduced-режим отличается от обычного (%d px в поле)" % d_red)
		taken = true
		break
	ok(taken, "плотный залп из 6+ событий с разными источниками собран (макс %d)" % best_sources)
	sim.speed = 1
	print("attack_fx_test: shots in buffer = ", sim.shots.size())
	await _settle(2)


func _shot_sources(shots: Array) -> Dictionary:
	var srcs := {}
	for sh in shots:
		if not (sh is Dictionary) or float(sh.get("ttl", 0.0)) <= 0.0:
			continue
		var f: Vector2 = sh.get("from", Vector2.ZERO)
		srcs["%.2f,%.2f" % [f.x, f.y]] = true
	return srcs


func _box_around(c: Vector2, r: int) -> Rect2i:
	return Rect2i(Vector2i(c) - Vector2i(r, r), Vector2i(r * 2, r * 2))


## Число бирюзовых (цвет атаки обычной турели) пикселей в кольце вокруг точки:
## снаружи силуэта врага, но рядом с ним. Коралловый враг и тёмная трава сюда
## не попадают, поэтому прирост означает реальные брызги, а не анимацию спрайта.
func _attack_pixels(path: String, c: Vector2, r_in: float, r_out: float) -> int:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return 0
	img.convert(Image.FORMAT_RGBA8)
	var n := 0
	var span := int(ceilf(r_out))
	for y in range(int(c.y) - span, int(c.y) + span + 1):
		for x in range(int(c.x) - span, int(c.x) + span + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d < r_in or d > r_out:
				continue
			var col := img.get_pixel(x, y)
			if col.g > 0.55 and col.b > 0.5 and col.r < 0.55 and col.g > col.r + 0.2:
				n += 1
	return n


## Зелёные пиксели полосы HP (C_OK), в том числе поверх эффектов.
func _count_hp_pixels(path: String) -> int:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return 0
	img.convert(Image.FORMAT_RGBA8)
	var n := 0
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var col := img.get_pixel(x, y)
			if col.g > 0.8 and col.r > 0.5 and col.b < 0.5:
				n += 1
	return n


func _diff_region(pa: String, pb: String, rect: Rect2i) -> int:
	var ia := Image.load_from_file(ProjectSettings.globalize_path(pa))
	var ib := Image.load_from_file(ProjectSettings.globalize_path(pb))
	if ia == null or ib == null:
		return 0
	ia.convert(Image.FORMAT_RGBA8)
	ib.convert(Image.FORMAT_RGBA8)
	var n := 0
	var x0 := maxi(0, rect.position.x)
	var y0 := maxi(0, rect.position.y)
	var x1 := mini(mini(ia.get_width(), ib.get_width()), rect.end.x)
	var y1 := mini(mini(ia.get_height(), ib.get_height()), rect.end.y)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var ca := ia.get_pixel(x, y)
			var cb := ib.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.10:
				n += 1
	return n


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
