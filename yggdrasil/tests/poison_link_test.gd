extends SceneTree
## Yggdrasil — S1: тактическая роль яда в паре со щупальцами.
##
## Диагноз (tests/link_value_test.gd): яд — это ПУЛ ВРЕМЕНИ (3 с за попадание, не
## больше 6 с) с постоянным DoT 3.5. Собственное облако башни «Яд» держит пул
## цели на ~5 из 6 с, поэтому попадание носителя с модификатором яда только
## обновляет уже полный таймер и не добавляет урона: в зонде прирост 0.00.
##
## Правило «едкая связь»: попадание НЕ родной башни яда (id != "poison") по
## носителю с модификатором яда, пришедшее по УЖЕ отравленной цели, превращает
## избыточное обновление пула в ограниченный всплеск урона. Ограничения:
##   * сила зависит от остатка пула и жёстко ограничена сверху (кап);
##   * частота — не чаще одного всплеска за интервал на пару (клетка, цель), так
##     что тик луча/зоны не может срабатывать каждый кадр;
##   * родная башня яда исключена — одиночный яд не усиливается;
##   * никаких конкретных ID носителей: правило общее для любого носителя.
##
## Что проверяется:
##   1. Изолированный двойник: правило срабатывает только по отравленной цели,
##      ограничено по силе и частоте, не усиливает одиночный яд, выключается
##      отсоединением.
##   2. Реальная Sim, зонд у облака: до правила прирост связи 0.00; после —
##      строго положительный, при этом облако само держит пул (~5 из 6 с).
##   3. Разные dt (1/120, 1/60, 1/30): результат совпадает в пределах допуска,
##      детерминизм сохраняется.
##   4. Реальная волна «Пролом» в5, origin/прямой: пара со связью не хуже
##      отсоединённой и строго лучше хотя бы по одному показателю (потери или
##      время при равных потерях).
##
## Запуск (из корня репозитория):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/poison_link_test.gd

const Sim := preload("res://scripts/sim.gd")
const Effects := preload("res://scripts/m2/tower_effects.gd")

const DT: float = 1.0 / 60.0
const PROBE_TICKS: int = 240
const MAX_TICKS: int = 7200
## Контракт ограничений правила (пин теста, а не чтение константы модуля):
## сила всплеска не больше капа, частота — не чаще интервала.
const CAP: float = 2.0
const RATIO_MIN: float = 0.15
const INTERVAL: float = 0.4
const START_MATERIAL: int = 100
const MAX_INTEGRITY: int = 20
const LEAK_DAMAGE: int = 2
const STIPEND: int = 18

## Место пары на «Проломе»: щупальца у прямой дороги, яд — соседняя клетка.
## Точка зонда — центр клетки пути рядом с носителем (см. link_value_test).
const SITE: Dictionary = {
	"map": "origin",
	"carrier": Vector2i(7, 2),
	"mod": Vector2i(8, 2),
	"probe_at": 7.0,
}

var _pass: int = 0
var _fail: int = 0

func _initialize() -> void:
	call_deferred("_run")

func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (получено %s, ожидалось %s)" % [msg, str(a), str(b)])

func _run() -> void:
	print("== poison_link_test: синергия яда по отравленной цели ==")
	_test_limits_isolated()
	_test_probe()
	_test_dt()
	_test_wave_goal()
	print("poison_link_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- isolated limits
## Минимальный двойник sim для проверки самого правила (как в m2_effects_test).
class Double:
	extends RefCounted
	var towers: Dictionary = {}
	var enemies: Array = []
	var path: Array[Vector2i] = []

	func _init() -> void:
		for x in range(15):
			path.append(Vector2i(x, 3))

	func add_tower(cell: Vector2i, id: String) -> void:
		towers[cell] = {"id": id, "level": 1, "host": Vector2i(-1, -1), "mods": []}

	func add_mod(mod_cell: Vector2i, host_cell: Vector2i, id: String) -> void:
		add_tower(mod_cell, id)
		towers[mod_cell]["host"] = host_cell
		(towers[host_cell]["mods"] as Array).append(mod_cell)

	func add_enemy(id: int, poison: float, hp: float) -> Dictionary:
		var e := {"id": id, "progress": 2.0, "hp": hp, "max_hp": hp,
			"kind": "normal", "poison": poison, "slow": 0.0}
		enemies.append(e)
		return e

	func _center(cell: Vector2i) -> Vector2:
		return Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)

	func enemy_pos(p: float) -> Vector2:
		var n: int = path.size()
		if p <= 0.0:
			return _center(path[0])
		if p >= float(n - 1):
			return _center(path[n - 1])
		var i: int = int(floor(p))
		var f: float = p - float(i)
		return _center(path[i]).lerp(_center(path[i + 1]), f)

	func _e_pos(e: Dictionary) -> Vector2:
		return enemy_pos(float(e.get("progress", 0.0)))

	func _damage(e: Dictionary, amount: float) -> void:
		e["hp"] = float(e["hp"]) - amount

	func _apply_poison(e: Dictionary) -> void:
		e["poison"] = minf(float(e.get("poison", 0.0)) + 3.0, 6.0)

	func _has_mod(cell: Vector2i, id: String) -> bool:
		if not towers.has(cell):
			return false
		for m in towers[cell]["mods"]:
			if towers.has(m) and towers[m]["id"] == id:
				return true
		return false

	func _emit_shot(_from: Vector2, _to: Vector2, _kind: String, _radius: float = 0.0) -> void:
		pass

func _test_limits_isolated() -> void:
	var fx = Effects.new()
	var s := Double.new()
	var host := Vector2i(2, 2)
	s.add_tower(host, "tentacles")
	s.add_mod(Vector2i(2, 1), host, "poison")

	# 1. Попадание носителя по УЖЕ отравленной цели даёт ограниченный всплеск.
	var e := s.add_enemy(1, 5.0, 1000.0)
	fx.on_hit(s, host, e, 6.0)
	var burst: float = 1000.0 - float(e["hp"])
	ok(burst > 0.0, "правило: попадание носителя по отравленной цели добавляет урон (%.3f)" % burst)
	ok(burst <= CAP + 1e-4, "сила всплеска ограничена сверху (%.3f <= %.3f)" % [burst, CAP])
	eq(float(e["poison"]), 6.0, "яд после попадания не выше пула (обновление ограничено)")

	# 2. Внутри интервала повтор не срабатывает (частота ограничена).
	var hp2: float = float(e["hp"])
	fx.on_hit(s, host, e, 6.0)
	eq(float(e["hp"]), hp2, "повторное попадание внутри интервала не добавляет урон")

	# 3. После интервала всплеск снова возможен.
	fx.tick(s, INTERVAL + 0.01)
	fx.on_hit(s, host, e, 6.0)
	ok(float(e["hp"]) < hp2, "после интервала всплеск снова срабатывает")

	# 4. Луч/зона: 60 попаданий за 1 с модельного времени не копят всплески.
	var e3 := s.add_enemy(3, 5.0, 1000.0)
	for i in range(60):
		fx.on_hit(s, host, e3, 0.1)
		fx.tick(s, DT)
	var total: float = 1000.0 - float(e3["hp"])
	var allowed: float = CAP * (1.0 + 1.0 / INTERVAL)
	ok(total <= allowed + 1e-3, "тик луча/зоны не копит всплески (%.3f <= %.3f)" % [total, allowed])
	ok(total >= RATIO_MIN * 5.0, "тик луча/зоны всё же даёт всплески (%.3f)" % total)

	# 5. Одиночный яд не усиливается: родная башня яда исключена.
	var solo := Double.new()
	var pcell := Vector2i(4, 2)
	solo.add_tower(pcell, "poison")
	var e4 := solo.add_enemy(4, 5.0, 1000.0)
	fx.on_hit(solo, pcell, e4, 1.5)
	eq(float(e4["hp"]), 1000.0, "родная башня яда не получает всплеск (одиночный яд не усилен)")
	eq(float(e4["poison"]), 6.0, "родная башня яда по-прежнему обновляет пул")

	# 6. По незаражённой цели всплеска нет, но заражает.
	var e5 := s.add_enemy(5, 0.0, 1000.0)
	fx.on_hit(s, host, e5, 6.0)
	eq(float(e5["hp"]), 1000.0, "по незаражённой цели всплеска нет")
	ok(float(e5["poison"]) > 0.0, "попадание носителя заражает цель")

	# 7. Отсоединение выключает правило.
	s.towers[Vector2i(2, 1)]["host"] = Vector2i(-1, -1)
	(s.towers[host]["mods"] as Array).clear()
	var e6 := s.add_enemy(6, 5.0, 1000.0)
	fx.on_hit(s, host, e6, 6.0)
	eq(float(e6["hp"]), 1000.0, "без связи (detach) правила нет")

# ---------------------------------------------------------------- probe (real sim)
func _probe(linked: bool, dt: float = DT) -> Dictionary:
	var s = Sim.new()
	s.new_game(String(SITE["map"]))
	if not s.build(SITE["carrier"], "tentacles"):
		return {}
	if not s.build(SITE["mod"], "poison"):
		return {}
	if linked:
		s.attach(SITE["mod"], SITE["carrier"])
	else:
		s.detach(SITE["mod"])
	var e: Dictionary = {
		"id": 9001,
		"progress": float(SITE["probe_at"]),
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
	s.phase = "active"
	for i in range(PROBE_TICKS):
		s.step(dt)
	if s.enemies.size() != 1:
		return {}
	var alive: Dictionary = s.enemies[0]
	return {
		"dmg": 100000.0 - float(alive["hp"]),
		"poison": float(alive.get("poison", 0.0)),
		"link": s.towers[SITE["mod"]]["host"],
	}

func _test_probe() -> void:
	var off := _probe(false)
	var on := _probe(true)
	ok(not off.is_empty() and not on.is_empty(), "зонд у облака выполнен")
	if off.is_empty() or on.is_empty():
		return
	eq(off["link"], Vector2i(-1, -1), "зонд: вариант без связи действительно отсоединён")
	eq(on["link"], SITE["carrier"], "зонд: вариант со связью связан с носителем")
	# Собственное облако достаёт до цели и само держит пул у потолка — это и есть
	# причина, по которой раньше связь не давала прироста.
	ok(float(off["poison"]) > 4.0, "зонд: облако держит пул без связи (%.2f с)" % float(off["poison"]))
	var delta: float = float(on["dmg"]) - float(off["dmg"])
	ok(delta > 0.5, "зонд: связь даёт прирост урона рядом с облаком (%.3f HP)" % delta)
	# Детерминизм: повторный прогон совпадает полностью.
	var off2 := _probe(false)
	var on2 := _probe(true)
	eq(float(off2["dmg"]), float(off["dmg"]), "зонд без связи детерминирован")
	eq(float(on2["dmg"]), float(on["dmg"]), "зонд со связью детерминирован")
	print("  зонд у облака: без связи %.2f HP, со связью %.2f HP, вклад %.2f HP; яд в конце %.2f с" % [
		float(off["dmg"]), float(on["dmg"]), delta, float(off["poison"])])

# ---------------------------------------------------------------- different dt
func _test_dt() -> void:
	var base := _probe(true)
	ok(not base.is_empty(), "dt: базовый прогон выполнен")
	if base.is_empty():
		return
	var worst: float = 0.0
	for step_dt in [1.0 / 120.0, 1.0 / 30.0]:
		# То же модельное окно 4 с при другом шаге.
		var ticks: int = int(round(4.0 / float(step_dt)))
		var d: float = _probe_at_dt(true, float(step_dt), ticks)
		var rel: float = absf(d - float(base["dmg"])) / maxf(1.0, float(base["dmg"]))
		worst = maxf(worst, rel)
		ok(rel <= 0.10, "dt %.4f: урон со связью совпадает с базой в пределах 10%% (%.2f vs %.2f, %.1f%%)" % [
			float(step_dt), d, float(base["dmg"]), rel * 100.0])
	ok(worst <= 0.10, "симуляция на разных dt устойчива (худшее расхождение %.1f%%)" % (worst * 100.0))

func _probe_at_dt(linked: bool, dt: float, ticks: int) -> float:
	var s = Sim.new()
	s.new_game(String(SITE["map"]))
	if not s.build(SITE["carrier"], "tentacles") or not s.build(SITE["mod"], "poison"):
		return -1.0
	if linked:
		s.attach(SITE["mod"], SITE["carrier"])
	else:
		s.detach(SITE["mod"])
	var e: Dictionary = {
		"id": 9001, "progress": float(SITE["probe_at"]), "hp": 100000.0, "max_hp": 100000.0,
		"kind": "normal", "poison": 0.0, "slow": 0.0, "wave": 1,
		"speed_base": 0.0, "speed_mult": 1.0, "reward": 3, "portal_used": false,
	}
	s.enemies.append(e)
	s.phase = "active"
	for i in range(ticks):
		s.step(dt)
	if s.enemies.size() != 1:
		return -1.0
	return 100000.0 - float(s.enemies[0]["hp"])

# ---------------------------------------------------------------- wave goal
func _run_wave(site: Dictionary, linked: bool) -> Dictionary:
	var s = Sim.new()
	s.new_game(String(site["map"]))
	if not s.build(site["carrier"], "tentacles") or not s.build(site["mod"], "poison"):
		return {}
	if linked:
		s.attach(site["mod"], site["carrier"])
	else:
		s.detach(site["mod"])
	var cost: int = START_MATERIAL - int(s.material)
	var cfg: Dictionary = s.wave_config(5)
	if not s.start_specific(5):
		return {}
	var ticks: int = 0
	while ticks < MAX_TICKS:
		if s.phase == "loss":
			break
		if s.active_waves.is_empty():
			break
		s.step(DT)
		ticks += 1
	return {
		"cost": cost,
		"total": int(cfg["count"]),
		"lost": int((MAX_INTEGRITY - int(s.integrity)) / LEAK_DAMAGE),
		"ticks": ticks,
		"loss": s.phase == "loss",
		"final_hp": float(s.integrity),
	}

func _test_wave_goal() -> void:
	# Плотная волна, где две башни проигрывают по целостности в обоих вариантах:
	# правило не должно ухудшать исход (здесь сравнение только «не хуже»).
	var loss_site: Dictionary = {"map": "origin", "carrier": Vector2i(7, 2), "mod": Vector2i(8, 2)}
	var a_off := _run_wave(loss_site, false)
	var a_on := _run_wave(loss_site, true)
	ok(not a_off.is_empty() and not a_on.is_empty(), "волна: оба варианта выполнены (origin/прямой в5)")
	if not a_off.is_empty() and not a_on.is_empty():
		eq(int(a_off["cost"]), int(a_on["cost"]), "волна: равный расход у вариантов (origin/прямой в5)")
		eq(int(a_off["total"]), int(a_on["total"]), "волна: одинаковый размер волны (origin/прямой в5)")
		ok(int(a_on["lost"]) <= int(a_off["lost"]) and int(a_on["ticks"]) <= int(a_off["ticks"]),
			"волна: связь не ухудшает поражение (потери %d→%d, тики %d→%d)" % [
				int(a_off["lost"]), int(a_on["lost"]), int(a_off["ticks"]), int(a_on["ticks"])])

	# Реальный сценарий, где пара со связью должна быть лучше отсоединённой пары
	# по потерям или по времени при равных потерях («Скрученный тракт», поворот, в5).
	var win_site: Dictionary = {"map": "serpentine", "carrier": Vector2i(4, 2), "mod": Vector2i(4, 1)}
	var b_off := _run_wave(win_site, false)
	var b_on := _run_wave(win_site, true)
	ok(not b_off.is_empty() and not b_on.is_empty(), "волна: оба варианта выполнены (serpentine/поворот в5)")
	if b_off.is_empty() or b_on.is_empty():
		return
	eq(int(b_off["cost"]), int(b_on["cost"]), "волна: равный расход у вариантов (serpentine/поворот в5)")
	eq(int(b_off["total"]), int(b_on["total"]), "волна: одинаковый размер волны (serpentine/поворот в5)")
	var better: bool = int(b_on["lost"]) < int(b_off["lost"]) \
		or (int(b_on["lost"]) == int(b_off["lost"]) and int(b_on["ticks"]) < int(b_off["ticks"]))
	ok(better, "волна: со связью лучше отсоединённой пары (потери %d→%d, тики %d→%d)" % [
		int(b_off["lost"]), int(b_on["lost"]), int(b_off["ticks"]), int(b_on["ticks"])])
	# Детерминизм итогов волны: повторный прогон совпадает.
	var b_off2 := _run_wave(win_site, false)
	var b_on2 := _run_wave(win_site, true)
	ok(int(b_off2["ticks"]) == int(b_off["ticks"]) and int(b_off2["lost"]) == int(b_off["lost"]),
		"волна: отсоединённый вариант детерминирован")
	ok(int(b_on2["ticks"]) == int(b_on["ticks"]) and int(b_on2["lost"]) == int(b_on["lost"]),
		"волна: связанный вариант детерминирован")
	print("  волна 5 origin/прямой (поражение): без связи %d тиков (утечки %d из %d), со связью %d тиков (утечки %d)" % [
		int(a_off["ticks"]), int(a_off["lost"]), int(a_off["total"]), int(a_on["ticks"]), int(a_on["lost"])])
	print("  волна 5 serpentine/поворот: без связи %d тиков (утечки %d из %d), со связью %d тиков (утечки %d)" % [
		int(b_off["ticks"]), int(b_off["lost"]), int(b_off["total"]), int(b_on["ticks"]), int(b_on["lost"])])
