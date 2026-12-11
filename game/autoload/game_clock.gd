extends Node
## Детерминированные фиксированные тики симуляции.
##
## Оригинал работал на setInterval (64/100/200 мс и т.п.). Здесь вся логика
## крутится на общем фиксированном шаге 60 Гц; конкретные интервалы систем
## задаются в секундах. Скорость игры и пауза — глобальные.

signal tick(delta: float)
signal paused_changed(paused: bool)
signal speed_changed(speed: float)

const TICK_RATE := 60.0
const MAX_TICKS_PER_FRAME := 8

var paused := false
var speed := 1.0
var sim_time := 0.0
var tick_count := 0

var _accumulator := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if paused:
		return
	_accumulator += delta * speed
	var step := 1.0 / TICK_RATE
	var steps := 0
	while _accumulator >= step and steps < MAX_TICKS_PER_FRAME:
		_accumulator -= step
		sim_time += step
		tick_count += 1
		steps += 1
		tick.emit(step)
	# Не копим долг при сильных лагах.
	if steps == MAX_TICKS_PER_FRAME:
		_accumulator = 0.0


## Пауза логическая: симуляция не получает тиков, но UI/анимации могут
## продолжать работать. SceneTree.paused намеренно не трогаем.
func set_paused(value: bool) -> void:
	if paused == value:
		return
	paused = value
	_accumulator = 0.0
	paused_changed.emit(paused)


func toggle_pause() -> void:
	set_paused(not paused)


func set_speed(value: float) -> void:
	speed = clampf(value, 0.0, 8.0)
	speed_changed.emit(speed)


func cycle_speed() -> void:
	if speed < 2.0:
		set_speed(2.0)
	elif speed < 4.0:
		set_speed(4.0)
	else:
		set_speed(1.0)


func reset() -> void:
	set_paused(false)
	set_speed(1.0)
	sim_time = 0.0
	tick_count = 0
	_accumulator = 0.0
