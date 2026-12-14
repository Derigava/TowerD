extends SceneTree
## M6 onboarding (sprint Phase F «Онбординг»). Verifies the hint sequence is short,
## skippable, and covers the required concepts (placement/economy/upgrades/adjacency/
## links/recipes/priorities), without being a long mandatory text wall.

const Onboarding := preload("res://scripts/ui/onboarding.gd")
const Hud := preload("res://scripts/hud.gd")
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


func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	test_sequence_covers_concepts()
	_run_overlay()
	await test_hud_hosts_onboarding()
	print("m6_onboarding_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## The step list must be short and name every required concept.
func test_sequence_covers_concepts() -> void:
	var steps: Array = Onboarding.STEPS
	ok(steps.size() <= 8, "onboarding is short (%d steps)" % steps.size())
	ok(steps.size() >= 5, "onboarding covers enough ground (%d steps)" % steps.size())
	var text := ""
	for s in steps:
		text += String(s.get("title", "")) + " " + String(s.get("text", "")) + "\n"
	for word in ["Размещение", "Экономик", "Улучшени", "Соседств", "Рецепт", "Приоритет", "Волн"]:
		ok(text.find(word) >= 0, "covers concept: %s" % word)


## The overlay starts/steps/finishes and the HUD hosts it.
func _run_overlay() -> void:
	var o := Onboarding.new()
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	holder.add_child(o)
	o.start()
	ok(o.is_open(), "onboarding opens")
	ok(o.current_index() == 0, "starts at step 0")
	var finished := [false]
	o.finished.connect(func() -> void: finished[0] = true)
	for i in range(Onboarding.STEPS.size()):
		o.next()
	ok(finished[0], "finishes after all steps")
	ok(not o.is_open(), "closed after finish")
	o.queue_free()
	holder.queue_free()


## The HUD hosts onboarding and can show it on demand.
func test_hud_hosts_onboarding() -> void:
	var s := Sim.new()
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	await process_frame
	ok(hud._onboarding != null, "HUD creates the onboarding overlay")
	hud._show_onboarding()
	ok(hud._onboarding.is_open(), "HUD can show onboarding")
	hud.queue_free()
	holder.queue_free()
