extends Node
## Состояние текущего матча. Всё, что нужно HUD и логике.

signal cash_changed(value: int)
signal lives_changed(value: int)
signal wave_changed(value: int)
signal kills_changed(value: int)
signal turrets_changed
signal match_finished(victory: bool)

## Порядок турелей в магазине (как turrets_cost в GameManager.as).
const TURRET_ORDER: Array[String] = [
	"Blue", "Green", "Red", "Yellow",
	"RangeUp", "DamageUp", "RateUpExchange", "RangeUpExchange",
	"RateUp", "DamageUpBig", "DamageUpBigExchange",
	"Targeter", "Sniper", "Fusion", "Railgun", "Combonly",
]

var mode := "normal"          # normal / challenge / sandbox / tutorial / mapping
var difficulty := "easy"
var map_id := "map1"
var challenge: Dictionary = {}

var cash := 0
var lives := 10
var wave := 0
var total_kills := 0
var total_spent := 0
var total_shots := 0

var match_time := 0.0
var time_limit := -1.0
var wave_limit := -1
var kill_target := -1
var turret_limit := -1
var turret_count := 0

var game_over := false
var victory := false
var running := false
## Доступные турели текущего матча (id -> bool), как turrets_available в AS2.
var turrets_available: Dictionary = {}


func start_match(params: Dictionary) -> void:
	mode = String(params.get("mode", "normal"))
	difficulty = String(params.get("difficulty", "easy"))
	map_id = String(params.get("map_id", "map1"))
	var raw_challenge: Variant = params.get("challenge", {})
	challenge = raw_challenge if typeof(raw_challenge) == TYPE_DICTIONARY else {}

	cash = int(params.get("cash", DataRegistry.starting_cash(difficulty)))
	lives = int(params.get("lives", DataRegistry.player_lives()))
	wave = 0
	total_kills = 0
	total_spent = 0
	total_shots = 0
	match_time = 0.0
	time_limit = float(params.get("time_limit", -1.0))
	wave_limit = int(params.get("wave_limit", -1))
	kill_target = int(params.get("kill_target", -1))
	turret_limit = int(params.get("turret_limit", -1))
	turret_count = 0
	game_over = false
	victory = false
	running = true
	_init_turrets()
	_emit_all()


func _emit_all() -> void:
	cash_changed.emit(cash)
	lives_changed.emit(lives)
	wave_changed.emit(wave)
	kills_changed.emit(total_kills)
	turrets_changed.emit()


## turrets_available по умолчанию + разблокировки режима (Debug/Sandbox).
func _init_turrets() -> void:
	turrets_available.clear()
	var defaults: Dictionary = DataRegistry.turrets_available_default()
	for id in TURRET_ORDER:
		turrets_available[id] = bool(defaults.get(id, false))

	match mode:
		"debug", "sandbox2":
			for id in TURRET_ORDER:
				turrets_available[id] = true
		"sandbox":
			# Sandbox в оригинале открывает модификаторы и Targeter,
			# но не Sniper/Fusion/Railgun/Combonly (они в sandbox2).
			for id in TURRET_ORDER:
				turrets_available[id] = id not in ["Sniper", "Fusion", "Railgun", "Combonly"]


## Доступные для постройки турели в порядке магазина.
func available_turrets() -> Array[String]:
	var defs: Dictionary = DataRegistry.turret_defs()
	var out: Array[String] = []
	for id in TURRET_ORDER:
		if bool(turrets_available.get(id, false)) and defs.has(id):
			out.append(id)
	# На случай турелей вне фиксированного порядка (моды/кастом).
	for id in defs.keys():
		if bool(turrets_available.get(String(id), false)) and not out.has(String(id)):
			out.append(String(id))
	return out


func is_turret_available(id: String) -> bool:
	return bool(turrets_available.get(id, false))


## Разблокировка по количеству убийств (turrets_unlock_by_kills в AS2).
func _check_turret_unlocks() -> void:
	var table: Dictionary = DataRegistry.turrets_unlock_by_kills()
	if table.is_empty():
		return
	var entry: Variant = table.get(str(total_kills), table.get(total_kills, null))
	if typeof(entry) != TYPE_ARRAY:
		return
	var unlocked: Array[String] = []
	for id in entry:
		var turret_id := String(id)
		if not bool(turrets_available.get(turret_id, false)):
			turrets_available[turret_id] = true
			unlocked.append(turret_id)
	if unlocked.is_empty():
		return
	turrets_changed.emit()
	for turret_id in unlocked:
		Events.toast_requested.emit("Turret unlocked: %s" % turret_id)


func add_cash(amount: int) -> void:
	cash = maxi(0, cash + amount)
	cash_changed.emit(cash)


func can_afford(amount: int) -> bool:
	return cash >= amount


func spend(amount: int) -> bool:
	if amount < 0 or cash < amount:
		return false
	cash -= amount
	total_spent += amount
	cash_changed.emit(cash)
	return true


func lose_life(amount: int = 1) -> void:
	if game_over:
		return
	lives = maxi(0, lives - amount)
	lives_changed.emit(lives)
	if lives <= 0:
		finish_match(false)


func register_kill(bounty: int) -> void:
	total_kills += 1
	add_cash(bounty)
	kills_changed.emit(total_kills)
	_check_turret_unlocks()
	if kill_target > 0 and total_kills >= kill_target:
		finish_match(true)


func set_wave(value: int) -> void:
	wave = value
	wave_changed.emit(wave)


## Победа по лимиту волн возможна только после зачистки волны:
## решение принимает WaveDirector, когда field пуст.
func wave_limit_reached() -> bool:
	return wave_limit > 0 and wave >= wave_limit


func register_turret() -> void:
	turret_count += 1


func unregister_turret() -> void:
	turret_count = maxi(0, turret_count - 1)


func finish_match(is_victory: bool) -> void:
	if game_over:
		return
	game_over = true
	victory = is_victory
	running = false
	match_finished.emit(is_victory)


func tick(delta: float) -> void:
	if not running:
		return
	match_time += delta
	if time_limit > 0 and match_time >= time_limit:
		finish_match(false)
