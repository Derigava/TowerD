extends SceneTree
## S3 · Честный проход кампании (50 волн) и контрольная стратегия.
##
## Прогон идёт ТОЛЬКО через публичный API симуляции:
##   Sim.new() + new_game("origin", MODE_CAMPAIGN), build(), attach(), upgrade_stat(),
##   upgrade_tracks() (чтение), start_wave(), step(1.0/60.0).
## Ни одного присваивания полям симуляции: весь прогресс — следствие покупок,
## улучшений, связей и шагов времени. Реального бюджета не касаемся: материя только
## тратится через build()/upgrade_stat() и приходит от самой симуляции.
##
## Сравниваются две стратегии:
##   * СМЕШАННАЯ — закупка и развитие по плану (щупальца, корни, огонь, замедление,
##     яд, холод), явные связи модификатор→носитель и с 19-й волны таланты для комбо;
##   * КОНТРОЛЬ — ровно первая закупка плана и больше ничего (материал копится,
##     никаких башен, улучшений и связей).
##
## Волны строго по очереди: перед start_wave доска пуста (нет ни активных волн, ни
## живых врагов), после старта — step() до полной зачистки доски. Перекрытия нет.
##
## Проверки (провал = ненулевой выход):
##   * контроль обязан проиграть до 50-й волны;
##   * номера волн идут 1,2,3,… без пропусков и без повторов;
##   * победа возможна ТОЛЬКО после 50 фактически пройденных волн;
##   * у каждой волны есть завершение (ограничение тиков не маскируется победой);
##   * материя не уходит в минус, траты совпадают с фактическим списанием;
##   * каждая заявленная связь реально принята симуляцией;
##   * прогон укладывается в бюджет времени и тиков.
## Флаг пользователя `--require-win` добавляет требование: смешанная стратегия
## обязана победить, иначе выход ненулевой (это и есть замер баланса).
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/campaign_run_test.gd -- --require-win

const Sim := preload("res://scripts/sim.gd")

const MAP_ID: String = "origin"
const DT: float = 1.0 / 60.0
## Потолок шагов на одну волну: 120 с модельного времени. Срабатывание потолка —
## провал проверки, а не «победа по таймауту».
const MAX_TICKS_PER_WAVE: int = 7200
## Потолок шагов на весь прогон.
const MAX_TOTAL_TICKS: int = 260000
## Потолок реального времени прогона, мс.
const MAX_WALL_MS: int = 110000

## План смешанной защиты: действия строго по порядку, пока хватает материи.
##   ["build", x, y, тип]  — покупка башни
##   ["up", x, y, ветка]   — улучшение (ветка урона: уровень 2 — +50 %, уровень 3 — ×2.2)
## Клетки — рядом с маршрутом (ряд 3) вдоль всего коридора: враг попадает под огонь
## почти от входа до Иггдрасиля. Щупальца и корни бьют по площади — на плотной
## очереди в одну линию это главный источник урона; замедление держит врага в зоне.
const MIXED_PLAN: Array = [
	["build", 6, 2, "tentacles"],
	["build", 9, 4, "tentacles"],
	["build", 8, 2, "slow"],
	["build", 3, 2, "tentacles"],
	["build", 12, 2, "roots"],
	["build", 5, 4, "tentacles"],
	["up", 6, 2, "damage"],
	["build", 11, 4, "tentacles"],
	["build", 1, 4, "roots"],
	["up", 9, 4, "damage"],
	["build", 7, 4, "tentacles"],
	["build", 5, 2, "poison"],
	["up", 6, 2, "damage"],
	["build", 13, 4, "fire"],
	["build", 2, 2, "tentacles"],
	["up", 9, 4, "damage"],
	["build", 10, 2, "roots"],
	["build", 0, 2, "tentacles"],
	["up", 3, 2, "damage"],
	["build", 13, 2, "tentacles"],
	["build", 4, 4, "tentacles"],
	["up", 5, 4, "damage"],
	["build", 12, 4, "tentacles"],
	["build", 8, 4, "roots"],
	["up", 11, 4, "damage"],
	["build", 11, 2, "cold"],
	["build", 6, 4, "tentacles"],
	["build", 12, 5, "slow"],
	["up", 7, 4, "damage"],
	["build", 3, 4, "roots"],
	["build", 9, 2, "tentacles"],
	["up", 2, 2, "damage"],
	["build", 14, 2, "tentacles"],
	["build", 1, 2, "roots"],
	["up", 13, 4, "damage"],
	["build", 0, 4, "tentacles"],
	["up", 12, 2, "damage"],
	["build", 14, 4, "tentacles"],
	["build", 7, 2, "roots"],
	["up", 10, 2, "damage"],
]
## Явные связи: [клетка модификатора x, y, клетка носителя x, y].
const MIXED_LINKS: Array = [
	[5, 2, 6, 2],     # яд -> щупальца
	[11, 2, 12, 2],   # холод -> корни
]
## Контроль: только первая закупка плана, дальше — никакого развития.
const CONTROL_PLAN: Array = [
	["build", 6, 2, "tentacles"],
]

## ------------------------------------------------------------------ helpers
func _sorted_cells(cells: Array) -> Array:
	var out: Array = cells.duplicate()
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y)
	return out


## Самое дешёвое доступное улучшение по ветке урона. [] — покупать нечего.
func _cheapest_damage_upgrade(s) -> Array:
	var best: Array = []
	var best_cost: int = 1 << 30
	for cell in _sorted_cells(s.towers.keys()):
		var tracks: Dictionary = s.upgrade_tracks(cell)
		if not tracks.has("damage"):
			continue
		var cost: int = int(tracks["damage"]["cost"])
		if cost < 0 or cost > int(s.material):
			continue
		if cost < best_cost:
			best_cost = cost
			best = [cell, "damage"]
	return best


## Выполнить одно действие плана. false — не выполнено (нет материала/клетка занята).
func _do_action(s, action: Array, log: Array) -> bool:
	var kind: String = String(action[0])
	var cell := Vector2i(int(action[1]), int(action[2]))
	var what: String = String(action[3])
	if kind == "build":
		if s.build(cell, what):
			return true
		if String(s.last_error) != "Недостаточно материала":
			log.append("план: %s на %s отклонён (%s)" % [what, cell, s.last_error])
		return false
	if kind == "up":
		return s.upgrade_stat(cell, what)
	log.append("план: неизвестное действие " + kind)
	return false


## Фаза покупок перед волной: действия плана по порядку, затем остаток — в самое
## дешёвое улучшение урона. Возвращает [указатель плана, потрачено, действий].
func _purchase_phase(s, plan: Array, idx: int, allow_upgrades: bool, log: Array) -> Array:
	var spent: int = 0
	var actions: int = 0
	var guard: int = 0
	while guard < 400:
		guard += 1
		var bought: bool = false
		if idx < plan.size():
			var before: int = int(s.material)
			if _do_action(s, plan[idx], log):
				spent += before - int(s.material)
				actions += 1
				bought = true
				idx += 1
			elif String(s.last_error) == "Недостаточно материала":
				pass   # ждём дохода, план не выбрасываем
			else:
				idx += 1   # действие неприменимо — пропускаем, чтобы не зациклиться
		if not bought and allow_upgrades:
			var pick: Array = _cheapest_damage_upgrade(s)
			if not pick.is_empty():
				var before2: int = int(s.material)
				if s.upgrade_stat(pick[0], String(pick[1])):
					spent += before2 - int(s.material)
					actions += 1
					bought = true
		if not bought:
			break
	return [idx, spent, actions]


## Один прогон кампании. `title` — подпись в логе.
func _run(title: String, plan: Array, links: Array, allow_upgrades: bool) -> Dictionary:
	print("\n=== %s ===" % title)
	print(_plan_text(plan, links, allow_upgrades))
	var s = Sim.new()
	var started_ok: bool = s.new_game(MAP_ID, Sim.MODE_CAMPAIGN)
	var fails: Array = []
	if not started_ok or s.mode != Sim.MODE_CAMPAIGN:
		fails.append("new_game не включил кампанию")
	var training = preload("res://tests/upgrade_picker.gd").new()
	training.use_corridor_plan()
	var combos := {}
	s.combined.connect(func(code): combos[code]=combos.get(code,0)+1)
	var waves: Array = []
	var idx: int = 0
	var total_ticks: int = 0
	var total_spend: int = 0
	var completed: int = 0
	var last_completed: int = 0
	var links_done: Array = []
	var wall_start: int = Time.get_ticks_msec()
	var abort_reason: String = ""
	var expected: int = 1
	var residue_ticks: int = 0

	while expected <= Sim.CAMPAIGN_WAVES:
		if s.phase == "win" or s.phase == "loss":
			break
		if int(Time.get_ticks_msec()) - wall_start > MAX_WALL_MS:
			abort_reason = "бюджет реального времени исчерпан"
			break
		# --- без перекрытия: доска пуста, номер волны ожидаемый
		if s.active_count() != 0 or s.waves_in_flight():
			fails.append("волна %d: на доске %d незакрытых волн" % [expected, s.active_count()])
		if not s.enemies.is_empty():
			fails.append("волна %d: %d врагов на доске до старта" % [expected, s.enemies.size()])
		var actual: int = int(s.next_wave())
		if actual != expected:
			fails.append("ожидалась волна %d, доступна %d" % [expected, actual])
		if s.early_start_bonus() != 0:
			fails.append("волна %d: выплата за наложение %d" % [expected, s.early_start_bonus()])
		# --- покупки перед волной
		var before_mat: int = int(s.material)
		var train: bool=allow_upgrades and expected>18 and idx==plan.size() and not OS.get_cmdline_user_args().has("--damage-only")
		var bought: Array = _purchase_phase(s, plan, idx, allow_upgrades and not train, fails)
		if train:
			while training.invest(s,"combo"): pass
			bought[1]=before_mat-int(s.material)
		idx = int(bought[0])
		var spent: int = int(bought[1])
		total_spend += spent
		if int(s.material) < 0 or int(s.material) != before_mat - spent:
			fails.append("волна %d: списание %d не совпало с остатком %d"
				% [expected, before_mat - int(s.material), s.material])
		# --- явные связи (только там, где обе башни уже стоят)
		if allow_upgrades:
			for l in links:
				var mod_cell := Vector2i(int(l[0]), int(l[1]))
				var host_cell := Vector2i(int(l[2]), int(l[3]))
				if not s.towers.has(mod_cell) or not s.towers.has(host_cell):
					continue
				var key: String = "%d,%d>%d,%d" % [mod_cell.x, mod_cell.y, host_cell.x, host_cell.y]
				if links_done.has(key):
					continue
				if s.towers[mod_cell].has("bound") or s.towers[host_cell].has("bound"):
					continue # Retry after the shaman falls. Both links are still required.
				if s.attach(mod_cell, host_cell):
					links_done.append(key)
				else:
					fails.append("связь %s не принята (%s)" % [key, s.last_error])
		if not s.start_wave():
			fails.append("волна %d не запустилась (%s)" % [expected, s.last_error])
			break
		var started: int = int(s.active_wave_numbers()[0])
		if started != expected:
			fails.append("запущена волна %d вместо %d" % [started, expected])
		# --- до полной зачистки доски
		var ticks: int = 0
		var wave_done_at: int = -1
		while s.phase == "active" and (s.waves_in_flight() or not s.enemies.is_empty()):
			s.step(DT)
			ticks += 1
			if wave_done_at < 0 and not s.waves_in_flight():
				wave_done_at = ticks
			if ticks >= MAX_TICKS_PER_WAVE:
				break
		total_ticks += ticks
		if wave_done_at >= 0 and ticks > wave_done_at:
			residue_ticks += ticks - wave_done_at
		if s.phase == "win" and expected < Sim.CAMPAIGN_WAVES:
			fails.append("победа на волне %d при %d пройденных" % [expected, completed])
		if s.phase == "loss":
			waves.append({"wave": expected, "integrity": 0, "material": int(s.material),
				"spent": spent, "ticks": ticks, "completed": completed, "phase": "loss"})
			print("В%02d  номер=%d  здоровье=0  остаток=%d  траты=+%d (всего %d)  тики=%d  завершено=%d  башен=%d  исход=loss"
				% [expected, started, s.material, spent, total_spend, ticks, completed, s.towers.size()])
			break
		if s.waves_in_flight() or (not s.enemies.is_empty() and s.phase == "active"):
			fails.append("волна %d не закрылась за %d тиков (врагов %d, волн %d)"
				% [expected, ticks, s.enemies.size(), s.active_count()])
			break
		completed += 1
		last_completed = expected
		waves.append({"wave": expected, "integrity": int(s.integrity), "material": int(s.material),
			"spent": spent, "ticks": ticks, "completed": completed, "phase": String(s.phase)})
		print("В%02d  номер=%d  здоровье=%d  остаток=%d  траты=+%d (всего %d)  тики=%d  завершено=%d  башен=%d  исход=%s"
			% [expected, started, s.integrity, s.material, spent, total_spend, ticks, completed,
				s.towers.size(), s.phase])
		if total_ticks > MAX_TOTAL_TICKS:
			abort_reason = "бюджет тиков исчерпан"
			break
		expected = completed + 1
	var wall_ms: int = int(Time.get_ticks_msec()) - wall_start
	var outcome: String = String(s.phase)
	var won: bool = outcome == "win"
	if allow_upgrades:
		print("Комбо ",combos)
		if won and combos.is_empty() and not OS.get_cmdline_user_args().has("--damage-only"):
			fails.append("За прохождение не сработало ни одного комбо")
	if won and not (completed == Sim.CAMPAIGN_WAVES and last_completed == Sim.CAMPAIGN_WAVES):
		fails.append("победа без 50 пройденных волн: %d" % completed)
	if not won and outcome != "loss" and abort_reason == "":
		fails.append("прогон оборвался без исхода (%s)" % outcome)
	if abort_reason != "":
		fails.append("прогон прерван: " + abort_reason)
	print("Итог %s: волн пройдено %d (последняя целиком %d), здоровье %d, остаток %d, траты %d, план %d/%d, связей %d, башен %d, тики %d (из них %d на добивание остатков), %.1f с, исход %s"
		% [title, completed, last_completed, s.integrity, s.material, total_spend, idx, plan.size(),
			links_done.size(), s.towers.size(), total_ticks, residue_ticks,
			float(wall_ms) / 1000.0, outcome])
	return {
		"title": title,
		"fails": fails,
		"waves": waves,
		"completed": completed,
		"last_completed": last_completed,
		"integrity": int(s.integrity),
		"material": int(s.material),
		"spend": total_spend,
		"plan_done": idx,
		"plan_size": plan.size(),
		"links": links_done.size(),
		"towers": s.towers.size(),
		"ticks": total_ticks,
		"residue_ticks": residue_ticks,
		"wall_ms": wall_ms,
		"outcome": outcome,
		"won": won,
	}


func _plan_text(plan: Array, links: Array, allow_upgrades: bool) -> String:
	var parts: Array = []
	for action in plan:
		var kind: String = String(action[0])
		var what: String = String(action[3])
		if kind == "build":
			parts.append("%s@(%d,%d)=%d" % [what, int(action[1]), int(action[2]), int(Sim.TYPES[what]["cost"])])
		else:
			parts.append("улучш.%s@(%d,%d)" % [what, int(action[1]), int(action[2])])
	var link_parts: Array = []
	for l in links:
		link_parts.append("(%d,%d)->(%d,%d)" % [int(l[0]), int(l[1]), int(l[2]), int(l[3])])
	var tail: String = " + дальнейшие улучшения урона на остаток" if allow_upgrades else ""
	if allow_upgrades and not OS.get_cmdline_user_args().has("--damage-only"): tail=" + таланты для комбо с 19-й волны, затем урон"
	var text: String = "План (%d действий): " % plan.size() + " · ".join(parts) + tail
	if not link_parts.is_empty():
		text += "\nСвязи: " + ", ".join(link_parts)
	return text


func _initialize() -> void:
	var args: Array = OS.get_cmdline_user_args()
	var require_win: bool = args.has("--require-win")
	print("Кампания: карта %s, цель %d волн, шаг %.5f с, тиков на волну <= %d, --require-win=%s"
		% [MAP_ID, Sim.CAMPAIGN_WAVES, DT, MAX_TICKS_PER_WAVE, str(require_win)])
	var mixed: Dictionary = _run("смешанная защита", MIXED_PLAN, MIXED_LINKS, true)
	var control: Dictionary = _run("контроль без развития", CONTROL_PLAN, [], false)
	# --- контроль обязан проиграть
	var fails: Array = []
	fails.append_array(mixed["fails"])
	fails.append_array(control["fails"])
	if control["outcome"] != "loss":
		fails.append("контроль не проиграл: исход %s после %d волн" % [control["outcome"], control["completed"]])
	if int(control["completed"]) >= Sim.CAMPAIGN_WAVES:
		fails.append("контроль дошёл до %d волн" % control["completed"])
	if int(mixed["plan_done"]) < int(mixed["plan_size"]):
		fails.append("план смешанной выполнен не полностью: %d из %d" % [mixed["plan_done"], mixed["plan_size"]])
	if mixed["won"] and int(mixed["completed"]) != Sim.CAMPAIGN_WAVES:
		fails.append("победа смешанной без 50 волн")
	if mixed["won"] and mixed["links"]!=MIXED_LINKS.size():
		fails.append("Не удалось подключить все модификаторы после снятия оков")
	if require_win and not bool(mixed["won"]):
		fails.append("--require-win: смешанная стратегия не победила (волн %d из %d)"
			% [mixed["completed"], Sim.CAMPAIGN_WAVES])
	print("\n=== Сводка ===")
	print("смешанная: волн %d/%d, здоровье %d, остаток %d, траты %d, связей %d, башен %d, тики %d, %.1f с, исход %s"
		% [mixed["completed"], Sim.CAMPAIGN_WAVES, mixed["integrity"], mixed["material"], mixed["spend"],
			mixed["links"], mixed["towers"], mixed["ticks"], float(mixed["wall_ms"]) / 1000.0, mixed["outcome"]])
	print("контроль:  волн %d/%d, здоровье %d, остаток %d, траты %d, тики %d, %.1f с, исход %s"
		% [control["completed"], Sim.CAMPAIGN_WAVES, control["integrity"], control["material"], control["spend"],
			control["ticks"], float(control["wall_ms"]) / 1000.0, control["outcome"]])
	if fails.is_empty():
		print("OK: проверки пройдены")
		quit(0)
	else:
		for f in fails:
			print("FAIL: " + String(f))
		quit(1)