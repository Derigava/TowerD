extends RefCounted
## Opt-in, local recording. All timings use the monotonic clock, never game time.
## One JSON line per second, plus markers. A force-stop loses at most the
## unflushed portion on a healthy filesystem. No player saves or identifiers.
const PATH := "user://performance.jsonl"
const MAX_ROWS := 3600
const CLIP_LIMIT := 56000
var recording := false
var failed := false
var rows := 0
var _android_debug
var _android_process
var _memory_info
var _activity_manager
var _file: FileAccess
var _start := 0
var _last := 0
var _from := 0
var _frames := PackedInt64Array()
var _worst := 0
var _slow := {}
var _logging_us := 0
var _hud_us := 0
var _total_hud := 0
var _stage_start := 0
var _stages := {}
var _steps := 0
var _sim_us := 0
var _draw_us := 0
var _refresh_us := 0
var _total_steps := 0
var _total_sim := 0
var _total_draw := 0
var _total_refresh := 0

func start(h) -> bool:
	if recording:
		return true
	_file = FileAccess.open(PATH, FileAccess.WRITE)
	failed = _file == null
	if failed:
		return false
	rows = 0
	_start = Time.get_ticks_usec()
	reset_interval()
	recording = true
	if OS.get_name() == "Android" and Engine.has_singleton("JavaClassWrapper"):
		var java = Engine.get_singleton("JavaClassWrapper")
		_android_debug = java.wrap("android.os.Debug")
		_android_process = java.wrap("android.os.Process")
		if Engine.has_singleton("AndroidRuntime"):
			var activity = Engine.get_singleton("AndroidRuntime").getActivity()
			_activity_manager = activity.getSystemService("activity")
			_memory_info = java.wrap("android.app.ActivityManager$MemoryInfo").new()
	var mem := _memory()
	_write({"type":"session", "format":1, "version":ProjectSettings.get_setting("application/config/version"),
		"godot":Engine.get_version_info().string, "os":OS.get_name(), "os_version":OS.get_version(),
		"model":OS.get_model_name(), "cores":OS.get_processor_count(), "ram_bytes":mem.get("physical",-1),
		"gpu":RenderingServer.get_video_adapter_name(), "driver":RenderingServer.get_current_rendering_driver_name(),
		"window":str(h.get_window().size), "started_utc":Time.get_datetime_string_from_system(true)})
	return recording

func _write(row: Dictionary) -> void:
	_file.store_line(JSON.stringify(row,"",false))
	_file.flush()
	if _file.get_error() != OK:
		failed = true
		recording = false
		_file.close()
		_file = null

func reset_interval() -> void:
	_last = 0
	_from = 0
	_frames.clear()
	_worst = 0
	_slow = {}
	_total_hud = 0
	_total_steps = 0
	_total_sim = 0
	_total_draw = 0
	_total_refresh = 0
	_clear_frame()

func _clear_frame() -> void:
	_logging_us = 0
	_hud_us = 0
	_stages.clear()
	_steps = 0
	_sim_us = 0
	_draw_us = 0
	_refresh_us = 0

func step(sim, delta: float) -> void:
	var before := Time.get_ticks_usec()
	_stage_start = before
	sim.step(delta, self)
	stage("finish")
	_steps += 1
	_sim_us += Time.get_ticks_usec() - before

func stage(key: String) -> void:
	var now := Time.get_ticks_usec()
	_stages[key] = int(_stages.get(key,0)) + (now - _stage_start)
	_stage_start = now

func hud_elapsed(started: int) -> void:
	_hud_us += Time.get_ticks_usec() - started

func draw_elapsed(started: int) -> void:
	_draw_us += Time.get_ticks_usec() - started

func refresh_elapsed(started: int) -> void:
	_refresh_us += Time.get_ticks_usec() - started

func frame(h, now: int) -> void:
	if not recording:
		return
	if _last == 0:
		_from = now
		_last = now
		_clear_frame()
		return
	var us := now - _last
	_last = now
	_frames.append(us)
	_total_hud += _hud_us
	_total_steps += _steps
	_total_sim += _sim_us
	_total_draw += _draw_us
	_total_refresh += _refresh_us
	if us > _worst:
		_worst = us
		_slow = {"at_ms":int((now-_start)/1000), "steps":_steps, "sim_us":_sim_us,
			"stages_us":_stages.duplicate(), "units":h.sim.enemies.size(),
			"logger_us":_logging_us, "hud_us":_hud_us, "draw_us":_draw_us, "refresh_us":_refresh_us}
	_clear_frame()
	if now - _from >= 1000000:
		_sample(h)

func _sample(h) -> void:
	if _frames.is_empty() or not recording:
		return
	var started := Time.get_ticks_usec()
	var mem := _memory()
	var s = h.sim
	var n := _frames.size()
	var elapsed := maxi(1,_last - _from)
	_frames.sort()
	var stalls := 0
	for t in _frames:
		if t >= 100000:
			stalls += 1
	var row := {"type":"frames","at_ms":int((_last-_start)/1000),"span_us":elapsed,
		"frames":n, "fps":snappedf(n*1000000.0/elapsed,.01), "p95_us":_frames[ceili(n*.95)-1],
		"max_us":_worst, "over_100ms":stalls, "worst":_slow,
		"hud_us":_total_hud, "steps":_total_steps, "sim_us":_total_sim, "draw_us":_total_draw, "refresh_us":_total_refresh,
		"menu":h._menu_overlay.visible, "quality":h._quality, "reduced":h._reduced_effects,
		"effects":h._settings_store.get_bool("effects","shot_effects"), "light":h._light.active,
		"viewport":str(h.get_viewport().get_texture().get_size()), "cell_px":roundi(h._cell),
		"bakes":h._tower_bakes.size(), "particles":h._painted_fx.events.size(),
		"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"static_bytes":OS.get_static_memory_usage(),
		"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"native_heap_bytes":mem.get("heap",-1), "cpu_ms":mem.get("cpu",-1),
		 "available_bytes":mem.get("available",-1)}
	if s != null:
		var roster := {}
		for tower in s.towers.values():
			roster[tower.id] = int(roster.get(tower.id,0)) + 1
		row.merge({"roster":roster,"map":s.map_id,"mode":s.mode,"phase":s.phase,"wave":s.wave,
			"waves":s.active_wave_numbers(),"speed":s.speed,"paused":s.paused,
			"enemies":s.enemies.size(),"towers":s.towers.size(),"shots":s.shots.size(),
			"zones":s._fx.zones.size(),"combos":s.volley.running.size(),"flashes":s.volley.flashes.size(),
			"epochs":s.memory.known})
	_write(row)
	rows += 1
	var previous := _last
	reset_interval()
	_last = previous
	_from = previous
	_logging_us = Time.get_ticks_usec() - started
	if recording and rows >= MAX_ROWS:
		stop(h,"limit")

func marker(h, reason: String) -> void:
	if not recording:
		return
	_sample(h)
	if recording:
		_write({"type":reason,"at_ms":int((Time.get_ticks_usec()-_start)/1000)})
	reset_interval()

func stop(h, reason := "stop") -> void:
	if not recording:
		return
	marker(h,reason)
	if recording:
		recording = false
		_file.close()
		_file = null

static func excerpt(text: String) -> String:
	# Android clipboard transactions have a size limit. Keep the worst active
	# interval with its lead-in, even if the player spent minutes in the menu.
	if text.length() <= CLIP_LIMIT:
		return text
	var lines := text.split("\n",false)
	var peak := 0
	var at := 1
	for i in range(1,lines.size()):
		var row = JSON.parse_string(lines[i])
		if row is Dictionary and not row.get("menu",true) and not row.get("paused",true) and row.get("max_us",0)>peak:
			peak = row.max_us
			at = i
	if peak == 0:
		at = lines.size()-1
	var first := maxi(1,at-32)
	return lines[0]+"\n"+'{"type":"excerpt"}'+"\n"+"\n".join(lines.slice(first,at+13))+"\n"

func export_log() -> String:
	var data := FileAccess.get_file_as_string(PATH)
	if data.is_empty():
		return ""
	var filename := "Yggdrasil-FPS-" + Time.get_datetime_string_from_system().replace(":","-") + ".txt"
	var path := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).path_join(filename)
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return ""
	out.store_string(data)
	out.flush()
	var ok := out.get_error() == OK
	out.close()
	return filename if ok else ""

# Android release templates may omit the Godot memory counters.
# Native heap excludes GPU allocations. CPU time is cumulative across threads.
func _memory() -> Dictionary:
	var mem := OS.get_memory_info()
	if _android_debug != null:
		mem.heap = _android_debug.getNativeHeapAllocatedSize()
	if _android_process != null:
		mem.cpu = _android_process.getElapsedCpuTime()
	if _activity_manager != null and _memory_info != null:
		_activity_manager.getMemoryInfo(_memory_info)
		mem.physical = _memory_info.totalMem
		mem.available = _memory_info.availMem
	return mem
