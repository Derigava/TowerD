extends SceneTree
## Stage-1 model contract. Battles are deliberately fake terminal transitions:
## this suite proves state, persistence and award safety, never combat balance.

const Catalog = preload("res://scripts/expedition/catalog.gd")
const Rules = preload("res://scripts/expedition/rules.gd")
const RunModel = preload("res://scripts/expedition/run.gd")
const StoreModel = preload("res://scripts/expedition/store.gd")
const Sim = preload("res://scripts/sim.gd")

const SIM_KEYS: Dictionary = {
	"legion": "Легион",
	"nature": "Природа",
	"cult": "Культ",
	"elements": "Элементалисты",
	"alchemy": "Алхимики",
	"chrono": "Хроно",
}

var _passed: int = 0
var _failed: int = 0
var _temp_paths: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_catalog_and_rules()
	_test_selection_matrix()
	_test_run_round_trips_and_both_forks()
	_test_false_awards()
	_test_mirror_once_and_persistent_shields()
	_test_store_recovery_and_mode_isolation()
	_cleanup_all()
	print("expedition_model_test: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + message)


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_expect(actual == expected, "%s (got %s, expected %s)" % [message, str(actual), str(expected)])


func _path(label: String) -> String:
	var result: String = "res://tests/.tmp_expedition_" + label + ".json"
	if not _temp_paths.has(result):
		_temp_paths.append(result)
	_cleanup(result)
	return result


func _cleanup(path: String) -> void:
	for suffix in ["", ".tmp", ".bak", ".bak.tmp", ".corrupt"]:
		var candidate: String = path + suffix
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)


func _cleanup_all() -> void:
	for path in _temp_paths:
		_cleanup(String(path))


func _write_raw(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_expect(file != null, "raw test file opens: " + path)
	if file != null:
		file.store_string(text)
		file.close()


func _store(label: String) -> StoreModel:
	return StoreModel.new(_path(label))


func _new_run(store: StoreModel, run_id: String, vows: Array, factions: Array = ["nature"]) -> bool:
	var accepted: bool = store.new_run(run_id, 1000 + int(run_id.hash() % 100000), factions, vows, Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES)
	_expect(accepted, "store starts %s: %s" % [run_id, store.last_error])
	return accepted


func _resolve_offer_skip(run: RunModel) -> bool:
	if run.offer_active():
		_expect(run.resolve_offer("", -1), "skip offer: %s" % run.last_error)
		return true
	return false

func _open_and_start(run: RunModel) -> Dictionary:
	_resolve_offer_skip(run)
	var context: Dictionary = run.open_battle()
	_expect(not context.is_empty(), "battle opens at stage %d: %s" % [run.stage, run.last_error])
	if context.is_empty():
		return {}
	_expect(Rules.validate_battle_context(context), "generated battle context is valid")
	_equal(context["wave_limit"], 8, "local battle has eight waves")
	_equal(context["map"], run.current_map(), "context carries current map")
	_expect(not run.finish_battle(true, run.integrity), "unstarted battle cannot finish")
	var checkpoint: Dictionary = {
		"wave": 1,
		"stage": run.stage,
		"material": Rules.start_material(context),
		"integrity": run.integrity,
		"towers": [],
	}
	_expect(run.capture_battle(checkpoint, true), "started checkpoint is captured")
	_expect(not run.capture_battle({}, false), "started battle cannot regress to unstarted")
	return context


func _choose(route_run: RunModel, first_choice: String, second_choice: String) -> void:
	var choice: String = first_choice if route_run.stage == 0 else second_choice
	_expect(route_run.options().has(choice), "route option is offered: " + choice)
	_expect(route_run.choose_route(choice), "route choice accepted: " + choice)


func _round_trip(source: RunModel) -> RunModel:
	var encoded: String = JSON.stringify(source.to_dict())
	var decoded: Variant = JSON.parse_string(encoded)
	_expect(decoded is Dictionary, "run JSON round trip parses")
	if not (decoded is Dictionary):
		return source
	var restored: RunModel = RunModel.new()
	var accepted: bool = restored.restore(decoded, Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES)
	_expect(accepted, "run restores at %s/%d: %s" % [source.state, source.stage, restored.last_error])
	if not accepted:
		return source
	_equal(restored.to_dict(), source.to_dict(), "round trip preserves every serialized field")
	return restored


func _exercise_full_run(run_id: String, vows: Array, factions: Array, first_choice: String, second_choice: String) -> RunModel:
	var input_vows: Array = vows.duplicate()
	var input_factions: Array = factions.duplicate()
	var model: RunModel = RunModel.new()
	_expect(model.start_new(run_id, 7123, input_factions, input_vows, Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "direct run starts")
	var fixed_vows: Array = (model.start["vows"] as Array).duplicate()
	var fixed_factions: Array = (model.start["factions"] as Array).duplicate()
	input_vows.clear()
	input_factions.clear()
	_equal(model.start["vows"], fixed_vows, "start copies vow selection")
	_equal(model.start["factions"], fixed_factions, "start copies faction selection")

	for expected_stage in range(5):
		model = _round_trip(model)
		if model.offer_active():
			_resolve_offer_skip(model)
			model = _round_trip(model)
		if model.state == "route":
			_choose(model, first_choice, second_choice)
			model = _round_trip(model)
		_equal(model.stage, expected_stage, "route reaches expected stage")
		_equal(model.state, "prepare", "stage starts in prepare")
		var context: Dictionary = _open_and_start(model)
		if not context.is_empty():
			(context["vows"] as Array).clear()
			_equal(model.start["vows"], fixed_vows, "returned context cannot mutate fixed vows")
			_equal((model.battle as Dictionary)["vows"], fixed_vows, "returned context cannot mutate stored battle")
		model = _round_trip(model)
		var remaining: int = maxi(1, model.integrity - 1)
		_expect(model.finish_battle(true, remaining), "fake terminal win accepted at stage %d" % expected_stage)
		_expect(not model.finish_battle(true, remaining), "battle result is consumed exactly once")
		model = _round_trip(model)
	_expect(model.is_complete(), "five fake transitions form a complete run")
	_equal(model.path.size(), 5, "complete route has five maps")
	_equal(model.completed, [true, true, true, true, true], "all five completions recorded")
	return model


func _finish_store_run(store: StoreModel, first_choice: String = "serpentine", second_choice: String = "labyrinth") -> bool:
	for expected_stage in range(5):
		if store.run.offer_active():
			_resolve_offer_skip(store.run)
			_expect(store.save(), "skipped offer persists")
		if store.run.state == "route":
			_choose(store.run, first_choice, second_choice)
			_expect(store.save(), "route choice persists")
		_equal(store.run.stage, expected_stage, "store route stage")
		_open_and_start(store.run)
		_expect(store.save(), "started battle persists")
		var loaded: StoreModel = StoreModel.new(store.path)
		_expect(not loaded.is_blocked() and loaded.run != null, "battle store reloads")
		if loaded.run == null:
			return false
		var remaining: int = maxi(1, store.run.integrity - 1)
		_expect(store.run.finish_battle(true, remaining), "store fake battle finishes")
		_expect(store.save(), "battle result persists")
		# Keep using the original owner: this also checks that its synchronous
		# revision still matches the canonical file after another instance read it.
	_expect(store.run.is_complete(), "store run reaches result")
	return store.run.is_complete()


func _advance_to_final_loss(store: StoreModel) -> void:
	for expected_stage in range(5):
		if store.run.offer_active():
			_resolve_offer_skip(store.run)
		if store.run.state == "route":
			_choose(store.run, "serpentine", "labyrinth")
		if expected_stage < 4:
			_open_and_start(store.run)
			_expect(store.run.finish_battle(true, maxi(1, store.run.integrity - 1)), "pre-final battle won")
		else:
			_open_and_start(store.run)
			_expect(store.run.finish_battle(false, 0), "final defeat recorded")
			_equal(store.run.state, "lost", "defeat closes run as lost")


func _expect_no_award(store: StoreModel, label: String) -> void:
	_expect(not store.commit_result(), label + " does not commit")
	_equal(store.profile["won_vows"], [], label + " grants no shields")
	_equal(store.profile["unlocked"], [], label + " grants no mirror")
	_expect(store.profile["last_award_run"] == null, label + " has no award marker")
	_expect(store.profile["pending_scene"] == null, label + " has no pending scene")


func _test_catalog_and_rules() -> void:
	_expect(Catalog.load_catalog(), "catalog loads: " + Catalog.error())
	_equal(Catalog.vow_ids(), Catalog.EXPECTED_VOW_IDS, "nine versioned vow IDs")
	_equal(Catalog.supply_ids(), Catalog.EXPECTED_SUPPLY_IDS, "five supply IDs")
	_equal(Catalog.faction_ids(), Catalog.EXPECTED_FACTION_IDS, "six faction IDs")
	_equal(Catalog.faction_map(), SIM_KEYS, "faction IDs map to real Russian Sim keys")
	_equal(Catalog.legend()["id"], "blind_mirror", "legend ID")
	_equal(Catalog.legend()["requires"], Catalog.EXPECTED_VOW_IDS, "legend requires the ruleset set")
	var copy: Array = Catalog.vow_ids()
	copy.clear()
	_equal(Catalog.vow_ids().size(), 9, "catalog lists are returned by value")
	var duplicate: Dictionary = Catalog.data()
	duplicate["vows"][1]["id"] = "loyalty"
	_expect(not Catalog.validate(duplicate), "duplicate catalog ID rejected")
	var unknown: Dictionary = Catalog.data()
	unknown["legend"]["requires"][0] = "unknown_vow"
	_expect(not Catalog.validate(unknown), "unknown legend requirement rejected")
	_expect(Catalog.load_catalog(), "valid catalog survives rejected candidates")

	_expect(Rules.validate_battle_context({}), "empty context is valid ordinary play")
	_expect(not Rules.is_expedition({}), "empty context is not expedition")
	_equal(Rules.wave_limit({}), 1000000, "ordinary wave ceiling unchanged")
	_equal(Rules.start_material({}), 100, "ordinary material unchanged")
	_equal(Rules.integrity_cap({}), 20, "ordinary integrity unchanged")
	_expect(Rules.allows_tower({}, "anything"), "ordinary shop is unfiltered")
	_expect(Rules.allows_sell({}) and Rules.allows_attach({}) and Rules.allows_roots({}), "ordinary actions remain allowed")
	_expect(Rules.allows_upgrade({}, "range"), "ordinary range upgrade remains allowed")
	_expect(not Rules.forced_auto_waves({}), "ordinary waves are not forced")
	var all: Dictionary = {"kind": "expedition", "vows": Catalog.vow_ids()}
	_equal(Rules.start_material(all), 70, "scarcity is floor(100 * 0.70)")
	_equal(Rules.integrity_cap(all), 1, "fragility cap is one")
	_equal(Rules.wave_limit(all), 8, "expedition wave limit is eight")
	_expect(not Rules.allows_sell(all), "irrevocable blocks selling")
	_expect(not Rules.allows_attach(all), "isolation blocks attachment")
	_expect(not Rules.allows_roots(all), "silence blocks active roots")
	_expect(not Rules.allows_upgrade(all, "range"), "oblivion blocks range")
	_expect(Rules.allows_upgrade(all, "damage"), "oblivion leaves damage upgrades alone")
	_expect(Rules.forced_auto_waves(all), "haste forces auto waves")
	_expect(not Rules.allows_tower(all, "turret"), "missing expedition shop list fails closed")


func _test_selection_matrix() -> void:
	var factions: Array = Catalog.faction_ids()
	var combinations: Array = []
	for first in range(factions.size()):
		combinations.append([factions[first]])
	for first in range(factions.size()):
		for second in range(first + 1, factions.size()):
			combinations.append([factions[first], factions[second]])
	for first in range(factions.size()):
		for second in range(first + 1, factions.size()):
			for third in range(second + 1, factions.size()):
				combinations.append([factions[first], factions[second], factions[third]])
	_equal(combinations.size(), 41, "all 1–3 faction subsets enumerated")
	var model: RunModel = RunModel.new()
	var checked_count: int = 0
	for mask in range(512):
		var vows: Array = []
		for bit in range(9):
			if (mask & (1 << bit)) != 0:
				vows.append(Catalog.EXPECTED_VOW_IDS[bit])
		for combination_value in combinations:
			var combination: Array = combination_value
			var loyalty_ok: bool = not vows.has("loyalty") or combination.size() == 1
			var attack_ok: bool = _expected_affordable_attacker(combination, vows)
			var expected: bool = loyalty_ok and attack_ok
			var accepted: bool = model.start_new("matrix", mask, combination, vows, Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES)
			_expect(accepted == expected, "512x41 selection validity mask=%d factions=%s" % [mask, str(combination)])
			checked_count += 1
	_equal(checked_count, 512 * 41, "entire validity matrix executed (not a balance test)")

	var loyalty: RunModel = RunModel.new()
	_expect(loyalty.start_new("loyal", 1, ["legion"], ["loyalty"], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "loyalty permits one attacking faction")
	_expect(not loyalty.start_new("loyal", 1, ["legion", "nature"], ["loyalty"], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "loyalty rejects mixed factions")
	var chrono: RunModel = RunModel.new()
	_expect(not chrono.start_new("chrono", 1, ["chrono"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "single Chrono rejected from real ATTACKERS")
	_expect(chrono.start_new("chrono", 1, ["chrono", "nature"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "Chrono plus Nature is valid")
	_expect(chrono.start_new("scarcity", 1, ["nature"], ["scarcity"], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "Nature has an attacker within 70 material")
	var duplicate: RunModel = RunModel.new()
	_expect(not duplicate.start_new("duplicate", 1, ["nature"], ["silence", "silence"], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "duplicate start vow rejected")
	_expect(not duplicate.start_new("unknown", 1, ["nature"], ["not_real"], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "unknown start vow rejected")
	_expect(not duplicate.start_new("factions", 1, ["nature", "nature"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "duplicate faction rejected")


func _expected_affordable_attacker(factions: Array, vows: Array) -> bool:
	var material: int = 70 if vows.has("scarcity") else 100
	for faction_id in factions:
		var russian_key: String = SIM_KEYS[faction_id]
		for tower_id in Sim.FACTIONS[russian_key]:
			if Sim.ATTACKERS.has(tower_id) and int(Sim.TYPES[tower_id]["cost"]) <= material:
				return true
	return false


func _test_run_round_trips_and_both_forks() -> void:
	var first: RunModel = _exercise_full_run("route-a", Catalog.vow_ids(), ["nature"], "serpentine", "labyrinth")
	_equal(first.path, ["origin", "serpentine", "fork", "labyrinth", "root_bend"], "first route uses both first choices")
	var second: RunModel = _exercise_full_run("route-b", [], ["chrono", "nature"], "root_bend", "serpentine")
	_equal(second.path, ["origin", "root_bend", "fork", "serpentine", "root_bend"], "second route covers alternate fork choices")
	_equal(second.integrity, 15, "ordinary integrity carries through all five battles")

	var rejected: RunModel = RunModel.new()
	_expect(rejected.start_new("bad-route", 8, ["nature"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "route rejection setup starts")
	_open_and_start(rejected)
	_expect(rejected.finish_battle(true, 20), "first battle won for route rejection")
	var before: Dictionary = rejected.to_dict()
	_expect(not rejected.choose_route("fork"), "fixed map cannot be selected at a fork")
	_equal(rejected.to_dict(), before, "bad route choice is atomic")
	_expect(not rejected.restore({"state": "result"}, Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "malformed restore rejected")
	_equal(rejected.to_dict(), before, "failed restore is atomic")


func _test_false_awards() -> void:
	var early: StoreModel = _store("false_early")
	_new_run(early, "early", Catalog.vow_ids())
	_open_and_start(early.run)
	_expect(early.run.finish_battle(true, 1), "early nonfinal win recorded")
	_expect_no_award(early, "early victory")
	_expect(not early.new_run("replacement", 2, ["nature"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "active run cannot be replaced implicitly")

	var loss: StoreModel = _store("false_loss")
	_new_run(loss, "loss", Catalog.vow_ids())
	_advance_to_final_loss(loss)
	_expect_no_award(loss, "final defeat")

	var incomplete: StoreModel = _store("false_incomplete")
	_new_run(incomplete, "incomplete", ["silence"])
	_finish_store_run(incomplete)
	incomplete.run.completed[4] = false
	_expect_no_award(incomplete, "incomplete completed list")

	var zero: StoreModel = _store("false_zero")
	_new_run(zero, "zero", ["silence"])
	_finish_store_run(zero)
	zero.run.integrity = 0
	_expect_no_award(zero, "zero integrity")

	var duplicate: StoreModel = _store("false_duplicate_vows")
	_new_run(duplicate, "duplicate-vows", Catalog.vow_ids())
	_finish_store_run(duplicate)
	duplicate.run.start["vows"][8] = "loyalty"
	_expect_no_award(duplicate, "nine entries with a duplicate")

	var unknown: StoreModel = _store("false_unknown_vows")
	_new_run(unknown, "unknown-vows", Catalog.vow_ids())
	_finish_store_run(unknown)
	unknown.run.start["vows"][8] = "not_in_catalog"
	_expect_no_award(unknown, "unknown vow in nine-entry list")

	var damaged: StoreModel = _store("false_damaged_list")
	_new_run(damaged, "damaged-list", Catalog.vow_ids())
	_finish_store_run(damaged)
	damaged.run.start["vows"] = "not-an-array"
	_expect_no_award(damaged, "damaged vow list")


func _test_mirror_once_and_persistent_shields() -> void:
	var store: StoreModel = _store("mirror_once")
	_new_run(store, "mirror-first", Catalog.vow_ids())
	_finish_store_run(store, "serpentine", "labyrinth")
	_expect(store.commit_result(), "first legitimate full run commits")
	_equal(store.profile["won_vows"], Catalog.vow_ids(), "all nine shields awarded")
	_equal(store.profile["unlocked"], ["blind_mirror"], "mirror unlocked exactly once")
	_equal(store.profile["pending_scene"], "blind_mirror", "mirror scene persists before presentation")
	_equal(store.profile["last_award_run"], "mirror-first", "award marker stores run ID")
	_expect(store.profile["next_supply"] == null, "no unimplemented supply reward")
	var profile_snapshot: Dictionary = store.profile.duplicate(true)
	var revision_snapshot: int = store.revision
	var disk_snapshot: String = FileAccess.get_file_as_string(store.path)
	_expect(store.commit_result(), "repeated commit is idempotent")
	_equal(store.profile, profile_snapshot, "repeat does not change profile")
	_equal(store.revision, revision_snapshot, "repeat does not write a revision")
	_equal(FileAccess.get_file_as_string(store.path), disk_snapshot, "repeat does not touch canonical file")
	_expect(store.acknowledge_mirror_scene(), "pending scene acknowledged")
	_expect(store.profile["pending_scene"] == null, "ack clears only pending scene")
	_equal(store.profile["unlocked"], ["blind_mirror"], "ack does not consume unlock")
	var ack_revision: int = store.revision
	_expect(store.acknowledge_mirror_scene(), "second ack is a no-op")
	_equal(store.revision, ack_revision, "second ack does not write")

	_new_run(store, "mirror-second", Catalog.vow_ids())
	_finish_store_run(store, "root_bend", "serpentine")
	_expect(store.commit_result(), "second full ordinary result commits")
	_equal(store.profile["unlocked"], ["blind_mirror"], "second full run does not duplicate mirror")
	_expect(store.profile["pending_scene"] == null, "second full run does not replay acknowledged scene")
	_equal(store.profile["last_award_run"], "mirror-second", "second run gets its own completion marker")
	_equal(store.profile["won_vows"], Catalog.vow_ids(), "repeat full run does not duplicate shields")

	var shields: StoreModel = _store("shield_selection")
	_new_run(shields, "four", ["loyalty", "scarcity", "silence", "haste"])
	_finish_store_run(shields)
	_expect(shields.commit_result(), "four-vow victory commits")
	var won_before: Array = (shields.profile["won_vows"] as Array).duplicate()
	_new_run(shields, "deselect", ["silence"])
	_equal(shields.profile["won_vows"], won_before, "deselecting a won vow in a new run keeps its shield")
	_equal(shields.profile["unlocked"], [], "partial historical shields do not unlock mirror")

	var sequential: StoreModel = _store("sequential_not_mirror")
	_new_run(sequential, "first-four", ["loyalty", "scarcity", "silence", "haste"])
	_finish_store_run(sequential)
	_expect(sequential.commit_result(), "first partial set commits")
	_new_run(sequential, "last-five", ["irrevocable", "solitude", "fragility", "isolation", "oblivion"])
	_finish_store_run(sequential)
	_expect(sequential.commit_result(), "remaining partial set commits")
	_equal((sequential.profile["won_vows"] as Array).size(), 9, "two runs accumulate nine historical shields")
	_equal(sequential.profile["unlocked"], [], "nine shields across different runs never unlock mirror")


func _test_store_recovery_and_mode_isolation() -> void:
	var store: StoreModel = _store("recovery")
	_new_run(store, "recoverable", [])
	var expected_revision: int = store.revision
	_open_and_start(store.run)
	_expect(store.save(), "second revision creates a backup")
	var backup_text: String = FileAccess.get_file_as_string(store.path + ".bak")
	_expect(not backup_text.is_empty(), "previous canonical file exists as backup")
	_write_raw(store.path, "{broken-json")
	var corrupted_text: String = FileAccess.get_file_as_string(store.path)
	var blocked: StoreModel = StoreModel.new(store.path)
	_expect(blocked.is_blocked(), "malformed canonical file blocks store")
	_expect(not blocked.save(), "blocked store cannot save")
	_expect(not blocked.new_run("overwrite", 3, ["nature"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "blocked store cannot replace damaged file with a new run")
	_equal(FileAccess.get_file_as_string(store.path), corrupted_text, "damaged file remains byte-for-byte untouched")
	_expect(blocked.recover_backup(), "explicit backup recovery succeeds")
	_expect(not blocked.is_blocked(), "recovery clears block")
	_equal(blocked.revision, expected_revision, "recovery restores previous revision")
	_equal(FileAccess.get_file_as_string(store.path), backup_text, "recovery restores verified backup bytes")

	_write_raw(store.path, '{"schema":99,"revision":7,"profile":{},"run":null}')
	var unknown_text: String = FileAccess.get_file_as_string(store.path)
	var unknown: StoreModel = StoreModel.new(store.path)
	_expect(unknown.is_blocked(), "unknown schema blocks store")
	_expect(not unknown.save(), "unknown schema is not overwritten automatically")
	_equal(FileAccess.get_file_as_string(store.path), unknown_text, "unknown schema remains available for migration")

	# Sentinels use isolated test paths. The expedition implementation must not
	# even name the ordinary checkpoint/record stores, much less write them.
	var campaign: String = _path("campaign_sentinel")
	var endless: String = _path("endless_sentinel")
	_write_raw(campaign, "campaign-sentinel")
	_write_raw(endless, "endless-sentinel")
	var isolated: StoreModel = _store("mode_isolation")
	_new_run(isolated, "isolated", ["silence"])
	_finish_store_run(isolated)
	_expect(isolated.commit_result(), "isolated expedition result commits")
	_equal(FileAccess.get_file_as_string(campaign), "campaign-sentinel", "campaign sentinel unchanged")
	_equal(FileAccess.get_file_as_string(endless), "endless-sentinel", "endless sentinel unchanged")
	var source: String = FileAccess.get_file_as_string("res://scripts/expedition/store.gd")
	_expect(not source.contains("checkpoint-v1.json") and not source.contains("yggdrasil_records.cfg"), "expedition store never names campaign/endless save files")
	_expect(not source.contains("checkpoint_store") and not source.contains("record_store"), "expedition store never opens ordinary stores")
	_equal(StoreModel.PATH, "user://expeditions_v1.json", "expedition has its own canonical path")
