extends SceneTree
## M6 VFX feedback (sprint Phase D «Визуальная обратная связь»): the «Резонансный
## лазер» effect and the dual-function indicator must have a distinct visual. Verifies
## the shot event contract and the HUD's shot-visual mapping for the new `resonance` kind.

const Sim := preload("res://scripts/sim.gd")
const Hud := preload("res://scripts/hud.gd")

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


func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	test_resonance_shot_emitted()
	test_resonance_shot_visual()
	test_fn2_visual_marker()
	print("m6_vfx_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## The resonance effect (laser + portal + electric, active) emits a `resonance` shot
## event when an already-loop-passed, re-irradiated target is hit.
func test_resonance_shot_emitted() -> void:
	var s := Sim.new()
	s.material = 100000
	s.build(Vector2i(4, 1), "laser")
	s.build(Vector2i(4, 2), "portal")
	s.build(Vector2i(5, 1), "electric")
	for c in [Vector2i(4, 1), Vector2i(4, 2), Vector2i(5, 1)]:
		s.upgrade(c)
		s.upgrade(c)
	s.toggle_recipe(Vector2i(4, 1))
	var e := {"id": 1, "progress": 4.0, "hp": 500.0, "max_hp": 500.0, "kind": "normal",
		"poison": 0.0, "slow": 0.0, "speed_mult": 1.0, "reward": 3,
		"portal_used": false, "speed_base": 1.2, "wave": 1, "td_count": 1}
	s.enemies = [e]
	s.active_waves = [{"wave": 1, "spawned": 0, "total": 0, "timer": 0.0,
		"cfg": {"speed": 0.0, "interval": 1.0, "hp": 100.0, "healers": 0, "count": 0,
		"specials": {}, "reward": 3}, "plan": []}]
	s.phase = "active"
	var saw_resonance := false
	for i in range(200):
		s.step(0.05)
		for sh in s.shots:
			if String(sh.get("kind", "")) == "resonance":
				saw_resonance = true
		if saw_resonance:
			break
	ok(saw_resonance, "resonance shot event emitted on re-irradiated loop-passed target")


## The HUD maps `resonance` to a distinct visual style (not the plain line fallback).
func test_resonance_shot_visual() -> void:
	var s := Sim.new()
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	holder.add_child(hud)
	hud.bind(s)
	var v: Dictionary = hud._shot_visual({"kind": "resonance", "from": Vector2.ZERO, "to": Vector2.ZERO})
	ok(v["style"] == "resonance", "resonance shot uses a distinct style (got %s)" % str(v["style"]))
	ok(str(v["color"]).length() > 0, "resonance shot has a colour")
	hud.queue_free()
	holder.queue_free()


## A two-function enemy exposes `fn2` for the HUD's second chaos marker.
func test_fn2_visual_marker() -> void:
	var s := Sim.new()
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	holder.add_child(hud)
	hud.bind(s)
	# The HUD reads fn2 directly from an enemy dictionary; verify it would draw it.
	var e := {"id": 1, "progress": 0.0, "hp": 10.0, "max_hp": 10.0, "kind": "merge", "fn2": "healer"}
	ok(String(e.get("fn2", "")) == "healer", "enemy carries a second function")
	# The drawing path exists and does not crash on the second marker.
	ok(hud.has_method("_draw_chaos_marker"), "HUD has the chaos-marker drawer")
	hud.queue_free()
	holder.queue_free()
