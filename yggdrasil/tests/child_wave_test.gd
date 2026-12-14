extends SceneTree
## S3 · ВОЛНА НЕ ЗАВЕРШЕНА, ПОКА ЖИВЫ ДОЧЕРНИЕ ВРАГИ (Делитель / Инкубатор).
##
## Дефект: дочерние враги из scripts/m2/chaos.gd (_split_child, _incubator_child)
## не наследовали номер волны. Sim._check_wave_end считает живых врагов по ключу
## e["wave"], поэтому ребёнок без номера для проверки невидим: волна объявлялась
## завершённой (стипендия WAVE_STIPEND, best_wave, победа кампании) при живых детях.
##
## Покрытие:
##   1) модуль: оба конструктора детей передают номер волны родителя И не
##      выдумывают его, когда у родителя номера нет;
##   2) РЕАЛЬНАЯ волна 7 (3 «Делителя»): смерть родителей настоящим путём
##      (Chaos.settle_death через step) оставляет 6 детей — волна 7 при этом НЕ
##      завершается, стипендия и best_wave ждут последнего ребёнка;
##   3) «Инкубатор»: ребёнок от тика Chaos.tick держит волну 9 открытой;
##   4) кампания: победа на 50-й волне и её стипендия ждут дочерних врагов.
##
## Искусственные точки (помечены в коде; всё поведение после них настоящее):
##   * в тестах 3 и 4 спавн волны объявляется исчерпанным (entry["spawned"] =
##     total) и поле очищается (sim.enemies = []): иначе зачистку волны 9/50
##     пришлось бы играть минутами (у волны 50 около 800 HP на врага);
##   * там же на поле ставится ОДИН враг с номером волны — дальше он тикает,
##     гибнет и порождает детей штатным кодом Sim.step.
## У теста 2 искусственных точек нет: волна 7 идёт от старта до конца сама.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil -s tests/child_wave_test.gd

const Sim := preload("res://scripts/sim.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")

const DT: float = 1.0 / 60.0
const MAX_STEPS: int = 20000

var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	call_deferred("_run")


# ---------------------------------------------------------------- harness
func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])


func section(name: String) -> void:
	print("-- ", name)


# ---------------------------------------------------------------- helpers
func _posf() -> Callable:
	return func(e: Dictionary) -> Vector2: return Vector2(float(e.get("progress", 0.0)), 0.0)


func _nextid(counter: Array) -> Callable:
	return func() -> int:
		counter[0] += 1
		return counter[0]


## A module-level enemy: exactly the fields scripts/m2/chaos.gd documents.
func _unit_enemy(id: int, kind: String, wave: Variant) -> Dictionary:
	var e: Dictionary = {"id": id, "progress": 1.0, "hp": 20.0, "max_hp": 40.0,
		"kind": kind, "reward": 3, "speed_mult": 1.0, "portal_used": false}
	if wave != null:
		e["wave"] = int(wave)
	Chaos.configure(e)
	return e


func _campaign_sim() -> Sim:
	var s = Sim.new()
	s.new_game("origin", Sim.MODE_CAMPAIGN)
	return s


## True while at least one active wave still has unspawned enemies.
func _spawn_left(s) -> bool:
	for w in s.active_waves:
		if int(w["spawned"]) < int(w["total"]):
			return true
	return false


## Run the REAL spawner until every active wave has spawned its whole plan.
func _step_until_spawned(s) -> int:
	var steps: int = 0
	while _spawn_left(s) and steps < MAX_STEPS:
		s.step(DT)
		steps += 1
	return steps


func _living_ids(s) -> Array:
	var out: Array = []
	for e in s.enemies:
		if float(e.get("hp", 0.0)) > 0.0:
			out.append(int(e.get("id", -1)))
	return out


func _kill(s, list: Array) -> void:
	for e in list:
		s._damage(e, 1.0e9)


func _describe(s) -> String:
	var parts: Array = []
	for e in s.enemies:
		parts.append("#%d %s hp=%.0f wave=%s" % [int(e.get("id", -1)), String(e.get("kind", "?")),
			float(e.get("hp", 0.0)), str(e.get("wave", "нет"))])
	return "[%s]" % ", ".join(parts)


## ВРАГ, ПОСТАВЛЕННЫЙ ТЕСТОМ (искусственная точка): поля как у Sim._spawn_enemy,
## включая номер волны. Дальше с ним работает штатный Sim.step.
func _inject(s, id: int, kind: String, wave_no: int, progress: float) -> Dictionary:
	var cfg: Dictionary = s.wave_config(wave_no)
	var hp: float = float(cfg["hp"])
	var e: Dictionary = {
		"id": id, "progress": progress, "hp": hp, "max_hp": hp,
		"kind": kind, "poison": 0.0, "slow": 0.0,
		"wave": wave_no, "speed_base": float(cfg.get("speed", 1.0)),
		"reward": int(cfg.get("reward", Chaos.REWARD_DEFAULT)),
	}
	Chaos.configure(e)
	s.enemies.append(e)
	return e


# ---------------------------------------------------------------- driver
func _run() -> void:
	test_split_child_inherits_wave()
	test_incubator_child_inherits_wave()
	test_no_wave_key_is_not_invented()
	test_real_wave_waits_for_split_children()
	test_incubator_child_holds_the_wave()
	test_campaign_victory_waits_for_children()
	test_fork_children_keep_routes()
	test_fork_portal_inheritance()

	print("child_wave_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------- 1. module: split
func test_split_child_inherits_wave() -> void:
	section("модуль: ребёнок Делителя наследует волну")
	var counter: Array = [100]
	var parent: Dictionary = _unit_enemy(1, "split", 7)
	parent["hp"] = 0.0
	var list: Array = [parent]
	Chaos.settle_death(parent, list, _nextid(counter))
	eq(list.size(), Chaos.SPLIT_COUNT, "Делитель оставил ровно двух детей")
	for c in list:
		ok(c.has("wave"), "у ребёнка Делителя есть номер волны")
		if c.has("wave"):
			eq(typeof(c["wave"]), TYPE_INT, "номер волны ребёнка — целое")
			eq(int(c["wave"]), 7, "ребёнок Делителя наследует волну 7")
		eq(String(c.get("kind", "")), "normal", "ребёнок Делителя — обычный враг")
		eq(bool(c.get("portal_used", true)), false, "ребёнок Делителя не получил portal_used из воздуха")


# ---------------------------------------------------------------- 2. module: incubator
func test_incubator_child_inherits_wave() -> void:
	section("модуль: ребёнок Инкубатора наследует волну")
	var counter: Array = [200]
	var parent: Dictionary = _unit_enemy(2, "incubator", 9)
	var list: Array = [parent]
	Chaos.tick(list, 0.1, _posf(), _nextid(counter))
	eq(list.size(), 2, "Инкубатор породил одного ребёнка")
	if list.size() == 2:
		var child: Dictionary = list[1]
		ok(child.has("wave"), "у ребёнка Инкубатора есть номер волны")
		if child.has("wave"):
			eq(typeof(child["wave"]), TYPE_INT, "номер волны ребёнка Инкубатора — целое")
			eq(int(child["wave"]), 9, "ребёнок Инкубатора наследует волну 9")
		eq(String(child.get("kind", "")), "normal", "ребёнок Инкубатора — обычный враг")


# ---------------------------------------------------------------- 3. module: no invention
func test_no_wave_key_is_not_invented() -> void:
	section("модуль: номер волны не выдумывается, если его нет у родителя")
	var counter: Array = [300]
	var parent: Dictionary = _unit_enemy(3, "split", null)
	parent["hp"] = 0.0
	var list: Array = [parent]
	Chaos.settle_death(parent, list, _nextid(counter))
	eq(list.size(), Chaos.SPLIT_COUNT, "Делитель без номера волны тоже оставил двух детей")
	for c in list:
		ok(not c.has("wave"), "ребёнок без родительской волны не получает выдуманный номер")

	var counter2: Array = [400]
	var inc: Dictionary = _unit_enemy(4, "incubator", null)
	var list2: Array = [inc]
	Chaos.tick(list2, 0.1, _posf(), _nextid(counter2))
	eq(list2.size(), 2, "Инкубатор без номера волны тоже породил ребёнка")
	if list2.size() == 2:
		ok(not (list2[1] as Dictionary).has("wave"),
			"ребёнок Инкубатора без родительской волны номер не получает")


# ---------------------------------------------------------------- 4. real wave 7
## Волна 7 = 10 врагов, из них 3 «Делителя» (WaveGen.OPENING). Бой идёт сам:
## спавнер Sim, смерть через настоящий settle_death, проверка волны — Sim.
func test_real_wave_waits_for_split_children() -> void:
	section("реальная волна 7: смерть Делителей не завершает волну")
	var s = _campaign_sim()
	eq(s.mode, Sim.MODE_CAMPAIGN, "режим кампании")
	ok(s.start_specific(7), "волна 7 запускается")
	eq(s.active_wave_numbers(), [7], "в полёте ровно волна 7")

	var steps: int = _step_until_spawned(s)
	ok(steps < MAX_STEPS, "спавнер волны 7 успел выдать весь план")
	eq(s.enemies.size(), int(s.wave_config(7)["count"]), "на поле все враги волны 7")
	eq(s.integrity, Sim.MAX_INTEGRITY, "до зачистки никто не дошёл до выхода")
	for e in s.enemies:
		eq(int(e.get("wave", -1)), 7, "у спавненного врага волна 7")

	# Родители гибнут одним шагом: 3 Делителя дают 6 детей.
	var parents: Array = s.enemies.duplicate()
	var m0: int = s.material
	_kill(s, parents)
	s.step(DT)
	var alive: Array = _living_ids(s)
	for p in parents:
		ok(not alive.has(int(p.get("id", -1))), "родитель #%d погиб" % int(p.get("id", -1)))
	eq(alive.size(), Chaos.SPLIT_COUNT * 3, "на поле остались только 6 детей Делителей: %s" % _describe(s))

	# ЯДРО ДЕФЕКТА: дети живы — волна 7 ещё не завершена.
	ok(s.active_wave_numbers().has(7),
		"пока живы дети Делителей, волна 7 остаётся в полёте (сейчас: %s)" % str(s.active_wave_numbers()))
	# Точная сумма: прибавка обязана быть РОВНО наградой за убийства (у Делителя
	# остаток после выдачи бюджета детям), без стипендии завершения волны.
	var expect_income: int = 0
	for p in parents:
		var base: int = int(p.get("reward", Chaos.REWARD_DEFAULT))
		if String(p.get("kind", "")) == "split":
			var per: int = int(floor(float(base) / float(Chaos.SPLIT_REWARD_DIVISOR)))
			expect_income += base - mini(base, per * Chaos.SPLIT_COUNT)
		else:
			expect_income += base
	eq(s.material - m0, expect_income,
		"прибавка материала — ровно награда за убийства, стипендии волны в ней нет")
	ok(int(s.best_wave) < 7, "лучшая волна не поднялась до 7, пока живы дети (best_wave=%d)" % int(s.best_wave))
	eq(s.phase, "active", "бой продолжается, пока живы дети")

	# Зачистка детей: только теперь волна вправе завершиться.
	var m1: int = s.material
	var children: Array = s.enemies.duplicate()
	_kill(s, children)
	s.step(DT)
	eq(s.enemies.size(), 0, "после смерти детей поле пусто")
	eq(s.active_wave_numbers(), [], "волна 7 завершена после смерти детей")
	ok(s.material - m1 >= Sim.WAVE_STIPEND,
		"стипендия волны начислена на шаге смерти последнего ребёнка (прибавка %d)" % [s.material - m1])
	eq(int(s.best_wave), 7, "лучшая волна зафиксировала 7")
	ok(s.phase != "win", "кампания не выиграна на 7-й волне")


# ---------------------------------------------------------------- 5. incubator
func test_incubator_child_holds_the_wave() -> void:
	section("волна 9: ребёнок Инкубатора держит волну открытой")
	var s = _campaign_sim()
	ok(s.start_specific(9), "волна 9 запускается")
	eq(s.active_wave_numbers(), [9], "в полёте ровно волна 9")

	# ИСКУССТВЕННАЯ ТОЧКА: спавн исчерпан, поле очищено, на поле один Инкубатор.
	var entry: Dictionary = s.active_waves[0]
	entry["spawned"] = int(entry["total"])
	s.enemies = []
	var inc: Dictionary = _inject(s, 900001, "incubator", 9, 1.0)
	s.step(DT)
	ok(s.enemies.size() >= 2, "Инкубатор породил ребёнка штатным тиком: %s" % _describe(s))

	var children: Array = []
	for e in s.enemies:
		if int(e.get("id", -1)) != 900001:
			children.append(e)
	ok(children.size() >= 1, "на поле есть ребёнок Инкубатора")
	for c in children:
		eq(int(c.get("wave", -1)), 9, "ребёнок Инкубатора на поле несёт волну 9")

	# ИКСУССТВЕННАЯ ТОЧКА: гибель родителя-Инкубатора.
	var m0: int = s.material
	_kill(s, [inc])
	s.step(DT)
	eq(_living_ids(s).size(), children.size(), "родитель погиб, дети живы: %s" % _describe(s))
	ok(s.active_wave_numbers().has(9),
		"пока жив ребёнок Инкубатора, волна 9 остаётся в полёте (сейчас: %s)" % str(s.active_wave_numbers()))
	ok(s.material - m0 < Sim.WAVE_STIPEND,
		"стипендия волны 9 не начислена, пока жив ребёнок (прибавка %d)" % [s.material - m0])
	ok(int(s.best_wave) < 9, "лучшая волна не поднялась до 9, пока жив ребёнок (best_wave=%d)" % int(s.best_wave))

	var m1: int = s.material
	_kill(s, s.enemies.duplicate())
	s.step(DT)
	eq(s.enemies.size(), 0, "после смерти детей поле пусто")
	eq(s.active_wave_numbers(), [], "волна 9 завершена после смерти детей")
	ok(s.material - m1 >= Sim.WAVE_STIPEND,
		"стипендия волны 9 начислена только с последним ребёнком (прибавка %d)" % [s.material - m1])
	eq(int(s.best_wave), 9, "лучшая волна зафиксировала 9")


# ---------------------------------------------------------------- 6. campaign victory
func test_campaign_victory_waits_for_children() -> void:
	section("кампания: победа на 50-й волне ждёт дочерних врагов")
	var s = _campaign_sim()
	var last: int = Sim.CAMPAIGN_WAVES
	ok(s.start_specific(last), "50-я волна запускается")
	eq(s.active_wave_numbers(), [last], "в полёте ровно 50-я волна")
	eq(s.phase, "active", "фаза боя")

	# ИСКУССТВЕННАЯ ТОЧКА: спавн 50-й исчерпан, поле очищено (иначе бой на ~800
	# HP на врага игрался бы минутами), на поле Делитель и Инкубатор с волной 50.
	var entry: Dictionary = s.active_waves[0]
	entry["spawned"] = int(entry["total"])
	s.enemies = []
	var splitter: Dictionary = _inject(s, 900002, "split", last, 1.0)
	var incubator: Dictionary = _inject(s, 900003, "incubator", last, 0.5)
	s.step(DT)
	ok(s.enemies.size() >= 3, "Инкубатор 50-й волны породил ребёнка: %s" % _describe(s))
	ok(s.active_wave_numbers().has(last), "пока живы враги 50-й, волна в полёте")
	ok(s.phase != "win", "победы нет, пока живы враги 50-й")

	# Гибель обоих родителей: 2 ребёнка Делителя + ребёнок Инкубатора живы.
	var m0: int = s.material
	_kill(s, [splitter, incubator])
	s.step(DT)
	eq(_living_ids(s).size(), 3, "живы ровно три ребёнка: %s" % _describe(s))
	for e in s.enemies:
		eq(int(e.get("wave", -1)), last, "ребёнок 50-й волны несёт номер 50")
	ok(s.active_wave_numbers().has(last),
		"пока живы дети, 50-я волна не завершена (сейчас: %s)" % str(s.active_wave_numbers()))
	ok(s.phase != "win", "ПОБЕДА не выдана при живых детях (phase=%s)" % String(s.phase))
	ok(s.material - m0 < Sim.WAVE_STIPEND,
		"стипендия 50-й не начислена при живых детях (прибавка %d)" % [s.material - m0])
	ok(int(s.best_wave) < last, "лучшая волна не зафиксировала 50 при живых детях (best_wave=%d)" % int(s.best_wave))

	# Зачистка детей: победа и награда — только теперь.
	var m1: int = s.material
	_kill(s, s.enemies.duplicate())
	s.step(DT)
	eq(s.enemies.size(), 0, "поле пусто")
	eq(s.active_wave_numbers(), [], "50-я волна завершена")
	ok(s.material - m1 >= Sim.WAVE_STIPEND,
		"стипендия 50-й начислена на шаге смерти последнего ребёнка (прибавка %d)" % [s.material - m1])
	eq(s.phase, "win", "победа кампании выдана после смерти детей")
	eq(int(s.best_wave), last, "лучшая волна зафиксировала 50")


# Child creation uses the real wave simulation. Keep the prepared encounter
# isolated from other wave members and start its parent just before a gate.
func _fork_family(kind: String, arm: int, progress: float, used: bool = false) -> Sim:
	var initial := Sim.new()
	initial.new_game("fork")
	var gate := Vector2i(4,0) if arm==1 else Vector2i(4,4)
	ok(initial.build(gate,"portal"),"fork gate built")
	var s := Sim.new()
	ok(s.restore(JSON.parse_string(JSON.stringify(initial.checkpoint()))),"restore fork before spawning family")
	ok(s.start_wave(),"start fork wave")
	s.active_waves[0].spawned = s.active_waves[0].total
	s._spawn_enemy({"plan":[kind],"wave":1},0,{"hp":100.0, "speed":1.0})
	var parent: Dictionary = s.enemies.back()
	eq(parent.arm, arm, "parent chosen by the map")
	parent.progress = progress
	if used:
		parent.portal_used = true
		parent.td_count = 1
		parent.td_progress = 3.0
	if kind=="split":
		parent.hp = 0.0
	s.step(DT)
	return s


func test_fork_children_keep_routes() -> void:
	section("fork: own route IDs, independent lifetimes, real targeting")
	var s := _fork_family("split",1,5.75)
	eq(s.enemies.size(),2,"two split children")
	var a: Dictionary = s.enemies[0]
	var b: Dictionary = s.enemies[1]
	eq(s._routes.size(),2,"stale parent route removed")
	for child in s.enemies:
		eq(child.get("arm",-1),1,"upper walkway retained")
		eq(child.get("route_id",-1),child.id,"each child owns a route until death")
		eq(s.enemy_position(child),Vector2(4.25,1.5),"continuous split location")
	eq(s._targets_in_range(Vector2(4.25,1.5),0.25,"area").size(),2,"targetable on upper arm")
	eq(s._targets_in_range(Vector2(6.25,3.5),0.25,"area").size(),0,"no ghost target on lower arm")
	a.hp=0.0
	s.step(DT)
	ok(not s._routes.has(a.id) and s._routes.has(b.id),"surviving sibling keeps its route")
	s._spawn_enemy({"plan":["healer"],"wave":1},0,{"hp":100.0})
	var near_root: Dictionary = s.enemies.back()
	near_root.progress = 5.1
	var selected := s._targets_in_range(Vector2(5,2),4.0,"single")
	eq(selected[0].id,near_root.id,"shorter remaining walk wins even with lower raw progress")
	var first := s._targets_in_range(Vector2(5,2),4.0,"single",Sim.TARGET_PRIORITY_FIRST)
	eq(first[0].id,b.id,"oldest target priority unaffected")
	b.hp=0
	near_root.hp=0
	s.step(DT)
	ok(s._routes.is_empty(),"no retained route after all family members die")


func test_fork_portal_inheritance() -> void:
	section("fork: correct path before and after temporal loop")
	for kind in ["split","incubator"]:
		var arm := 1 if kind=="split" else 0
		var entry := 9 if arm==1 else 7
		var s := _fork_family(kind,arm,entry-0.03)
		var child: Dictionary = s.enemies.back()
		eq(child.kind,"normal","new child on fork")
		eq(child.get("route_id",-1),child.id,"separate routing key")
		eq(child.get("arm",-1),arm,"correct gate selected")
		s.step(0.04)
		eq(child.progress,float(entry-6),"same distance as the parent would travel")
		ok(child.portal_used,"portal used by child")
		eq(s.enemy_position(child),s.shots.back().to,"actual landing matches the visual flight")
		var used := _fork_family(kind,arm,entry-0.03,true)
		var descendant: Dictionary = used.enemies.back()
		ok(descendant.portal_used,"child inherits consumed transfer")
		eq(descendant.get("td_count",-1),1,"reentry budget inherited")
		eq(descendant.get("td_progress",-1.0),3.0,"last exit retained")
		used.step(0.04)
		ok(descendant.progress>entry,"no repeated portal after parent already used one")
