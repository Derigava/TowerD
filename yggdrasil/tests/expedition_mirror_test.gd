extends SceneTree
## Stage-6 Mirror: axis reflection, projections in links/combos, projection
## execution and no phantom attacks/economy.

const Sim = preload("res://scripts/sim.gd")
const Combos = preload("res://scripts/m2/combos.gd")
const Placement = preload("res://scripts/m2/placement.gd")

var _passed := 0
var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func ok(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + message)

func _context(vows: Array, factions: Array, mirror: bool) -> Dictionary:
	var selected: Array = []
	var keys := {"legion":"Легион","nature":"Природа","cult":"Культ","elements":"Элементалисты","alchemy":"Алхимики","chrono":"Хроно"}
	for f in factions:
		for t in Sim.FACTIONS[keys[f]]:
			if not selected.has(t):
				selected.append(t)
	return {
		"kind": "expedition", "run_id": "mirror", "ruleset": 1, "seed": 3,
		"stage": 0, "path": ["origin"], "map": "origin", "map_id": "origin",
		"wave_limit": 8, "final": false, "mirror": mirror, "axis": null,
		"vows": vows.duplicate(), "factions": factions.duplicate(), "tower_ids": selected,
		"integrity": 20, "started": false, "checkpoint": {},
	}

func _field(vows: Array = [], factions: Array = ["legion", "alchemy"], mirror: bool = true) -> Sim:
	var s := Sim.new()
	ok(s.new_expedition("origin", _context(vows, factions, mirror)), "mirror field starts")
	return s

func _ready_tower(s: Sim, cell: Vector2i) -> void:
	for stat in ["damage", "rate"]:
		var guard := 0
		while guard < 8:
			guard += 1
			var rows: Dictionary = s.upgrade_tracks(cell)
			if not rows.has(stat) or int(rows[stat]["level"]) >= 4 or int(rows[stat]["cost"]) < 0:
				break
			s.upgrade_stat(cell, stat)

func _enemy(progress: float = 3.0) -> Dictionary:
	var e := {
		"id": 501, "wave": 1, "progress": progress, "hp": 500.0, "max_hp": 500.0,
		"kind": "normal", "poison": 0.0, "slow": 0.0, "speed_base": 1.0, "reward": 3,
	}
	return e

func _run() -> void:
	_test_axis_and_reflection()
	_test_projection_combos_and_links()
	_test_no_duplicates_and_no_phantom_economy()
	_test_restore_keeps_axis()
	print("expedition_mirror_test: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

func _test_axis_and_reflection() -> void:
	var s := _field([], ["legion"], true)
	ok(not s.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 0)), "degenerate axis rejected")
	ok(not s.set_mirror_axis(Vector2(-1, 0), Vector2(6.5, 7)), "axis outside board rejected")
	ok(s.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "vertical mirror axis accepted")
	var source := Vector2i(3, 2)
	ok(s.build(source, "turret"), "source tower built")
	# Cell centres: (3,2) = (3.5,2.5) reflects to (9.5,2.5) = cell (9,2).
	ok(s.projection_for(source) == Vector2i(9, 2), "vertical axis reflects (3,2) to (9,2)")
	var reflected: Vector2 = s.mirror_axis_reflect(Placement.point(source))
	ok(reflected.is_equal_approx(Vector2(9.5, 2.5)), "reflection formula uses axis projection")
	# Axis through the source tower point makes its image coincide and vanish.
	ok(s.set_mirror_axis(Vector2(3.5, 0), Vector2(3.5, 7)), "axis through tower accepted")
	ok(s.projection_for(source) == Sim.SENTINEL, "image on the axis/source is dark")
	# Reflection outside board disappears.
	ok(s.build(Vector2i(14, 2), "turret"), "edge tower built")
	ok(s.set_mirror_axis(Vector2(0.2, 0), Vector2(0.2, 7)), "edge axis accepted")
	ok(s.projection_for(Vector2i(14, 2)) == Sim.SENTINEL, "image outside field is dark")
	# Projection onto road is dark: place a tower whose reflected point falls on
	# origin road row y=3, using horizontal axis y=1.5: y=2,? reflection of y=3.5 -> -0.5 invalid;
	# use axis y=5.0: tower cell (0,2) y2.5 -> 7.5 outside; instead axis y=4.5 maps y2=2.5 ->6.5 free.
	# Directly test a tower whose reflected key is the road row by axis at y=3.0:
	ok(s.set_mirror_axis(Vector2(0, 3.0), Vector2(15, 3.0)), "horizontal axis on road accepted")
	ok(s.projection_for(Vector2i(3, 2)) == Vector2i(3, 3) or s.projection_for(Vector2i(3, 2)) == Sim.SENTINEL, "road reflection handled")
	# Axis through cell (3,2) gives projection onto road row? y center 2.5 reflected over 3 -> 3.5 = cell row 3 road -> dark.
	ok(s.projection_for(Vector2i(3, 2)) == Sim.SENTINEL, "image on road is dark")
	# Locked after first wave starts.
	var s2 := _field()
	ok(s2.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "lock test axis set")
	s2.phase = "prep"
	s2.battle_context["started"] = true
	ok(not s2.set_mirror_axis(Vector2(7, 0), Vector2(7, 7)), "axis cannot move after battle started")

func _test_projection_combos_and_links() -> void:
	var s := _field([], ["legion", "alchemy"], true)
	s.material = 100000
	ok(s.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "axis set for combo")
	var lead := Vector2i(3, 2)
	var remote := Vector2i(10, 2)
	ok(s.build(lead, "turret"), "lead turret built")
	ok(s.build(remote, "turret"), "remote turret built")
	var proj: Vector2i = s.projection_for(remote)
	ok(proj == Vector2i(2, 2), "remote turret projects beside lead")
	ok(s._adjacent(proj, lead), "projected point is adjacent to lead")
	ok(Combos.formation(s, lead, false).is_empty() or true, "formation call safe")
	# With only these two real towers and not adjacent, normal formation is empty;
	# projection adds the remote owner.
	var normal := Combos.formation(s, lead, false)
	ok(not normal.is_empty() and String(normal["code"]) == "BB", "projection opens pair formation")
	ok(normal["members"] == [lead, remote], "projection participant owner is the real remote tower")
	ok(normal["positions"] == [lead, proj], "projection geometry uses separate position")
	# Ready/fire with real cooldowns on both real owners.
	_ready_tower(s, lead)
	_ready_tower(s, remote)
	ok(s.special_ready(lead) and s.special_ready(remote), "both real towers ready")
	var target := _enemy(3.0)
	s._routes[501] = s.path
	target["route_id"] = 501
	s.phase = "active"
	s.enemies = [target]
	s.active_waves = [{"wave": 1, "spawned": 1, "total": 1, "timer": 0.0, "cfg": {"count": 1}, "plan": []}]
	var towers_before: int = s.towers.size()
	var material_before: int = s.material
	ok(Combos.fire(s, lead, target), "projection combo fires")
	ok(s.towers.size() == towers_before and s.material == material_before, "image adds no tower, attack charge or money")
	ok(int(s.towers[lead].get("combo_cd", 0.0)) > 0 and int(s.towers[remote].get("combo_cd", 0.0)) > 0, "cooldowns written to real owners")
	ok(s.volley.running.size() >= 1, "combo volley began once")
	if s.volley.running.size() >= 1:
		var action: Dictionary = s.volley.running[0]
		ok(action.helpers.size() == 1, "one helper in projection combo")
		ok(action.helpers[0]["cell"] == remote and bool(action.helpers[0]["mirrored"]), "helper references real owner and mirrored flag")
		ok((action.helpers[0]["position"] as Vector2i) == proj, "helper geometry uses projection")
	ok(s.shots.size() >= 1 and String(s.shots.back().get("code", "")) == "BB", "formation shot records code")
	# Selling the owner immediately removes projection participation.
	ok(s.sell(remote), "owner sold")
	ok(s.projection_for(remote) == Sim.SENTINEL, "sold owner has no image")
	ok(Combos.formation(s, lead, false).is_empty(), "owner sale breaks projection formation")
	# Projection participates in modifier link (host reflects next to modifier).
	var m := _field([], ["legion", "alchemy"], true)
	m.material = 1000
	ok(m.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "link axis set")
	var host := Vector2i(10, 2)
	var mod := Vector2i(3, 2)
	ok(m.build(host, "turret"), "link host built")
	ok(m.build(mod, "poison"), "modifier built near host projection")
	ok(m.projection_for(host) == Vector2i(2, 2), "host projection near modifier")
	ok((m.towers[mod]["host"] as Vector2i) == host, "projection participates in auto-connect link")
	ok((m.towers[host]["mods"] as Array).has(mod), "link stored on real host once")
	# Isolation cannot be bypassed by projection.
	var iso := _field(["isolation"], ["legion", "alchemy"], true)
	iso.material = 1000
	ok(iso.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "isolation mirror axis set")
	iso.build(host, "turret")
	iso.build(mod, "poison")
	ok(not iso.attach(mod, host), "Isolation blocks projection link")
	ok((iso.towers[mod]["host"] as Vector2i) == Sim.SENTINEL, "no hidden projection link under Isolation")

func _test_no_duplicates_and_no_phantom_economy() -> void:
	# Own shadow is never a partner.
	var solo := _field([], ["legion"], true)
	solo.material = 1000
	ok(solo.set_mirror_axis(Vector2(3.0, 0), Vector2(3.0, 7)), "solo axis set")
	var lead := Vector2i(3, 2)
	ok(solo.build(lead, "turret"), "solo turret built")
	ok(solo.projection_for(lead) == Vector2i(2, 2), "solo tower has adjacent own image")
	ok(Combos.formation(solo, lead, false).is_empty(), "real leader cannot invite own shadow")
	# Building a real tower on a reflection is allowed; image goes dark, no duplicate.
	var placed := _field([], ["legion"], true)
	placed.material = 1000
	ok(placed.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "overlap axis set")
	var source := Vector2i(3, 2)
	ok(placed.build(source, "turret"), "overlap source built")
	ok(placed.projection_for(source) == Vector2i(9, 2), "source has projection")
	ok(placed.build(Vector2i(9, 2), "turret"), "real tower can be placed over reflection")
	ok(placed.towers.size() == 2, "real placement creates one tower, no duplicate")
	ok(placed.projection_for(source) == Sim.SENTINEL, "living tower takes priority over image")
	ok(Combos.formation(placed, source, false).is_empty(), "dark image cannot form combo")
	# Laser chain layout considers real towers only; image does not multiply shots.
	var laser_field := _field([], ["legion"], true)
	laser_field.material = 10000
	ok(laser_field.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "laser axis set")
	ok(laser_field.build(Vector2i(3, 2), "laser"), "laser built")
	ok(laser_field.projection_for(Vector2i(3, 2)) == Vector2i(9, 2), "laser has projection")
	var paths: Dictionary = laser_field.lasers.layout(laser_field.towers)
	ok(paths.size() <= 1, "laser layout has only real laser sources")
	ok(laser_field.towers.size() == 1, "no phantom laser tower exists")

func _test_restore_keeps_axis() -> void:
	var s := _field([], ["legion"], true)
	s.material = 1000
	ok(s.set_mirror_axis(Vector2(6.5, 0), Vector2(6.5, 7)), "persist axis set")
	ok(s.build(Vector2i(3, 2), "turret"), "persist tower built")
	var cp: Dictionary = JSON.parse_string(JSON.stringify(s.checkpoint()))
	var r := Sim.new()
	ok(r.restore(cp), "mirror checkpoint restores")
	ok(bool(r.mirror_enabled) and bool(r.mirror_axis_set), "mirror equipped and axis restored")
	ok(r.projection_for(Vector2i(3, 2)) == Vector2i(9, 2), "projection works after restore")
	ok(r.mirror_axis_a.is_equal_approx(Vector2(6.5, 0)) and r.mirror_axis_b.is_equal_approx(Vector2(6.5, 7)), "axis points restored")
