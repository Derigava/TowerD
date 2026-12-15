extends RefCounted

static func _on_formation(hud, shot: Dictionary) -> void:
	hud._bonds.fired(hud.sim.towers,shot)

static func _on_launch(hud, number: int) -> void:
	if hud.sim.has_method("adaptive") and hud.sim.adaptive() and hud.sim.memory.notice!="":
		if hud.sim.memory.announcing:
			hud.set_notice("")
			hud._epoch_t = hud.WeatherArt.DURATION
			hud._place_wave_strip(hud._W)
		else:
			hud.set_notice(hud.sim.memory.notice)
		hud._sfx("weather")
		hud._notice_t = 4.5
		return
	if hud._sim_mode()=="campaign" and not hud.Lore.campaign(number).is_empty():
		hud.set_notice(hud.Lore.campaign(number))
		hud._notice_t = 4.5

static func _toggle_pause(hud) -> void:
	if not hud._ok():
		return
	hud.sim.paused = not hud.sim.paused
	hud._sfx("ui_click")
	hud._update_action_panel()
	hud.queue_redraw()

static func _toggle_speed(hud) -> void:
	if not hud._ok():
		return
	hud.sim.set_speed(2 if int(hud.sim.speed) == 1 else 1)
	hud._sfx("ui_click")
	hud.queue_redraw()

## M6: switch game mode (campaign ↔ endless) via a fresh run on the current map.
static func _cycle_mode(hud) -> void:
	if not hud._ok():
		return
	if hud.expedition_session:
		hud.set_notice("Режим экспедиции нельзя сменить на обычную партию")
		return
	var next = "endless" if hud._sim_mode() == "campaign" else "campaign"
	# Only allowed in preparation or after a finished run — never mid-wave, so the
	# mid-wave checkpoint is not silently discarded under the player.
	if String(hud.sim.phase) != "prep" and String(hud.sim.phase) != "win" and String(hud.sim.phase) != "loss":
		hud.set_notice("Режим меняется между волнами")
		return
	var map_id: String = String(hud.sim.map_id)
	hud._build_type = ""
	hud.sim.new_game(map_id, next)
	hud.match_started.emit()
	hud._sfx("ui_click")
	hud.set_notice("Режим: %s" % ("кампания" if next == "campaign" else "бесконечный"))
	hud.refresh()
	hud.queue_redraw()

# ----------------------------------------------------------------- main menu (M6)
static func _menu_expedition(hud) -> void:
	if hud._menu_overlay:
		hud._menu_overlay.close()
	hud._reset_board_gesture()
	hud.expedition_requested.emit()
	hud._sfx("ui_click")

static func _open_menu(hud) -> void:
	if not hud._ok():
		return
	# Pause the match while the menu is open (qa-ux-iteration-1 §6).
	if String(hud.sim.phase) == "active" and not hud.sim.paused:
		hud.sim.paused = true
	if hud._menu_overlay:
		hud._menu_overlay.can_continue = true
		hud._menu_overlay.bind(hud.sim, hud._settings_store)
		hud._menu_overlay.open("menu")
	hud._sfx("ui_click")

static func _menu_continue(hud) -> void:
	# Resume: un-pause only if the run is still active (a finished run stays ended).
	if hud._ok() and String(hud.sim.phase) == "active" and hud.sim.paused:
		hud.sim.paused = false
	if hud._menu_overlay:
		hud._menu_overlay.close()
	hud._sfx("ui_click")
	hud.refresh()
	hud.queue_redraw()

static func _menu_new_game(hud, map_id: String, game_mode: String) -> void:
	if not hud._ok():
		return
	if hud.expedition_session:
		# Game must restore the suspended normal Sim BEFORE this method resets it.
		hud.normal_game_requested.emit(map_id, game_mode)
		return
	hud._build_type = ""
	hud.sim.new_game(map_id, game_mode)
	hud.match_started.emit()
	hud._confirm_open = false
	hud._reset_view()
	if hud._menu_overlay:
		hud._menu_overlay.close()
	hud._sfx("wave_start")
	hud.set_notice("%s · %s" % [String(hud.sim.Maps.resolve(map_id).get("name", map_id)), "кампания" if game_mode == "campaign" else "бесконечный"])
	hud._clear_selection()
	# Show onboarding once (persisted "seen" flag), only on a fresh first game.
	if hud._settings_store != null and not hud._settings_store.get_bool("interface", "onboarding_seen"):
		_show_onboarding(hud)
	hud.refresh()
	hud.queue_redraw()

static func _menu_exit(hud) -> void:
	# The controller owns process exit; signal the reset path is not appropriate.
	# A graceful exit is requested via the engine; on a desktop build this quits.
	hud._sfx("ui_click")
	if hud._menu_overlay:
		hud._menu_overlay.close()
	hud.get_tree().quit()

# ----------------------------------------------------------------- onboarding (M6)
## Show the onboarding hint sequence (skippable). Called from the menu and, once,
## automatically at the first new game (persisted "seen" flag in settings).
static func _show_onboarding(hud) -> void:
	if hud._onboarding:
		hud._onboarding.move_to_front()
		hud._onboarding.start()
	hud._sfx("ui_click")

static func _onboarding_finished(hud) -> void:
	# Mark it seen so it is not re-shown automatically (still reachable via menu).
	if hud._settings_store != null:
		hud._settings_store.set_value("interface", "onboarding_seen", true)
		hud._settings_store.flush()
	hud._sfx("ui_click")

static func _toggle_auto(hud) -> void:
	if hud.expedition_session and (hud.sim.battle_context.get("vows", []) as Array).has("haste"):
		hud.set_notice("Нетерпение: автозапуск нельзя отключить")
		return
	hud.sim.auto_waves = not hud.sim.auto_waves
	hud.set_notice("Автозапуск после зачистки" if hud.sim.auto_waves else "Волны запускаются вручную")
	hud.refresh()

static func _cast_roots(hud) -> void:
	if hud.sim.cast_roots():
		hud._sfx("world_roots")
		hud.refresh()

static func input_cb(hud, event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not hud._ok():
		return
	if event.keycode == KEY_ESCAPE:
		if hud._pal_drag_pressed:
			hud._reset_palette_drag()
		elif hud._supply_mode != "":
			hud._cancel_supply_mode(true)
			hud._bag_open = false
			hud.set_notice("Действие припаса отменено")
			hud._refresh_supply_ui()
		elif hud._axis_mode:
			hud._toggle_axis_mode()
		elif hud._bag_open:
			hud._bag_open = false
			hud._refresh_supply_ui()
		elif hud._expedition_overlay != null and hud._expedition_overlay.visible:
			hud._expedition_overlay.back()
		elif hud._onboarding.visible:
			hud._onboarding.finish()
		elif hud._menu_overlay.visible:
			hud._menu_overlay.back()
		elif hud._confirm_open:
			_hide_confirm(hud)
		elif hud._active_modal() == hud.MODAL_PAUSE:
			_toggle_pause(hud)
		elif hud._selected.x >= 0 or hud._build_type != "" or hud._enemy_id >= 0:
			hud._build_type = ""
			hud._clear_selection()
			hud._hide_palette_desc()
		else:
			_open_menu(hud)
		hud.get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or hud._menu_overlay.visible or hud._onboarding.visible or (hud._expedition_overlay != null and hud._expedition_overlay.visible):
		return
	var modal = hud._active_modal()
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if modal == hud.MODAL_PAUSE and key == KEY_SPACE:
		_toggle_pause(hud)
	elif modal != hud.MODAL_NONE:
		return
	elif key == KEY_SPACE and hud._phase() == "active":
		_toggle_pause(hud)
	elif key == KEY_R and hud._btn_roots.visible:
		_cast_roots(hud)
	elif key == KEY_F:
		_toggle_speed(hud)
	elif key == KEY_W:
		hud._start_wave()
	else:
		return
	hud.get_viewport().set_input_as_handled()

static func _ask_reset(hud) -> void:
	# The reset confirmation becomes the single active window: the victory /
	# defeat screen (or pause) it was opened from is hidden until cancelled.
	hud._confirm_open = true
	hud._sync_modals()
	hud._place_overlays(hud._W, hud._H)
	hud.queue_redraw()

static func _hide_confirm(hud) -> void:
	# Cancel returns to whatever was underneath: the result screen or the pause
	# overlay, both restored by _active_modal from the live sim state.
	hud._confirm_open = false
	hud._sync_modals()
	hud.queue_redraw()

static func _do_reset_confirm(hud) -> void:
	hud._build_type = ""
	hud._confirm_open = false
	hud.emit_signal("reset_requested")
	hud._sync_modals()
	hud.set_notice("Прогресс сброшен")
	hud._clear_selection()
	hud.queue_redraw()
