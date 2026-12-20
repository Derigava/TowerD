extends Node
## AudioEngine — global audio manager autoload.
##
## Public API:
##   AudioEngine.observe_battle(sim, dt)
##   AudioEngine.play("world_roots")
##   AudioEngine.set_bus_volume_linear("SFX", 0.8)
##   AudioEngine.get_bus_volume_linear("Music")
##   AudioEngine.set_bus_mute("Master", true)
##   AudioEngine.is_bus_mute("SFX")
##   AudioEngine.apply_settings(settings_store)
##   AudioEngine.bus_names() -> PackedStringArray
##
## Buses: Master (0), Music (1), SFX (2), UI (3), Ambience (4)
## Pool: 16 AudioStreamPlayer voices with priority-based stealing.
## Cooldown: per-sound minimum interval prevents spam.
## Critical sounds (enemy_death, wave_clear, victory, defeat, danger)
## steal voices from lower-priority sounds when the pool is full.

const BUS_MASTER := "Master"
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"
const BUS_UI := "UI"

const PRIORITY_CRITICAL := 4
const PRIORITY_HIGH := 3
const PRIORITY_NORMAL := 2
const PRIORITY_LOW := 1

const DEFAULT_POOL_SIZE := 16
const BUS_AMBIENCE := "Ambience"
const ScoreState = preload("res://scripts/audio/score_state.gd")
const SOUND_DIR := "res://assets/audio"
const BattleMix := preload("res://scripts/audio/battle_mix.gd")

# ─── state ──────────────────────────────────────────────────────────────────

var _sounds: Dictionary = {}        # name → AudioStream
var _priorities: Dictionary = {}    # name → int
var _cooldowns: Dictionary = {}     # name → last_play_msec (int)
var _cooldown_ms: Dictionary = {}   # name → min_interval_ms
var _bus_map: Dictionary = {}       # name → bus_name (String)
var _pool: Array[AudioStreamPlayer] = []
var _bus_indices: Dictionary = {}   # bus_name → index
var _initialized: bool = false
var _combat := BattleMix.new()
var _board: Dictionary = {}
var _frozen := false
var _pitch_index := 0
var _duck := 0.0


# ─── lifecycle ──────────────────────────────────────────────────────────────

func _ready() -> void:
	_initialize()


func _enter_tree() -> void:
	_initialize()


## Call this once after instantiation when _ready / _enter_tree may not
## fire (headless -s scripts, CI).  Safe to call multiple times — idempotent.
func initialize() -> void:
	_initialize()


func _initialize() -> void:
	if _initialized:
		return
	_setup_buses()
	_register_sounds()
	_create_pool()
	_initialized = true


func _setup_buses() -> void:
	# Master bus always exists at index 0
	_bus_indices[BUS_MASTER] = 0

	for bus in [BUS_MUSIC,BUS_SFX,BUS_UI,BUS_AMBIENCE,"FieldLeft","FieldRight"]:
		var index := AudioServer.get_bus_index(bus)
		if index == -1:
			index = AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(index,bus)
		_bus_indices[bus] = index
		var spatial: bool = bus in ["FieldLeft","FieldRight"]
		AudioServer.set_bus_send(index,BUS_SFX if spatial else BUS_MASTER)
		if spatial and AudioServer.get_bus_effect_count(index) == 0:
			var pan := AudioEffectPanner.new()
			pan.pan = -0.42 if bus == "FieldLeft" else 0.42
			AudioServer.add_bus_effect(index,pan)


func _create_pool() -> void:
	for _i in range(DEFAULT_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = BUS_SFX
		player.set_meta("priority", 0)
		player.set_meta("sound_name", "")
		add_child(player)
		_pool.append(player)


# ─── sound registration ────────────────────────────────────────────────────

func _register_sounds() -> void:
	_register("turret_shoot",      PRIORITY_NORMAL,   50, BUS_SFX)
	_register("laser",             PRIORITY_NORMAL,   50, BUS_SFX)
	_register("rocket_explode",    PRIORITY_NORMAL,   60, BUS_SFX)
	_register("poison",            PRIORITY_NORMAL,   50, BUS_SFX)
	_register("electric_charge",   PRIORITY_NORMAL,   50, BUS_SFX)
	_register("frost",             PRIORITY_NORMAL,   50, BUS_SFX)
	_register("curse",             PRIORITY_NORMAL,   50, BUS_SFX)
	_register("root_burst",        PRIORITY_NORMAL,   50, BUS_SFX)
	_register("hit_generic",       PRIORITY_NORMAL,   40, BUS_SFX)
	_register("enemy_death",       PRIORITY_CRITICAL, 80, BUS_SFX)
	_register("tower_build",       PRIORITY_HIGH,     60, BUS_UI)
	_register("tower_upgrade",     PRIORITY_HIGH,     60, BUS_UI)
	_register("tower_sell",        PRIORITY_LOW,      40, BUS_UI)
	_register("tower_select",      PRIORITY_LOW,      40, BUS_UI)
	_register("link_connect",      PRIORITY_NORMAL,   50, BUS_SFX)
	_register("concord",            PRIORITY_HIGH,    650, BUS_SFX)
	_register("recipe_activate",   PRIORITY_HIGH,     80, BUS_SFX)
	_register("portal_teleport",   PRIORITY_HIGH,     80, BUS_SFX)
	_register("wave_start",        PRIORITY_HIGH,    100, BUS_SFX)
	_register("wave_clear",        PRIORITY_CRITICAL, 100, BUS_SFX)
	_register("victory",           PRIORITY_CRITICAL, 200, BUS_SFX)
	_register("defeat",            PRIORITY_CRITICAL, 200, BUS_SFX)
	_register("ui_click",          PRIORITY_LOW,      40, BUS_UI)
	_register("ui_hover",          PRIORITY_LOW,      40, BUS_UI)
	_register("ui_error",          PRIORITY_LOW,      50, BUS_UI)
	_register("weather", PRIORITY_CRITICAL, 150, BUS_SFX)
	_register("danger",            PRIORITY_CRITICAL, 500, BUS_SFX)

	for id in BattleMix.REPEAT:
		_register("strike_"+id, PRIORITY_LOW, 0, BUS_SFX, "voices/")
	for id in BattleMix.Combos.TYPES.values():
		_register("skill_"+id, PRIORITY_NORMAL, 0, BUS_SFX, "voices/")
	for cue in _combat.choir.values():
		_register(cue, PRIORITY_HIGH, 0, BUS_SFX, "voices/")
	for cue in BattleMix.SPECIALS:
		var priority := PRIORITY_HIGH if cue in ["world_roots","warden","silence"] else PRIORITY_LOW
		_register(cue, priority, 0, BUS_SFX, "voices/")


func _register(sound_name: String, priority: int, cooldown_ms: int, bus: String, folder := "") -> void:
	_priorities[sound_name] = priority
	_cooldowns[sound_name] = -10000
	_cooldown_ms[sound_name] = cooldown_ms
	_bus_map[sound_name] = bus
	# Load AudioStream (try ResourceLoader first, then raw WAV)
	var stream: AudioStream = _try_load(folder+sound_name)
	if stream != null:
		_sounds[sound_name] = stream


func _try_load(sound_name: String) -> AudioStream:
	var path := SOUND_DIR + "/" + sound_name + ".wav"
	# 1) Godot-imported resource (works in editor / exported game)
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path, "AudioStream", ResourceLoader.CACHE_MODE_REUSE)
		if res is AudioStream:
			return res
	# 2) Raw WAV fallback (headless / CI)
	return _load_raw_wav(path)


func _load_raw_wav(path: String) -> AudioStream:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var riff := f.get_buffer(4).get_string_from_ascii()
	if riff != "RIFF":
		f.close()
		return null
	f.get_32()  # chunk size
	var wave := f.get_buffer(4).get_string_from_ascii()
	if wave != "WAVE":
		f.close()
		return null

	var fmt_found := false
	var data_found := false
	var num_channels := 1
	var sample_rate := 22050
	var bits_per_sample := 16
	var data_bytes := PackedByteArray()

	while f.get_position() < f.get_length():
		var chunk_id := f.get_buffer(4).get_string_from_ascii()
		var chunk_size := f.get_32()
		if chunk_id == "fmt ":
			var af := f.get_16()
			num_channels = f.get_16()
			sample_rate = f.get_32()
			f.get_32()  # byte_rate
			f.get_16()  # block_align
			bits_per_sample = f.get_16()
			fmt_found = true
			if chunk_size > 16:
				f.get_buffer(chunk_size - 16)
		elif chunk_id == "data":
			data_bytes = f.get_buffer(chunk_size)
			data_found = true
		else:
			f.get_buffer(chunk_size)
	f.close()

	if not fmt_found or not data_found:
		return null

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS if bits_per_sample == 16 else AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = sample_rate
	stream.stereo = num_channels >= 2
	stream.data = data_bytes
	return stream


# ─── public API ─────────────────────────────────────────────────────────────

## Play a registered sound by name.  No-op when the sound is unknown,
## its resource failed to load, or it is still within its cooldown window.
func play(sound_name: String) -> void:
	_play(sound_name, 1.0)


func _play(sound_name: String, tempo: float) -> void:
	if not _initialized:
		return
	if not _sounds.has(sound_name):
		return
	var bus: String = _bus_map[sound_name]
	if _silent(BUS_MASTER) or _silent(bus):
		return
	var now := Time.get_ticks_msec()

	# Cooldown gate
	var last: int = _cooldowns.get(sound_name, 0)
	var cd: int = _cooldown_ms.get(sound_name, 0)
	if now - last < cd:
		return

	var stream := _sounds[sound_name] as AudioStream
	if stream == null:
		return

	var priority: int = _priorities.get(sound_name, PRIORITY_NORMAL)

	# Allocate a voice
	var player := _find_voice(priority)
	if player == null:
		return

	_cooldowns[sound_name] = now
	var chorus := sound_name.begins_with("choir_")
	var strike := sound_name.begins_with("strike_")
	var battle := chorus or strike or sound_name.begins_with("skill_") or sound_name in BattleMix.SPECIALS
	player.stop()
	player.stream_paused = false
	player.stream = stream
	player.pitch_scale = 1.0
	# Legacy cues were mastered much louder than the quieter field sounds.
	player.volume_db = 0.0 if battle or sound_name in ["victory","wave_clear","concord","weather"] else -11.0
	if sound_name == "danger":
		_duck = maxf(_duck, 0.72)
		player.volume_db = -3.0
	elif sound_name in ["tower_build", "tower_upgrade", "tower_sell"]:
		player.volume_db = -6.0
	elif chorus:
		# Match the visual impact clock, including the 1.35x cinema cap.
		player.pitch_scale = tempo
		_duck = maxf(_duck, 0.78 / tempo)
	elif strike or sound_name == "beast":
		const INFLECTION := [1.0, 1.024, 0.978, 1.016, 0.987]
		_pitch_index = (_pitch_index + 1) % INFLECTION.size()
		player.pitch_scale = INFLECTION[_pitch_index]
		player.volume_db = -6.0 if _duck > 0.0 else -2.0
	elif sound_name == "warden":
		player.pitch_scale = [1.0, 0.89, 0.75][clampi(_combat.stage-1, 0, 2)]
	player.set_meta("field_voice", strike or sound_name == "beast")
	player.set_meta("battle", battle)
	player.bus = bus
	if strike and bus == BUS_SFX:
		if _combat.strike_column < 5:
			player.bus = "FieldLeft"
		elif _combat.strike_column > 9:
			player.bus = "FieldRight"
	player.set_meta("priority", priority)
	player.set_meta("sound_name", sound_name)
	# A player outside the scene tree (headless -s runs, CI) cannot start playback
	# and raises an engine error on play(); in-game the autoload IS in the tree, so
	# this guard is a pure no-op for real sessions and a silent no-op headless.
	if player.is_inside_tree() and DisplayServer.get_name() != "headless":
		player.play()


func _find_voice(needed_priority: int) -> AudioStreamPlayer:
	var steal_candidate: AudioStreamPlayer = null
	var lowest_seen := 999
	for p in _pool:
		if not p.playing and not p.stream_paused:
			return p
		var pp := p.get_meta("priority", 0) as int
		if pp < needed_priority and pp < lowest_seen:
			lowest_seen = pp
			steal_candidate = p
	return steal_candidate


func _silent(bus: String) -> bool:
	var index := _bus_index(bus)
	return AudioServer.is_bus_mute(index) or AudioServer.get_bus_volume_db(index) <= -80.0


func _stop_muted(bus: String) -> void:
	if bus == BUS_MASTER or bus == BUS_SFX:
		_duck = 0.0
	for player in _pool:
		if bus == BUS_MASTER or player.bus == bus or (bus == BUS_SFX and player.bus in ["FieldLeft","FieldRight"]):
			player.stop()
			player.stream_paused = false


## Linear volume 0.0–1.0 for a named bus.
func set_bus_volume_linear(bus_name: String, volume: float) -> void:
	set_bus_volume_db(bus_name, linear_to_db(clampf(volume, 0.0, 1.0)))


func get_bus_volume_linear(bus_name: String) -> float:
	var idx := _bus_index(bus_name)
	if idx < 0:
		return 1.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


## Direct dB volume.
func set_bus_volume_db(bus_name: String, db: float) -> void:
	var idx := _bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, db)
	if db <= -80.0:
		_stop_muted(bus_name)


func get_bus_volume_db(bus_name: String) -> float:
	var idx := _bus_index(bus_name)
	if idx < 0:
		return 0.0
	return AudioServer.get_bus_volume_db(idx)


func set_bus_mute(bus_name: String, mute: bool) -> void:
	var idx := _bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, mute)
	if mute:
		_stop_muted(bus_name)


func is_bus_mute(bus_name: String) -> bool:
	var idx := _bus_index(bus_name)
	if idx < 0:
		return false
	return AudioServer.is_bus_mute(idx)


func bus_names() -> PackedStringArray:
	return PackedStringArray([BUS_MASTER, BUS_MUSIC, BUS_SFX, BUS_UI, BUS_AMBIENCE])


func has_sound(sound_name: String) -> bool:
	return _sounds.has(sound_name)


## Apply volume settings from a SettingsStore instance.
## Reads "audio" section: master (float), sfx (float), music (float).
func apply_settings(store) -> void:
	if store == null:
		return
	if store.has_method("get_float"):
		set_bus_volume_linear(BUS_MASTER, store.get_float("audio", "master"))
		set_bus_volume_linear(BUS_SFX,    store.get_float("audio", "sfx"))
		set_bus_volume_linear(BUS_MUSIC,  store.get_float("audio", "music"))
		set_bus_volume_linear(BUS_UI, store.get_float("audio","interface"))
		set_bus_volume_linear(BUS_AMBIENCE,store.get_float("audio","ambience"))
	if store.has_method("get_bool"):
		set_bus_mute(BUS_UI, not store.get_bool("audio", "ui_sounds"))


## Reset all cooldowns (useful for tests).
func reset_cooldowns() -> void:
	for key in _cooldowns:
		_cooldowns[key] = -10000


## Test helpers — not part of the gameplay API.
func get_pool_size() -> int:
	return _pool.size()


func get_playing_count(sound_name: String = "") -> int:
	var n := 0
	for p in _pool:
		if not p.playing:
			continue
		if sound_name == "" or p.get_meta("sound_name", "") == sound_name:
			n += 1
	return n


# ─── internals ──────────────────────────────────────────────────────────────

func _bus_index(bus_name: String) -> int:
	if _bus_indices.has(bus_name):
		return _bus_indices[bus_name] as int
	return AudioServer.get_bus_index(bus_name)
var _score: AudioStreamSynchronized
var _music_player: AudioStreamPlayer
const EpochBed := preload("res://scripts/audio/epoch_bed.gd")
var _epochs: EpochBed
var _forest: AudioStreamPlayer
var _levels := Vector4(.52,0,0,0)

func start_score() -> void:
	if _score != null or DisplayServer.get_name() == "headless":
		return
	_score = AudioStreamSynchronized.new()
	_score.stream_count = 3
	var layers := [preload("res://assets/audio/aurora.ogg"), preload("res://assets/audio/march.ogg"), preload("res://assets/audio/warden.ogg")]
	for i in layers.size():
		layers[i].loop = true
		_score.set_sync_stream(i, layers[i])
	_score.set_sync_stream_volume(0, -5.0)
	_score.set_sync_stream_volume(1, -80.0)
	_score.set_sync_stream_volume(2, -80.0)
	_forest = AudioStreamPlayer.new()
	_forest.bus = BUS_AMBIENCE
	var wind := preload("res://assets/audio/canopy.ogg")
	wind.loop = true
	_forest.stream = wind
	_forest.volume_db = -80
	add_child(_forest)
	_forest.play()
	_epochs = EpochBed.new()
	add_child(_epochs)
	_epochs.setup(BUS_AMBIENCE)
	var player := AudioStreamPlayer.new()
	_music_player = player
	player.bus = BUS_MUSIC
	player.stream = _score
	add_child(player)
	player.play()

func mix_battle(sim, menu: bool, delta: float) -> void:
	if _score == null:
		return
	var scene := ScoreState.select(sim,menu,not _combat._wardens.is_empty())
	var goal: Vector4 = ScoreState.MIX[scene]
	var blend := 1.0 - exp(-delta*1.7)
	_levels = _levels.lerp(goal,blend)
	for i in 3:
		_score.set_sync_stream_volume(i,linear_to_db(maxf(.0001,_levels[i])))
	_forest.volume_db = linear_to_db(maxf(.0001,_levels.w))
	var epoch: String = "" if menu else sim.memory.active
	_epochs.mix(epoch, _levels.w, delta)
	var pitch: float = ScoreState.WIND.get(epoch, 1.0)
	_forest.pitch_scale = lerpf(_forest.pitch_scale,pitch,blend)
	var target_db := -4.0 if _duck > 0.0 and not _frozen else 0.0
	_music_player.volume_db = move_toward(_music_player.volume_db,target_db,delta*(28.0 if target_db < 0 else 7.0))

func stop_score() -> void:
	_stop_muted(BUS_MASTER)
	_reset_battle()
	if _music_player != null:
		_music_player.stop()
		_music_player.stream = null
		_music_player.queue_free()
		_music_player = null
		_epochs.stop()
		_epochs.queue_free()
		_epochs = null
		_forest.stop()
		_forest.queue_free()
		_forest = null
		_levels = Vector4(.52,0,0,0)
		# Allow the audio mixer to release its synchronized playback before shutdown.
		OS.delay_msec(75)
		_score = null

## Event staging in the game scene is read-only for the audio mixer.
func observe_battle(sim, delta: float) -> void:
	if not _initialized or sim == null:
		return
	if not is_same(_board, sim.towers):
		_reset_battle()
		_board = sim.towers
	if _frozen != sim.paused:
		_frozen = sim.paused
		for player in _pool:
			if player.get_meta("battle",false) and (player.playing or player.stream_paused):
				player.stream_paused = _frozen
	if _frozen:
		return
	_duck = maxf(0.0, _duck - delta)
	_mix_field(delta)
	if sim.phase != "active":
		return
	# Consume events even while muted. Unmuting must never play a backlog.
	for cue in _combat.collect(sim.shots, sim.enemies, delta):
		_play(cue, minf(1.35, float(sim.speed)))


# Ease existing tails under warnings and choirs, including panned voices.
func _mix_field(delta: float) -> void:
	var count := 0
	for voice in _pool:
		if voice.playing and voice.get_meta("field_voice", false):
			count += 1
	if count == 0:
		return
	var target := -2.0 - minf(6.0, maxf(0, count - 3) * 1.2)
	if _duck > 0:
		target -= 5.0
	for voice in _pool:
		if voice.playing and voice.get_meta("field_voice", false):
			var rate := 100.0 if target < voice.volume_db else 18.0
			voice.volume_db = move_toward(voice.volume_db, target, rate * delta)

func _reset_battle() -> void:
	for player in _pool:
		if player.get_meta("battle",false):
			player.stop()
			player.stream_paused = false
	_combat.reset()
	_board = {}
	_frozen = false
	_duck = 0.0
