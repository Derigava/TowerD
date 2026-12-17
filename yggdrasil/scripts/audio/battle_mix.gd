extends RefCounted
## Read-only listener for the simulation's short-lived visual events.
## Keep the score in real seconds even during double-speed play.
const Combos := preload("res://scripts/m2/combos.gd")
const REPEAT := {
	"turret":0.116, "rocket":0.285, "laser":0.620, "electric":0.175,
	"tentacles":0.314, "curse":0.357, "fire":0.283, "cold":0.224,
	"roots":0.542, "seeds":0.319, "poison":0.248, "portal":0.425,
}
const OVERTONES := {
	"focus":"laser", "relay":"laser", "resonance":"laser", "recipe_roots":"roots"
}
const CALLS := {
	"howl":"howl", "heal":"mend", "brood":"hatch", "merge":"hatch", "split_left":"hatch",
}
const SPECIALS := ["world_roots", "warden", "silence", "beast", "howl", "mend", "hatch"]

var strike_column := 7.0
var choir := {}
var stage := 1
var _clock := 0.0
var _next := {}
var _seen := []
var _alive := []
var _calling := {}
var _wardens := {}


func _init() -> void:
	# Lowercase letters are support towers. Keep Cp and CP distinct on disk.
	for code in Combos.TABLE:
		var key := "choir_"
		for letter in code:
			key += "_"+letter if letter == letter.to_lower() else letter.to_lower()
		choir[code] = key


func reset() -> void:
	_seen.clear()
	_alive.clear()
	_calling.clear()
	_wardens.clear()
	_next.clear()
	_clock = 0.0
	stage = 1


func _first_new(shots: Array) -> int:
	# TTL pruning preserves relative order. A beam can outlive several later
	# hits, so remembering only the last shot would replay it. Compare by
	# reference, not by value (two bursts can have identical coordinates).
	var first := 0
	for shot in _seen:
		if first == shots.size():
			break
		if is_same(shot, shots[first]):
			first += 1
	if first < shots.size():
		_seen = shots.duplicate()
	elif shots.is_empty():
		_seen.clear()
	return first


func _ready(key: String) -> bool:
	return _clock >= float(_next.get(key, 0.0))


func _voices(enemies: Array) -> String:
	# Resolve group deaths as a single accent. A leak or a merge removes an
	# enemy too, but leaves its HP positive. No reference survives two frames.
	var death := false
	for e in _alive:
		if e.hp <= 0:
			death = true
			break
	_alive.clear()
	var call := ""
	var major := ""
	var calls := {}
	var wardens := {}
	for e in enemies:
		if e.hp <= 0:
			continue
		_alive.append(e)
		if e.has("warden"):
			var state := Vector3i(e.stage, e.cast_index, int(e.get("interrupted",false)))
			var old: Vector3i = _wardens.get(e.id, Vector3i.ZERO)
			wardens[e.id] = state
			if old != state and major != "silence":
				stage = e.stage
				var broken := state.z == 1 and (old.y != state.y or old.z == 0)
				major = "silence" if broken else "warden"
		elif e.get("act_left", 0.0) > 0:
			calls[e.id] = e.act
			if _calling.get(e.id,"") != e.act and CALLS.has(e.act):
				call = CALLS[e.act]
	_calling = calls
	_wardens = wardens
	if major != "":
		return major
	if call != "" and _ready("call"):
		_next.call = _clock + 0.81
		return call
	if death and _ready("death"):
		_next.death = _clock + 0.34
		return "beast"
	return ""


func collect(shots: Array, enemies: Array, dt: float) -> Array:
	_clock += dt
	var result := []
	var chorus := ""
	var talent := ""
	var attack := ""
	for i in range(_first_new(shots), shots.size()):
		var shot: Dictionary = shots[i]
		var key: String = shot.kind
		match key:
			"combo":
				chorus = choir.get(shot.get("code",""), "")
			"talent":
				talent = shot.get("source", "")
			"focus", "relay", "resonance", "recipe_roots":
				if talent == "":
					talent = OVERTONES[key]
			_:
				if key == "arc":
					key = "electric"
				elif key in ["satellite","nova"]:
					key = "rocket"
				if REPEAT.has(key) and _ready(key):
					# Prefer the least recently heard participant in a crowd.
					if attack == "" or _next.get(key,0.0) < _next.get(attack,0.0):
						attack = key
						strike_column = shot.get("from",Vector2(7,0)).x

	# A combo already contains the lead's talent and its partners. Leave
	# headroom for the impact ~320 ms later, even at a low frame rate.
	var enemy := _voices(enemies)
	if enemy in ["warden","silence"]:
		result.append(enemy)
	if chorus != "" and _ready("choir"):
		_next.choir = _clock + 0.55
		_next.foes = _clock + 0.35
		_next.skill = _clock + 0.46
		_next.strike = _clock + 0.37
		result.append(chorus)
	elif talent != "" and _ready("skill"):
		_next.skill = _clock + 0.31
		_next.strike = _clock + 0.13
		result.append("skill_" + talent)
	elif attack != "" and _ready("strike"):
		_next[attack] = _clock + REPEAT[attack]
		_next.strike = _clock + 0.105
		result.append("strike_" + attack)
	if enemy != "" and enemy not in ["warden","silence"] and _ready("foes") and result.is_empty():
		result.append(enemy)
	return result
