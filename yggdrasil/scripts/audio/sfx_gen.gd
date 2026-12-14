@tool
extends SceneTree
## Synthesises short 16-bit PCM WAV files for every game sound and writes them
## into assets/audio/. Idempotent — overwrites existing files with the same
## deterministic output.  Run headless:
##   Godot --headless --path . -s scripts/audio/sfx_gen.gd

const SAMPLE_RATE := 22050
const BITS := 16
const MAX_AMP := float(1 << (BITS - 1)) - 1.0
const OUTPUT_DIR := "res://assets/audio"

# ─── helpers ────────────────────────────────────────────────────────────────

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	_generate_all()
	print("\n=== SFX generation complete ===")
	quit(0)


func _sin(t: float, freq: float) -> float:
	return sin(t * freq * TAU)


func _noise(seed_val: int) -> float:
	# simple xorshift-like noise sample
	var x := hash(seed_val)
	return (float(x & 0x7FFFFFFF) / float(0x7FFFFFFF)) * 2.0 - 1.0


func _envelope_ad(attack: float, decay: float, i: int, n: int) -> float:
	if n <= 0:
		return 0.0
	if i < attack:
		return float(i) / float(max(attack, 1))
	var t := float(i - attack) / float(max(n - attack, 1))
	return 1.0 - t


func _env_delayed_attack(delay: float, attack: float, i: int, n: int) -> float:
	if i < delay:
		return 0.0
	var j := i - delay
	var a := max(attack, 1)
	if j < a:
		return float(j) / float(a)
	var remaining := n - delay - a
	if remaining <= 0:
		return 1.0
	var t := float(j - a) / float(remaining)
	return 1.0 - t * t


func _mix(a: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
	var n := max(a.size(), b.size())
	if a.size() < n:
		a.resize(n)
	if b.size() < n:
		b.resize(n)
	var out := PackedByteArray()
	out.resize(n)
	for i in range(0, n, 2):
		var s1 := a.decode_s16(i)
		var s2 := b.decode_s16(i)
		var s := clamp(s1 + s2, -32768, 32767)
		out.encode_s16(i, s)
	return out


func _write_wav(global_path: String, samples: PackedByteArray) -> void:
	var f := FileAccess.open(global_path, FileAccess.WRITE)
	if f == null:
		printerr("FAIL open: ", global_path)
		return
	var data_bytes := samples.size()
	var num_samples := data_bytes / 2
	var byte_rate := SAMPLE_RATE * 2

	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(data_bytes + 36)
	f.store_buffer("WAVE".to_ascii_buffer())

	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)           # PCM
	f.store_16(1)           # mono
	f.store_32(SAMPLE_RATE)
	f.store_32(byte_rate)
	f.store_16(2)           # block align
	f.store_16(BITS)

	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data_bytes)
	f.store_buffer(samples)
	f.close()
	print("  OK  ", global_path.get_file())


func _to_samples(frames: Array[float]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(len(frames) * 2)
	for i in frames.size():
		var v := clampf(frames[i], -1.0, 1.0)
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


# ─── generators ─────────────────────────────────────────────────────────────

func _gen_burst(freq: float, dur: float, amp: float = 0.7) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	var attack := int(n * 0.1)
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var env := _envelope_ad(attack, n - attack, i, n)
		var v := _sin(t, freq) * env * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_descending(start_freq: float, end_freq: float, dur: float, amp: float = 0.7) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var frac := float(i) / float(n)
		var freq := lerpf(start_freq, end_freq, frac)
		var t := float(i) / SAMPLE_RATE
		var env := 1.0 - frac
		var v := _sin(t, freq) * env * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_ascending(start_freq: float, end_freq: float, dur: float, amp: float = 0.7) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var frac := float(i) / float(n)
		var freq := lerpf(start_freq, end_freq, frac)
		var env := 0.5 + 0.5 * sin(frac * PI)
		var v := _sin(float(i) / SAMPLE_RATE, freq) * env * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_noise_burst(dur: float, amp: float = 0.6, seed_base: int = 0) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var env := 1.0 - float(i) / float(n)
		var v := _noise(seed_base + i * 31) * env * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_tone_pair(f1: float, f2: float, d1: float, d2: float, amp: float = 0.6) -> PackedByteArray:
	var s1 := _gen_burst(f1, d1, amp)
	var s2 := _gen_burst(f2, d2, amp)
	var out := PackedByteArray()
	out.resize(s1.size() + s2.size())
	for i in s1.size():
		out.encode_u8(i, s1.decode_u8(i))
	for i in s2.size():
		out.encode_u8(s1.size() + i, s2.decode_u8(i))
	return out


func _gen_modulated(freq: float, mod_freq: float, dur: float, amp: float = 0.6) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var env := 1.0 - float(i) / float(n)
		var mod := 1.0 + 0.5 * _sin(t, mod_freq)
		var v := _sin(t, freq * mod) * env * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_tremolo(freq: float, trem_freq: float, dur: float, amp: float = 0.6) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var env := 1.0 - float(i) / float(n)
		var trem := 0.5 + 0.5 * _sin(t, trem_freq)
		var v := _sin(t, freq) * env * trem * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_chord(freqs: Array, dur: float, amp: float = 0.4) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var env := 1.0 - float(i) / float(n)
		var v := 0.0
		for f in freqs:
			v += _sin(t, f)
		v *= env * amp / float(len(freqs))
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_click(dur: float, freq: float, amp: float = 0.8) -> PackedByteArray:
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var env := 1.0 - pow(float(i) / float(n), 0.3)
		var v := _sin(float(i) / SAMPLE_RATE, freq) * env * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_sweep_noise(dur: float, low: float = 200.0, high: float = 2000.0, amp: float = 0.5) -> PackedByteArray:
	# band-pass-like sweep over noise: just noise with amplitude envelope shaped like a sweep
	var n := int(SAMPLE_RATE * dur)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var frac := float(i) / float(n)
		var env := sin(frac * PI)  # rise and fall
		var v := _noise(i * 47) * env * amp
		out.encode_s16(i * 2, int(v * MAX_AMP))
	return out


func _gen_pulse_train(freq: float, pulse_dur: float, gap_dur: float, count: int, amp: float = 0.6) -> PackedByteArray:
	var chunks: Array[PackedByteArray] = []
	for k in count:
		chunks.append(_gen_burst(freq, pulse_dur, amp))
		var gap_n := int(SAMPLE_RATE * gap_dur)
		var silence := PackedByteArray()
		silence.resize(gap_n * 2)
		chunks.append(silence)
	var total := 0
	for c in chunks:
		total += c.size()
	var out := PackedByteArray()
	out.resize(total)
	var off := 0
	for c in chunks:
		for j in c.size():
			out.encode_u8(off + j, c.decode_u8(j))
		off += c.size()
	return out


# ─── all sounds ─────────────────────────────────────────────────────────────

func _generate_all() -> void:
	print("Generating SFX wave files …\n")
	
	_gen("turret_shoot", _gen_burst(900.0, 0.09, 0.65))
	_gen("laser", _gen_ascending(500.0, 1500.0, 0.22, 0.55))
	_gen("rocket_explode", _mix(_gen_noise_burst(0.35, 0.65, 1), _gen_burst(80.0, 0.30, 0.5)))
	_gen("poison", _gen_modulated(400.0, 12.0, 0.28, 0.5))
	_gen("electric_charge", _gen_pulse_train(2200.0, 0.015, 0.015, 6, 0.55))
	_gen("frost", _gen_burst(1800.0, 0.18, 0.45))
	_gen("curse", _gen_tremolo(130.0, 8.0, 0.35, 0.6))
	_gen("root_burst", _mix(_gen_noise_burst(0.28, 0.55, 7), _gen_burst(60.0, 0.25, 0.4)))
	_gen("hit_generic", _gen_burst(300.0, 0.06, 0.75))
	_gen("enemy_death", _gen_descending(600.0, 150.0, 0.45, 0.65))
	_gen("tower_build", _mix(_gen_burst(150.0, 0.12, 0.5), _gen_click(0.04, 800.0, 0.5)))
	_gen("tower_upgrade", _gen_ascending(400.0, 1200.0, 0.32, 0.55))
	_gen("tower_sell", _gen_tone_pair(1200.0, 1600.0, 0.06, 0.08, 0.5))
	_gen("tower_select", _gen_click(0.03, 1400.0, 0.7))
	_gen("link_connect", _gen_tone_pair(600.0, 900.0, 0.07, 0.09, 0.5))
	_gen("recipe_activate", _gen_chord([523.0, 659.0, 784.0], 0.45, 0.4))
	_gen("portal_teleport", _gen_sweep_noise(0.38, 200.0, 3000.0, 0.5))
	_gen("wave_start", _gen_burst(440.0, 0.55, 0.55))
	_gen("wave_clear", _gen_chord([523.0, 659.0, 784.0, 1047.0], 0.5, 0.35))
	_gen("victory", _gen_chord([523.0, 659.0, 784.0, 1047.0, 1319.0], 0.7, 0.3))
	_gen("defeat", _gen_descending(400.0, 100.0, 0.6, 0.55))
	_gen("ui_click", _gen_click(0.025, 1800.0, 0.7))
	_gen("ui_hover", _gen_click(0.015, 2400.0, 0.4))
	_gen("ui_error", _mix(_gen_burst(200.0, 0.08, 0.5), _gen_burst(300.0, 0.08, 0.35)))
	_gen("danger", _gen_pulse_train(880.0, 0.08, 0.08, 4, 0.6))


func _gen(name: String, samples: PackedByteArray) -> void:
	var path := OUTPUT_DIR + "/" + name + ".wav"
	_write_wav(path, samples)