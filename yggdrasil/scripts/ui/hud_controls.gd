extends RefCounted
# generated module: hud_controls.gd

static func _on_formation(_hudr, shot: Dictionary) -> void:
	_hudr._bonds.fired(_hudr.sim.towers,shot)

static func _on_launch(_hudr, number: int) -> void:
	if _hudr.sim.has_method("adaptive") and _hudr.sim.adaptive() and _hudr.sim.memory.notice!="":
		_hudr.set_notice(_hudr.sim.memory.notice)
		_hudr._sfx("weather")
		_hudr._notice_t = 4.5
		return
	if _hudr._sim_mode()=="campaign" and not _hudr.Lore.campaign(number).is_empty():
		_hudr.set_notice(_hudr.Lore.campaign(number))
		_hudr._notice_t = 4.5

static func _toggle_pause(_hudr) -> void:
	if not _hudr._ok():
		return
	_hudr.sim.paused = not _hudr.sim.paused
	_hudr._sfx("ui_click")
	_hudr._update_action_panel()
	_hudr.queue_redraw()

static func _toggle_speed(_hudr) -> void:
	if not _hudr._ok():
		return
	_hudr.sim.set_speed(2 if int(_hudr.sim.speed) == 1 else 1)
	_hudr._sfx("ui_click")
	_hudr.queue_redraw()



## M6: switch game mode (campaign ↔ endless) via a fresh run on the current map.
static func _cycle_mode(_hudr) -> void:
	if not _hudr._ok():
		return
	if _hudr.expedition_session:
		_hudr.set_notice("Режим экспедиции нельзя сменить на обычную партию")
		return
	var next = "endless" if _hudr._sim_mode() == "campaign" else "campaign"
	# Only allowed in preparation or after a finished run — never mid-wave, so the
	# mid-wave checkpoint is not silently discarded under the player.
	if String(_hudr.sim.phase) != "prep" and String(_hudr.sim.phase) != "win" and String(_hudr.sim.phase) != "loss":
		_hudr.set_notice("Режим меняется между волнами")
		return
	var map_id: String = String(_hudr.sim.map_id)
	_hudr._build_type = ""
	_hudr.sim.new_game(map_id, next)
	_hudr.match_started.emit()
	_hudr._sfx("ui_click")
	_hudr.set_notice("Режим: %s" % ("кампания" if next == "campaign" else "бесконечный"))
	_hudr.refresh()
	_hudr.queue_redraw()



# ----------------------------------------------------------------- main menu (M6)
static func _menu_expedition(_hudr) -> void:
	if _hudr._menu_overlay:
		_hudr._menu_overlay.close()
	_hudr._reset_board_gesture()
	_hudr.expedition_requested.emit()
	_hudr._sfx("ui_click")

static func _open_menu(_hudr) -> void:
	if not _hudr._ok():
		return
	# Pause the match while the menu is open (qa-ux-iteration-1 §6).
	if String(_hudr.sim.phase) == "active" and not _hudr.sim.paused:
		_hudr.sim.paused = true
	if _hudr._menu_overlay:
		_hudr._menu_overlay.can_continue = true
		_hudr._menu_overlay.bind(_hudr.sim, _hudr._settings_store)
		_hudr._menu_overlay.open("menu")
	_hudr._sfx("ui_click")

static func _menu_continue(_hudr) -> void:
	# Resume: un-pause only if the run is still active (a finished run stays ended).
	if _hudr._ok() and String(_hudr.sim.phase) == "active" and _hudr.sim.paused:
		_hudr.sim.paused = false
	if _hudr._menu_overlay:
		_hudr._menu_overlay.close()
	_hudr._sfx("ui_click")
	_hudr.refresh()
	_hudr.queue_redraw()

static func _menu_new_game(_hudr, map_id: String, game_mode: String) -> void:
	if not _hudr._ok():
		return
	if _hudr.expedition_session:
		# Game must restore the suspended normal Sim BEFORE this method resets it.
		_hudr.normal_game_requested.emit(map_id, game_mode)
		return
	_hudr._build_type = ""
	_hudr.sim.new_game(map_id, game_mode)
	_hudr.match_started.emit()
	_hudr._confirm_open = false
	_hudr._reset_view()
	if _hudr._menu_overlay:
		_hudr._menu_overlay.close()
	_hudr._sfx("wave_start")
	_hudr.set_notice("%s · %s" % [String(_hudr.sim.Maps.resolve(map_id).get("name", map_id)), "кампания" if game_mode == "campaign" else "бесконечный"])
	_hudr._clear_selection()
	# Show onboarding once (persisted "seen" flag), only on a fresh first game.
	if _hudr._settings_store != null and not _hudr._settings_store.get_bool("interface", "onboarding_seen"):
		_hudr._show_onboarding()
	_hudr.refresh()
	_hudr.queue_redraw()

static func _menu_exit(_hudr) -> void:
	# The controller owns process exit; signal the reset path is not appropriate.
	# A graceful exit is requested via the engine; on a desktop build this quits.
	_hudr._sfx("ui_click")
	if _hudr._menu_overlay:
		_hudr._menu_overlay.close()
	_hudr.get_tree().quit()



# ----------------------------------------------------------------- onboarding (M6)
## Show the onboarding hint sequence (skippable). Called from the menu and, once,
## automatically at the first new game (persisted "seen" flag in settings).
static func _show_onboarding(_hudr) -> void:
	if _hudr._onboarding:
		_hudr._onboarding.move_to_front()
		_hudr._onboarding.start()
	_hudr._sfx("ui_click")

static func _onboarding_finished(_hudr) -> void:
	# Mark it seen so it is not re-shown automatically (still reachable via menu).
	if _hudr._settings_store != null:
		_hudr._settings_store.set_value("interface", "onboarding_seen", true)
		_hudr._settings_store.flush()
	_hudr._sfx("ui_click")

static func _toggle_auto(_hudr) -> void:
	if _hudr.expedition_session and (_hudr.sim.battle_context.get("vows", []) as Array).has("haste"):
		_hudr.set_notice("Нетерпение: автозапуск нельзя отключить")
		return
	_hudr.sim.auto_waves = not _hudr.sim.auto_waves
	_hudr.set_notice("Автозапуск после зачистки" if _hudr.sim.auto_waves else "Волны запускаются вручную")
	_hudr.refresh()

static func _expedition_field(_hudr) -> bool:
	return _hudr.Bag.expedition_field(_hudr)

static func _supply_title(_hudr, id: String) -> String:
	return _hudr.Bag.supply_title(_hudr, id)

static func _supply_slots(_hudr) -> Array:
	return _hudr.Bag.supply_slots(_hudr)

static func _freeze_for_supply(_hudr) -> void:
	_hudr.Bag.freeze_for_supply(_hudr)

static func _cancel_supply_mode(_hudr, restore_pause: bool) -> void:
	_hudr.Bag.cancel_supply_mode(_hudr, restore_pause)

static func _toggle_bag(_hudr) -> void:
	_hudr.Bag.toggle_bag(_hudr)

static func _begin_supply(_hudr, uid: String) -> void:
	_hudr.Bag.begin_supply(_hudr, uid)

static func _select_ashes_wave(_hudr, wave_no: int) -> void:
	_hudr.Bag.select_ashes_wave(_hudr, wave_no)

static func _supply_can_confirm(_hudr) -> bool:
	return _hudr.Bag.supply_can_confirm(_hudr)

static func _confirm_supply(_hudr) -> void:
	_hudr.Bag.confirm_supply(_hudr)

static func _handle_supply_tap(_hudr, p: Vector2) -> void:
	_hudr.Bag.handle_supply_tap(_hudr, p)

static func _toggle_axis_mode(_hudr) -> void:
	_hudr.Bag.toggle_axis_mode(_hudr)

static func _handle_axis_tap(_hudr, p: Vector2) -> void:
	_hudr.Bag.handle_axis_tap(_hudr, p)

static func _clear_mirror_axis_ui(_hudr) -> void:
	_hudr.Bag.clear_mirror_axis_ui(_hudr)

static func _clear_bag_box(_hudr) -> void:
	_hudr.Bag.clear_bag_box(_hudr)

static func _rebuild_bag_panel(_hudr) -> void:
	_hudr.Bag.rebuild_bag_panel(_hudr)

static func _refresh_supply_ui(_hudr) -> void:
	_hudr.Bag.refresh_supply_ui(_hudr)

static func _cast_roots(_hudr) -> void:
	if _hudr.sim.cast_roots():
		_hudr._sfx("world_roots")
		_hudr.refresh()

static func input_cb(_hudr, event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not _hudr._ok():
		return
	if event.keycode == KEY_ESCAPE:
		if _hudr._pal_drag_pressed:
			_hudr._reset_palette_drag()
		elif _hudr._supply_mode != "":
			_hudr._cancel_supply_mode(true)
			_hudr._bag_open = false
			_hudr.set_notice("Действие припаса отменено")
			_hudr._refresh_supply_ui()
		elif _hudr._axis_mode:
			_hudr._toggle_axis_mode()
		elif _hudr._bag_open:
			_hudr._bag_open = false
			_hudr._refresh_supply_ui()
		elif _hudr._expedition_overlay != null and _hudr._expedition_overlay.visible:
			_hudr._expedition_overlay.back()
		elif _hudr._onboarding.visible:
			_hudr._onboarding.finish()
		elif _hudr._menu_overlay.visible:
			_hudr._menu_overlay.back()
		elif _hudr._confirm_open:
			_hudr._hide_confirm()
		elif _hudr._active_modal() == _hudr.MODAL_PAUSE:
			_hudr._toggle_pause()
		elif _hudr._selected.x >= 0 or _hudr._build_type != "" or _hudr._enemy_id >= 0:
			_hudr._build_type = ""
			_hudr._clear_selection()
			_hudr._hide_palette_desc()
		else:
			_hudr._open_menu()
		_hudr.get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or _hudr._menu_overlay.visible or _hudr._onboarding.visible or (_hudr._expedition_overlay != null and _hudr._expedition_overlay.visible):
		return
	var modal = _hudr._active_modal()
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if modal == _hudr.MODAL_PAUSE and key == KEY_SPACE:
		_hudr._toggle_pause()
	elif modal != _hudr.MODAL_NONE:
		return
	elif key == KEY_SPACE and _hudr._phase() == "active":
		_hudr._toggle_pause()
	elif key == KEY_R and _hudr._btn_roots.visible:
		_hudr._cast_roots()
	elif key == KEY_F:
		_hudr._toggle_speed()
	elif key == KEY_W:
		_hudr._start_wave()
	else:
		return
	_hudr.get_viewport().set_input_as_handled()

static func _ask_reset(_hudr) -> void:
	# The reset confirmation becomes the single active window: the victory /
	# defeat screen (or pause) it was opened from is hidden until cancelled.
	_hudr._confirm_open = true
	_hudr._sync_modals()
	_hudr._place_overlays(_hudr._W, _hudr._H)
	_hudr.queue_redraw()

static func _hide_confirm(_hudr) -> void:
	# Cancel returns to whatever was underneath: the result screen or the pause
	# overlay, both restored by _active_modal from the live sim state.
	_hudr._confirm_open = false
	_hudr._sync_modals()
	_hudr.queue_redraw()

static func _do_reset_confirm(_hudr) -> void:
	_hudr._build_type = ""
	_hudr._confirm_open = false
	_hudr.emit_signal("reset_requested")
	_hudr._sync_modals()
	_hudr.set_notice("Прогресс сброшен")
	_hudr._clear_selection()
	_hudr.queue_redraw()


