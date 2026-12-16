extends SceneTree
## S3 · ГРАНИЧНЫЙ ТЕСТ ФИНИША КАМПАНИИ (50 волн) — независимый QA.
##
## ВАЖНО: это НЕ прохождение кампании и не доказательство её баланса. Чтобы
## оказаться на последних волнах без 48 сыгранных боёв, тест подставляет
## ЗАКОННОЕ сохранение (формат v1, как у Sim.checkpoint) перед 49-й волной и
## восстанавливает его публичным Sim.restore. Всё дальнейшее поведение —
## настоящее: реальные start_wave/queue_waves/step/checkpoint.
##
## Искусственные точки ровно две, обе помечены в коде:
##   1) в проверке победы спавн 50-й объявляется исчерпанным (entry["spawned"] =
##      total) и поле очищается вручную (sim.enemies = []), иначе зачистку 50-й
##      пришлось бы играть минутами;
##   2) в красной проверке Q2 подставляется сейв с волной 54 — сам дефект и есть
##      «такое сохранение принимается».
## Всё остальное идёт через настоящий step()/start_wave()/queue_waves().
##
## Проверяется:
##   * одиночный запуск на границе 49 → 50;
##   * очередь в пределах остатка (49+50) стартует одним нажатием и пустеет;
##   * 51-я волна в кампании не запускается ни кнопкой, ни start_specific;
##   * откат после рестарта активной серии возвращает к её НАЧАЛУ (49), а не к 50;
##   * победа не выдаётся, пока на поле есть враги 50-й волны;
##   * endless не имеет лимита 50 (999-я волна, длинная очередь, сейв с wave=51);
##   * штатная кнопка HUD не может пропустить волну (связь только со start_wave).
##
## Отдельно вынесены КРАСНЫЕ проверки найденных дефектов API кампании (в штатном
## HUD не воспроизводятся, но ломают сейв/API):
##   Q1. queue_waves() в кампании принимает волны выше 50: они навсегда остаются
##       в очереди, next_wave() показывает недоступную волну.
##   Q2. restore() принимает кампанийное сохранение с wave > 50 и оставляет игру
##       в тупике: старт запрещён (can_start=false), step() не идёт, победы нет.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil -s tests/campaign_boundary_test.gd

const Sim := preload("res://scripts/sim.gd")
const WaveGen := preload("res://scripts/m2/wave_gen.gd")
const Maps := preload("res://scripts/m2/maps.gd")

var _pass: int = 0
var _fail: int = 0
var _defects: int = 0


func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


## Красная проверка известного дефекта: падение учитывается отдельно, чтобы
## отчёт явно отличал дефект игры от сломанного теста.
func red(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		_defects += 1
		printerr("  DEFECT: ", msg)


func eq(got, want, msg: String) -> void:
	ok(got == want, "%s (получено %s, ожидалось %s)" % [msg, str(got), str(want)])


func _run() -> void:
	test_save_before_49()
	test_single_launch()
	test_wave_51_refused()
	test_queue_within_remainder()
	test_rollback_active_group()
	test_no_win_while_enemies()
	test_endless_has_no_limit()
	test_hud_button_cannot_skip()
	# --- красные проверки известных дефектов ---
	test_defect_queue_over_limit()
	test_defect_campaign_save_above_50()
	test_defect_preview_promises_51()

	if _defects > 0:
		printerr("campaign_boundary_test: КРАСНЫЕ ПРОВЕРКИ — %d известных дефектов, игровые файлы не менялись" % _defects)
	print("campaign_boundary_test: %d passed, %d failed (%d из них — красные проверки дефектов)" % [_pass, _fail, _defects])
	quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------- helpers
## Законное сохранение формата v1 (как `_snapshot()`): ровно те поля, которые
## принимает Sim.restore. Никаких внутренних объектов Sim не подставляется.
func _save(wave_n: int, game_mode: String, material: int = 500, integrity: int = 20) -> Dictionary:
	return {
		"version": 1,
		"wave": wave_n,
		"material": material,
		"integrity": integrity,
		"towers": [],
		"map": "origin",
		"mode": game_mode,
		"best_wave": 0,
	}


# ---------------------------------------------------------------- boundary save
## Законное сохранение перед 49-й: восстановление даёт ровно это состояние.
func test_save_before_49() -> void:
	var s = Sim.new()
	ok(s.restore(_save(49, Sim.MODE_CAMPAIGN)), "кампанийное сохранение перед 49-й восстанавливается")
	eq(s.wave, 49, "волна сохранения — 49")
	eq(s.mode, Sim.MODE_CAMPAIGN, "режим кампании сохранён")
	eq(s.phase, "prep", "после restore фаза — подготовка")
	eq(s.material, 500, "материал из сохранения")
	eq(s.integrity, Sim.MAX_INTEGRITY, "целостность из сохранения")
	eq(s.active_count(), 0, "активных волн после restore нет")
	eq(s.queued_count(), 0, "очередь после restore пуста")
	ok(s.can_start(), "перед 49-й запуск разрешён")
	eq(s.next_wave(), 49, "кнопка указывает на 49-ю")
	var cp: Dictionary = s.checkpoint()
	eq(int(cp.get("wave", -1)), 49, "checkpoint перед стартом тоже указывает на 49")


# ---------------------------------------------------------------- single launch
## Одиночное нажатие на границе запускает ровно одну волну и не перескакивает.
func test_single_launch() -> void:
	var s = Sim.new()
	s.restore(_save(49, Sim.MODE_CAMPAIGN))
	ok(s.start_wave(), "одиночный запуск на границе 49 срабатывает")
	eq(str(s.active_wave_numbers()), "[49]", "запущена ровно 49-я")
	eq(s.queued_count(), 0, "очередь осталась пустой")
	eq(s.phase, "active", "фаза — бой")
	eq(s.wave, 50, "указатель перешёл на 50-ю")
	eq(s.next_wave(), 50, "следующая доступная — 50-я")
	ok(s.can_start(), "50-я ещё доступна")
	ok(s.start_label()["enabled"], "кнопка на 50-й активна")


# ---------------------------------------------------------------- wave 51 refused
## 51-я волна не существует в кампании ни для кнопки, ни для start_specific.
func test_wave_51_refused() -> void:
	var s = Sim.new()
	s.restore(_save(49, Sim.MODE_CAMPAIGN))
	ok(not s.start_specific(Sim.CAMPAIGN_WAVES + 1), "51-я в кампании не запускается через start_specific")
	eq(s.active_count(), 0, "после отказа активных волн нет")
	eq(s.wave, 49, "отказ не сдвигает указатель волны")
	ok(s.last_error != "", "причина отказа записана в last_error")
	ok(s.start_wave(), "49-я запускается")
	s.step(0.05)
	ok(s.start_wave(), "50-я запускается")
	s.step(0.05)
	eq(str(s.active_wave_numbers()), "[49, 50]", "одновременно идут 49-я и 50-я")
	eq(s.next_wave(), Sim.CAMPAIGN_WAVES + 1, "после 50-й указатель — 51")
	ok(not s.can_start(), "на 51-й кнопка заблокирована")
	ok(not s.start_wave(), "start_wave не запускает 51-ю")
	eq(s.active_count(), 2, "51-я не появилась среди активных")


# ---------------------------------------------------------------- queue in limit
## Очередь сверх одной волны, но в пределах остатка (49 и 50) — штатная работа.
func test_queue_within_remainder() -> void:
	var s = Sim.new()
	s.restore(_save(49, Sim.MODE_CAMPAIGN))
	eq(s.queue_waves(2), 2, "в очередь добавлены обе доступные волны (49, 50)")
	eq(s.queued_count(), 2, "в очереди две волны")
	eq(s.next_wave(), 49, "голова очереди — 49")
	ok(s.can_start(), "запуск очереди разрешён")
	ok(s.start_wave(), "вся очередь стартует одним нажатием")
	eq(str(s.active_wave_numbers()), "[49, 50]", "стартовали 49-я и 50-я")
	eq(s.queued_count(), 0, "очередь пуста после старта")
	eq(s.next_wave(), Sim.CAMPAIGN_WAVES + 1, "дальше — только 51, которой нет")


# ---------------------------------------------------------------- rollback
## Рестарт активной серии откатывает к её началу: 50-я не становится новой 49-й.
func test_rollback_active_group() -> void:
	var s = Sim.new()
	s.restore(_save(49, Sim.MODE_CAMPAIGN))
	s.queue_waves(2)
	ok(s.start_wave(), "серия 49+50 запускается одним нажатием")
	eq(str(s.active_wave_numbers()), "[49, 50]", "серия активна")
	s.step(0.6)
	ok(s.enemies.size() > 0, "враги серии на поле")
	var cp: Dictionary = s.checkpoint()
	ok(not cp.is_empty(), "checkpoint активной серии отдаёт сохранение")
	eq(int(cp.get("wave", -1)), 49, "checkpoint возвращает к началу серии (49), а не к 50")
	var r = Sim.new()
	ok(r.restore(cp), "checkpoint активной серии восстанавливается")
	eq(r.wave, 49, "после рестарта снова 49-я")
	eq(r.active_count(), 0, "активных волн после отката нет")
	eq(r.enemies.size(), 0, "врагов после отката нет")
	eq(r.queued_count(), 0, "очередь после отката пуста")
	eq(r.phase, "prep", "после отката — подготовка")
	ok(r.can_start(), "после отката запуск снова разрешён")
	eq(r.next_wave(), 49, "кнопка предлагает 49-ю, а не 50-ю")


# ---------------------------------------------------------------- no win while enemies
## Победа на 50-й волне выдаётся только после зачистки поля.
func test_no_win_while_enemies() -> void:
	var s = Sim.new()
	s.restore(_save(50, Sim.MODE_CAMPAIGN))
	ok(s.can_start(), "перед 50-й запуск разрешён")
	ok(s.start_wave(), "50-я запускается")
	s.step(0.5)
	ok(s.enemies.size() > 0, "на 50-й появились враги")
	eq(s.phase, "active", "фаза — бой")
	ok(s.phase != "win", "победа не выдана, пока враги на поле")
	# Спавн исчерпан, но враги ещё живы: победы быть не должно.
	var entry: Dictionary = s.active_waves[0]
	entry["spawned"] = int(entry["total"])
	s.step(0.1)
	ok(s.enemies.size() > 0, "враги живы при исчерпанном спавне")
	ok(s.phase != "win", "даже с исчерпанным спавном победа ждёт зачистки поля")
	ok(s.waves_in_flight(), "серия ещё в полёте")
	# ГРАНИЧНАЯ ИЗОЛЯЦИЯ (не прохождение): очищаем поле, чтобы увидеть само условие победы.
	s.enemies = []
	s.step(0.1)
	eq(s.phase, "win", "победа наступает после зачистки поля 50-й волны")
	ok(s.best_wave >= Sim.CAMPAIGN_WAVES, "лучшая волна зафиксировала 50")
	ok(not s.can_start(), "после победы запуск запрещён")


# ---------------------------------------------------------------- endless
## Endless не знает лимита 50: высокая волна, длинная очередь, сейв с wave=51.
func test_endless_has_no_limit() -> void:
	var s = Sim.new()
	ok(s.new_game("origin", Sim.MODE_ENDLESS), "новая игра в бесконечном режиме")
	ok(s.start_specific(999), "в endless запускается 999-я волна")
	eq(str(s.active_wave_numbers()), "[999]", "активна 999-я")
	eq(s.wave, 1000, "указатель ушёл на 1000-ю")
	s.step(0.05)
	ok(s.can_start(), "в endless кнопка активна и после 999-й")
	eq(s.queue_waves(40), 40, "в endless очередь не упирается в 50")
	ok(s.start_wave(), "накопленная очередь стартует")
	ok(s.active_count() <= s.max_active_waves(), "потолок одновременных волн соблюдён")
	ok(s.phase != "win", "в endless победы нет")
	var s2 = Sim.new()
	ok(s2.restore(_save(51, Sim.MODE_ENDLESS)), "endless-сохранение с волной 51 восстанавливается")
	ok(s2.can_start(), "после restore можно продолжать")
	ok(s2.start_specific(51), "51-я в endless запускается")


# ---------------------------------------------------------------- HUD button
## Штатная кнопка вызывает только start_wave и не может прыгнуть через волну.
func test_hud_button_cannot_skip() -> void:
	var src: String = ""
	var f := FileAccess.open("res://scripts/hud.gd", FileAccess.READ)
	ok(f != null, "hud.gd читается")
	if f != null:
		src = f.get_as_text()
		f.close()
	ok(src.contains("_btn_wave.pressed.connect(_start_wave)"), "кнопка «Волна» связана с _start_wave")
	ok(src.contains("sim.start_wave()"), "обработчик кнопки вызывает sim.start_wave()")
	ok(not src.contains("start_specific"), "в HUD нет прямого запуска произвольной волны")
	# Поведение того же вызова на границе.
	var s = Sim.new()
	s.restore(_save(49, Sim.MODE_CAMPAIGN))
	ok(s.start_wave(), "путь кнопки на 49-й запускает волну")
	eq(str(s.active_wave_numbers()), "[49]", "кнопка запускает ровно указанную волну, без прыжка")
	eq(s.next_wave(), 50, "следующая — 50, пропуска нет")


# ---------------------------------------------------------------- defects (red)
## Q1 (исправлен): queue_waves() не пускает в кампании волны 51+, поэтому очередь
## на границе пустеет, а после старта 50-й next_wave() показывает служебный
## указатель CAMPAIGN_WAVES+1. Каждый инвариант проверяется отдельно: прежнее
## составное условие `queued_count() == 0 and next_wave() <= 50` противоречило
## контракту (строки выше: указатель 51 — норма, а не дефект).
func test_defect_queue_over_limit() -> void:
	var s = Sim.new()
	s.restore(_save(49, Sim.MODE_CAMPAIGN))
	var added: int = s.queue_waves(5)
	red(added == 2, "Q1 · queue_waves(5) перед 49-й добавил %d волн; в кампании доступны только 49 и 50" % added)
	red(int(s.wave) <= Sim.CAMPAIGN_WAVES + 1, "Q1 · указатель волны ушёл на %d, выше 51" % int(s.wave))
	ok(s.start_wave(), "накопленная очередь всё же стартует")
	eq(str(s.active_wave_numbers()), "[49, 50]", "стартовали только доступные 49 и 50")
	# Пока 50-я идёт: очередь пуста, next_wave() — служебный 51, старт запрещён.
	eq(s.queued_count(), 0, "Q1 · после старта очередь пуста, волн 51+ в ней нет")
	eq(s.next_wave(), Sim.CAMPAIGN_WAVES + 1, "Q1 · пока 50-я идёт, next_wave() — служебный указатель 51")
	ok(not s.can_start(), "Q1 · на служебном указателе 51 старт запрещён")
	var active_before: int = s.active_count()
	s.step(0.05)
	var started_again: bool = s.start_wave()   # попытка запустить 51-ю
	eq(started_again, false, "Q1 · отказ start_wave на 51 не запускает волну")
	eq(s.active_count(), active_before, "Q1 · после отказа активных волн не прибавилось")
	var t = Sim.new()
	t.restore(_save(50, Sim.MODE_CAMPAIGN))
	t.start_wave()
	t.step(0.05)
	var refused: bool = t.start_wave()   # попытка запустить 51-ю
	red(not refused and t.queued_count() == 0, "Q1 · отказанный старт 51-й оставляет её в очереди (queued=%d)" % t.queued_count())
	eq(t.active_count(), 1, "Q1 · отказанный старт 51-й не добавил активных волн")


## ДЕФЕКТ Q2: restore() принимает кампанийное сохранение с wave > 50. Старт после
## него запрещён (next_wave > 50), step() не выполняется (фаза не active), победа
## не наступает (_last_started = -1) — кампания навсегда замирает. Такое состояние
## создаёт Q1 (сейв после queue_waves), а значит тупик достижим через сейв.
func test_defect_campaign_save_above_50() -> void:
	var s = Sim.new()
	var accepted: bool = s.restore(_save(54, Sim.MODE_CAMPAIGN))
	red(not accepted, "Q2 · restore принимает кампанийное сохранение с волной 54 (выше 50)")
	var can_start_now: bool = s.can_start()
	var started: bool = s.start_wave()
	red(can_start_now or started or s.phase == "win",
		"Q2 · кампания с wave=54 после restore не может ни стартовать, ни победить (phase=%s, can_start=%s)" % [s.phase, str(can_start_now)])


## ДЕФЕКТ Q3: на активной последней волне кампании wave_preview() берёт next_wave()
## — служебный указатель 51 — и показывает прогноз волны, которой нет («Волна 51»).
## Контракт: пока 50-я идёт, полоса сообщает о финале; в endless 51-я — обычная
## волна и прогнозируется как всегда.
func test_defect_preview_promises_51() -> void:
	var s = Sim.new()
	s.restore(_save(50, Sim.MODE_CAMPAIGN))
	ok(s.start_wave(), "Q3 · 50-я запускается для проверки прогноза")
	eq(s.next_wave(), Sim.CAMPAIGN_WAVES + 1, "Q3 · пока 50-я идёт, указатель — служебный 51")
	s.step(0.05)
	var text: String = s.wave_preview()
	red(
		text.to_lower().contains("финал") and not text.contains("Волна %d" % (Sim.CAMPAIGN_WAVES + 1)),
		"Q3 · на активной 50-й wave_preview() обещает 51-ю вместо финала: «%s»" % text
	)
	# Endless: 51-я существует и прогнозируется обычно, как любая другая волна.
	var e = Sim.new()
	ok(e.new_game("origin", Sim.MODE_ENDLESS), "Q3 · endless-игра создана")
	ok(e.start_specific(50), "Q3 · в endless 50-я запускается")
	e.step(0.05)
	eq(e.next_wave(), Sim.CAMPAIGN_WAVES + 1, "Q3 · в endless после 50-й указатель — 51")
	eq(
		e.wave_preview(),
		WaveGen.preview(Sim.CAMPAIGN_WAVES + 1, Maps.resolve("origin"), Sim.Chaos.NAMES, Sim.MODE_ENDLESS, e.wave_config(51)),
		"Q3 · в endless 51-я прогнозируется как обычная волна"
	)