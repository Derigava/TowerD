extends RefCounted
## Local record store (sprint §2.3): a persistent best-wave record per mode, kept
## OUTSIDE the run checkpoint so it survives a reset/new game. Local only — no
## meta-progression, no unlocks, no inter-run currency (sprint §2.3 forbids those).
##
## One ConfigFile -> user://yggdrasil_records.cfg, written atomically. Values are
## clamped on read so a damaged file can never break the game.

const PATH := "user://yggdrasil_records.cfg"

var path: String = PATH
var _cfg: ConfigFile = ConfigFile.new()

func _init(custom_path: String = "") -> void:
	if custom_path != "":
		path = custom_path
	load_file()

func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		_cfg = cf

## Highest wave reached in `mode` (MODE_ENDLESS / MODE_CAMPAIGN). Non-negative.
func best_wave(mode: String) -> int:
	var v = _cfg.get_value("records", mode, 0)
	if not (v is int or v is float):
		return 0
	return maxi(0, int(v))

## Record `wave` for `mode` if it is a new best; returns true when it improved.
func record(mode: String, wave: int) -> bool:
	if wave <= best_wave(mode):
		return false
	_cfg.set_value("records", mode, int(wave))
	save_file()
	return true

func save_file() -> bool:
	var tmp := path + ".tmp"
	if _cfg.save(tmp) != OK:
		return false
	var d := DirAccess.open(path.get_base_dir())
	if d == null:
		return false
	if d.file_exists(path.get_file()):
		d.remove(path.get_file())
	return d.rename(tmp.get_file(), path.get_file()) == OK
