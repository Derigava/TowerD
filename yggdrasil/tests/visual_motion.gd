extends SceneTree
## S7 · Динамика боя по РЕАЛЬНЫМ событиям Sim — независимый графический стенд.
##
## Зачем: сравнить «до/после» правок анимации атак на ОДНОМ и том же сценарии.
## Стенд ничего не подменяет:
##   * Sim шагает сам — сцена `scenes/game.tscn` крутится игровым процессом,
##     `--fixed-fps 60` даёт ровно один шаг Sim (1/60 с) на кадр движка, speed=1;
##   * башни ставятся штатным `sim.build()`, волна — штатным `sim.start_wave()`;
##   * момент старта атаки определяется по ПЕРВОМУ РЕАЛЬНОМУ событию `sim.shots`
##     нужного вида (для roots — пульс активной зоны), без подстановки событий,
##     без правки ttl и без прямого вызова draw.
##
## Съёмка: viewport окна 1152×648 после `RenderingServer.frame_post_draw`, 24
## кадра на клип с шагом 30 fps (каждый второй кадр движка 60 fps) →
## 0,00…0,77 с от старта атаки: 0,09 с жизни события (SHOT_TTL) и последующие 0,7 с.
##
## Клипы (каждый в своей папке shots/<tag>/000.png..023.png):
##   rocket    — первый залп ракетницы с дистанции > 2 клеток;
##   tentacles — первый удар щупалец, накрывающий несколько врагов сразу;
##   roots     — пульс активной зоны корней, в которую уже зашёл живой враг;
##   mixed     — заполненное поле: башни разных фракций и живые враги,
##               первая же атака по живому врагу (поле уже в бою).
## В каждом клипе — обычный игровой HUD (не меню, не пауза, без оверлеев).
##
## Запуск ИЗ КОРНЯ проекта (нужен реальный рендер, не --headless):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --audio-driver Dummy --fixed-fps 60 \
##       --path yggdrasil -s tests/visual_motion.gd -- --out=/абсолютная/папка
##
## FAIL (exit 1): события нужного вида нет за отведённое время; нет движения
## (Sim не сдвинул врагов или кадры не отличаются); неверный размер/битый PNG;
## в кадре меню или пауза; HUD не привязан к Sim.

const CAP_W: int = 1152
const CAP_H: int = 648
const CLIP_FRAMES: int = 24          ## кадров на клип
const CLIP_FPS: int = 30             ## шаг съёмки
const ENGINE_FPS: int = 60           ## --fixed-fps 60
const STRIDE: int = ENGINE_FPS / CLIP_FPS  ## 2 кадра движка на кадр клипа
const SHOT_TTL: float = 0.09         ## SHOT_TTL из sim.gd (только для диагностики)
const MAX_WAIT_FRAMES: int = 1800    ## 30 с боя на ожидание старта атаки
const MIN_CLIP_BYTES: int = 15000    ## пустой/битый PNG отсекаем
const PIXEL_STEP: int = 16           ## сравниваем каждый 4-й пиксель (RGBA8)
const MIN_PAIR_DIFF: int = 40        ## «кадр изменился» в выборке
const MIN_MOTION_PAIRS: int = 12     ## столько пар из 23 должны отличаться
const MIN_TOTAL_DIFF: int = 150      ## разница первого и последнего кадра
const MAP_ID: String = "origin"
const WAVE: int = 5                  ## реальная волна игры: 16 врагов, спавн 0.35 с

var _out: String = ""
var _pass: int = 0
var _fail: int = 0
var _game: Node = null
var _hud: Control = null
var _clip_frames: int = 0
var _clips_failed: int = 0
var _written: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--out="):
			_out = s.substr(6)
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


# ---------------------------------------------------------------- clips
## Башни клипа: только штатные клетки поля (маршрут «Пролом» — строка y=3, поле
## 15×7), поэтому все постройки валидны и стоят ВНЕ дороги.
func _specs() -> Array:
	return [
		{
			"tag": "rocket",
			"kind": "rocket",
			"note": "ракетница: первый залп с дистанции > 2 клеток",
			"towers": [{"cell": Vector2i(5, 2), "id": "rocket"}],
			"check_x1": true,
		},
		{
			"tag": "tentacles",
			"kind": "tentacles",
			"note": "щупальца: удар по нескольким врагам сразу",
			"towers": [{"cell": Vector2i(2, 2), "id": "tentacles"}],
			"check_x1": false,
		},
		{
			"tag": "roots",
			"kind": "roots",
			"note": "корни: пульс активной зоны с живым врагом внутри",
			"towers": [{"cell": Vector2i(6, 2), "id": "roots"}],
			"check_x1": false,
		},
		{
			"tag": "mixed",
			"kind": "*",
			"note": "смешанный бой: заполненное поле, башни разных фракций",
			"check_x1": false,
			# Заполненное поле: слева поддержка (не бьёт по спавну), справа — оборона
			# всех шести фракций. Поэтому первое событие sim.shots наступает, когда
			# враги уже растянулись по дороге, и кадр показывает бой, а не пустой вход.
			"towers": [
				# Алхимики
				{"cell": Vector2i(0, 1), "id": "transmute"},
				{"cell": Vector2i(0, 5), "id": "expander"},
				# Хроно
				{"cell": Vector2i(1, 2), "id": "slow"},
				{"cell": Vector2i(1, 4), "id": "haste"},
				# Природа
				{"cell": Vector2i(3, 4), "id": "collector"},
				{"cell": Vector2i(11, 4), "id": "roots"},
				{"cell": Vector2i(13, 4), "id": "seeds"},
				# Легион
				{"cell": Vector2i(5, 2), "id": "turret"},
				{"cell": Vector2i(9, 2), "id": "laser"},
				{"cell": Vector2i(13, 2), "id": "rocket"},
				# Культ
				{"cell": Vector2i(5, 4), "id": "curse"},
				{"cell": Vector2i(7, 2), "id": "tentacles"},
				{"cell": Vector2i(14, 1), "id": "link"},
				# Элементалисты
				{"cell": Vector2i(7, 4), "id": "fire"},
				{"cell": Vector2i(9, 4), "id": "cold"},
				{"cell": Vector2i(11, 2), "id": "electric"},
			],
		},
	]


func _run() -> void:
	if _out.is_empty():
		printerr("visual_motion: нужен -- --out=<абсолютная папка>")
		_fail += 1
		_done()
		return
	if not _out.is_absolute_path():
		printerr("visual_motion: --out должен быть абсолютным путём (got %s)" % _out)
		_fail += 1
		_done()
		return
	var mk := DirAccess.make_dir_recursive_absolute(_out)
	ok(mk == OK or DirAccess.dir_exists_absolute(_out), "папка вывода доступна: %s" % _out)
	if not DirAccess.dir_exists_absolute(_out):
		_done()
		return

	(root as Window).size = Vector2i(CAP_W, CAP_H)
	_game = load("res://scenes/game.tscn").instantiate()
	# Приёмка без старых сохранений: пустой путь = ничего не читаем и не пишем.
	_game.save_path = ""
	root.add_child(_game)
	await _settle(6)
	_hud = _game.hud
	if not _boot_checks():
		_done()
		return

	for spec in _specs():
		await _run_clip(spec)
	_done()


func _done() -> void:
	print("visual_motion: %d passed, %d failed, клипов с ошибкой: %d" % [_pass, _fail, _clips_failed])
	print("visual_motion: файлов снято %d (out=%s)" % [_written.size(), _out])
	quit(1 if (_fail > 0 or _clips_failed > 0) else 0)


# ---------------------------------------------------------------- boot contract
func _boot_checks() -> bool:
	ok(_game != null, "сцена game.tscn загружена")
	ok(_hud != null and is_instance_valid(_hud), "HUD на месте")
	if _hud == null:
		return false
	ok(_hud.sim == _game.sim, "HUD привязан к реальному Sim сцены")
	ok(String(_game.save_path) == "", "save_path пуст: сохранения не читаются/не пишутся")
	# Здесь Sim обязан шагать ИГРОВЫМ процессом (фиксированный fps), а не вручную.
	ok(bool(_game.is_physics_processing()), "physics_process сцены включён: Sim шагает игровым процессом")
	ok(bool(_hud.is_processing()), "HUD анимируется своим _process (кадр живой, не заморожен)")
	var win := root as Window
	ok(win.size.x == CAP_W and win.size.y == CAP_H,
		"окно %dx%d (got %dx%d)" % [CAP_W, CAP_H, win.size.x, win.size.y])
	ok(is_equal_approx(float(_hud._W), float(CAP_W)) and is_equal_approx(float(_hud._H), float(CAP_H)),
		"HUD разложен по кадру %dx%d (got %sx%s)" % [CAP_W, CAP_H, str(_hud._W), str(_hud._H)])
	ok(Engine.get_physics_ticks_per_second() == ENGINE_FPS,
		"частота физики %d Гц (got %d)" % [ENGINE_FPS, Engine.get_physics_ticks_per_second()])
	ok(_modal_clear(), "на старте нет меню/паузы/оверлеев")
	print("boot: окно %dx%d, физика %d Гц, fixed step=1/%d, speed=%d" % [
		win.size.x, win.size.y, Engine.get_physics_ticks_per_second(), ENGINE_FPS,
		int(_game.sim.speed)])
	return true


## В кадре должен быть обычный игровой HUD: ни меню, ни паузы, ни оверлеев.
func _modal_clear() -> bool:
	if _hud == null or not is_instance_valid(_hud):
		return false
	if String(_hud._active_modal()) != "":
		return false
	if _hud._menu_overlay and (bool(_hud._menu_overlay.visible) or bool(_hud._menu_overlay.is_open())):
		return false
	if _hud._onboarding and bool(_hud._onboarding.visible):
		return false
	return true


# ---------------------------------------------------------------- one clip
func _run_clip(spec: Dictionary) -> void:
	var tag := String(spec["tag"])
	var dir: String = _out.path_join(tag)
	var mk := DirAccess.make_dir_recursive_absolute(dir)
	ok(mk == OK or DirAccess.dir_exists_absolute(dir), "%s: папка клипа: %s" % [tag, dir])
	if not DirAccess.dir_exists_absolute(dir):
		_clips_failed += 1
		return
	_clip_frames = 0
	if not await _prepare(spec):
		_clips_failed += 1
		return
	print("%s: сценарий — %s" % [tag, String(spec["note"])])

	var start: Dictionary = await _wait_start(spec)
	if not bool(start["found"]):
		_fail += 1
		_clips_failed += 1
		printerr("  FAIL: %s: за %d кадров (%.2f с боя) нужного события sim.shots нет (%s)" % [
			tag, _clip_frames, float(_clip_frames) / float(ENGINE_FPS), String(start["reason"])])
		return

	var sim = _game.sim
	var events: Array = start["events"]
	# ---- диагностика старта: координаты, вид, тайминг, ttl
	var e0: Dictionary = events[0]
	var from: Vector2 = e0["from"]
	var to: Vector2 = e0["to"]
	var dist: float = from.distance_to(to)
	var radius: float = float(e0.get("radius", 0.0))
	var kinds: Dictionary = {}
	for e in events:
		kinds[String(e["kind"])] = true
	print("%s: СТАРТ кадра=%d t=%.3f с | событий в кадре=%d | виды=%s | первое: %s from=%s to=%s dist=%.2f клеток radius=%.2f ttl=%.3f (SHOT_TTL=%.3f)" % [
		tag, _clip_frames, float(_clip_frames) / float(ENGINE_FPS), events.size(),
		", ".join(PackedStringArray(kinds.keys())), String(e0["kind"]), str(from), str(to),
		dist, radius, float(e0.get("ttl", 0.0)), SHOT_TTL])
	ok(events.size() >= 1, "%s: событие %s найдено в кадре %d" % [tag, String(e0["kind"]), _clip_frames])
	ok(_modal_clear(), "%s: в момент старта атаки HUD обычный (нет меню/паузы)" % tag)
	ok(not bool(sim.paused), "%s: игра не на паузе в момент старта атаки" % tag)
	ok(String(sim.phase) == "active", "%s: фаза боя active (got %s)" % [tag, String(sim.phase)])
	# Анимация события обязана дойти до слоя отрисовки HUD (это чистая функция
	# attack_fx.build поверх тех же sim.shots; draw не вызывается).
	var prims: Array = _hud._shot_fx_primitives(sim.shots)
	ok(prims.size() >= 1, "%s: у HUD есть примитивы для события (%d)" % [tag, prims.size()])
	print("%s: примитивов HUD на кадре старта=%d, живых врагов=%d" % [tag, prims.size(), _alive(sim)])

	var before: Dictionary = _enemy_snapshot(sim)

	# ---- кадр 000 — тот самый кадр, в котором Sim породил событие (уже отрисован)
	var frame0: Image = _grab()
	if not _save_frame(tag, 0, frame0):
		_fail += 1
		_clips_failed += 1
		return
	var prev: Image = frame0
	var total_diff: int = 0
	var motion_pairs: int = 0
	var first_diff: int = -1

	# ---- кадры 001..023: шаг 30 fps (каждый второй кадр движка)
	for i in range(1, CLIP_FRAMES):
		for k in range(STRIDE):
			await _next_frame()
		var img: Image = _grab()
		if not _save_frame(tag, i, img):
			_fail += 1
			_clips_failed += 1
			return
		var d: int = _diff_pixels(prev, img)
		if first_diff < 0:
			first_diff = d
		if d >= MIN_PAIR_DIFF:
			motion_pairs += 1
		total_diff += maxi(0, d)
		prev = img

	ok(_modal_clear(), "%s: к последнему кадру HUD остаётся игровым (нет меню/паузы)" % tag)
	ok(not bool(sim.paused), "%s: игра не на паузе к последнему кадру" % tag)

	# ---- движение: данные Sim и пиксели кадра
	var after: Dictionary = _enemy_snapshot(sim)
	var moved: Array = _moved_enemies(before, after)
	var alive: int = _alive(sim)
	ok(motion_pairs >= MIN_MOTION_PAIRS,
		"%s: кадры отличаются (пар с движением %d из %d, порог %d)" % [tag, motion_pairs, CLIP_FRAMES - 1, MIN_MOTION_PAIRS])
	ok(total_diff >= MIN_TOTAL_DIFF,
		"%s: суммарное изменение кадра %d (порог %d)" % [tag, total_diff, MIN_TOTAL_DIFF])
	ok(moved.size() >= 1 or alive == 0,
		"%s: враги в Sim сдвинулись за клип (%d двигались из %d живых)" % [tag, moved.size(), alive])
	print("%s: КАДРЫ 001..023 через %d кадр(а) движка = %.1f fps | t=%.3f…%.3f с" % [
		tag, STRIDE, float(ENGINE_FPS) / float(STRIDE),
		float(_clip_frames) / float(ENGINE_FPS),
		float(_clip_frames + STRIDE * (CLIP_FRAMES - 1)) / float(ENGINE_FPS)])
	print("%s: движение — живых врагов=%d, сдвинулись=%d, пар с движением=%d/%d, изменилось пикселей суммарно=%d (первая пара %d)" % [
		tag, alive, moved.size(), motion_pairs, CLIP_FRAMES - 1, total_diff, first_diff])
	print("%s: снято %d кадров %dx%d в %s (000.png..%03d.png)" % [
		tag, CLIP_FRAMES, CAP_W, CAP_H, dir, CLIP_FRAMES - 1])


## Постановка сцены: сброс на карту, реальное строительство, штатный старт волны.
func _prepare(spec: Dictionary) -> bool:
	var tag := String(spec["tag"])
	var sim = _game.sim
	ok(sim.new_game(MAP_ID), "%s: карта %s запускается (%s)" % [tag, MAP_ID, String(sim.last_error)])
	ok(String(sim.map_id) == MAP_ID, "%s: активная карта %s" % [tag, MAP_ID])
	ok(int(sim.speed) == 1, "%s: скорость симуляции 1х (got %d)" % [tag, int(sim.speed)])
	ok(not bool(sim.paused), "%s: игра не на паузе перед стартом" % tag)
	await _settle(2)

	sim.material = 100000
	var towers: Array = spec["towers"]
	var built: int = 0
	for t in towers:
		var cell: Vector2i = t["cell"]
		var tid := String(t["id"])
		if bool(sim.build(cell, tid)):
			built += 1
		else:
			printerr("  build %s at %s: %s" % [tid, str(cell), String(sim.last_error)])
	ok(built == towers.size(), "%s: построено %d/%d башен штатным build()" % [tag, built, towers.size()])
	var factions: Dictionary = {}
	for cell in sim.towers:
		var id := String(sim.towers[cell]["id"])
		for f in sim.FACTIONS:
			if (sim.FACTIONS[f] as Array).has(id):
				factions[f] = true
	if tag == "mixed":
		ok(factions.size() >= 3, "mixed: на поле башни разных фракций (%d: %s)" % [
			factions.size(), ", ".join(PackedStringArray(factions.keys()))])
		print("mixed: фракций на поле=%d (%s), башен=%d" % [
			factions.size(), ", ".join(PackedStringArray(factions.keys())), sim.towers.size()])

	sim.wave = WAVE
	ok(sim.start_wave(), "%s: волна %d стартует штатным start_wave() (%s)" % [tag, int(sim.wave), String(sim.last_error)])
	ok(String(sim.phase) == "active", "%s: фаза боя active (got %s)" % [tag, String(sim.phase)])
	ok(not bool(sim.paused), "%s: игра не на паузе после старта волны" % tag)

	# Один кадр движка = ровно один шаг Sim 1/60 при speed=1: проверяем по реальному
	# смещению врага в первом клипе (в нём нет ни замедления, ни порталов).
	if bool(spec.get("check_x1", false)):
		for i in range(3):
			await _next_frame()
		ok(sim.enemies.size() >= 1, "%s: волна действительно породила врагов (%d)" % [tag, sim.enemies.size()])
		if sim.enemies.size() >= 1:
			var p: float = float(sim.enemies[0]["progress"])
			var want: float = 3.0 * float(sim.enemies[0]["speed_base"]) / float(ENGINE_FPS)
			ok(absf(p - want) < 1e-4, "%s: 1 кадр = 1 шаг Sim 1/60 (progress=%.4f, ожидалось %.4f)" % [tag, p, want])
			print("%s: шаг симуляции — progress=%.4f за 3 кадра (ровно %.4f/кадр)" % [
				tag, p, float(sim.enemies[0]["speed_base"]) / float(ENGINE_FPS)])
	return String(sim.phase) == "active"


## Ждём первый кадр, в котором Sim породил событие нужного вида (с гейтами клипа).
func _wait_start(spec: Dictionary) -> Dictionary:
	var sim = _game.sim
	var reason := ""
	while _clip_frames < MAX_WAIT_FRAMES:
		await _next_frame()
		_clip_frames += 1
		var pick: Dictionary = _pick(spec, sim)
		reason = String(pick.get("reason", ""))
		if bool(pick.get("hit", false)):
			return {"found": true, "events": pick["events"]}
	return {"found": false, "events": [], "reason": reason}


## Отбор событий кадра. Гейты взяты из контракта карточки, а не из удобства:
##   rocket    — дистанция залпа > 2 клеток;
##   tentacles — несколько врагов в одном ударе (событие на каждого);
##   roots     — активная зона: живой враг уже внутри радиуса пульса;
##   mixed     — любой вид, но с реальной целью (from != to, т.е. атака по живому
##               врагу, а не самопульс зоны) и не меньше 4 живых врагов на поле.
func _pick(spec: Dictionary, sim) -> Dictionary:
	var want := String(spec["kind"])
	var evs: Array = []
	for s in sim.shots:
		if not (s is Dictionary):
			continue
		if float(s.get("ttl", 0.0)) <= 0.0:
			continue
		var k := String(s.get("kind", ""))
		if want != "*" and k != want:
			continue
		evs.append(s)
	if evs.is_empty():
		return {"hit": false, "events": [], "reason": "нет живых событий %s" % want}

	match String(spec["tag"]):
		"rocket":
			var far: Array = []
			for e in evs:
				var a: Vector2 = e["from"]
				var b: Vector2 = e["to"]
				if a.distance_to(b) > 2.0:
					far.append(e)
			if far.is_empty():
				return {"hit": false, "events": [], "reason": "залп ближе 2 клеток"}
			return {"hit": true, "events": far}
		"tentacles":
			if evs.size() < 2:
				return {"hit": false, "events": [], "reason": "удар только по одному врагу (%d)" % evs.size()}
			return {"hit": true, "events": evs}
		"roots":
			var with_enemy: Array = []
			for e in evs:
				var c: Vector2 = e["to"]
				var r: float = float(e.get("radius", 0.0))
				for en in sim.enemies:
					if float(en.get("hp", 0.0)) <= 0.0:
						continue
					if c.distance_to(sim.enemy_position(en)) <= r:
						with_enemy.append(e)
						break
			if with_enemy.is_empty():
				return {"hit": false, "events": [], "reason": "зона пустая: врагов в радиусе нет"}
			return {"hit": true, "events": with_enemy}
		"mixed":
			var real: Array = []
			for e in evs:
				var a2: Vector2 = e["from"]
				var b2: Vector2 = e["to"]
				if a2.distance_to(b2) <= 0.001:
					continue
				real.append(e)
			if real.is_empty():
				return {"hit": false, "events": [], "reason": "атак по живым врагам нет"}
			if _alive(sim) < 4:
				return {"hit": false, "events": [], "reason": "врагов на поле %d (<4): поле не в бою" % _alive(sim)}
			return {"hit": true, "events": real}
	return {"hit": true, "events": evs}


# ---------------------------------------------------------------- frame helpers
## Ровно один кадр движка: физика (шаг Sim 1/60) → отрисовка → frame_post_draw.
func _next_frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _settle(n: int) -> void:
	for i in range(n):
		await _next_frame()


func _grab() -> Image:
	return (root as Window).get_texture().get_image()


func _alive(sim) -> int:
	var n := 0
	for e in sim.enemies:
		if float(e.get("hp", 0.0)) > 0.0:
			n += 1
	return n


func _enemy_snapshot(sim) -> Dictionary:
	var out: Dictionary = {}
	for e in sim.enemies:
		out[int(e["id"])] = float(e.get("progress", 0.0))
	return out


func _moved_enemies(before: Dictionary, after: Dictionary) -> Array:
	var out: Array = []
	for id in after:
		if not before.has(id):
			continue
		if absf(float(after[id]) - float(before[id])) > 1e-4:
			out.append(id)
	return out


## Сравнение кадров по выборке (каждый 4-й пиксель RGBA8): сколько пикселей
## изменилось заметнее порога. Дешёвая, но честная проверка «картинка живая».
func _diff_pixels(a: Image, b: Image) -> int:
	if a == null or b == null:
		return -1
	if a.get_width() != b.get_width() or a.get_height() != b.get_height():
		return -1
	var pa := a.get_data()
	var pb := b.get_data()
	if pa.size() == 0 or pa.size() != pb.size():
		return -1
	var n := pa.size()
	var changed := 0
	var i := 0
	while i + 3 < n:
		if absi(int(pa[i]) - int(pb[i])) > 8 \
				or absi(int(pa[i + 1]) - int(pb[i + 1])) > 8 \
				or absi(int(pa[i + 2]) - int(pb[i + 2])) > 8:
			changed += 1
		i += PIXEL_STEP
	return changed


func _save_frame(tag: String, index: int, img: Image) -> bool:
	if img == null:
		printerr("  FAIL: %s/%03d.png: viewport вернул null" % [tag, index])
		return false
	if img.get_width() != CAP_W or img.get_height() != CAP_H:
		printerr("  FAIL: %s/%03d.png: размер %dx%d, нужен %dx%d" % [
			tag, index, img.get_width(), img.get_height(), CAP_W, CAP_H])
		return false
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var path: String = _out.path_join(tag).path_join("%03d.png" % index)
	var err: int = img.save_png(path)
	if err != OK:
		printerr("  FAIL: %s: PNG не записан (%d)" % [path, err])
		return false
	if not FileAccess.file_exists(path):
		printerr("  FAIL: %s: файла нет после записи" % path)
		return false
	var bytes: int = FileAccess.get_file_as_bytes(path).size()
	if bytes < MIN_CLIP_BYTES:
		printerr("  FAIL: %s: кадр пустой (%d байт)" % [path, bytes])
		return false
	_written.append(path)
	return true
