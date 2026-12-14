extends SceneTree
const Lore := preload("res://scripts/ui/chronicle.gd")
const Sim := preload("res://scripts/sim.gd")
const Combos := preload("res://scripts/m2/combos.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
const Wardens := preload("res://scripts/m2/wardens.gd")

var _errors := 0
var _seen := {}

func _check(valid: bool, reason: String) -> void:
	if not valid:
		push_error(reason)
		_errors += 1

func _entry(line: String, limit: int, key: String) -> void:
	_check(not line.is_empty() and line == line.strip_edges(), "Missing text " + key)
	_check(line.length() <= limit and not line.contains("\n"), "Text too long " + key)
	_check(not _seen.has(line), "Duplicate text " + key)
	_seen[line] = true

func _initialize() -> void:
	_check(Lore.FACTIONS.size() == Sim.FACTIONS.size(), "Stale faction")
	_check(Lore.TOWERS.size() == Sim.TYPES.size(), "Stale tower")
	_check(Lore.COMBOS.size() == Combos.TABLE.size(), "Stale combo")
	_check(Lore.FOES.size() == Chaos.NAMES.size() + Wardens.NAMES.size(), "Stale foe")
	for name in Sim.FACTIONS:
		_entry(Lore.faction(name), 150, name)
	for id in Sim.TYPES:
		_entry(Lore.tower(id), 45, id)
		_entry(Lore.story(id), 150, id)
	for code in Combos.TABLE:
		_entry(Lore.combo(code), 75, code)
	for key in Chaos.NAMES.keys() + Wardens.NAMES.values():
		_entry(Lore.foe(key), 75, key)
	for wave in [1] + Wardens.NAMES.keys():
		_entry(Lore.campaign(wave), 66, str(wave))
	for wave in range(2, 51):
		if not Wardens.NAMES.has(wave):
			_check(Lore.campaign(wave).is_empty(), "Unexpected campaign event " + str(wave))
	for line in [Lore.tower(""), Lore.story(""), Lore.faction(""), Lore.combo(""), Lore.foe(""), Lore.campaign(0)]:
		_check(line.is_empty(), "Unexpected fallback")
	print("Chronicle: %d unique texts, %d errors" % [_seen.size(), _errors])
	quit(int(_errors > 0))
