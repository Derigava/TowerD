extends SceneTree
## Run tools/showcase22.sh. Prepare each late-wave encounter separately. The
## simulation picks every target, talent and formation at its normal 60 Hz.
const Geo := preload("res://scripts/m2/placement.gd")
const Groups := preload("res://scripts/m2/combos.gd")
const FRAME := Rect2i(0, 96, 1152, 420)
const DT := 1.0 / 60.0
const FRAMES := 135
const LINES := {
	"G":{"map":"origin","wave":42,"center":Vector2(4.3,2.72),"zoom":1.94,
		"sites":[Vector2(5.4,2.6)],"start":44,"stills":[28,64,101]},
	"GGG":{"map":"origin","wave":42,"center":Vector2(4.7,2.72),"zoom":1.94,
		"sites":[Vector2(4.4,2.62),Vector2(5.8,1.81),Vector2(7.21,2.27)],"start":42,"stills":[28,64,101]},
	"GGGGGG":{"map":"origin","wave":42,"center":Vector2(5.54,2.68),"zoom":1.75,
		"sites":[Vector2(3.44,2.62),Vector2(4.47,1.94),Vector2(5.67,1.77),Vector2(6.92,2.25),Vector2(8.19,2.57),Vector2(9.31,1.85)],"start":25,"stills":[28,64,101]},
}
const DUETS := ["BB","BRG","GF","YI","Ia","TC","Cx","PF","SF","TT","FI"]

func duet(code: String) -> Dictionary:
	if code in ["TC","YI","FI"]:
		return SCENES[code]
	var x: float = {"BB":6.25,"BRG":6.6,"GF":6.4,"Ia":6.15,"Cx":5.16,"PF":5.46,"SF":4.65,"TT":5.08}[code]
	var sites := [Vector2(x,2.62),Vector2(x+1.28,2.37)]
	if code=="BRG":
		sites.append(Vector2(x+0.85,1.57))
	return {"map":"origin","wave":42,"center":Vector2(x-1.04,2.44 if code=="BRG" else 2.68),"zoom":2.03 if code in ["BRG","BB","GF"] else 2.17,
		"sites":sites,"start":90 if code=="SF" else (86 if code=="BB" else 52),"stills":[12,28,42,58,74,91,114]}

const SCENES := {
	"R": {
		"map":"origin", "wave":38, "center":Vector2(5.2,2.68), "zoom":2.55,
		"sites":[Vector2(7.3,2.67)], "start":0, "stills":[28,57,71,83,106]},
	"RG": {
		"map":"origin", "wave":38, "center":Vector2(4.93,2.47), "zoom":2.30,
		"sites":[Vector2(6.1,2.65),Vector2(7.25,2.5)], "start":0, "stills":[38,46,51,64,77,91,104,118]},
	"FI": {
		"map":"serpentine", "wave":38, "center":Vector2(4.68,2.31), "zoom":1.80, "offset":165,
		"sites":[Vector2(6.39,2.81),Vector2(7.55,2.93)], "start":380, "stills":[30,46,53,66,87]},
	"TC": {
		"map":"origin", "wave":36, "center":Vector2(4.5,2.64), "zoom":2.61,
		"sites":[Vector2(5.32,2.63),Vector2(6.50,2.67)], "start":46, "stills":[28,46,54,65,85]},
	"YI": {
		"map":"origin", "wave":37, "center":Vector2(4.59,2.64), "zoom":2.52,
		"sites":[Vector2(5.97,2.62),Vector2(7.23,2.59)], "start":42, "stills":[26,43,51,59,82]},
	"merge": {
		"map":"origin", "wave":42, "center":Vector2(3.35,3.22), "zoom":3.0, "offset":330,
		"sites":[], "start":118, "stills":[24,42,59,76,108,124]},
}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Video capture requires a display.")
		quit(1)
		return
	root.gui_disable_input = true
	root.unresizable = true
	var preview := "--preview" in OS.get_cmdline_user_args()
	var codes: Array = LINES.keys() if "--lasers" in OS.get_cmdline_user_args() else SCENES.keys()
	if "--duets" in OS.get_cmdline_user_args():
		codes = DUETS
	for code in codes:
		if preview and not LINES.has(code) and OS.get_cmdline_user_args().size() > (2 if codes==DUETS else 1) and not code in OS.get_cmdline_user_args():
			continue
		var game = load("res://scenes/game.tscn").instantiate()
		game.save_path = ""
		root.add_child(game)
		root.get_node("AudioEngine").set_bus_mute("Master", true)
		game.set_physics_process(false)
		game.set_process(false)
		game.hud.set_process(false)
		game.hud.set_process_input(false)
		var ok := await capture(game, code, preview)
		game.queue_free()
		await process_frame
		if not ok:
			push_error("Incomplete demonstration: " + code)
			quit(1)
			return
	quit()

func capture(game, code: String, preview: bool) -> bool:
	var s = game.sim
	var hud = game.hud
	var scene: Dictionary = duet(code) if "--duets" in OS.get_cmdline_user_args() else (LINES[code] if LINES.has(code) else SCENES[code])
	if not s.new_game(scene.map, "campaign"):
		return false
	s.material = 18000
	for i in scene.sites.size():
		var cell := Geo.key(scene.sites[i])
		if not s.build(cell, Groups.TYPES[code[i]]) or not s.learn_talent(cell):
			printerr(s.last_error)
			return false
	if code in ["BRG","PF"]:
		for i in 6:
			s.upgrade_stat(Geo.key(scene.sites[0]),"range")
	hud.refresh()
	await process_frame
	var center: Vector2 = hud._board_viewport().get_center()
	hud._zoom_at(center, scene.zoom)
	hud._pan_by(center - hud._w2s(scene.center))
	if scene.has("offset"):
		# Reframe the entrance against its existing painted left margin.
		hud._origin.x += scene.offset
		hud._board.position = hud._origin
	if not s.start_specific(scene.wave):
		return false
	hud.set_notice("")
	var clip: FileAccess
	if not preview:
		clip = FileAccess.open("user://%s.rgb" % code, FileAccess.WRITE)
		if clip == null:
			return false
	var casts := []
	s.formation_fired.connect(func(shot): casts.append(shot.code))
	var bodies := 1
	var reserve := 0
	var peak := 0
	var fired := false
	for tick in scene.start + FRAMES * 2:
		s.step(DT)
		hud._process(DT)
		var recording: bool = tick >= scene.start
		var frame: int = (tick - scene.start) / 2
		if LINES.has(code):
			if not s.lasers.power.is_empty() and s.lasers.feeds.size()==code.length()-1:
				fired = true
				if frame in scene.stills and tick%2==1:
					print(code," ",frame," ",s.lasers.power)
		elif code == "merge":
			for e in s.enemies:
				if not s.roots_spent and (e.kind == "merge" or e.get("fn2") == "merge"):
					if not s.cast_roots():
						return false
				if e.get("merge_count", 1) > bodies:
					bodies = e.merge_count
					print("merge ×", bodies, " at frame ", frame)
		elif code == "R":
			var stock: int = s.towers.values()[0].get("satellites", 0)
			if stock != reserve:
				print("R reserve ", stock, " at frame ", frame)
				peak = maxi(peak, stock)
				fired = fired or (recording and peak >= 6 and stock == 0)
				reserve = stock
		for cast in casts:
			if recording:
				print(code, " cast ", cast, " at frame ", frame)
				fired = fired or cast == code
		casts.clear()
		if tick % 2 == 0:
			continue
		hud.refresh()
		var still: bool = frame in scene.stills
		if not recording or (preview and not still):
			continue
		await process_frame
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		if image.get_size() != Vector2i(1152,648) or s.phase != "active" or s.paused:
			return false
		image = image.get_region(FRAME)
		image.convert(Image.FORMAT_RGB8)
		if still and image.save_png("user://demo22-%s-%03d.png" % [code,frame]) != OK:
			return false
		if clip and not clip.store_buffer(image.get_data()):
			return false
	if clip:
		clip.close()
	return bodies == 4 if code == "merge" else fired
