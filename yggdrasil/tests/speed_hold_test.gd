extends SceneTree

func _initialize():
	call_deferred("_run")

func _press(button: Button,down: bool):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = down
	root.push_input(event,true)

func _run():
	root.size = Vector2i(1152,648)
	var h = preload("res://scripts/hud.gd").new()
	var s = preload("res://scripts/sim.gd").new()
	root.add_child(h)
	h.bind(s)
	s.start_wave()
	h.refresh()
	await process_frame
	var button: Button = h._btn_speed
	for step in [[false,"×2"],[false,"×1"],[false,"×2"],[true,"×0"],[false,"×2"],[true,"×0"],[true,"×2"]]:
		_press(button,true)
		if step[0]:
			await create_timer(.6).timeout
		_press(button,false)
		await process_frame
		if button.text!=step[1] or s.paused!=(step[1]=="×0"):
			printerr("Expected ",step," got ",button.text)
			quit(1)
			return
	print("Speed button passed")
	quit()
