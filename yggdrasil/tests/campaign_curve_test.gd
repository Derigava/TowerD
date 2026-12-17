extends SceneTree
## S3 · Кривая кампании 11–50: изоляция режимов, стык с 1–10 и прогноз HUD.
##
## Проверяет ровно то, что обещает карточка настройки кампании:
##   * волны 1–9 усиливают давление в кампании;
##   * endless не изменился ни на одной волне 11–50 (замороженные значения);
##   * кампания 11–50 идёт СВОЕЙ кривой: рост плавный, шаг между соседями в узком
##     коридоре, на стыке 10→11 нет скачка;
##   * состав волны (численность, интервал, скорость, лекари, функции) в кампании
##     тот же, что в endless — меняется только здоровье, никаких послаблений;
##   * давление волны (суммарное здоровье) укладывается в измеренную ёмкость доски:
##     не выше 80 % и не ниже 40 % от неё, иначе либо непроходимо, либо пусто;
##   * «испытания» (каждые 5 волн с 15-й) заметно тяжелее соседей, «передышки»
##     после них — заметно легче;
##   * живой бой и прогноз HUD берут ОДНУ И ТУ ЖЕ кривую: стартовав волну 11 в
##     кампании и в endless, получаем разные здоровьем врагов, и прогноз показывает
##     ровно то здоровье, с которым враги выходят на карту.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/campaign_curve_test.gd

const Sim := preload("res://scripts/sim.gd")
const WaveGen := preload("res://scripts/m2/wave_gen.gd")
const Maps := preload("res://scripts/m2/maps.gd")

## Замороженные значения endless-кривой ДО пересборки кампании (волны 11–50).
## Это охранный забор: endless не должен поехать вместе с кампанией.
const LEGACY: Dictionary = {
	11: {"hp": 135.1, "count": 11, "interval": 0.86},
	15: {"hp": 219.8, "count": 13, "interval": 0.81},
	20: {"hp": 492.3, "count": 16, "interval": 0.75},
	25: {"hp": 694.7, "count": 19, "interval": 0.70},
	30: {"hp": 1517.2, "count": 21, "interval": 0.65},
	40: {"hp": 4551.5, "count": 27, "interval": 0.55},
	50: {"hp": 13463.0, "count": 32, "interval": 0.48},
}

## Измеренная ёмкость доски (урон, который честная смешанная защита реально
## выдаёт за волну): ~12 000 на 25-й волне, рост ~ (n/25)^1.6. Замер — прогон
## campaign_run_test.gd и инструментальный замер урона по волнам.
const CAPACITY_AT_25: float = 12000.0
const CAPACITY_EXP: float = 1.6
const LOAD_MIN: float = 0.40
const LOAD_MAX: float = 0.80

const WAVE_FROM: int = 11
const WAVE_TO: int = 50
const JOIN_WAVE: int = 10

var _fails: Array = []


func ok(cond: bool, what: String) -> void:
	if cond:
		print("ok: " + what)
	else:
		_fails.append(what)
		print("FAIL: " + what)


func _cfg(n: int, mode: String) -> Dictionary:
	return WaveGen.wave_config(n, Maps.resolve("origin"), mode)


func _total(n: int, mode: String) -> float:
	var c: Dictionary = _cfg(n, mode)
	return float(c["hp"]) * float(c["count"])


func _capacity(n: int) -> float:
	return CAPACITY_AT_25 * pow(float(n) / 25.0, CAPACITY_EXP)


func _initialize() -> void:
	print("Кривая кампании: origin, волны %d–%d, стык %d" % [WAVE_FROM, WAVE_TO, JOIN_WAVE])
	_check_opening_pressure()
	_check_endless_untouched()
	_check_join_has_no_step()
	_check_campaign_is_smooth()
	_check_composition_unchanged()
	_check_pressure_matches_board()
	_check_tests_and_breathers()
	_check_hud_matches_battle()
	if _fails.is_empty():
		print("OK: кривая кампании 11–50 проверена")
		quit(0)
	else:
		print("FAIL всего: %d" % _fails.size())
		quit(1)


## 1–10 в кампании — усиление с плавным возвратом к десятой волне.
func _check_opening_pressure() -> void:
	for n in range(1, JOIN_WAVE + 1):
		var a: Dictionary = _cfg(n, Sim.MODE_CAMPAIGN)
		var b: Dictionary = _cfg(n, Sim.MODE_ENDLESS)
		ok(
			is_equal_approx(float(a["hp"]), float(b["hp"]) * [1.40,1.42,1.38,1.16,1.24,1.22,1.18,1.14,1.08,1.0][n-1])
				and int(a["count"]) == int(b["count"])
				and is_equal_approx(float(a["interval"]), float(b["interval"])),
			"волна %d кампании держит заданное давление (hp %.2f, врагов %d)" % [n, float(a["hp"]), int(a["count"])]
		)
	# Стык 10 должна держать формула, а не ручной вход: с него растёт кампания.
	ok(
		is_equal_approx(float(_cfg(JOIN_WAVE, Sim.MODE_CAMPAIGN)["hp"]), WaveGen.health(JOIN_WAVE)),
		"волна 10 стоит на формуле (hp %.2f)" % WaveGen.health(JOIN_WAVE)
	)


## Endless 11–50 не поехал: сверка с замороженными числами до пересборки.
func _check_endless_untouched() -> void:
	for n in LEGACY:
		var c: Dictionary = _cfg(int(n), Sim.MODE_ENDLESS)
		var want: Dictionary = LEGACY[n]
		ok(
			absf(float(c["hp"]) - float(want["hp"])) < 0.05
				and int(c["count"]) == int(want["count"])
				and absf(float(c["interval"]) - float(want["interval"])) < 0.005,
			"endless волна %d не изменилась (hp %.1f, врагов %d, интервал %.2f)"
				% [int(n), float(c["hp"]), int(c["count"]), float(c["interval"])]
		)


## Стык 10→11: шаг не больше 15 % и никакого «обрыва» вниз.
func _check_join_has_no_step() -> void:
	var hp10: float = float(_cfg(JOIN_WAVE, Sim.MODE_CAMPAIGN)["hp"])
	var hp11: float = float(_cfg(WAVE_FROM, Sim.MODE_CAMPAIGN)["hp"])
	var step: float = hp11 / hp10
	ok(step >= 1.0 and step <= 1.15, "стык 10→11 плавный: %.0f → %.0f (шаг %.3f)" % [hp10, hp11, step])
	ok(
		not is_equal_approx(hp11, float(_cfg(WAVE_FROM, Sim.MODE_ENDLESS)["hp"])),
		"кампания 11 действительно идёт своей кривой (%.1f против endless %.1f)"
			% [hp11, float(_cfg(WAVE_FROM, Sim.MODE_ENDLESS)["hp"])]
	)


## Рост монотонный и без рывков; передышка после испытания — не глубже 25 %.
func _check_campaign_is_smooth() -> void:
	var prev: float = float(_cfg(JOIN_WAVE, Sim.MODE_CAMPAIGN)["hp"])
	for n in range(WAVE_FROM, WAVE_TO + 1):
		var hp: float = float(_cfg(n, Sim.MODE_CAMPAIGN)["hp"])
		var step: float = hp / prev
		ok(step >= 0.75 and step <= 1.30, "волна %d: шаг здоровья %.3f (в коридоре 0,75–1,30)" % [n, step])
		prev = hp
	ok(
		float(_cfg(WAVE_TO, Sim.MODE_CAMPAIGN)["hp"]) <= 1200.0,
		"кривая на 50-й волне конечна и посильна: %.0f здоровья на врага (было 13463)"
			% float(_cfg(WAVE_TO, Sim.MODE_CAMPAIGN)["hp"])
	)


## Меняется только здоровье: численность, интервал, скорость, лекари и функции — те же.
func _check_composition_unchanged() -> void:
	for n in range(WAVE_FROM, WAVE_TO + 1):
		var a: Dictionary = _cfg(n, Sim.MODE_CAMPAIGN)
		var b: Dictionary = _cfg(n, Sim.MODE_ENDLESS)
		var same: bool = (
			int(a["count"]) == int(b["count"])
			and is_equal_approx(float(a["interval"]), float(b["interval"]))
			and is_equal_approx(float(a["speed"]), float(b["speed"]))
			and int(a["healers"]) == int(b["healers"])
			and int(a["reward"]) == int(b["reward"])
			and str(a["specials"]) == str(b["specials"])
		)
		ok(same, "волна %d: состав и экономика совпадают с endless" % n)


## Давление волны (суммарное здоровье) — в коридоре измеренной ёмкости доски.
func _check_pressure_matches_board() -> void:
	for n in range(WAVE_FROM, WAVE_TO + 1):
		var load: float = _total(n, Sim.MODE_CAMPAIGN) / _capacity(n)
		ok(
			load >= LOAD_MIN and load <= LOAD_MAX,
			"волна %d: давление %.2f от ёмкости доски (коридор %.2f–%.2f)"
				% [n, load, LOAD_MIN, LOAD_MAX]
		)


## Испытания каждые 5 волн с 15-й заметно тяжелее соседей, передышка — легче.
func _check_tests_and_breathers() -> void:
	for n in range(15, WAVE_TO, 5):
		var t: float = _total(n, Sim.MODE_CAMPAIGN)
		var before: float = _total(n - 1, Sim.MODE_CAMPAIGN)
		var after: float = _total(n + 1, Sim.MODE_CAMPAIGN)
		ok(t > before * 1.05, "волна %d — испытание: %.0f против %.0f до неё" % [n, t, before])
		ok(t > after * 1.05, "волна %d — испытание: %.0f против %.0f после неё" % [n, t, after])
		ok(
			bool(_cfg(n, Sim.MODE_CAMPAIGN)["spike"]),
			"волна %d помечена как скачок в прогнозе" % n
		)
		ok(
			not bool(_cfg(n + 1, Sim.MODE_CAMPAIGN)["spike"]),
			"волна %d не помечена как скачок" % (n + 1)
		)


## Прогноз HUD и бой — одна кривая: стартуем волну и сверяем здоровье врагов.
func _check_hud_matches_battle() -> void:
	for n in [WAVE_FROM, 20, 25, 40, WAVE_TO]:
		var campaign = Sim.new()
		campaign.new_game("origin", Sim.MODE_CAMPAIGN)
		var cfg: Dictionary = campaign.wave_config(n)
		var text: String = WaveGen.preview(n, Maps.resolve("origin"), Sim.Chaos.NAMES, Sim.MODE_CAMPAIGN)
		ok(
			text.contains("Волна %d" % n)
				and text.contains("%d врагов" % int(cfg["count"]))
				and text.contains("здоровье %d" % int(round(float(cfg["hp"])))),
			"прогноз волны %d показывает боевые числа: %s" % [n, text]
		)
		ok(campaign.start_specific(n), "волна %d стартовала в кампании" % n)
		# HUD берёт строку через сам Sim: следующий прогноз обязан идти по кампании.
		# На последней волне следующей в кампании нет: 51 — только служебный
		# указатель, поэтому полоса сообщает о финале, а старт заблокирован.
		if n < Sim.CAMPAIGN_WAVES:
			ok(
				campaign.wave_preview() == WaveGen.preview(n + 1, Maps.resolve("origin"), Sim.Chaos.NAMES, Sim.MODE_CAMPAIGN, campaign.wave_config(n+1)),
				"прогноз HUD после старта %d берёт кампанийную кривую волны %d" % [n, n + 1]
			)
		else:
			var final_text: String = campaign.wave_preview()
			ok(
				final_text.to_lower().contains("финал")
					and final_text.contains("%d" % Sim.CAMPAIGN_WAVES)
					and not final_text.contains("%d" % (Sim.CAMPAIGN_WAVES + 1)),
				"после старта %d HUD показывает финал волны %d без 51: «%s»" % [n, Sim.CAMPAIGN_WAVES, final_text]
			)
			ok(
				campaign.next_wave() == Sim.CAMPAIGN_WAVES + 1 and not campaign.can_start(),
				"после старта %d next_wave() — служебный 51, старт заблокирован" % n
			)
		var ticks: int = 0
		while campaign.enemies.is_empty() and ticks < 240:
			campaign.step(1.0 / 60.0)
			ticks += 1
		ok(not campaign.enemies.is_empty(), "волна %d вывела врагов на карту" % n)
		if campaign.enemies.is_empty():
			continue
		var live: float = float(campaign.enemies[0]["max_hp"])
		ok(
			absf(live - float(cfg["hp"])) < 0.01,
			"волна %d: в бою здоровье %.1f = прогноз %.1f" % [n, live, float(cfg["hp"])]
		)
		# Тот же номер волны в endless обязан остаться на старой кривой.
		var endless = Sim.new()
		endless.new_game("origin", Sim.MODE_ENDLESS)
		ok(endless.start_specific(n), "волна %d стартовала в endless" % n)
		# В endless 51-я существует: после 50-й полоса прогнозирует её как обычно.
		if n == WAVE_TO:
			ok(
				endless.wave_preview() == WaveGen.preview(n + 1, Maps.resolve("origin"), Sim.Chaos.NAMES, Sim.MODE_ENDLESS, endless.wave_config(n+1)),
				"в endless после %d прогноз HUD — обычный прогноз волны %d" % [n, n + 1]
			)
		var k: int = 0
		while endless.enemies.is_empty() and k < 240:
			endless.step(1.0 / 60.0)
			k += 1
		if endless.enemies.is_empty():
			ok(false, "endless волна %d не вывела врагов" % n)
			continue
		var legacy_hp: float = float(_cfg(n, Sim.MODE_ENDLESS)["hp"])
		ok(
			absf(float(endless.enemies[0]["max_hp"]) - legacy_hp) < 0.01
				and not is_equal_approx(float(endless.enemies[0]["max_hp"]), live),
			"волна %d: endless остался на старой кривой (%.1f), кампания — на новой (%.1f)"
				% [n, float(endless.enemies[0]["max_hp"]), live]
		)
