extends SceneTree
## M6 local record store (sprint §2.3): persistent best-wave per mode, isolated
## from the run checkpoint, no meta-progression. Uses a hermetic test path.

const RecordStore := preload("res://scripts/record_store.gd")

var _pass: int = 0
var _fail: int = 0

func _init() -> void:
	_run()
	quit()


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	var p := "res://tests/.tmp_record_test.cfg"
	_clean(p)

	var rs := RecordStore.new(p)
	ok(rs.best_wave("endless") == 0, "fresh store reads 0")

	ok(rs.record("endless", 15), "first record improves")
	ok(rs.best_wave("endless") == 15, "record stored")
	ok(not rs.record("endless", 10), "lower wave does not improve")
	ok(rs.best_wave("endless") == 15, "record unchanged after lower wave")

	ok(rs.record("campaign", 50), "campaign record independent")
	ok(rs.best_wave("campaign") == 50, "campaign record stored")
	ok(rs.best_wave("endless") == 15, "endless record unaffected")

	# Persistence: a NEW store instance reads the same file back.
	var rs2 := RecordStore.new(p)
	ok(rs2.best_wave("endless") == 15, "record persisted across instances")
	ok(rs2.best_wave("campaign") == 50, "campaign record persisted")

	# Damaged value clamps to 0.
	var cf := ConfigFile.new()
	cf.set_value("records", "endless", "garbage")
	cf.save(p)
	var rs3 := RecordStore.new(p)
	ok(rs3.best_wave("endless") == 0, "damaged value clamps to 0")

	_clean(p)
	print("m6_record_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _clean(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
