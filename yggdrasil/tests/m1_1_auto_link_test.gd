extends SceneTree
## Yggdrasil 1.1 — automatic + manual links, elemental modifiers (docs/update-1.1.md).
##
## Auto-connect contract:
##   * building a modifier OR a potential host auto-connects to the nearest legal
##     free slot in the 8 neighbours (squared distance, ties by (y,x));
##   * an existing link is never changed by auto-connect;
##   * an explicit detach is never undone by auto-connect (manual opt-out persists
##     through save/load);
##   * 1.0.x saves migrate without losing links; old unlinked towers may auto-link
##     unless a manual opt-out was saved;
##   * selling a linked host has a deterministic outcome (modifiers are freed).
##
## Elemental contract: Fire and Electric become ATTACHABLE MODIFIERS while keeping
## their own attacks; Cold keeps its existing frostbite role; Electric charges a hit
## directly without ALSO stacking the same aura on the same hit (no double charge).
##
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m1_1_auto_link_test.gd

const Sim := preload("res://scripts/sim.gd")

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

func approx(a: float, b: float, msg: String, eps := 1e-3) -> void:
	ok(absf(a - b) <= eps, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func _run() -> void:
	test_elemental_are_modifiers()
	test_auto_connect_on_build_modifier()
	test_auto_connect_on_build_host()
	test_auto_connect_nearest_and_tie_break()
	test_auto_connect_does_not_change_existing_link()
	test_auto_connect_respects_distance()
	test_detach_opts_out_of_auto()
	test_manual_reattach_clears_optout()
	test_sell_linked_host_deterministic()
	test_restore_preserves_links_and_auto_opts()
	test_restore_auto_links_old_towers()
	test_fire_modifier_bounded_burn()
	test_electric_modifier_no_double_charge()
	test_cold_modifier_unchanged()
	test_dual_role_towers_never_form_a_mutual_link()
	print("m1_1_auto_link_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

func _new() -> Variant:
	var s = Sim.new()
	s.material = 100000
	return s

# ---------------------------------------------------------------- elemental roles
func test_elemental_are_modifiers() -> void:
	var s = _new()
	for id in ["fire", "electric"]:
		ok(s.MODIFIERS.has(id), "%s is an attachable modifier" % id)
		ok(s.ATTACKERS.has(id), "%s keeps its own attack" % id)
	ok(s.MODIFIERS.has("cold"), "cold keeps its modifier role")
	# fire/electric can attach to a host (they are real modifiers now).
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "fire")
	eq(s.attach_error(Vector2i(4, 1), Vector2i(4, 2)), "", "fire can attach to a host")

# ---------------------------------------------------------------- auto-connect build
func test_auto_connect_on_build_modifier() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	# Build a poison modifier adjacent: it must auto-attach without a manual call.
	ok(s.build(Vector2i(4, 1), "poison"), "build adjacent poison")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "modifier auto-connected to the host on build")
	ok((s.towers[Vector2i(4, 2)]["mods"] as Array).has(Vector2i(4, 1)), "host records the auto link")

func test_auto_connect_on_build_host() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")     # built first: nothing to link yet
	s.build(Vector2i(5, 2), "poison")     # auto-connects backwards to the turret
	# Now build a FRESH host beside an already-free modifier: the host auto-connects.
	var s2 = _new()
	# Build the modifier with no host in range -> stays free.
	ok(s2.build(Vector2i(4, 1), "poison"), "build lone poison (no host yet)")
	eq(s2.towers[Vector2i(4, 1)]["host"], Vector2i(-1, -1), "lone modifier stays free")
	ok(s2.build(Vector2i(4, 2), "turret"), "build a host next to the free modifier")
	eq(s2.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "host build auto-connects the free modifier")

func test_auto_connect_nearest_and_tie_break() -> void:
	# Two candidate free slots; nearest by squared distance wins. When distances tie,
	# the lower (y, then x) cell wins.
	var s = _new()
	s.build(Vector2i(4, 2), "fire")     # far host (diagonal, dist^2 = 2)
	s.build(Vector2i(5, 2), "turret")   # near host (orthogonal, dist^2 = 1)
	ok(s.build(Vector2i(5, 1), "poison"), "build poison next to two hosts")
	eq(s.towers[Vector2i(5, 1)]["host"], Vector2i(5, 2), "nearest host (min squared distance) wins")
	# Tie-break by (y,x): two equidistant hosts above/below a modifier.
	var t = _new()
	t.build(Vector2i(4, 1), "turret")   # up (y=1)
	t.build(Vector2i(4, 3), "turret")   # down (y=3)
	ok(t.build(Vector2i(4, 2), "poison"), "build poison between two equidistant hosts")
	eq(t.towers[Vector2i(4, 2)]["host"], Vector2i(4, 1), "tie resolved by (y,x) -> lower y wins")

func test_auto_connect_does_not_change_existing_link() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "poison")     # auto-connected to (4,2)
	var host_before: Vector2i = s.towers[Vector2i(4, 1)]["host"]
	# A new, nearer host appears: the existing link must not be re-pointed.
	s.build(Vector2i(4, 0), "turret")
	eq(s.towers[Vector2i(4, 1)]["host"], host_before, "auto-connect never re-points an existing link")

func test_auto_connect_respects_distance() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "link")     # modifier, NOT an attacker
	s.build(Vector2i(3, 1), "expander") # modifier, NOT an attacker
	eq((s.towers[Vector2i(4, 2)]["mods"] as Array).size(), 2, "two attached neighbours")
	s.build(Vector2i(5,2),"fire")
	eq(s.towers[Vector2i(4,2)].mods.size(),3,"third nearby modifier connects")
	ok(s.restore(s.checkpoint()),"restore multi-link board")
	eq(s.towers[Vector2i(4,2)].mods.size(),3,"all links survive reload")
	s.build(Vector2i(4,0),"cold")
	eq(s.towers[Vector2i(4,0)].host,Vector2i(-1,-1),"distant modifier stays free")

# ---------------------------------------------------------------- detach opt-out
func test_detach_opts_out_of_auto() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "poison")     # auto-connected
	ok(s.detach(Vector2i(4, 1)), "manual detach")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(-1, -1), "detached")
	# Building anything nearby must not silently re-link the opted-out modifier.
	s.build(Vector2i(4, 0), "turret")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(-1, -1), "explicit detach is not undone by auto-connect")

func test_manual_reattach_clears_optout() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "poison")
	s.detach(Vector2i(4, 1))
	ok(s.attach(Vector2i(4, 1), Vector2i(4, 2)), "manual re-attach after detach")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "manual link restored")
	# Now auto-connect is allowed again for this modifier.
	var rt = JSON.parse_string(JSON.stringify(s.checkpoint()))
	var s2 = Sim.new()
	ok(s2.restore(rt), "restore after manual re-attach")
	eq(s2.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "manual link persists; opt-out cleared")

# ---------------------------------------------------------------- sell host
func test_sell_linked_host_deterministic() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "poison")
	eq((s.towers[Vector2i(4, 2)]["mods"] as Array).size(), 1, "host has the modifier")
	ok(s.sell(Vector2i(4, 2)), "sell the linked host")
	ok(s.towers.has(Vector2i(4, 1)), "modifier survives the host sale")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(-1, -1), "modifier is freed (host sentinel)")
	# Deterministic: a freed modifier is auto-eligible again if a host is built next.
	ok(s.build(Vector2i(3, 2), "turret"), "build a new host beside the freed modifier")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(3, 2), "freed modifier auto-links to the new host")

# ---------------------------------------------------------------- restore
func test_restore_preserves_links_and_auto_opts() -> void:
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "poison")     # auto link
	s.build(Vector2i(6, 2), "turret")
	s.build(Vector2i(6, 1), "cold")
	s.detach(Vector2i(6, 1))              # explicit opt-out that must survive
	var rt = JSON.parse_string(JSON.stringify(s.checkpoint()))
	var s2 = Sim.new()
	ok(s2.restore(rt), "restore")
	eq(s2.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "manual/auto link preserved on restore")
	eq(s2.towers[Vector2i(6, 1)]["host"], Vector2i(-1, -1), "saved opt-out preserved on restore (no relink)")
	# A larger build must not relink the opted-out modifier either.
	s2.build(Vector2i(5, 1), "turret")
	eq(s2.towers[Vector2i(6, 1)]["host"], Vector2i(-1, -1), "restored opt-out still blocks auto-connect")

func test_restore_auto_links_old_towers() -> void:
	# A 1.0.x save with an unlinked modifier next to a compatible host (no opt-out)
	# migrates and auto-links.
	var legacy: Dictionary = {"version": 1, "wave": 2, "material": 10, "integrity": 20,
		"towers": [
			{"x": 4, "y": 2, "id": "turret", "level": 1},
			{"x": 4, "y": 1, "id": "poison", "level": 1}]}
	var s = Sim.new()
	ok(s.restore(legacy), "legacy save restores")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "old unlinked tower auto-links on migration")
	# A legacy save WITH a saved opt-out must not auto-link.
	var legacy2: Dictionary = {"version": 1, "wave": 2, "material": 10, "integrity": 20,
		"towers": [
			{"x": 4, "y": 2, "id": "turret", "level": 1},
			{"x": 4, "y": 1, "id": "poison", "level": 1, "no_auto": true}]}
	var s2 = Sim.new()
	ok(s2.restore(legacy2), "legacy save with opt-out restores")
	eq(s2.towers[Vector2i(4, 1)]["host"], Vector2i(-1, -1), "saved opt-out blocks auto-link on migration")

# ---------------------------------------------------------------- elemental effects
func test_fire_modifier_bounded_burn() -> void:
	# Fire attached to a host adds bounded burning on the host's hits.
	var s = Sim.new()
	s.material = 100000
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "fire")
	var host: Vector2i = s.towers[Vector2i(4, 1)]["host"]
	eq(host, Vector2i(4, 2), "fire auto-attached to turret")
	s.phase = "active"
	s._wave_cfg = {"speed": 0.0, "interval": 1.0, "hp": 100000.0, "healers": 0, "count": 1}
	s._spawned = 1
	s._spawn_total = 1
	s.enemies = [{"id": 1, "progress": 4.0, "hp": 100000.0, "max_hp": 100000.0, "kind": "normal", "poison": 0.0, "slow": 0.0}]
	for i in range(30):
		s.step(0.1)
	ok(float(s.enemies[0].get("burn", 0.0)) > 0.0, "fire modifier applies burning on host hits")
	ok(float(s.enemies[0]["burn"]) <= s.BURN_MAX + 1e-4, "burning stays bounded")
	# Burning also deals real periodic damage.
	var hp_before: float = float(s.enemies[0]["hp"])
	for i in range(60):
		s.step(0.1)
	ok(float(s.enemies[0]["hp"]) < hp_before, "burning deals periodic damage")

func test_electric_modifier_no_double_charge() -> void:
	# Electric attached to a host charges its hit DIRECTLY; the same hit must not
	# ALSO add the electric aura charge (no stacking of the same source).
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "electric")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "electric auto-attached to turret")
	# One hit through the host's on_hit applies charge at most once.
	var e := {"id": 1, "progress": 4.0, "hp": 100000.0, "max_hp": 100000.0, "kind": "normal", "poison": 0.0, "slow": 0.0}
	s.enemies = [e]
	s._fx.reset()
	s._fx.on_hit(s, Vector2i(4, 2), e, 5.0)
	approx(float(e.get("charge", 0.0)), s._fx.CHARGE_STEP, "electric modifier charges exactly once per hit")
	# The modifier's host hit does not double-count with the (co-located) aura.
	ok(float(e["charge"]) <= s._fx.CHARGE_STEP + 1e-4, "no double electric charge from the same hit")
	# Strongest case: an electric MODIFIER on the host AND an electric AURA tower
	# adjacent. The hit has its own electric source, so the aura must NOT add again.
	var s2 = _new()
	s2.build(Vector2i(4, 2), "turret")
	s2.build(Vector2i(4, 1), "electric")   # modifier on the host
	s2.build(Vector2i(5, 2), "electric")   # aura tower (also auto-eligible)
	var e2 := {"id": 2, "progress": 4.0, "hp": 100000.0, "max_hp": 100000.0, "kind": "normal", "poison": 0.0, "slow": 0.0}
	s2.enemies = [e2]
	s2._fx.reset()
	s2._fx.on_hit(s2, Vector2i(4, 2), e2, 5.0)
	approx(float(e2.get("charge", 0.0)), s2._fx.CHARGE_STEP, "modifier + adjacent aura still charges only once")

func test_cold_modifier_unchanged() -> void:
	# Cold keeps its existing frostbite role: mark without slow, consumed on next hit.
	var s = _new()
	s.build(Vector2i(4, 2), "turret")
	s.build(Vector2i(4, 1), "cold")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "cold auto-attached to turret")
	var e := {"id": 1, "progress": 4.0, "hp": 200.0, "max_hp": 200.0, "kind": "normal", "poison": 0.0, "slow": 0.0}
	s.enemies = [e]
	s._fx.reset()
	s._fx.on_hit(s, Vector2i(4, 2), e, 5.0)
	ok(float(e.get("frost", 0.0)) > 0.0, "cold modifier applies frostbite")
	approx(float(e["slow"]), 0.0, "cold modifier never slows")

## Building two dual-role towers (fire/electric) side by side must never create a
## mutual host<->modifier cycle: build runs only the modifier direction for them,
## exactly like restore does.
func test_dual_role_towers_never_form_a_mutual_link() -> void:
	var s = _new()
	ok(s.build(Vector2i(1, 1), "fire"), "build fire A")
	ok(s.build(Vector2i(2, 1), "fire"), "build fire B")
	var a: Vector2i = s.towers[Vector2i(1, 1)]["host"]
	var b: Vector2i = s.towers[Vector2i(2, 1)]["host"]
	ok(not (a == Vector2i(2, 1) and b == Vector2i(1, 1)), "no mutual modifier link between two fire towers")
	# And the cycle must not appear after a save round-trip either.
	var s2 = Sim.new()
	ok(s2.restore(JSON.parse_string(JSON.stringify(s.checkpoint()))), "restore")
	var a2: Vector2i = s2.towers[Vector2i(1, 1)]["host"]
	var b2: Vector2i = s2.towers[Vector2i(2, 1)]["host"]
	ok(not (a2 == Vector2i(2, 1) and b2 == Vector2i(1, 1)), "no mutual modifier link after restore")
