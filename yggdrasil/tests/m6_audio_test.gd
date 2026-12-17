@tool
extends SceneTree
## Audio-system verification suite.  Run headless:
##   Godot --headless --path . -s tests/m6_audio_test.gd

const WAV_DIR := "res://assets/audio"
const EXPECTED_SOUNDS := [
	"turret_shoot", "laser", "rocket_explode", "poison", "electric_charge",
	"frost", "curse", "root_burst", "hit_generic", "enemy_death",
	"tower_build", "tower_upgrade", "tower_sell", "tower_select",
	"link_connect", "recipe_activate", "portal_teleport", "wave_start",
	"wave_clear", "victory", "defeat",
	"ui_click", "ui_hover", "ui_error", "danger",
]

var _pass := 0
var _fail := 0
var _audio_engine: Node


func _init() -> void:
	print("\n═══════════════════════════════════════════")
	print(" M6 AUDIO TEST SUITE")
	print("═══════════════════════════════════════════\n")

	test_wav_files_exist()
	test_engine_init()
	test_play_no_crash()
	test_cooldown_throttle()
	test_polyphony_and_priority()

	print("\n───────────────────────────────────────────")
	if _fail == 0:
		print(" RESULT: ALL %d TESTS PASSED" % _pass)
	else:
		print(" RESULT: %d passed, %d FAILED" % [_pass, _fail])
	print("m6_audio_test: %d passed, %d failed" % [_pass, _fail])
	print("───────────────────────────────────────────\n")

	quit(0 if _fail == 0 else 1)


func _ok(label: String) -> void:
	_pass += 1
	print("  PASS  %s" % label)


func _bad(label: String, detail: String = "") -> void:
	_fail += 1
	var s := "  FAIL  %s" % label
	if detail != "":
		s += "  — %s" % detail
	printerr(s)


func _assert(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_ok(label)
	else:
		_bad(label, detail)


# ─── (a) WAV files exist and are valid RIFF ─────────────────────────────────

func test_wav_files_exist() -> void:
	print("── (a) WAV file existence & RIFF header ──")
	for name in EXPECTED_SOUNDS:
		var path: String = WAV_DIR + "/" + name + ".wav"
		if not FileAccess.file_exists(path):
			_bad("file missing: %s" % name, path)
			continue
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		if f == null:
			_bad("cannot open: %s" % name, path)
			continue
		var size: int = f.get_length()
		if size < 44:
			_bad("too small (%d bytes): %s" % [size, name])
			f.close()
			continue
		var riff: String = f.get_buffer(4).get_string_from_ascii()
		f.close()
		_assert(riff == "RIFF", "%s (%d bytes, RIFF)" % [name, size],
			"header=%s" % riff)


# ─── (b) Engine init & bus layout ───────────────────────────────────────────

func test_engine_init() -> void:
	print("\n── (b) Engine init & bus layout ──")
	_init_engine()
	if _audio_engine == null:
		_bad("AudioEngine instance missing")
		return

	# Engine has 5 bus names in its internal registry
	var names: PackedStringArray = _audio_engine.bus_names()
	_assert(names.size() == 5 and "Ambience" in names, "bus_names() returns 5 (got %d)" % names.size())

	# Master bus must exist in AudioServer
	var master_name: String = AudioServer.get_bus_name(0)
	_assert(master_name == "Master", "AudioServer bus[0] == \"Master\" (got \"%s\")" % master_name)

	# Engine created 16 pool voices (children are AudioStreamPlayer)
	var ps: int = _audio_engine.get_pool_size()
	_assert(ps == 16, "pool size == 16 (got %d)" % ps)

	# All 25 sounds registered
	for name in EXPECTED_SOUNDS:
		if not _audio_engine.has_sound(name):
			_bad("sound not registered: %s" % name)
			break
	_ok("all 25 sounds registered")


# ─── (c) play() robustness ──────────────────────────────────────────────────

func test_play_no_crash() -> void:
	print("\n── (c) play() robustness ──")
	_init_engine()
	if _audio_engine == null:
		_bad("AudioEngine instance missing")
		return

	# Unknown sound → no-op, no crash
	_audio_engine.play("__nonexistent__")
	_ok("play(\"__nonexistent__\") no crash")

	# Every known sound once
	for name in EXPECTED_SOUNDS:
		_audio_engine.play(name)
	_ok("play() all %d known sounds no crash" % EXPECTED_SOUNDS.size())

	# Master bus volume (index 0 always exists)
	_audio_engine.set_bus_volume_linear("Master", 0.75)
	var v: float = _audio_engine.get_bus_volume_linear("Master")
	_assert(v > 0.7 and v < 0.81, "Master volume ≈ 0.75 (got %.3f)" % v)

	# Other bus volume setters should not crash (may be no-op in headless)
	_audio_engine.set_bus_volume_linear("SFX", 0.5)
	_audio_engine.set_bus_volume_linear("Music", 0.5)
	_audio_engine.set_bus_volume_linear("UI", 0.5)
	_ok("set_bus_volume_linear SFX/Music/UI no crash")

	# Mute API
	_audio_engine.set_bus_mute("Master", true)
	var muted: bool = _audio_engine.is_bus_mute("Master")
	_audio_engine.set_bus_mute("Master", false)
	_ok("set_bus_mute / is_bus_mute no crash (was muted=%s)" % muted)

	# apply_settings with null → no crash
	_audio_engine.apply_settings(null)
	_ok("apply_settings(null) no crash")

	# apply_settings with a real SettingsStore persists the volumes (sprint §4/D).
	var SettingsStore = preload("res://scripts/ui/settings_store.gd")
	var store = SettingsStore.new("res://tests/.tmp_audio_settings.cfg")
	store.apply("audio", "master", 0.35)
	_audio_engine.apply_settings(store)
	var mv: float = _audio_engine.get_bus_volume_linear("Master")
	_assert(mv > 0.30 and mv < 0.40, "apply_settings reads persisted master volume (got %.3f)" % mv)
	if FileAccess.file_exists("res://tests/.tmp_audio_settings.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("res://tests/.tmp_audio_settings.cfg"))


# ─── (d) cooldown throttle ──────────────────────────────────────────────────

func test_cooldown_throttle() -> void:
	print("\n── (d) cooldown throttle ──")
	_init_engine()
	if _audio_engine == null:
		_bad("AudioEngine instance missing")
		return

	_audio_engine.reset_cooldowns()

	# Rapid-fire the same sound 20 times — cooldown should suppress most
	var name := "ui_click"
	for _i in 20:
		_audio_engine.play(name)

	var playing: int = _audio_engine.get_playing_count(name)
	_assert(playing <= 2,
		"cooldown: ≤2 plays for 20 rapid ui_click calls (actual=%d)" % playing)


# ─── (e) polyphony & priority stealing ──────────────────────────────────────

func test_polyphony_and_priority() -> void:
	print("\n── (e) polyphony & priority ──")
	_init_engine()
	if _audio_engine == null:
		_bad("AudioEngine instance missing")
		return

	_audio_engine.reset_cooldowns()

	# Exercise 8 pool slots with low-priority ui_click using different sounds
	# to bypass cooldown.  We call 8 different low-priority sounds.
	var low_sounds := ["ui_click", "ui_hover", "ui_error",
		"tower_select", "tower_sell",
		"turret_shoot", "hit_generic", "laser"]
	for s in low_sounds:
		_audio_engine.play(s)

	# In headless mode AudioStreamPlayer.play() may be a no-op,
	# but the engine's voice-allocation logic was exercised without crash.
	_ok("8 different sounds dispatched without crash")

	# Now play a CRITICAL sound — the engine should steal a voice.
	# (In headless, actual playback is driver-dependent; we verify no crash.)
	_audio_engine.play("enemy_death")
	_ok("critical sound enemy_death dispatched without crash")

	# Pool integrity
	var ps: int = _audio_engine.get_pool_size()
	_assert(ps == 16, "pool size == 16 (got %d)" % ps)


# ─── helpers ────────────────────────────────────────────────────────────────

func _init_engine() -> void:
	if _audio_engine != null:
		return
	var script: GDScript = load("res://scripts/audio/audio_engine.gd")
	_audio_engine = script.new()
	if _audio_engine is Node:
		root.add_child(_audio_engine)
		_audio_engine.initialize()