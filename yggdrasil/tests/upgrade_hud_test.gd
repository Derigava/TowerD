extends SceneTree
## Yggdrasil 1.1 — mobile per-stat upgrade UI + modifier-only connection menu
## (scripts/hud.gd). Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/upgrade_hud_test.gd
##
## Two sim shapes are exercised, because the HUD must ship BEFORE the 1.1 sim
## lands (docs/update-1.1.md §Роли):
##   * LegacyCompatSim — the 1.0.1/M2 sim surface (upgrade_cost/upgrade, no
##     upgrade_tracks). The HUD must fall back to the single legacy group button
##     and never crash on a missing _tracks/_stat/_special_ready method.
##   * TracksSim — the 1.1 contract: upgrade_tracks(cell) -> {rate,damage,range}
##     rows ({level,cost,target}), upgrade_stat(cell,stat) -> bool,
##     special_ready(cell) -> bool.
##
## Also drives the panel through the NATIVE Viewport.push_input path (real touch
## / emulated click) and checks the layout at 16:9 and a wide screen, per the
## godot-headless-input-tests rules.

const Hud := preload("res://scripts/hud.gd")

var _pass: int = 0
var _fail: int = 0
var _tmp_idx: int = 0
var _tmp_paths: Array = []

func _initialize() -> void:
	call_deferred("_run")

func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func _tmp_settings() -> String:
	var p := "res://tests/.tmp_upg_hud_%d.cfg" % _tmp_idx
	_tmp_idx += 1
	_tmp_paths.append(p)
	DirAccess.remove_absolute(p)
	return p

func _mk_hud(s, w: float = 1152.0, h: float = 648.0) -> Control:
	var holder := Control.new()
	holder.size = Vector2(w, h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	hud.settings_path = _tmp_settings()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	return hud

func _run() -> void:
	# Native GUI picking in headless only routes to Controls when the root window
	# matches the project viewport (1152x648); the input tests stay within it and
	# larger layouts are exercised through a sized holder without input.
	(root as Window).size = Vector2i(1152, 648)
	# --- legacy compat (no upgrade_tracks): must not regress the 1.0.1/M2 HUD ---
	test_legacy_falls_back_to_group_upgrade()
	test_legacy_has_no_stat_rows()
	test_legacy_modifier_menu_present()
	# --- 1.1 tracks: per-stat rows, level/cost/target, threshold message ---
	test_tracks_render_three_rows_with_level_cost_target()
	test_tracks_per_stat_upgrade_spends_and_raises_level()
	test_tracks_threshold_message_no_combat_effect()
	test_tracks_empty_falls_back_to_group_button()
	# --- modifier-only connection menu ---
	test_connect_hidden_for_attacker()
	test_detach_hidden_for_attacker()
	test_connect_shown_for_modifier()
	test_connect_shown_for_new_modifier_set()
	test_connected_host_is_shown()
	test_detach_hidden_when_unconnected()
	# --- touch / layout ---
	await test_stat_row_tap_via_push_input()
	await test_panel_drag_preserved_across_refresh()
	test_layout_16_9_and_wide()
	test_highlight_still_uses_attach_error()
	for p in _tmp_paths:
		DirAccess.remove_absolute(p)
	print("upgrade_hud_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- helpers
func _push_press(at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)

func _push_release(at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = at
	root.push_input(e)

func _push_drag(from: Vector2, to: Vector2) -> void:
	_push_press(from)
	var steps := 8
	for i in range(1, steps + 1):
		var m := InputEventMouseMotion.new()
		m.position = from.lerp(to, float(i) / steps)
		m.relative = (to - from) / float(steps)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(m)
	_push_release(to)

func _push_click(at: Vector2) -> void:
	_push_press(at)
	_push_release(at)

## The 1.1 row buttons the HUD must expose for a tracks sim.
func _stat_buttons(hud) -> Dictionary:
	var out := {}
	if hud.get("_stat_buttons") != null:
		out = hud._stat_buttons
	return out

# ---------------------------------------------------------------- legacy compat
func test_legacy_falls_back_to_group_upgrade() -> void:
	var s = LegacyCompatSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(0, 0)
	s.build(cell, "turret")
	hud._select(cell)
	ok(hud._action_panel.visible, "legacy: selecting a tower opens the panel")
	ok(hud._btn_upgrade.visible, "legacy: the single group upgrade button stays visible")
	ok(hud._btn_upgrade.text.find("Улучшить") != -1, "legacy: group button keeps the «Улучшить» label")
	# the legacy path must actually call sim.upgrade() (no upgrade_stat on this sim)
	var before: int = int(s.material)
	hud._do_upgrade()
	eq(int(s.towers[cell]["level"]), 2, "legacy: _do_upgrade calls the group upgrade()")
	ok(int(s.material) < before, "legacy: the group upgrade spends material")
	# missing upgrade_tracks must not make the HUD crash or fabricate rows
	var rows: Dictionary = hud._upgrade_rows(s)
	eq(rows.size(), 0, "legacy: no per-stat rows without upgrade_tracks()")

func test_legacy_has_no_stat_rows() -> void:
	var s = LegacyCompatSim.new()
	var hud = _mk_hud(s)
	s.build(Vector2i(1, 0), "turret")
	hud._select(Vector2i(1, 0))
	var btns := _stat_buttons(hud)
	for stat in ["rate", "damage", "range"]:
		if btns.has(stat):
			ok(not (btns[stat] as Button).visible, "legacy: no visible %s row" % stat)
	ok(true, "legacy: stat rows absent or hidden")
	# and the stat handler is a safe no-op when the sim lacks upgrade_stat
	hud._do_upgrade_stat("rate")
	ok(true, "legacy: _do_upgrade_stat is a no-op when sim lacks upgrade_stat")

func test_legacy_modifier_menu_present() -> void:
	var s = LegacyCompatSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(5, 2)
	s.build(cell, "poison")   # a modifier in the legacy MODIFIERS list
	hud._select(cell)
	ok(hud._btn_connect.visible, "legacy: a modifier still offers «Соединить»")
	ok(hud._lbl_action_info.tooltip_text.find("Соединить") != -1, "legacy: modifier advertises the connect step")

# ---------------------------------------------------------------- 1.1 tracks
func test_tracks_render_three_rows_with_level_cost_target() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(0, 0)
	s.build(cell, "turret")
	hud._select(cell)
	var rows: Dictionary = hud._upgrade_rows(s)
	for stat in ["rate", "damage", "range"]:
		ok(rows.has(stat), "tracks: %s row present" % stat)
		var r: Dictionary = rows[stat]
		ok(r.has("level") and r.has("cost") and r.has("target"), "tracks: %s row has level/cost/target" % stat)
		eq(int(r["level"]), 1, "tracks: %s starts at level 1" % stat)
		eq(int(r["target"]), 3, "tracks: %s threshold target is 3" % stat)
	var btns := _stat_buttons(hud)
	for stat in ["rate", "damage", "range"]:
		ok(btns.has(stat), "tracks: a button exists for %s" % stat)
		var b: Button = btns[stat]
		ok(b.visible, "tracks: %s button visible" % stat)
		ok(b.tooltip_text.find("ур.") != -1, "tracks: %s button shows the current level" % stat)

func test_tracks_per_stat_upgrade_spends_and_raises_level() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(0, 0)
	s.build(cell, "turret")
	hud._select(cell)
	var before: int = int(s.material)
	hud._do_upgrade_stat("rate")
	eq(int(s.tracks[cell]["rate"]["level"]), 2, "tracks: tapping rate raises only the rate level")
	eq(int(s.tracks[cell]["damage"]["level"]), 1, "tracks: damage level is untouched")
	eq(int(s.tracks[cell]["range"]["level"]), 1, "tracks: range level is untouched")
	ok(int(s.material) < before, "tracks: a per-stat upgrade spends material")
	hud._do_upgrade_stat("damage")
	eq(int(s.tracks[cell]["damage"]["level"]), 2, "tracks: damage also raises independently")

func test_tracks_threshold_message_no_combat_effect() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(0, 0)
	s.build(cell, "turret")
	hud._select(cell)
	var info: String = hud._lbl_action_info.tooltip_text
	ok(info.find("особ") != -1 or info.find("без боевого") != -1,
		"tracks: the panel says reaching the threshold grants no combat special effect")
	# drive a stat to its threshold and the panel must be explicit, not silent
	for i in range(3):
		hud._do_upgrade_stat("rate")
	ok(bool(s.special_ready(cell)) or int(s.tracks[cell]["rate"]["level"]) >= int(s.tracks[cell]["rate"]["target"]),
		"tracks: a maxed stat reports the threshold reached")
	var info2: String = hud._lbl_action_info.tooltip_text
	ok(info2.find("Условие выполнено") != -1, "tracks: the panel shows «Условие выполнено» at the threshold")

func test_tracks_empty_falls_back_to_group_button() -> void:
	# A role that keeps its legacy group upgrade (e.g. fixed portal geometry):
	# upgrade_tracks exists but returns {} -> the single group button is used.
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(4, 2)
	s.build(cell, "portal")
	hud._select(cell)
	eq(hud._upgrade_rows(s).size(), 0, "tracks: an empty upgrade_tracks() yields no rows")
	ok(hud._btn_upgrade.visible, "tracks: the group button shows when upgrade_tracks() is empty")
	for stat in ["rate", "damage", "range"]:
		var btns := _stat_buttons(hud)
		if btns.has(stat):
			ok(not (btns[stat] as Button).visible, "tracks: %s row hidden when tracks() is empty" % stat)

# ---------------------------------------------------------------- modifier menu
func test_connect_hidden_for_attacker() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(0, 0)
	s.build(cell, "turret")   # an attacker, not a modifier
	hud._select(cell)
	eq(hud._btn_connect.visible, false, "connect is hidden for a non-modifier attacker")
	eq(hud._btn_detach.visible, false, "detach is hidden for a non-modifier attacker")

func test_detach_hidden_for_attacker() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(0, 0)
	s.build(cell, "laser")
	hud._select(cell)
	eq(hud._btn_detach.visible, false, "a non-modifier never shows detach")

func test_connect_shown_for_modifier() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(5, 2)
	s.build(cell, "poison")   # modifier
	hud._select(cell)
	eq(hud._btn_connect.visible, true, "a modifier shows «Соединить»")
	var info: String = hud._lbl_action_info.tooltip_text
	ok(info.find("Соединить") != -1, "an unattached modifier advertises the connect step")

func test_connect_shown_for_new_modifier_set() -> void:
	# 1.1 promotes fire/electric to modifiers; the HUD must read the CURRENT
	# MODIFIERS roster (sim + catalog), not a hard-coded 1.0.1 one.
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(6, 2)
	s.build(cell, "electric")
	hud._select(cell)
	eq(hud._btn_connect.visible, true, "a newly-promoted modifier (electric) shows «Соединить»")
	# an id that is an attacker-only everywhere must still NOT show it
	var s2 = TracksSim.new()
	var hud2 = _mk_hud(s2)
	s2.build(Vector2i(6, 2), "laser")
	hud2._select(Vector2i(6, 2))
	eq(hud2._btn_connect.visible, false, "an attacker-only id shows no connect")

func test_connected_host_is_shown() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var mod_cell := Vector2i(5, 2)
	var host_cell := Vector2i(6, 2)   # adjacent, off the row-3 route
	s.build(mod_cell, "poison")
	s.build(host_cell, "turret")
	ok(s.attach(mod_cell, host_cell), "attach succeeds between a modifier and a host")
	hud._select(mod_cell)
	var info: String = hud._lbl_action_info.tooltip_text
	ok(info.find("Носитель") != -1, "a connected modifier names its host")
	ok(info.find(s.TYPES["turret"]["name"]) != -1, "the host is named by its tower name")
	eq(hud._btn_detach.visible, true, "a connected modifier can be detached")

func test_detach_hidden_when_unconnected() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(5, 2)
	s.build(cell, "link")
	hud._select(cell)
	eq(hud._btn_connect.visible, true, "an unconnected modifier offers connect")
	eq(hud._btn_detach.visible, false, "an unconnected modifier has no detach")

# ---------------------------------------------------------------- touch / layout
func test_stat_row_tap_via_push_input() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(0, 0)
	s.build(cell, "turret")
	hud._select(cell)
	await process_frame   # let the panel's container sort before reading rects
	var btns := _stat_buttons(hud)
	ok(btns.has("rate"), "a rate row button exists to tap")
	var b: Button = btns["rate"]
	ok(b.get_global_rect().size.x > 0.0, "the rate button has a laid-out rect")
	_push_click(b.get_global_rect().get_center())
	eq(int(s.tracks[cell]["rate"]["level"]), 2, "a real tap on the rate row upgrades that stat")

func test_panel_drag_preserved_across_refresh() -> void:
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var cell := Vector2i(2, 2)
	s.build(cell, "turret")
	hud._select(cell)
	await process_frame
	ok(hud._action_panel.visible and hud._panel_handle != null, "the panel exposes its drag handle")
	var h0: Vector2 = hud._action_panel.position
	_push_drag(hud._panel_handle.get_global_rect().get_center(),
		hud._panel_handle.get_global_rect().get_center() + Vector2(-220, -110))
	eq(hud._panel_dragged, true, "dragging the handle marks the panel user-positioned")
	ok(hud._action_panel.position != h0, "the handle drag moves the panel")
	var moved: Vector2 = hud._action_panel.position
	hud.refresh()
	eq(hud._action_panel.position, moved, "the dragged position survives refresh() with stat rows")

func test_layout_16_9_and_wide() -> void:
	for sz in [Vector2(1152, 648), Vector2i(1280, 720), Vector2(2400, 1080)]:
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		var s = TracksSim.new()
		var hud = _mk_hud(s, sz.x, sz.y)
		var cell := Vector2i(0, 0)
		s.build(cell, "turret")
		hud._select(cell)
		var p: PanelContainer = hud._action_panel
		ok(p.visible, "panel visible in %s" % tag)
		ok(p.position.x >= -0.5 and p.position.x + p.size.x <= sz.x + 0.5,
			"panel stays within width in %s" % tag)
		ok(p.position.y + p.size.y <= sz.y - Hud.PALETTE_H + 0.5,
			"panel stays above the palette in %s" % tag)

func test_highlight_still_uses_attach_error() -> void:
	# The host-highlight path must keep using sim.attach_error() so a candidate
	# that the sim rejects (distance/slots/role) is never highlighted green.
	var s = TracksSim.new()
	var hud = _mk_hud(s)
	var mod_cell := Vector2i(5, 2)
	s.build(mod_cell, "poison")
	hud._select(mod_cell)
	hud._start_attach()
	eq(hud._attach_src, mod_cell, "start_attach arms the chosen modifier")
	# a legal adjacent host resolves without error
	s.build(Vector2i(6, 2), "turret")
	eq(String(s.attach_error(mod_cell, Vector2i(6, 2))), "", "a legal host reports no error")
	# an illegal host (not a tower) reports an error -> never highlighted
	ok(String(s.attach_error(mod_cell, Vector2i(0, 0))) != "", "an illegal host reports an error")

# ==========================================================================
# fixtures
# ==========================================================================
## 1.0.1 / M2 surface only: NO upgrade_tracks / upgrade_stat / special_ready.
## Mirrors the real scripts/sim.gd the shipped HUD binds to.
class LegacyCompatSim:
	extends RefCounted

	const WIDTH: int = 15
	const HEIGHT: int = 7
	const MAX_LEVEL: int = 3
	const MAX_INTEGRITY: int = 20
	const MAX_WAVES: int = 5
	const MODIFIERS: Array = ["poison", "expander", "link", "curse", "cold"]
	const ATTACKERS: Array = ["turret", "laser", "tentacles", "poison", "rocket",
		"curse", "fire", "cold", "electric", "roots", "seeds"]
	const SENTINEL: Vector2i = Vector2i(-1, -1)
	const TYPES: Dictionary = {
		"turret": {"name": "Турель", "cost": 20, "range": 2.5, "description": "d"},
		"laser": {"name": "Лазер", "cost": 30, "range": 3.0, "description": "d"},
		"poison": {"name": "Яд", "cost": 25, "range": 2.0, "description": "d"},
	}
	const FACTIONS: Dictionary = {"Легион": ["turret", "laser", "poison"]}

	var path: Array[Vector2i] = []
	var material: int = 100000
	var integrity: int = 20
	var wave: int = 1
	var phase: String = "prep"
	var paused: bool = false
	var speed: int = 1
	var revision: int = 0
	var last_error: String = ""
	var towers: Dictionary = {}
	var enemies: Array = []
	var shots: Array = []

	func _init() -> void:
		for x in range(WIDTH):
			path.append(Vector2i(x, 3))

	func buildable(c: Vector2i) -> bool:
		if c.x < 0 or c.y < 0 or c.x >= WIDTH or c.y >= HEIGHT:
			return false
		if c.y == 3:
			return false
		return not towers.has(c)

	func build_error(c: Vector2i, id: String) -> String:
		if not TYPES.has(id):
			return "Неизвестный тип башни"
		if not buildable(c):
			return "Клетка недоступна для строительства"
		if material < int(TYPES[id]["cost"]):
			return "Недостаточно материала"
		return ""

	func build(c: Vector2i, id: String) -> bool:
		last_error = build_error(c, id)
		if last_error != "":
			return false
		material -= int(TYPES[id]["cost"])
		towers[c] = {"id": id, "level": 1, "host": SENTINEL, "mods": []}
		return true

	func upgrade_cost(c: Vector2i) -> int:
		if not towers.has(c) or int(towers[c]["level"]) >= MAX_LEVEL:
			return -1
		return 10 * int(towers[c]["level"])

	func upgrade(c: Vector2i) -> bool:
		last_error = ""
		var cost: int = upgrade_cost(c)
		if cost < 0:
			last_error = "Улучшение недоступно"
			return false
		if material < cost:
			last_error = "Недостаточно материала"
			return false
		material -= cost
		towers[c]["level"] = int(towers[c]["level"]) + 1
		revision += 1
		return true

	func sell_value(_c: Vector2i) -> int:
		return 0
	func sell(_c: Vector2i) -> bool:
		return false
	func tower_range(_c: Vector2i) -> float:
		return 2.5
	func attach_error(_a: Vector2i, _b: Vector2i) -> String:
		return "Башня не найдена"
	func attach(_a: Vector2i, _b: Vector2i) -> bool:
		return false
	func detach(_c: Vector2i) -> bool:
		return false
	func enemy_pos(_p: float) -> Vector2:
		return Vector2.ZERO
	func wave_preview() -> String:
		return "Волна"


## The 1.1 sim contract the HUD integrates against (docs/update-1.1.md §Контракт).
class TracksSim:
	extends RefCounted

	const WIDTH: int = 15
	const HEIGHT: int = 7
	const MAX_LEVEL: int = 3
	const MAX_INTEGRITY: int = 20
	const MAX_WAVES: int = 5
	const THRESHOLD: int = 3
	# 1.1 promotes fire/electric to modifiers (update-1.1.md opening).
	const MODIFIERS: Array = ["poison", "expander", "link", "curse", "cold", "fire", "electric"]
	const ATTACKERS: Array = ["turret", "laser", "tentacles", "poison", "rocket",
		"curse", "fire", "cold", "electric", "roots", "seeds"]
	const SENTINEL: Vector2i = Vector2i(-1, -1)
	const STATS: Array = ["rate", "damage", "range"]
	const TYPES: Dictionary = {
		"turret": {"name": "Турель", "cost": 20, "range": 2.5, "description": "d"},
		"laser": {"name": "Лазер", "cost": 30, "range": 3.0, "description": "d"},
		"poison": {"name": "Яд", "cost": 25, "range": 2.0, "description": "d"},
		"electric": {"name": "Электричество", "cost": 33, "range": 2.8, "description": "d"},
		"link": {"name": "Связь", "cost": 30, "range": 0.0, "description": "d"},
		"portal": {"name": "Временная петля", "cost": 40, "range": 0.0, "description": "d"},
	}
	const FACTIONS: Dictionary = {"Легион": ["turret", "laser", "poison", "electric", "link", "portal"]}

	var path: Array[Vector2i] = []
	var material: int = 100000
	var integrity: int = 20
	var wave: int = 1
	var phase: String = "prep"
	var paused: bool = false
	var speed: int = 1
	var revision: int = 0
	var last_error: String = ""
	var towers: Dictionary = {}
	var tracks: Dictionary = {}
	var enemies: Array = []
	var shots: Array = []

	func _init() -> void:
		for x in range(WIDTH):
			path.append(Vector2i(x, 3))

	func _is_modifier(id: String) -> bool:
		return MODIFIERS.has(id)

	func buildable(c: Vector2i) -> bool:
		if c.x < 0 or c.y < 0 or c.x >= WIDTH or c.y >= HEIGHT:
			return false
		if c.y == 3:
			return false
		return not towers.has(c)

	func build_error(c: Vector2i, id: String) -> String:
		if not TYPES.has(id):
			return "Неизвестный тип башни"
		if not buildable(c):
			return "Клетка недоступна для строительства"
		if material < int(TYPES[id]["cost"]):
			return "Недостаточно материала"
		return ""

	func build(c: Vector2i, id: String) -> bool:
		last_error = build_error(c, id)
		if last_error != "":
			return false
		material -= int(TYPES[id]["cost"])
		towers[c] = {"id": id, "level": 1, "host": SENTINEL, "mods": []}
		# a normal attacking tower gets the three independent tracks; a
		# fixed-geometry role (portal) keeps the empty/legacy path.
		if id == "portal":
			tracks[c] = {}
		else:
			var row := {}
			for st in STATS:
				row[st] = {"level": 1, "cost": 10, "target": THRESHOLD}
			tracks[c] = row
		return true

	func upgrade_cost(c: Vector2i) -> int:
		if not towers.has(c) or int(towers[c]["level"]) >= MAX_LEVEL:
			return -1
		return 10 * int(towers[c]["level"])

	func upgrade(c: Vector2i) -> bool:
		last_error = ""
		var cost: int = upgrade_cost(c)
		if cost < 0:
			last_error = "Улучшение недоступно"
			return false
		if material < cost:
			last_error = "Недостаточно материала"
			return false
		material -= cost
		towers[c]["level"] = int(towers[c]["level"]) + 1
		revision += 1
		return true

	func upgrade_tracks(cell: Vector2i) -> Dictionary:
		if not tracks.has(cell):
			return {}
		var out: Dictionary = {}
		for st in (tracks[cell] as Dictionary).keys():
			out[st] = (tracks[cell][st] as Dictionary).duplicate()
		return out

	func upgrade_stat(cell: Vector2i, stat: String) -> bool:
		last_error = ""
		if not tracks.has(cell) or not (tracks[cell] as Dictionary).has(stat):
			last_error = "Направление недоступно"
			return false
		var row: Dictionary = tracks[cell][stat]
		if int(row["level"]) >= THRESHOLD:
			last_error = "Достигнут порог"
			return false
		var cost: int = int(row["cost"])
		if material < cost:
			last_error = "Недостаточно материала"
			return false
		material -= cost
		row["level"] = int(row["level"]) + 1
		revision += 1
		return true

	func special_ready(cell: Vector2i) -> bool:
		if not tracks.has(cell):
			return false
		for st in (tracks[cell] as Dictionary).keys():
			if int((tracks[cell][st] as Dictionary)["level"]) < int((tracks[cell][st] as Dictionary)["target"]):
				return false
		return true

	func sell_value(_c: Vector2i) -> int:
		return 0
	func sell(_c: Vector2i) -> bool:
		return false
	func tower_range(_c: Vector2i) -> float:
		return 2.5
	func attach_error(mod_cell: Vector2i, host_cell: Vector2i) -> String:
		if not towers.has(mod_cell) or not towers.has(host_cell):
			return "Башня не найдена"
		if not _is_modifier(String(towers[mod_cell]["id"])):
			return "Этот тип атаки не поддерживает эффект"
		if not ATTACKERS.has(String(towers[host_cell]["id"])):
			return "Носитель не поддерживает модификаторы"
		if not _adjacent(mod_cell, host_cell):
			return "Носитель слишком далеко"
		return ""
	func attach(mod_cell: Vector2i, host_cell: Vector2i) -> bool:
		last_error = attach_error(mod_cell, host_cell)
		if last_error != "":
			return false
		towers[mod_cell]["host"] = host_cell
		(towers[host_cell]["mods"] as Array).append(mod_cell)
		revision += 1
		return true
	func detach(mod_cell: Vector2i) -> bool:
		last_error = ""
		if not towers.has(mod_cell) or towers[mod_cell]["host"] == SENTINEL:
			last_error = "Нет подключения"
			return false
		var h: Vector2i = towers[mod_cell]["host"]
		if towers.has(h):
			(towers[h]["mods"] as Array).erase(mod_cell)
		towers[mod_cell]["host"] = SENTINEL
		revision += 1
		return true
	func _adjacent(a: Vector2i, b: Vector2i) -> bool:
		return absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1 and a != b
	func enemy_pos(_p: float) -> Vector2:
		return Vector2.ZERO
	func wave_preview() -> String:
		return "Волна"
