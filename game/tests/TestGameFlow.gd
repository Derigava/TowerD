extends Node
## Интеграционный тест полного игрового цикла (headless).
##
## Запуск:
##   Godot_v4.8-stable_linux.x86_64 --headless --path game res://tests/TestGameFlow.tscn
##
## Принципы:
## - тест детерминирован: GameClock принудительно ставится на паузу, симуляция
##   прокручивается только ручными вызовами GameWorld.simulate(dt);
## - каждый пункт — отдельное утверждение с говорящим именем;
## - игровой код не изменяется.

const GAME_SCENE := preload("res://scenes/Game.tscn")
const MENU_SCENE := preload("res://scenes/screens/Menu.tscn")
const DT := 0.05

var _passed := 0
var _failed := 0

var _game: Node = null
var _world: Node = null


func _ready() -> void:
	seed(1234567)
	print("=== TestGameFlow ===")
	await _run_all()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	# Teardown: останавливаем звук, чтобы к выходу не осталось играющих
	# playback-объектов (иначе Godot печатает ObjectDB/resource leak warnings).
	if Audio.has_method("stop_all"):
		Audio.stop_all()
	if Audio.has_method("clear_stream_cache"):
		Audio.clear_stream_cache()
	await get_tree().process_frame
	get_tree().quit(0 if _failed == 0 else 1)


func _run_all() -> void:
	await _test_normal_match()
	await _test_wave_limit_victory()
	await _test_turret_limit()
	await _test_menu_smoke()


# --------------------------------------------------------------- utilities ---

func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else "  (" + detail + ")"
		print("FAIL: " + title + suffix)


func _check_near(title: String, actual: float, expected: float, eps: float = 0.1,
		detail: String = "") -> void:
	var ok := absf(actual - expected) <= eps
	var text := "actual=%.4f expected=%.4f" % [actual, expected]
	if not detail.is_empty():
		text += " " + detail
	_check(title, ok, text)


## Создаёт Game.tscn, добавляет в дерево и сразу инициализирует.
## setup() вызывается синхронно, поэтому отложенный _fallback_setup из Game.gd
## увидит _initialized == true и не перезапишет наши параметры.
func _spawn_game(params: Dictionary) -> Node:
	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	game.setup(params)
	# Автоматические тики GameClock отключены: симуляция только ручная.
	GameClock.set_paused(true)
	await get_tree().process_frame
	return game


func _despawn_game() -> void:
	if is_instance_valid(_game):
		_game.queue_free()
		_game = null
		_world = null
		await get_tree().process_frame
		await get_tree().process_frame


func _simulate(seconds: float) -> void:
	var steps := int(round(seconds / DT))
	for i in steps:
		if not is_instance_valid(_world):
			return
		_world.simulate(DT)


## Убивает всех живых врагов огромным уроном (для прокрутки волн без турели).
func _kill_all_enemies() -> int:
	var killed := 0
	if not is_instance_valid(_world):
		return 0
	for enemy in _world.enemies:
		if is_instance_valid(enemy) and enemy.alive:
			enemy.take_damage(1.0e9)
			killed += 1
	return killed


func _find_buttons(node: Node, out: Array) -> void:
	if node is Button:
		out.append(node)
	for child in node.get_children():
		_find_buttons(child, out)


func _button_texts(root: Node) -> Array[String]:
	var buttons: Array = []
	_find_buttons(root, buttons)
	var texts: Array[String] = []
	for button in buttons:
		texts.append((button as Button).text)
	return texts


# ---------------------------------------------------- 1-7: обычный матч ---

func _test_normal_match() -> void:
	print("--- normal match ---")
	_game = await _spawn_game({
		"mode": "normal",
		"difficulty": "easy",
		"map_id": "map1",
	})
	_world = _game.get_node("World")

	# --- GameState -----------------------------------------------------------
	_check("game state: cash == 30", GameState.cash == 30, "cash=%d" % GameState.cash)
	_check("game state: lives == 10", GameState.lives == 10, "lives=%d" % GameState.lives)
	_check("game state: wave >= 1 after setup", GameState.wave >= 1, "wave=%d" % GameState.wave)
	_check("game state: map_id == map1", GameState.map_id == "map1", GameState.map_id)
	_check("game state: mode == normal", GameState.mode == "normal", GameState.mode)

	# --- GameWorld -----------------------------------------------------------
	_check("world: map_name == Classic", _world.map_name == "Classic", _world.map_name)
	_check("world: 13 waypoints", _world.waypoints.size() == 13,
		"size=%d" % _world.waypoints.size())
	_check_near("world: base_position.x ~= 574.9", _world.base_position.x, 574.9, 0.1)
	_check_near("world: base_position.y ~= 75.7", _world.base_position.y, 75.7, 0.1)
	var road: Node = _world.get_node("Road")
	var road_length := float(road.get_total_length())
	_check("world: road length > 0", road_length > 0.0, "length=%.2f" % road_length)

	# --- Постройка турели ----------------------------------------------------
	var build_point := Vector2(250, 300)
	_check("world: build point is placeable", _world.can_place(build_point),
		str(build_point))

	var cash_before := GameState.cash
	var turrets_before: int = _world.turrets.size()
	var built: bool = _world.build_turret("Blue", build_point)
	_check("turret: build at valid point returns true", built)
	_check("turret: turrets array grew by 1",
		_world.turrets.size() == turrets_before + 1,
		"before=%d after=%d" % [turrets_before, _world.turrets.size()])
	_check("turret: cash decreased by cost 10", GameState.cash == cash_before - 10,
		"before=%d after=%d" % [cash_before, GameState.cash])
	_check("turret: GameState.turret_count == 1", GameState.turret_count == 1,
		"count=%d" % GameState.turret_count)

	# --- Невалидная точка: прямо на вейпоинте (на дороге) --------------------
	var waypoint: Vector2 = _world.waypoints[2]
	var cash_before_bad := GameState.cash
	var turrets_before_bad: int = _world.turrets.size()
	var count_before_bad: int = GameState.turret_count
	var built_bad: bool = _world.build_turret("Blue", waypoint)
	_check("turret: build on road waypoint returns false", not built_bad,
		"waypoint=%s" % str(waypoint))
	_check("turret: failed build does not spend cash",
		GameState.cash == cash_before_bad,
		"before=%d after=%d" % [cash_before_bad, GameState.cash])
	_check("turret: failed build keeps turret arrays unchanged",
		_world.turrets.size() == turrets_before_bad
			and GameState.turret_count == count_before_bad)

	# Граничные случаи размещения: база и выход за карту.
	var cash_before_edge := GameState.cash
	_check("turret: build on base returns false",
		not _world.build_turret("Blue", _world.base_position))
	_check("turret: build outside map rect returns false",
		not _world.build_turret("Blue", Vector2(-50, -50)))
	_check("turret: edge-case rejects do not spend cash",
		GameState.cash == cash_before_edge, "cash=%d" % GameState.cash)

	# --- Симуляция 60 секунд -------------------------------------------------
	var cash_after_build := GameState.cash
	var saw_enemy := false
	var max_wave := GameState.wave
	var max_enemies := 0
	var reached_game_over := false

	for i in int(round(60.0 / DT)):
		_world.simulate(DT)
		saw_enemy = saw_enemy or _world.enemy_count() > 0
		max_enemies = maxi(max_enemies, _world.enemy_count())
		max_wave = maxi(max_wave, GameState.wave)
		if GameState.game_over:
			reached_game_over = true
			break

	_check("sim: enemies were spawned", saw_enemy,
		"max_enemies=%d kills=%d" % [max_enemies, GameState.total_kills])
	_check("sim: wave advanced to >= 2", max_wave >= 2,
		"max_wave=%d kills=%d" % [max_wave, GameState.total_kills])
	_check("sim: match survived 60s (lives > 0)", not reached_game_over,
		"lives=%d game_over=%s kills=%d" % [GameState.lives, str(GameState.game_over),
			GameState.total_kills])

	# --- Экономика -----------------------------------------------------------
	_check("economy: cash never negative", GameState.cash >= 0, "cash=%d" % GameState.cash)
	if GameState.total_kills > 0:
		_check("economy: bounty credited on kills (cash grew after build)",
			GameState.cash >= cash_after_build,
			"after_build=%d now=%d kills=%d" % [cash_after_build, GameState.cash,
				GameState.total_kills])
	else:
		_check("economy: at least one kill for bounty check", false,
			"total_kills=0")

	# --- Game over -----------------------------------------------------------
	var finish_results: Array = []
	var on_finish := func(victory: bool) -> void:
		finish_results.append(victory)
	GameState.match_finished.connect(on_finish)

	var wave_before_over := GameState.wave
	var enemies_before_over: int = _world.enemies.size()
	GameState.lose_life(10)

	_check("game over: lives == 0", GameState.lives == 0, "lives=%d" % GameState.lives)
	_check("game over: game_over == true", GameState.game_over)
	_check("game over: match_finished(false) emitted once",
		finish_results.size() == 1 and finish_results[0] == false,
		str(finish_results))

	# После game_over world.simulate должен молча выходить: ни спавна, ни волн.
	_simulate(1.0)
	_check("game over: no new enemies spawn after game over",
		_world.enemies.size() <= enemies_before_over,
		"before=%d after=%d" % [enemies_before_over, _world.enemies.size()])
	_check("game over: wave does not advance after game over",
		GameState.wave == wave_before_over,
		"before=%d after=%d" % [wave_before_over, GameState.wave])

	GameState.match_finished.disconnect(on_finish)
	await _despawn_game()


# --------------------------------------- 8: победа по лимиту волн ---

func _test_wave_limit_victory() -> void:
	print("--- wave limit victory ---")
	_game = await _spawn_game({
		"mode": "challenge",
		"difficulty": "easy",
		"map_id": "map1",
		"challenge": {
			"objective": "w,2",
			"difficulty": "easy",
			"cash": 30,
			"wavesize": "10",
			"wavespeed": "60",
		},
		"cash": 30,
		"wave_limit": 2,
	})
	_world = _game.get_node("World")

	_check("challenge: wave_limit == 2", GameState.wave_limit == 2,
		"wave_limit=%d" % GameState.wave_limit)
	_check("challenge: mode == challenge", GameState.mode == "challenge", GameState.mode)
	_check("challenge: wave_limit_reached() false at start",
		not GameState.wave_limit_reached(), "wave=%d" % GameState.wave)

	var finish_results: Array = []
	var on_finish := func(victory: bool) -> void:
		finish_results.append(victory)
	GameState.match_finished.connect(on_finish)

	# Прокручиваем волны: каждый тик добиваем появившихся врагов, чтобы не
	# зависеть от DPS турели и не потерять жизни. Сама логика волн и победы
	# остаётся штатной (world.simulate).
	var victory_seen := false
	var wave_at_victory := 0
	var spawn_left_at_victory := -1
	var steps := 0
	for i in int(round(40.0 / DT)):
		_world.simulate(DT)
		steps = i + 1
		if not finish_results.is_empty():
			victory_seen = true
			wave_at_victory = GameState.wave
			spawn_left_at_victory = int(_world.get_node("WaveDirector").spawn_left)
			break
		_kill_all_enemies()

	_check("challenge: victory emitted (match_finished(true))", victory_seen,
		"steps=%d wave=%d kills=%d" % [steps, GameState.wave, GameState.total_kills])
	if victory_seen:
		_check("challenge: victory flag is true", finish_results[0] == true,
			str(finish_results))
		_check("challenge: game_over == true after victory", GameState.game_over)
		_check("challenge: wave_limit_reached() == true", GameState.wave_limit_reached(),
			"wave=%d limit=%d" % [GameState.wave, GameState.wave_limit])
		_check("challenge: field is clear at victory", _world.enemy_count() == 0,
			"enemies=%d" % _world.enemy_count())

		# Ожидание дизайна: "Beat 2 waves" = обе волны должны быть выпущены
		# и зачищены. Если на момент победы в финальной волне ещё остались
		# невыпущенные юниты — победа засчитана раньше времени.
		_check("challenge: final wave fully spawned before victory (design expectation)",
			spawn_left_at_victory == 0,
			"spawn_left=%d wave=%d" % [spawn_left_at_victory, wave_at_victory])

	GameState.match_finished.disconnect(on_finish)
	await _despawn_game()


# ------------------------------------------------ 9: лимит турелей ---

func _test_turret_limit() -> void:
	print("--- turret limit ---")
	_game = await _spawn_game({
		"mode": "challenge",
		"difficulty": "easy",
		"map_id": "map1",
		"challenge": {"objective": "k,1000", "difficulty": "easy", "cash": 100},
		"cash": 100,
		"turret_limit": 1,
	})
	_world = _game.get_node("World")

	_check("limit: turret_limit == 1", GameState.turret_limit == 1,
		"turret_limit=%d" % GameState.turret_limit)
	_check("limit: second build point is placeable", _world.can_place(Vector2(450, 300)),
		str(Vector2(450, 300)))

	var built_first: bool = _world.build_turret("Blue", Vector2(250, 300))
	_check("limit: first turret builds", built_first)
	_check("limit: turret_count == 1", GameState.turret_count == 1,
		"count=%d" % GameState.turret_count)

	var cash_before_second := GameState.cash
	var turrets_before_second: int = _world.turrets.size()
	var built_second: bool = _world.build_turret("Blue", Vector2(450, 300))
	_check("limit: second turret is rejected", not built_second)
	_check("limit: rejected build keeps cash", GameState.cash == cash_before_second,
		"before=%d after=%d" % [cash_before_second, GameState.cash])
	_check("limit: rejected build keeps turret arrays",
		_world.turrets.size() == turrets_before_second
			and GameState.turret_count == 1,
		"turrets=%d count=%d" % [_world.turrets.size(), GameState.turret_count])

	await _despawn_game()


# ------------------------------------------------ 10: смоук меню ---

func _test_menu_smoke() -> void:
	print("--- menu smoke ---")
	var menu: Control = MENU_SCENE.instantiate()
	add_child(menu)
	await get_tree().process_frame

	var texts := _button_texts(menu)
	_check("menu: Campaign button exists", texts.has("Campaign"), str(texts))
	_check("menu: Settings button exists", texts.has("Settings"), str(texts))
	_check("menu: Quit button exists but is not pressed", texts.has("Quit"), str(texts))
	_check("menu: root stays in tree", menu.is_inside_tree())

	menu.queue_free()
	await get_tree().process_frame
