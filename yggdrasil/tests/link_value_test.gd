extends SceneTree
## Yggdrasil — S1: измерить вклад СВЯЗИ, а не просто двух башен.
##
## Задача (docs/planning/merge.md, этап 1): для каждой пары «носитель + модификатор»
## провести ТРИ боя за один и тот же бюджет: (а) пара без связи, (б) два одинаковых
## носителя на тех же клетках, (в) та же пара со связью. Во всех трёх вариантах на
## поле ровно две атакующие башни за одну и ту же цену (50 у «щупальца + яд»,
## 60 у «лазер + холод»); остаток стартового материала не тратится, поэтому разница
## в потерях/времени не может быть объяснена другой закупкой. Вариант «два носителя»
## отделяет вклад СВЯЗИ от простого второго ствола: если пара со связью не лучше
## двух одинаковых носителей за те же деньги, связь не стоит своей цены.
##
## Что проверяется:
##   1. Контракт связи: реальная автосвязь после постройки, явный detach оставляет
##      башню без носителя и запрещает автосвязь, attach на тех же клетках её
##      возвращает; связь не меняется ни за один тик боя. Два одинаковых носителя
##      связать нельзя (носитель не модификатор), автосвязи у них нет.
##   2. Геометрия мест: клетки валидны (buildable), соседние, носитель достаёт
##      маршрут; «прямой участок» действительно прямой, «поворот» — у поворота;
##      носитель строится на ОБЕИХ клетках пары — иначе вариант «два носителя» на
##      тех же клетках невозможен.
##   3. Зонд связи: один неподвижный враг, одинаковые условия, фиксированное окно
##      тиков — прямой вклад связи в урон (в HP), отдельно от урона самих башен.
##      Плюс проверка связи на краю радиуса: точка, которую достаёт носитель и не
##      достаёт модификатор. Там любой статус на цели может прийти только по связи,
##      поэтому тест видит, что связь действительно работает, и почему её вклад
##      теряется, когда собственное облако модификатора достаёт до той же цели.
##   4. Волны: разреженная (1), средняя (2), плотная (5) на «Проломе» и
##      «Скрученном тракте», фиксированный шаг 1/60, лимит тиков, без покупок
##      после старта. Таблица: карта, участок, волна, вариант, расход, потери,
##      тики до конца.
##   5. Детерминизм: каждый замер выполняется дважды на свежих Sim и сравнивается
##      полностью. Числа не подгоняются: тест печатает то, что даёт симуляция.
##
## Запуск (из корня репозитория):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/link_value_test.gd

const Sim := preload("res://scripts/sim.gd")

## Фиксированный шаг симуляции: 1/60 с (как в остальных боевых тестах).
const DT: float = 1.0 / 60.0
## Лимит тиков на одну волну: 120 с модельного времени, дальше замер обрывается.
const MAX_TICKS: int = 60 * 120
## Окно зонда связи: 4 с модельного времени.
const PROBE_TICKS: int = 240
const START_MATERIAL: int = 100
const MAX_INTEGRITY: int = 20
const LEAK_DAMAGE: int = 2
const STIPEND: int = 18

## Пары (носитель + модификатор). Обе башни пары — атакующие: модификатор
## стреляет и сам, поэтому «detach» не выключает его урон, а только снимает
## эффект, который он передаёт носителю.
const PAIRS: Array = [
	{"carrier": "tentacles", "mod": "poison", "label": "щупальца+яд"},
	{"carrier": "laser", "mod": "cold", "label": "лазер+холод"},
]

## Места замеров. carrier — клетка носителя, mod — клетка модификатора (соседняя).
## Оба стоят у дороги: носитель вплотную к маршруту, модификатор рядом с ним на
## той же прибрежной полосе — так игрок и собирает пару. probe_at — прогресс
## вдоль маршрута, ровно центр клетки пути рядом с носителем.
const SITES: Array = [
	{"map": "origin", "site": "прямой", "carrier": Vector2i(7, 2), "mod": Vector2i(8, 2), "probe_at": 7.0},
	{"map": "serpentine", "site": "прямой", "carrier": Vector2i(7, 2), "mod": Vector2i(8, 2), "probe_at": 19.0},
	{"map": "serpentine", "site": "поворот", "carrier": Vector2i(4, 2), "mod": Vector2i(4, 1), "probe_at": 4.0},
]

## Волны разной плотности. Функций хаоса (деление/слияние врагов) в них нет,
## поэтому убийства + утечки обязаны точно равняться размеру волны. Лекарей нет
## только в волнах 1 и 2; в волне 5 их два (scripts/m2/wave_gen.gd: OPENING[4] =
## {"count": 16, "healers": 2}). Лекари входят в count и лечат соседей, но врагов
## не добавляют, поэтому баланс «убийства + утечки = размер волны» сохраняется;
## их лечение действует одинаково во всех трёх вариантах и влияет на время и
## потери, а не на состав волны.
const WAVES: Array = [
	{"n": 1, "density": "разреженная"},
	{"n": 2, "density": "средняя"},
	{"n": 5, "density": "плотная"},
]

## Три варианта одной и той же расстановки (merge.md, этап 1). Расход во всех трёх
## одинаков, поэтому сравнение честное: меняется только состав двух башен.
##   off  — пара без связи: носитель + модификатор, связь снята явным detach;
##   twin — два ОДИНАКОВЫХ носителя на тех же клетках (вторая покупка — не
##          модификатор, а второй носитель): 25 + 25 = 50 и 30 + 30 = 60;
##   on   — та же пара со связью: носитель + модификатор, attach.
const VARIANTS: Array = ["off", "twin", "on"]
const VARIANT_LABELS: Dictionary = {
	"off": "без связи",
	"twin": "два носителя",
	"on": "со связью",
}

var _pass: int = 0
var _fail: int = 0
var _quiet: bool = false
var _wave_rows: Array = []
var _probe_rows: Array = []

func _initialize() -> void:
	call_deferred("_run")

# ---------------------------------------------------------------- assertions
func ok(cond: bool, msg: String) -> void:
	if _quiet:
		return
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (получено %s, ожидалось %s)" % [msg, str(a), str(b)])

func _run() -> void:
	print("== link_value_test: вклад связи против второго носителя (шаг 1/60 с, лимит %d тиков на волну) ==" % MAX_TICKS)
	_test_link_contract()
	_test_sites()
	_probes()
	_link_proof()
	_waves()
	_print_report()
	print("link_value_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- setup
## Собрать сцену на заданном месте для одного из трёх вариантов (см. VARIANTS).
## Возвращает Sim или null, если сцена не собралась (тогда замер невозможен).
## Расход обязан совпасть во всех вариантах: «носитель + модификатор» и «два
## одинаковых носителя» на тех же клетках стоят одну и ту же цену, остаток
## стартового материала (50 или 40) не тратится ни в одном варианте.
func _setup(site: Dictionary, pair: Dictionary, variant: String) -> Variant:
	var map_id := String(site["map"])
	var ccell: Vector2i = site["carrier"]
	var mcell: Vector2i = site["mod"]
	var carrier := String(pair["carrier"])
	var mod := String(pair["mod"])
	var tag := "%s/%s/%s/%s" % [map_id, String(site["site"]), String(pair["label"]),
		String(VARIANT_LABELS.get(variant, variant))]
	var twin: bool = variant == "twin"
	# На второй клетке либо модификатор пары, либо ТОТ ЖЕ носитель (вариант twin).
	var second: String = carrier if twin else mod

	var s = Sim.new()
	s.new_game(map_id)
	eq(String(s.map_id), map_id, "%s: карта применена" % tag)
	eq(s.build_error(ccell, carrier), "", "%s: клетка носителя валидна" % tag)
	eq(s.build_error(mcell, second), "", "%s: вторая клетка валидна для %s" % [tag, second])
	if not s.build(ccell, carrier) or not s.build(mcell, second):
		printerr("  FAIL: %s: сцена не собралась (%s / %s)" % [tag, s.last_error, s.build_error(mcell, second)])
		_fail += 1
		return null
	var cost: int = START_MATERIAL - int(s.material)
	if twin:
		# Два одинаковых носителя: связи быть не может (носитель не модификатор),
		# слоты пусты, автосвязь ничего не выдумала.
		eq(String(s.towers[mcell]["id"]), carrier, "%s: на второй клетке тот же носитель" % tag)
		eq(s.towers[mcell]["host"], Vector2i(-1, -1), "%s: связи между носителями нет" % tag)
		eq(s.towers[ccell]["host"], Vector2i(-1, -1), "%s: у первого носителя тоже нет связи" % tag)
		ok((s.towers[ccell]["mods"] as Array).is_empty(), "%s: у первого носителя нет модификаторов" % tag)
		ok((s.towers[mcell]["mods"] as Array).is_empty(), "%s: у второго носителя нет модификаторов" % tag)
		ok(s._no_auto.is_empty(), "%s: автосвязь не потребовала запрета" % tag)
		eq(cost, 2 * int(s.TYPES[carrier]["cost"]), "%s: расход = цена двух одинаковых носителей" % tag)
	else:
		# Постройка модификатора рядом с носителем обязана дать реальную автосвязь:
		# именно её мы потом явно снимаем в варианте «без связи».
		eq(s.towers[mcell]["host"], ccell, "%s: автосвязь после постройки существует" % tag)
		eq((s.towers[ccell] as Dictionary).has("mods"), true, "%s: у носителя есть слоты" % tag)
		if variant == "on":
			ok(s.attach(mcell, ccell), "%s: attach выполнен" % tag)
			eq(s.towers[mcell]["host"], ccell, "%s: связь есть (носитель записан)" % tag)
			ok((s.towers[ccell]["mods"] as Array).has(mcell), "%s: носитель видит модификатор" % tag)
		else:
			ok(variant == "off", "%s: вариант известен (%s)" % [tag, variant])
			ok(s.detach(mcell), "%s: явный detach выполнен" % tag)
			eq(s.towers[mcell]["host"], Vector2i(-1, -1), "%s: связи нет" % tag)
			ok((s.towers[ccell]["mods"] as Array).is_empty(), "%s: у носителя нет модификаторов" % tag)
			ok(s._no_auto.has(mcell), "%s: detach запретил автосвязь" % tag)
	# Ключевая гарантия честности: во всех вариантах потрачено одно и то же.
	eq(cost, int(s.TYPES[carrier]["cost"]) + int(s.TYPES[mod]["cost"]),
		"%s: расход равен цене пары (одинаковый бюджет во всех вариантах)" % tag)
	eq(int(s.material), START_MATERIAL - cost, "%s: остаток материала не тронут" % tag)
	return s

# ---------------------------------------------------------------- 1. contract
func _test_link_contract() -> void:
	var pair: Dictionary = PAIRS[0]
	var site: Dictionary = SITES[0]
	var ccell: Vector2i = site["carrier"]
	var mcell: Vector2i = site["mod"]

	var s = _setup(site, pair, "off")
	if s == null:
		return
	# Явный detach — это opt-out: новая соседняя башня не должна вернуть связь.
	s.build(Vector2i(6, 2), "turret")
	eq(s.towers[mcell]["host"], Vector2i(-1, -1), "detach переживает постройку новой соседней башни")
	# Обратное: attach на тех же клетках — реальная связь, и она же чистит opt-out.
	ok(s.attach(mcell, ccell), "attach после detach проходит")
	eq(s.towers[mcell]["host"], ccell, "attach восстановил связь")
	ok(not s._no_auto.has(mcell), "attach снял запрет автосвязи")
	# Нельзя связать неадекватную пару: расстояниe и роли проверяются контрактом.
	var far = Sim.new()
	far.new_game(String(site["map"]))
	far.build(Vector2i(0, 0), "tentacles")
	far.build(Vector2i(1, 1), "poison")
	far.build(Vector2i(5, 5), "turret")
	eq(far.attach_error(Vector2i(1, 1), Vector2i(0, 0)), "", "диагональный сосед — допустимая связь")
	eq(far.attach_error(Vector2i(1, 1), Vector2i(5, 5)), "Носитель слишком далеко", "дальняя связь отклонена")
	# Вариант «два носителя»: связать два одинаковых носителя нельзя — второй не
	# модификатор, поэтому в этом варианте связи нет по определению.
	var twins = Sim.new()
	twins.new_game(String(site["map"]))
	twins.build(ccell, String(pair["carrier"]))
	twins.build(mcell, String(pair["carrier"]))
	eq(twins.attach_error(mcell, ccell), "Этот тип атаки не поддерживает эффект",
		"два одинаковых носителя связать нельзя")
	eq(twins.towers[mcell]["host"], Vector2i(-1, -1), "автосвязь двух носителей не создала")

# ---------------------------------------------------------------- 2. geometry
func _test_sites() -> void:
	for site in SITES:
		var map_id := String(site["map"])
		var s = Sim.new()
		s.new_game(map_id)
		var ccell: Vector2i = site["carrier"]
		var mcell: Vector2i = site["mod"]
		var tag := "%s/%s" % [map_id, String(site["site"])]
		ok(s.buildable(ccell), "%s: клетка носителя %s доступна для стройки" % [tag, str(ccell)])
		ok(s.buildable(mcell), "%s: клетка модификатора %s доступна для стройки" % [tag, str(mcell)])
		eq(absi(ccell.x - mcell.x) <= 1 and absi(ccell.y - mcell.y) <= 1 and ccell != mcell, true,
			"%s: носитель и модификатор соседние" % tag)
		var d := _dist_to_route(s.path, _center(ccell))
		for pair in PAIRS:
			# Вариант «два носителя»: носитель обязан строиться и на клетке пары,
			# которая в остальных вариантах занята модификатором.
			eq(s.build_error(mcell, String(pair["carrier"])), "",
				"%s: носитель %s строится и на клетке модификатора (вариант «два носителя»)" % [tag, String(pair["carrier"])])
			ok(d <= float(s.TYPES[String(pair["carrier"])]["range"]),
				"%s: носитель %s достаёт маршрут (расстояние %.2f, радиус %.2f)" % [
					tag, String(pair["carrier"]), d, float(s.TYPES[String(pair["carrier"])]["range"])])
		var near_turn := _near_turn(s.path, _center(ccell))
		if String(site["site"]) == "поворот":
			ok(near_turn, "%s: место действительно у поворота" % tag)
		else:
			ok(not near_turn, "%s: место на прямом участке (не у поворота)" % tag)
		# «Валидные клетки у дороги»: модификатор тоже стоит у маршрута, не в глубине поля.
		var dm := _dist_to_route(s.path, _center(mcell))
		ok(dm <= 2.05, "%s: модификатор у дороги (расстояние %.2f)" % [tag, dm])

# ---------------------------------------------------------------- 3. probes
## Зонд: один неподвижный враг с большим запасом HP в центре ближней клетки пути.
## Обе башни стоят на одних и тех же клетках, отличает варианты только связь.
## Разница «со связью − без связи» и есть вклад связи в урон за окно. В конце окна
## дополнительно читается состояние цели (яд/мороз): если модификатор сам держит
## статус на цели, связи нечего добавить — это и объясняет нулевой прирост.
func _probes() -> void:
	for site in SITES:
		for pair in PAIRS:
			var off: Dictionary = {}
			var on: Dictionary = {}
			var res: Dictionary = {}
			var tag := "зонд %s/%s/%s" % [String(site["map"]), String(site["site"]), String(pair["label"])]
			for pass_i in range(2):
				_quiet = pass_i == 1
				var a := _run_probe(site, pair, false, pass_i == 0)
				var b := _run_probe(site, pair, true, pass_i == 0)
				_quiet = false
				if not bool(a["ok"]) or not bool(b["ok"]):
					if pass_i == 0:
						_fail += 1
						printerr("  FAIL: %s: зонд не выполнен" % tag)
					continue
				if pass_i == 0:
					ok(float(b["dmg"]) >= float(a["dmg"]) - 0.001,
						"%s: связь не может уменьшать урон (%.3f)" % [tag, float(b["dmg"]) - float(a["dmg"])])
					ok(float(a["dmg"]) > 0.0 and float(b["dmg"]) > 0.0, "%s: башни реально наносят урон" % tag)
					off = a
					on = b
					res = {"off": a, "on": b}
				else:
					ok(_same_probe(a, off) and _same_probe(b, on), "%s: детерминизм (два прогона совпали)" % tag)
			if res.is_empty():
				continue
			_probe_rows.append({
				"map": String(site["map"]),
				"site": String(site["site"]),
				"pair": String(pair["label"]),
				"mod": String(pair["mod"]),
				"off": off,
				"on": on,
			})

func _run_probe(site: Dictionary, pair: Dictionary, linked: bool, check: bool, progress: float = -1.0) -> Dictionary:
	var out: Dictionary = {"ok": false, "dmg": 0.0, "poison": 0.0, "frost": 0.0}
	var s = _setup(site, pair, "on" if linked else "off")
	if s == null:
		return out
	var ccell: Vector2i = site["carrier"]
	var mcell: Vector2i = site["mod"]
	var prog: float = float(site["probe_at"]) if progress < 0.0 else progress
	var tag := "зонд %s/%s/%s/%s" % [String(site["map"]), String(site["site"]),
		String(pair["label"]), "со связью" if linked else "без связи"]
	var e: Dictionary = {
		"id": 9001,
		"progress": prog,
		"hp": 100000.0,
		"max_hp": 100000.0,
		"kind": "normal",
		"poison": 0.0,
		"slow": 0.0,
		"wave": 1,
		"speed_base": 0.0,
		"speed_mult": 1.0,
		"reward": 3,
		"portal_used": false,
	}
	s.enemies.append(e)
	# Волна не запускается: бой идёт тем же step(), но спавнер пуст и враг стоит.
	s.phase = "active"
	if check:
		eq(s.enemies.size(), 1, "%s: в зонде ровно один враг" % tag)
	for i in range(PROBE_TICKS):
		s.step(DT)
	if s.enemies.size() != 1:
		if check:
			printerr("  FAIL: %s: враг исчез из зонда" % tag)
			_fail += 1
		return out
	var alive: Dictionary = s.enemies[0]
	out["ok"] = true
	out["dmg"] = 100000.0 - float(alive["hp"])
	out["poison"] = float(alive.get("poison", 0.0))
	out["frost"] = float(alive.get("frost", 0.0))
	if check:
		eq(int(s.towers.size()), 2, "%s: во время зонда не появилось других башен" % tag)
		# Связь не меняется ни за один тик боя.
		if linked:
			eq(s.towers[mcell]["host"], ccell, "%s: связь дожила до конца окна" % tag)
		else:
			eq(s.towers[mcell]["host"], Vector2i(-1, -1), "%s: отсутствие связи дожило до конца окна" % tag)
	return out

func _same_probe(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	return bool(a["ok"]) == bool(b["ok"]) and float(a["dmg"]) == float(b["dmg"]) \
		and float(a["poison"]) == float(b["poison"]) and float(a["frost"]) == float(b["frost"])

# ---------------------------------------------------------------- 3b. link proof
## Прямая проверка, что связь реально работает: точка на маршруте, которую
## достаёт носитель, но НЕ достаёт сам модификатор. Тогда любой эффект на цели
## (яд/мороз) может прийти только по связи. Здесь же видно, почему в обычной
## расстановке вклада нет: собственное облако/аура модификатора уже достаёт до
## той же цели и держит статус само.
func _link_proof() -> void:
	var cases: Array = [
		{"site": SITES[2], "pair": PAIRS[0], "progress": 5.15, "status": "poison", "label": "поворот·край"},
		{"site": SITES[2], "pair": PAIRS[1], "progress": 14.2, "status": "frost", "label": "поворот·край"},
	]
	for c in cases:
		var site: Dictionary = c["site"]
		var pair: Dictionary = c["pair"]
		var prog: float = float(c["progress"])
		var tag := "проверка связи %s" % String(pair["label"])
		# Геометрия точки: носитель достаёт, модификатор — нет.
		var probe = Sim.new()
		probe.new_game(String(site["map"]))
		ok(probe.build(site["carrier"], String(pair["carrier"])), "%s: носитель построен" % tag)
		ok(probe.build(site["mod"], String(pair["mod"])), "%s: модификатор построен" % tag)
		var target: Vector2 = probe.enemy_pos(prog)
		var r_host: float = probe.tower_range(site["carrier"])
		var r_mod: float = probe.tower_range(site["mod"])
		var d_host: float = target.distance_to(_center(site["carrier"]))
		var d_mod: float = target.distance_to(_center(site["mod"]))
		ok(d_host <= r_host, "%s: цель в радиусе носителя (%.2f <= %.2f)" % [tag, d_host, r_host])
		ok(d_mod > r_mod, "%s: цель вне радиуса модификатора (%.2f > %.2f)" % [tag, d_mod, r_mod])
		var off := _run_probe(site, pair, false, false, prog)
		var on := _run_probe(site, pair, true, false, prog)
		ok(bool(off["ok"]) and bool(on["ok"]), "%s: зонд у края радиуса выполнен" % tag)
		if not bool(off["ok"]) or not bool(on["ok"]):
			continue
		var off2 := _run_probe(site, pair, false, false, prog)
		var on2 := _run_probe(site, pair, true, false, prog)
		ok(_same_probe(off, off2) and _same_probe(on, on2), "%s: детерминизм (два прогона совпали)" % tag)
		if String(c["status"]) == "poison":
			eq(float(off["poison"]), 0.0, "%s: без связи цель не отравлена (яд есть только у модификатора)" % tag)
			ok(float(on["poison"]) > 0.0, "%s: связь отравила цель попаданием носителя" % tag)
		else:
			eq(float(off["frost"]), 0.0, "%s: без связи мороза на цели нет" % tag)
		ok(float(on["dmg"]) > float(off["dmg"]),
			"%s: связь добавила урон (%.2f -> %.2f)" % [tag, float(off["dmg"]), float(on["dmg"])])
		_probe_rows.append({
			"map": String(site["map"]),
			"site": String(c["label"]),
			"pair": String(pair["label"]),
			"mod": String(pair["mod"]),
			"off": off,
			"on": on,
		})

# ---------------------------------------------------------------- 4. waves
func _waves() -> void:
	for site in SITES:
		for pair in PAIRS:
			for w in WAVES:
				var variant_results: Dictionary = {}
				for variant in VARIANTS:
					var tag := "%s/%s/%s/%s/%s" % [String(site["map"]), String(site["site"]),
						String(pair["label"]), String(VARIANT_LABELS[variant]), "в%d" % int(w["n"])]
					_quiet = false
					var a := _run_wave(site, pair, String(variant), int(w["n"]), true)
					_quiet = true
					var b := _run_wave(site, pair, String(variant), int(w["n"]), false)
					_quiet = false
					if a.is_empty() or b.is_empty():
						_fail += 1
						printerr("  FAIL: %s: замер не выполнен" % tag)
						continue
					ok(_same_result(a, b), "%s: детерминизм (два прогона совпали)" % tag)
					a["map"] = String(site["map"])
					a["site"] = String(site["site"])
					a["pair"] = String(pair["label"])
					a["density"] = String(w["density"])
					a["variant"] = String(variant)
					_wave_rows.append(a)
					variant_results[String(variant)] = a
				# Сравнение вариантов допустимо только при равном расходе и условиях.
				if variant_results.size() == VARIANTS.size():
					var base: Dictionary = variant_results["off"]
					for variant in VARIANTS:
						var other: Dictionary = variant_results[variant]
						eq(int(other["cost"]), int(base["cost"]),
							"%s/%s/в%d/%s: равный расход у всех вариантов" % [String(site["map"]), String(pair["label"]), int(w["n"]), String(VARIANT_LABELS[variant])])
						eq(int(other["total"]), int(base["total"]),
							"%s/%s/в%d/%s: одинаковый размер волны" % [String(site["map"]), String(pair["label"]), int(w["n"]), String(VARIANT_LABELS[variant])])
						eq(float(other["hp"]), float(base["hp"]),
							"%s/%s/в%d/%s: одинаковое здоровье врагов" % [String(site["map"]), String(pair["label"]), int(w["n"]), String(VARIANT_LABELS[variant])])

func _run_wave(site: Dictionary, pair: Dictionary, variant: String, wave_no: int, check: bool) -> Dictionary:
	var s = null
	if check:
		s = _setup(site, pair, variant)
	else:
		var saved := _quiet
		_quiet = true
		s = _setup(site, pair, variant)
		_quiet = saved
	if s == null:
		return {}
	var ccell: Vector2i = site["carrier"]
	var mcell: Vector2i = site["mod"]
	var tag := "%s/%s/%s/%s/в%d" % [String(site["map"]), String(site["site"]), String(pair["label"]),
		String(VARIANT_LABELS.get(variant, variant)), wave_no]
	var cost: int = START_MATERIAL - int(s.material)
	var cfg: Dictionary = s.wave_config(wave_no)
	var total: int = int(cfg["count"])
	var hp: float = float(cfg["hp"])
	var reward: int = int(cfg["reward"])
	if check:
		# Одинаковые стартовые условия до первого тика.
		eq(int(s.integrity), MAX_INTEGRITY, "%s: целостность на старте" % tag)
		eq(int(s.wave), 1, "%s: счётчик волн на старте" % tag)
		eq(s.phase, "prep", "%s: фаза на старте" % tag)
		ok(s.enemies.is_empty(), "%s: врагов на старте нет" % tag)
		ok(s.active_waves.is_empty(), "%s: волн в полёте на старте нет" % tag)
		eq(int(s.towers.size()), 2, "%s: на поле ровно две башни" % tag)
	if not s.start_specific(wave_no):
		if check:
			printerr("  FAIL: %s: волна не запустилась (%s)" % [tag, s.last_error])
			_fail += 1
		return {}
	if check:
		eq(s.active_wave_numbers(), [wave_no], "%s: в полёте ровно одна волна" % tag)
	var ticks: int = 0
	while ticks < MAX_TICKS:
		if s.phase == "loss":
			break
		if s.active_waves.is_empty():
			break
		s.step(DT)
		ticks += 1
	var finished: bool = s.active_waves.is_empty() and s.phase != "loss"
	var lost_units: int = MAX_INTEGRITY - int(s.integrity)
	var leaked: int = int(lost_units / LEAK_DAMAGE)
	var gain: int = int(s.material) - (START_MATERIAL - cost)
	var stipend: int = STIPEND if finished else 0
	var kills: int = int(round(float(gain - stipend) / float(maxi(1, reward))))
	if check:
		# Никаких покупок после старта: башни и связь те же, материал вырос только
		# на награды за убийства (+18 за завершённую волну).
		eq(int(s.towers.size()), 2, "%s: после старта не появилось новых башен" % tag)
		if variant == "on":
			eq(s.towers[mcell]["host"], ccell, "%s: связь сохранялась весь бой" % tag)
		elif variant == "off":
			eq(s.towers[mcell]["host"], Vector2i(-1, -1), "%s: связи не было весь бой" % tag)
			ok(s._no_auto.has(mcell), "%s: запрет автосвязи сохранялся весь бой" % tag)
		else:
			eq(String(s.towers[mcell]["id"]), String(pair["carrier"]), "%s: второй носитель стоял весь бой" % tag)
			eq(s.towers[mcell]["host"], Vector2i(-1, -1), "%s: связи между носителями не появилось" % tag)
			ok((s.towers[ccell]["mods"] as Array).is_empty(), "%s: слоты первого носителя пусты весь бой" % tag)
			ok((s.towers[mcell]["mods"] as Array).is_empty(), "%s: слоты второго носителя пусты весь бой" % tag)
		ok(gain == kills * reward + stipend,
			"%s: материал вырос только на награды (%d != %d*%d+%d)" % [tag, gain, kills, reward, stipend])
		if finished:
			eq(kills + leaked, total, "%s: убийства + утечки = размер волны" % tag)
		if s.phase == "loss":
			eq(int(s.integrity), 0, "%s: поражение по целостности" % tag)
	return {
		"wave": wave_no,
		"variant": variant,
		"cost": cost,
		"total": total,
		"hp": hp,
		"final_hp": float(s.integrity),
		"lost": leaked,
		"lost_units": lost_units,
		"kills": kills,
		"ticks": ticks,
		"finished": finished,
		"loss": s.phase == "loss",
	}

func _same_result(a: Dictionary, b: Dictionary) -> bool:
	for key in ["cost", "total", "lost", "kills", "ticks", "finished", "loss", "final_hp"]:
		if a[key] != b[key]:
			return false
	return true

# ---------------------------------------------------------------- report
func _print_report() -> void:
	print("")
	print("== Зонд связи: урон за %.0f с по одному неподвижному врагу (HP) ==" % (float(PROBE_TICKS) * DT))
	print("карта       участок      пара             без связи  со связью  вклад связи  цель в конце (без/со)")
	for row in _probe_rows:
		var off: Dictionary = row["off"]
		var on: Dictionary = row["on"]
		var state := "яд %.2fс/%.2fс" % [float(off["poison"]), float(on["poison"])]
		if String(row["mod"]) == "cold":
			state = "мороз %.1f/%.1f" % [float(off["frost"]), float(on["frost"])]
		print("%-11s %-12s %-16s %10.2f %10.2f %12.2f  %s" % [row["map"], row["site"], row["pair"],
			float(off["dmg"]), float(on["dmg"]), float(on["dmg"]) - float(off["dmg"]), state])

	print("")
	print("== Волны: две башни за один и тот же бюджет, без покупок после старта ==")
	print("карта       участок  волна плотность     пара             вариант      расход потери(враг/цел) тики  итог")
	for row in _wave_rows:
		var status := "зачищена"
		if bool(row["loss"]):
			status = "поражение"
		elif not bool(row["finished"]):
			status = "лимит тиков"
		print("%-11s %-8s %5d %-14s %-16s %-12s %6d %10s %11d  %s" % [
			row["map"], row["site"], int(row["wave"]), row["density"], row["pair"],
			String(VARIANT_LABELS[row["variant"]]),
			int(row["cost"]), "%d/%d" % [int(row["lost"]), int(row["lost_units"])],
			int(row["ticks"]), status])

	print("")
	print("== Бюджет замеров: во всех трёх вариантах потрачено одно и то же ==")
	var meta = Sim.new()
	for pair in PAIRS:
		var pair_cost: int = int(meta.TYPES[String(pair["carrier"])]["cost"]) + int(meta.TYPES[String(pair["mod"])]["cost"])
		var twin_cost: int = 2 * int(meta.TYPES[String(pair["carrier"])]["cost"])
		var same: String = "совпадает" if pair_cost == twin_cost else "РАСХОДИТСЯ"
		print("%-16s пара %d, два одинаковых носителя %d (%s), остаток %d" % [
			String(pair["label"]), pair_cost, twin_cost, same, START_MATERIAL - pair_cost])

	# Три сравнения: вклад связи в паре, вклад второго ствола и «связь против ствола».
	_diff_table("Разница: со связью − без связи (вклад связи в паре)", "off", "on")
	_diff_table("Разница: два носителя − без связи (вклад второго ствола за те же деньги)", "off", "twin")
	_diff_table("Разница: со связью − два носителя (что даёт именно связь за те же деньги)", "twin", "on")

## Одно сравнение двух вариантов по всем сценариям «место × пара × волна».
## a_key — база сравнения, b_key — сравниваемый вариант; dпотери/dтики = b − a.
func _diff_table(title: String, a_key: String, b_key: String) -> void:
	print("")
	print("== %s ==" % title)
	print("база: %s | сравнивается: %s" % [String(VARIANT_LABELS[a_key]), String(VARIANT_LABELS[b_key])])
	print("карта       участок  волна пара             dпотери dтики   d%  вывод")
	var identical: Array = []
	var tally: Dictionary = {}
	for pair in PAIRS:
		tally[String(pair["label"])] = {"помогает": 0, "вредит": 0, "нейтрально": 0, "исход": 0, "оба_проиграли": 0}
	for site in SITES:
		for pair in PAIRS:
			for w in WAVES:
				var base := _find_row(String(site["map"]), String(site["site"]), String(pair["label"]), int(w["n"]), a_key)
				var other := _find_row(String(site["map"]), String(site["site"]), String(pair["label"]), int(w["n"]), b_key)
				if base.is_empty() or other.is_empty():
					continue
				var dl: int = int(other["lost"]) - int(base["lost"])
				var dk: int = int(other["ticks"]) - int(base["ticks"])
				var pct: float = 100.0 * float(dk) / float(maxi(1, int(base["ticks"])))
				var base_loss: bool = bool(base["loss"])
				var other_loss: bool = bool(other["loss"])
				var verdict := ""
				if dl == 0 and dk == 0:
					verdict = "результат идентичен"
					identical.append("%s/%s в%d %s" % [String(site["map"]), String(site["site"]), int(w["n"]), String(pair["label"])])
				elif base_loss and other_loss:
					verdict = "оба проиграли: сравнение только по тикам до поражения"
				elif base_loss != other_loss:
					verdict = "меняет исход: %s" % ("зачистка" if base_loss else "поражение")
				elif dl < 0 and dk <= 0:
					verdict = "помогает: меньше потерь и не дольше"
				elif dl < 0 and dk > 0:
					verdict = "смешанно: меньше потерь, но дольше"
				elif dl == 0 and dk < 0:
					verdict = "помогает: быстрее при равных потерях"
				elif dl > 0:
					verdict = "вредит: больше потерь"
				else:
					verdict = "вредит: дольше при равных потерях"
				if absf(pct) <= 5.0 and dl == 0 and verdict != "результат идентичен":
					verdict += " (эффект < 5% времени)"
				print("%-11s %-8s %5d %-16s %7d %5d %5.1f  %s" % [String(site["map"]), String(site["site"]),
					int(w["n"]), String(pair["label"]), dl, dk, pct, verdict])
				var t: Dictionary = tally[String(pair["label"])]
				if verdict.begins_with("результат идентичен"):
					t["нейтрально"] = int(t["нейтрально"]) + 1
				elif verdict.begins_with("меняет исход"):
					t["исход"] = int(t["исход"]) + 1
				elif verdict.begins_with("оба проиграли"):
					t["оба_проиграли"] = int(t["оба_проиграли"]) + 1
				elif verdict.begins_with("помогает") or verdict.begins_with("смешанно"):
					t["помогает"] = int(t["помогает"]) + 1
				else:
					t["вредит"] = int(t["вредит"]) + 1
	if identical.is_empty():
		print("Полное совпадение потерь и тиков: ни одного случая.")
	else:
		print("Полное совпадение потерь и тиков: " + ", ".join(PackedStringArray(identical)))
	print("")
	print("Итог по парам (сценариев из %d):" % (SITES.size() * WAVES.size()))
	for pair in PAIRS:
		var t: Dictionary = tally[String(pair["label"])]
		print("%-16s помогает %d | вредит %d | результат идентичен %d | меняет исход %d | оба проиграли %d" % [
			String(pair["label"]), int(t["помогает"]), int(t["вредит"]), int(t["нейтрально"]),
			int(t["исход"]), int(t["оба_проиграли"])])

func _find_row(map_id: String, site: String, pair: String, wave_no: int, variant: String) -> Dictionary:
	for row in _wave_rows:
		if String(row["map"]) == map_id and String(row["site"]) == site \
				and String(row["pair"]) == pair and int(row["wave"]) == wave_no \
				and String(row["variant"]) == variant:
			return row
	return {}

# ---------------------------------------------------------------- geometry
func _center(cell: Vector2i) -> Vector2:
	return Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 <= 0.0:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

## Минимальное расстояние от точки до ломаной маршрута.
func _dist_to_route(path: Array, p: Vector2) -> float:
	var best: float = INF
	for i in range(1, path.size()):
		var d: float = _seg_dist(p, _center(path[i - 1]), _center(path[i]))
		if d < best:
			best = d
	return best

## Есть ли поворот маршрута в пределах 1.5 клетки от точки.
func _near_turn(path: Array, p: Vector2) -> bool:
	for i in range(1, path.size() - 1):
		var a: Vector2i = path[i] - path[i - 1]
		var b: Vector2i = path[i + 1] - path[i]
		if a == b:
			continue
		if p.distance_to(_center(path[i])) <= 1.5:
			return true
	return false
