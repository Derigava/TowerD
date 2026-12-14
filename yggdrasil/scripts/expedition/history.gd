extends RefCounted
class_name ExpeditionHistory
## Battle-time ring for the Time Tear. Snapshots are explicit deep copies and
## never contain live enemy/tower dictionaries. The paid-kill ledger lives in
## Sim outside this ring so rewinding cannot re-award a spawn.

const STEP: float = 0.25
const MAX_SLOTS: int = 61
const REWIND_SECONDS: float = 15.0

var slots: Array = []          ## [{time: float, data: Dictionary}]
var clock: float = 0.0
var _accum: float = 0.0


func clear() -> void:
	slots.clear()
	clock = 0.0
	_accum = 0.0


func observe(sim, dt: float) -> void:
	if dt <= 0.0 or sim == null:
		return
	if String(sim.phase) != "active":
		return
	if not sim.waves_in_flight() and (sim.enemies as Array).is_empty():
		return
	clock += dt
	_accum += dt
	if _accum < STEP and not slots.is_empty():
		return
	_accum = 0.0
	var snapshot: Dictionary = sim.battle_snapshot()
	if snapshot.is_empty():
		return
	slots.append({"time": clock, "data": snapshot})
	while slots.size() > MAX_SLOTS:
		slots.remove_at(0)


func available_seconds() -> float:
	if slots.is_empty():
		return 0.0
	var oldest: float = float(slots[0]["time"])
	return clampf(clock - oldest, 0.0, REWIND_SECONDS)


func plan() -> Dictionary:
	if slots.is_empty():
		return {}
	var oldest: float = float(slots[0]["time"])
	if clock - oldest <= 0.0001:
		return {}
	var target_time: float = maxf(oldest, clock - REWIND_SECONDS)
	var chosen: Dictionary = slots[0]
	for entry in slots:
		if float(entry["time"]) <= target_time + 0.0001:
			chosen = entry
		else:
			break
	return {
		"seconds": clampf(clock - float(chosen["time"]), 0.0, REWIND_SECONDS),
		"available": clampf(clock - oldest, 0.0, REWIND_SECONDS),
		"time": float(chosen["time"]),
		"data": chosen["data"],
	}


## Rewind the sim and truncate every future snapshot so the next rollback cannot
## overlap into the discarded timeline.
func rewind(sim) -> bool:
	var choice: Dictionary = plan()
	if choice.is_empty() or sim == null:
		return false
	if not sim.restore_battle_snapshot(choice["data"] as Dictionary):
		return false
	var cutoff: float = float(choice["time"])
	var kept: Array = []
	for entry in slots:
		if float(entry["time"]) <= cutoff + 0.0001:
			kept.append(entry)
	slots = kept
	clock = cutoff
	_accum = 0.0
	return true
