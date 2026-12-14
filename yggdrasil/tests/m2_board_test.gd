extends SceneTree
## Headless tests for scripts/m2/board_rules.gd — M2 geometry, portal movement
## rule and recipe validation (GDD §6-7).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m2_board_test.gd

const Board := preload("res://scripts/m2/board_rules.gd")

var _pass: int = 0
var _fail: int = 0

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

func approx(a: float, b: float, msg: String, eps := 1e-4) -> void:
	ok(absf(a - b) <= eps, "%s (got %s, want %s)" % [msg, str(a), str(b)])

static func linear_path() -> Array[Vector2i]:
	var p: Array[Vector2i] = []
	for x in range(15):
		p.append(Vector2i(x, 3))
	return p

static func tower(id: String, level: int) -> Dictionary:
	return {"id": id, "level": level, "host": Vector2i(-1, -1), "mods": []}

func _run() -> void:
	test_portal_candidate_valid()
	test_portal_candidate_distance()
	test_portal_candidate_rejects_cell()
	test_portal_candidate_rejects_range()
	test_portal_candidate_rejects_gap()
	test_portal_candidate_occupied()
	test_portal_advance_basic()
	test_portal_advance_once()
	test_portal_advance_no_crossing()
	test_portal_advance_earliest()
	test_portal_advance_high_speed()
	test_portal_advance_preserves_fields()
	test_portal_candidate_anchors_near_route()
	test_portal_candidate_bent_path_two_portals()
	test_portal_candidate_distinct_segments()
	test_portal_advance_two_portals()
	test_recipe_valid()
	test_recipe_requires_all_levels()
	test_recipe_requires_members()
	test_recipe_requires_connection()
	test_recipe_members_only_connection()
	test_recipe_locality()
	test_recipe_deterministic()
	test_recipe_leader_role()

	print("m2_board_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- portal_candidate
func test_portal_candidate_valid() -> void:
	var p := linear_path()
	# center index (15-1)/2 = 7 -> exit 4, entry 10 for d=3.
	var r: Dictionary = Board.portal_candidate(p, Vector2i(7, 2), [])
	ok(not r.has("error"), "valid candidate has no error")
	eq(int(r.get("entry", -1)), 10, "entry index")
	eq(int(r.get("exit", -1)), 4, "exit index")
	# Same segment from any cell adjacent to the centre.
	var r2: Dictionary = Board.portal_candidate(p, Vector2i(7, 4), [])
	ok(not r2.has("error"), "symmetric cell also valid")
	eq(int(r2.get("entry", -1)), 10, "entry index symmetric")

func test_portal_candidate_distance() -> void:
	var p := linear_path()
	var r: Dictionary = Board.portal_candidate(p, Vector2i(7, 2), [], 2)
	ok(not r.has("error"), "d=2 valid")
	eq(int(r.get("exit", -1)), 5, "d=2 exit")
	eq(int(r.get("entry", -1)), 9, "d=2 entry")
	var bad: Dictionary = Board.portal_candidate(p, Vector2i(7, 2), [], 0)
	ok(bad.has("error"), "d=0 rejected")
	ok((bad["error"] as String).length() > 0, "error text present")

func test_portal_candidate_rejects_cell() -> void:
	var p := linear_path()
	var on_path: Dictionary = Board.portal_candidate(p, Vector2i(7, 3), [])
	ok(on_path.has("error"), "device cell on path rejected")
	var far: Dictionary = Board.portal_candidate(p, Vector2i(0, 0), [])
	ok(far.has("error"), "device cell far from middle rejected")

func test_portal_candidate_rejects_range() -> void:
	var p := linear_path()
	var r: Dictionary = Board.portal_candidate(p, Vector2i(7, 2), [], 9)
	ok(r.has("error"), "distance beyond path rejected")
	var short: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	var rs: Dictionary = Board.portal_candidate(short, Vector2i(1, 1), [], 3)
	ok(rs.has("error"), "distance beyond short path rejected")
	var empty: Array[Vector2i] = []
	ok(Board.portal_candidate(empty, Vector2i(1, 1), []).has("error"), "empty path rejected")

func test_portal_candidate_rejects_gap() -> void:
	# A disconnected diagonal jump is not a walkable bend.
	var p: Array[Vector2i] = []
	for x in range(7):
		p.append(Vector2i(x, 3))
	for x in range(7, 15):
		p.append(Vector2i(x, 2))
	# centre index 7 -> (7,2); exit 4, entry 10 spans the corner at index 6->7.
	var r: Dictionary = Board.portal_candidate(p, Vector2i(7, 1), [])
	ok(r.has("error"), "segment with a diagonal gap rejected")

func test_portal_candidate_occupied() -> void:
	var p := linear_path()
	var occ_overlap: Array = [{"entry": 9, "exit": 5}]
	ok(Board.portal_candidate(p, Vector2i(7, 2), occ_overlap).has("error"), "overlapping occupied rejected")
	var occ_clear: Array = [{"entry": 2, "exit": 0}]
	ok(not Board.portal_candidate(p, Vector2i(7, 2), occ_clear).has("error"), "non-overlapping occupied accepted")
	var occ_touch: Array = [{"entry": 10, "exit": 8}]
	ok(Board.portal_candidate(p, Vector2i(7, 2), occ_touch).has("error"), "touching entry rejected")

# ---------------------------------------------------------------- portal anchoring / segments
func test_portal_candidate_anchors_near_route() -> void:
	# The anchor must be the path cell beside the device, not the map midpoint, so
	# portals can exist at more than one place on the same route.
	var p: Array[Vector2i] = []
	for x in range(21):
		p.append(Vector2i(x, 3))
	# Device beside index 3 -> exit 0, entry 6 (a global-midpoint anchor would give 7/13).
	var r: Dictionary = Board.portal_candidate(p, Vector2i(3, 2), [])
	ok(not r.has("error"), "near-route anchor valid")
	eq(int(r.get("exit", -1)), 0, "anchor uses nearby route centre (exit)")
	eq(int(r.get("entry", -1)), 6, "anchor uses nearby route centre (entry)")
	# Device beside index 17 -> exit 14, entry 20.
	var r2: Dictionary = Board.portal_candidate(p, Vector2i(17, 2), [])
	ok(not r2.has("error"), "far-route anchor valid")
	eq(int(r2.get("exit", -1)), 14, "second anchor exit")
	eq(int(r2.get("entry", -1)), 20, "second anchor entry")

func test_portal_candidate_bent_path_two_portals() -> void:
	# L-shaped route: horizontal arm (0..10) then vertical arm (11..17), bend at index 10.
	var p: Array[Vector2i] = []
	for x in range(11):
		p.append(Vector2i(x, 5))
	for y in range(6, 13):
		p.append(Vector2i(10, y))
	# Device beside the horizontal arm, far from the map midpoint (index 8 sits on the bend).
	var a: Dictionary = Board.portal_candidate(p, Vector2i(4, 6), [])
	ok(not a.has("error"), "horizontal-arm portal valid on bent route")
	eq(int(a.get("exit", -1)), 1, "horizontal anchor exit")
	eq(int(a.get("entry", -1)), 7, "horizontal anchor entry")
	# Device beside the vertical arm, on the other side of the bend.
	var b: Dictionary = Board.portal_candidate(p, Vector2i(11, 8), [])
	ok(not b.has("error"), "vertical-arm portal valid on bent route")
	eq(int(b.get("exit", -1)), 10, "vertical anchor exit")
	eq(int(b.get("entry", -1)), 16, "vertical anchor entry")
	# Both stretches coexist on one route: the second is accepted with the first occupied.
	var c: Dictionary = Board.portal_candidate(p, Vector2i(11, 8), [{"entry": int(a.get("entry", -9)), "exit": int(a.get("exit", -9))}])
	ok(not c.has("error"), "second portal accepted alongside the first")
	eq(int(c.get("exit", -1)), 10, "second portal exit unchanged")

func test_portal_candidate_distinct_segments() -> void:
	var p: Array[Vector2i] = []
	for x in range(21):
		p.append(Vector2i(x, 3))
	var a: Dictionary = Board.portal_candidate(p, Vector2i(3, 2), [])  # exit 0, entry 6
	eq(int(a.get("exit", -1)), 0, "first stretch exit")
	eq(int(a.get("entry", -1)), 6, "first stretch entry")
	var occ: Array = [{"entry": int(a.get("entry", -9)), "exit": int(a.get("exit", -9))}]
	# A disjoint later stretch on the same straight run is accepted.
	var b: Dictionary = Board.portal_candidate(p, Vector2i(11, 2), occ)
	ok(not b.has("error"), "second non-overlapping stretch accepted")
	eq(int(b.get("exit", -1)), 8, "second stretch exit")
	eq(int(b.get("entry", -1)), 14, "second stretch entry")
	# Sharing any cell of an accepted stretch conflicts (inclusive).
	var touch: Dictionary = Board.portal_candidate(p, Vector2i(8, 2), occ)  # exit 5, entry 11
	ok(touch.has("error"), "sharing a stretch cell conflicts inclusively")
	eq(touch.get("error", ""), Board.ERR_OVERLAP, "overlap error text")
	# Adjacent but disjoint stretches do not conflict.
	var adjacent: Dictionary = Board.portal_candidate(p, Vector2i(10, 2), occ)  # exit 7, entry 13
	ok(not adjacent.has("error"), "adjacent disjoint stretch accepted")

# ---------------------------------------------------------------- advance_with_portals
func test_portal_advance_basic() -> void:
	var e := {"progress": 1.0, "hp": 10.0, "portal_used": false}
	var portals: Array = [{"entry": 3, "exit": 0}]
	var r: float = Board.advance_with_portals(e, 5.0, portals)
	approx(r, 0.0, "teleport returns exit progress")
	approx(float(e["progress"]), 0.0, "enemy progress moved to exit")
	eq(e["portal_used"], true, "portal_used flag set")

func test_portal_advance_once() -> void:
	var e := {"progress": 1.0, "portal_used": true}
	var portals: Array = [{"entry": 3, "exit": 0}]
	var r: float = Board.advance_with_portals(e, 5.0, portals)
	approx(r, 5.0, "used portal ignored, progress kept")
	approx(float(e["progress"]), 5.0, "progress unchanged when already used")

func test_portal_advance_no_crossing() -> void:
	var e := {"progress": 0.0, "portal_used": false}
	var r: float = Board.advance_with_portals(e, 1.0, [{"entry": 3, "exit": 0}])
	approx(r, 1.0, "no crossing returns next progress")

func test_portal_advance_earliest() -> void:
	var e := {"progress": 0.0, "portal_used": false}
	var portals: Array = [{"entry": 4, "exit": 1}, {"entry": 2, "exit": 0}]
	var r: float = Board.advance_with_portals(e, 6.0, portals)
	approx(r, 0.0, "earliest entry wins")
	eq(e["portal_used"], true, "flag set on earliest")

func test_portal_advance_high_speed() -> void:
	# T07: position jumps past the entry cell in a single tick.
	var e := {"progress": 0.5, "portal_used": false}
	var r: float = Board.advance_with_portals(e, 10.5, [{"entry": 3, "exit": 0}])
	approx(r, 0.0, "crossing detected despite jump")
	eq(e["portal_used"], true, "flag set on jumped crossing")

func test_portal_advance_preserves_fields() -> void:
	var e := {"progress": 1.0, "hp": 7.5, "max_hp": 9.0, "kind": "normal", "poison": 2.5, "slow": 0.3, "portal_used": false}
	var before: Dictionary = e.duplicate(true)
	Board.advance_with_portals(e, 5.0, [{"entry": 3, "exit": 0}])
	approx(float(e["hp"]), float(before["hp"]), "hp preserved")
	approx(float(e["max_hp"]), float(before["max_hp"]), "max_hp preserved")
	approx(float(e["poison"]), float(before["poison"]), "poison preserved")
	approx(float(e["slow"]), float(before["slow"]), "slow preserved")
	eq(e["kind"], before["kind"], "kind preserved")

func test_portal_advance_two_portals() -> void:
	# More than one valid portal on the route: the earliest crossed is used, the
	# other is ignored for an enemy that already used a portal.
	var e := {"progress": 0.0, "portal_used": false}
	var portals: Array = [{"entry": 8, "exit": 5}, {"entry": 3, "exit": 0}]
	var r: float = Board.advance_with_portals(e, 9.0, portals)
	approx(r, 0.0, "earliest of the two portals used")
	eq(e["portal_used"], true, "flag set after using one portal")
	var r2: float = Board.advance_with_portals(e, 5.0, portals)
	approx(r2, 5.0, "second portal ignored for an enemy that already used one")

# ---------------------------------------------------------------- recipe_cells
func test_recipe_valid() -> void:
	var t := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(5, 2): tower("collector", 3),
	}
	var cells := Board.recipe_cells(t, Vector2i(3, 2))
	eq(cells.size(), 3, "recipe returns three cells")
	eq(cells[0], Vector2i(3, 2), "leader first")
	eq(cells[1], Vector2i(4, 2), "roots matched")
	eq(cells[2], Vector2i(5, 2), "collector matched")

func test_recipe_requires_all_levels() -> void:
	var t := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 2),
		Vector2i(5, 2): tower("collector", 3),
	}
	eq(Board.recipe_cells(t, Vector2i(3, 2)).size(), 0, "roots below level III fails")
	var t2 := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(5, 2): tower("collector", 2),
	}
	eq(Board.recipe_cells(t2, Vector2i(3, 2)).size(), 0, "collector below level III fails")

func test_recipe_requires_members() -> void:
	var only_roots := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 3),
	}
	eq(Board.recipe_cells(only_roots, Vector2i(3, 2)).size(), 0, "missing collector fails")
	var only_collector := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(5, 2): tower("collector", 3),
	}
	eq(Board.recipe_cells(only_collector, Vector2i(3, 2)).size(), 0, "missing roots fails")

func test_recipe_requires_connection() -> void:
	# Members exist but are not in the leader's neighbourhood component.
	var t := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(12, 6): tower("collector", 3),
	}
	eq(Board.recipe_cells(t, Vector2i(3, 2)).size(), 0, "disconnected collector fails")

func test_recipe_members_only_connection() -> void:
	# A non-member tower must NOT bridge the members (GDD §6.3: participants connect
	# through their own adjacency graph, arbitrary towers are not bridges).
	var t := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(5, 2): tower("roots", 3),
		Vector2i(6, 2): tower("collector", 3),
		Vector2i(4, 2): tower("turret", 1),
	}
	eq(Board.recipe_cells(t, Vector2i(3, 2)).size(), 0, "arbitrary tower cannot bridge members")
	# The same three members connected directly through the member graph pass:
	# the collector is not adjacent to the leader, only to the roots.
	var ok_t := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(5, 2): tower("collector", 3),
	}
	var cells := Board.recipe_cells(ok_t, Vector2i(3, 2))
	eq(cells.size(), 3, "members connected through the member graph")
	ok(cells.has(Vector2i(4, 2)), "roots matched")
	ok(cells.has(Vector2i(5, 2)), "collector matched through member chain")

func test_recipe_locality() -> void:
	# Members reachable only through a long corridor of non-member towers are rejected
	# (locality: no bridging beyond the local member cluster).
	var t := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(10, 2): tower("collector", 3),
		Vector2i(5, 2): tower("turret", 1),
		Vector2i(6, 2): tower("turret", 1),
		Vector2i(7, 2): tower("turret", 1),
		Vector2i(8, 2): tower("turret", 1),
		Vector2i(9, 2): tower("turret", 1),
	}
	eq(Board.recipe_cells(t, Vector2i(3, 2)).size(), 0, "collector bridged by tower corridor rejected")

func test_recipe_deterministic() -> void:
	var t := {
		Vector2i(3, 2): tower("seeds", 3),
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(3, 1): tower("roots", 3),
		Vector2i(5, 2): tower("collector", 3),
	}
	var cells := Board.recipe_cells(t, Vector2i(3, 2))
	eq(cells.size(), 3, "pair selected")
	eq(cells[1], Vector2i(3, 1), "smallest roots chosen (sorted by y then x)")

func test_recipe_leader_role() -> void:
	var t := {
		Vector2i(3, 2): tower("turret", 3),
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(5, 2): tower("collector", 3),
	}
	eq(Board.recipe_cells(t, Vector2i(3, 2)).size(), 0, "non-seeds leader fails")
	var none := {
		Vector2i(4, 2): tower("roots", 3),
		Vector2i(5, 2): tower("collector", 3),
	}
	eq(Board.recipe_cells(none, Vector2i(9, 9)).size(), 0, "missing leader fails")
