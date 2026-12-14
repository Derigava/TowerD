extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const DT := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var with_loop = Sim.new()
	var control = Sim.new()
	var c := Vector2i(4, 2)
	if not with_loop.build(c, "portal") or not with_loop.start_wave() or not control.start_wave():
		_fail("public build/start did not succeed")
		return
	var ends: Dictionary = with_loop.portal_endpoints(c)
	if not String(ends.get("error", "missing")).is_empty():
		_fail("real portal has no endpoints")
		return
	var compared := false
	for i in range(500):
		if not with_loop.enemies.is_empty() and not control.enemies.is_empty():
			var a: Dictionary = with_loop.enemies[0]
			var b: Dictionary = control.enemies[0]
			if float(a.progress) + 0.05 >= float(ends.entry):
				for e: Dictionary in [a, b]:
					e.poison = 2.5
					e.curse = 1.75
					e.frost = 1.2
					e.charge = 0.9
					e.burn = 1.1
				with_loop.step(DT)
				control.step(DT)
				if bool(a.get("portal_used", false)):
					if not is_equal_approx(float(a.progress), float(ends.exit)) or bool(b.get("portal_used", false)):
						_fail("expected rewind on real entry crossing, control must not rewind")
						return
					for key in ["hp", "poison", "curse", "frost", "charge", "burn"]:
						if not is_equal_approx(float(a.get(key, -1)), float(b.get(key, -2))) or float(a.get(key, 0)) <= 0.0:
							_fail("portal changed %s independently of the normal tick" % key)
							return
					compared = true
					break
				continue
		with_loop.step(DT)
		control.step(DT)
	if not compared:
		_fail("no real enemy crossed the real portal")
		return
	print("PASS: real portal preserves HP, poison, curse, frostbite, charge and burn versus the control tick")
	quit(0)

func _fail(reason: String) -> void:
	printerr("FAIL: " + reason)
	quit(1)
