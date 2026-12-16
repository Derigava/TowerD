extends RefCounted

const Combos := preload("res://scripts/m2/combos.gd")
const Wardens := preload("res://scripts/m2/wardens.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
var enemies := {}
var events := {}
var combos := {}
var _legacy := []
var _path := ""
var _sim: WeakRef

func _init(path: String = "") -> void:
	_path = path
	var cfg := ConfigFile.new()
	if path.is_empty() or not FileAccess.file_exists(path) or cfg.load(path)!=OK:
		return
	for key in cfg.get_value("journal","events",[]):
		if key is String: events[key]=true
	for key in cfg.get_value("journal","enemies",[]):
		if Chaos.NAMES.has(key) or key in Wardens.NAMES.values():
			enemies[key] = true
	for key in cfg.get_value("journal","combos",[]):
		if not key is String: continue
		var code := Combos.canonical(key)
		if code!=key: _legacy.append(key)
		if not code.is_empty(): combos[code] = true

func watch(sim) -> void:
	if _sim and _sim.get_ref()==sim:
		return
	if _sim and _sim.get_ref():
		_sim.get_ref().encountered.disconnect(meet)
		_sim.get_ref().combined.disconnect(unlock)
	if sim == null or not sim.has_signal("encountered"):
		_sim = null
		return
	_sim = weakref(sim)
	sim.encountered.connect(meet)
	sim.combined.connect(unlock)
	for enemy in sim.enemies:
		meet(enemy)

func meet(enemy: Dictionary) -> void:
	var before := enemies.size()
	for key in [enemy.get("warden",enemy.kind),enemy.get("fn2","")]:
		if Chaos.NAMES.has(key) or key in Wardens.NAMES.values():
			enemies[key] = true
	if enemies.size()>before:
		_save()

func unlock(code: String) -> void:
	if not combos.has(code) and Combos.TABLE.has(code):
		combos[code] = true
		_save()

func discover_event(id: String) -> bool:
	if events.has(id): return false
	events[id] = true
	_save()
	return true

func _save() -> void:
	if _path.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("journal","events",events.keys())
	cfg.set_value("journal","enemies",enemies.keys())
	cfg.set_value("journal","combos",combos.keys()+_legacy)
	if cfg.save(_path+".tmp")!=OK or DirAccess.rename_absolute(_path+".tmp",_path)!=OK:
		push_warning("Не удалось сохранить открытия")
