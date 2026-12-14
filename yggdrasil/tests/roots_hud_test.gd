extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func press(hud, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	hud._input(event)

func run() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	var h = game.hud
	var s = game.sim
	h.refresh()
	assert(h._btn_roots.disabled)
	press(h, KEY_W)
	s.step(0.016)
	h.refresh()
	assert(not h._btn_roots.disabled)
	h._btn_auto.pressed.emit()
	assert(s.auto_waves)
	press(h, KEY_SPACE)
	press(h, KEY_R)
	assert(s.paused and not s.roots_spent)
	press(h, KEY_SPACE)
	press(h, KEY_R)
	assert(s.roots_spent and h._btn_roots.disabled)
	press(h, KEY_F)
	assert(s.speed == 2)
	h._open_menu()
	press(h, KEY_F)
	assert(s.speed == 2)
	h._menu_continue()
	h.refresh()
	assert(not h._btn_auto.get_rect().intersects(h._btn_roots.get_rect()))
	assert(not h._lbl_wave_preview.get_rect().intersects(h._btn_roots.get_rect()))
	print("PASS: battle controls")
	quit()
