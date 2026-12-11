extends Node
## Тесты GameClock: пауза, скорость, reset и сигналы.

var _passed := 0
var _failed := 0


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		print("FAIL: ", label, ("  (" + detail + ")") if detail != "" else "")


func _ready() -> void:
	print("=== TestClock ===")
	var paused_events: Array = []
	var speed_events: Array = []
	var on_paused := func(v: bool): paused_events.append(v)
	var on_speed := func(v: float): speed_events.append(v)
	GameClock.paused_changed.connect(on_paused)
	GameClock.speed_changed.connect(on_speed)

	GameClock.reset()
	_check("reset: not paused", not GameClock.paused)
	_check("reset: speed 1", is_equal_approx(GameClock.speed, 1.0))

	GameClock.set_paused(true)
	_check("pause sets flag", GameClock.paused)
	_check("pause signal emitted", paused_events.size() == 1 and paused_events[0] == true)
	GameClock.set_paused(true)
	_check("second pause does not re-emit", paused_events.size() == 1)

	GameClock.set_speed(2.0)
	_check("speed 2 applied", is_equal_approx(GameClock.speed, 2.0))
	_check("speed signal emitted", speed_events.size() >= 1 and is_equal_approx(float(speed_events[speed_events.size() - 1]), 2.0))
	GameClock.cycle_speed()
	_check("cycle 2 -> 4", is_equal_approx(GameClock.speed, 4.0))
	GameClock.cycle_speed()
	_check("cycle 4 -> 1", is_equal_approx(GameClock.speed, 1.0))

	GameClock.reset()
	_check("reset clears pause and speed", not GameClock.paused and is_equal_approx(GameClock.speed, 1.0))

	# Тик не идёт на паузе и идёт после снятия (несколько кадров движка).
	var ticks := [0]
	var on_tick := func(_dt: float): ticks[0] += 1
	GameClock.tick.connect(on_tick)
	GameClock.set_paused(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var ticks_paused: int = int(ticks[0])
	GameClock.set_paused(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("no ticks while paused", ticks_paused == 0, str(ticks_paused))
	_check("ticks resume after unpause", ticks[0] > 0, str(ticks[0]))

	GameClock.tick.disconnect(on_tick)
	GameClock.paused_changed.disconnect(on_paused)
	GameClock.speed_changed.disconnect(on_speed)
	GameClock.reset()

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
