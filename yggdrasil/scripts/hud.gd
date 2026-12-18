extends "res://scripts/ui/hud_state.gd"

var _perf_log := preload("res://scripts/diagnostics/performance_log.gd").new()
const ActorArt := preload("res://scripts/ui/actor_art.gd")
const HudRuntime := preload("res://scripts/ui/hud_runtime.gd")
const HudLayout := preload("res://scripts/ui/hud_layout.gd")
const HudInput := preload("res://scripts/ui/hud_input.gd")
const HudUpgrade := preload("res://scripts/ui/hud_upgrade.gd")
const HudControls := preload("res://scripts/ui/hud_controls.gd")
const HudPanels := preload("res://scripts/ui/hud_panels.gd")
const HudDraw := preload("res://scripts/ui/hud_draw.gd")

# ==========================================================================
# lifecycle
# ==========================================================================
var _event_caption_left := 0.0
var _event_focus := ""
var _intro = preload("res://scripts/ui/event_intro.gd").new()
var _intro_queue := []

func _ready() -> void:
	_combat_atlas.prepare(self)
	add_child(_intro)
	_intro.hide()
	# Own the rect explicitly: full-rect anchors on a late-sized Control parent
	# can leave size at (0,0) (input dead). Track the viewport/parent instead.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	_font_head = ComboKit.font_head()
	_font_body = ComboKit.font_body()
	_font_mono = ComboKit.font_mono()
	_load_settings()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_world.prepare()
	_build_styles()
	_build_theme()
	_setup_nodes()
	_menu_overlay.perf_hud = self
	RenderingServer.frame_post_draw.connect(_perf_frame)
	resized.connect(_relayout)
	get_viewport().size_changed.connect(_on_vp_resized)
	if get_parent() is Control:
		get_parent().resized.connect(_relayout)
	set_process(true)
	_relayout()
	if sim == null:
		_lbl_title.queue_redraw()
	queue_redraw()

func bind(s) -> void:
	_intro.finish()
	_intro_queue.clear()
	_event_focus=""
	_event_caption_left=0.0
	if _ok() and sim.has_signal("formation_fired") and sim.formation_fired.is_connected(_on_formation):
		sim.formation_fired.disconnect(_on_formation)
		sim.wave_launched.disconnect(_on_launch)
	_cancel_supply_mode(false)
	_bag_open = false
	_axis_mode = false
	_axis_pending_a = null
	sim = s
	_epoch_t = 0.0
	_clear_event_banner()
	if _ok() and sim.has_signal("formation_fired"):
		sim.formation_fired.connect(_on_formation)
		sim.wave_launched.connect(_on_launch)
		_bonds.tick(sim,0,_selected)
	journal.watch(sim)
	if _menu_overlay:
		_menu_overlay.journal = journal
	# S7: другой матч — другая очередь эффектов (сброс на смене матча/карты).
	var sid: int = 0
	if s != null and s.has_method("get_instance_id"):
		sid = int(s.get_instance_id())
	if sid != _painted_sim_id:
		_painted_fx.reset()
		_painted_sim_id = sid
		# Never carry expedition enemies/animations into the restored match.
		_actor_projection = preload("res://scripts/ui/actor_projection.gd").new()
		_prev_enemy_pos.clear()
		_dying.clear()
		_hit_clock.clear()
		_health_bars.clear()
		_warden = {}
		_enemy_id = -1
		_last_integrity = -1
		_last_phase = ""
	_sync_board_size()
	_build_palette()
	if _menu_overlay:
		_menu_overlay.bind(sim, _settings_store)
	# Apply persisted settings (audio volumes etc.) so a saved preference takes
	# effect on boot, not only when the user touches a control (sprint §4/D).
	_apply_settings_to_audio()
	if is_inside_tree():
		_relayout()
	refresh()

func refresh() -> void:
	if not _ok():
		_update_topbar()
		_sync_modals()
		queue_redraw()
		return
	_detect_battle_events()
	_track_enemy_deaths()
	_update_topbar()
	_refresh_supply_ui()
	_update_palette()
	_update_action_panel()
	_sync_modals()
	_update_enemy_panel()
	queue_redraw()

func set_notice(text: String) -> void:
	_notice = text
	_notice_t = 3.0
	if _lbl_notice:
		_lbl_notice.text = text
		_notice_panel.visible = text != "" and _settings_store.get_bool("interface", "notices")
		if _notice_panel.visible:
			_notice_panel.reset_size()
			_notice_panel.position = Vector2((_W - _notice_panel.size.x) / 2.0, TOPBAR_H + WAVE_STRIP_H + 8.0)
			_avoid_notice_overlap()

func _begin_event(text: String, duration: float = 0.0) -> void:
	_event_text = text
	_event_duration = duration if duration > 0.0 else EventBanner.DURATION
	_event_t = _event_duration

func _clear_event_banner() -> void:
	_event_text = ""
	_event_t = 0.0
	_event_duration = 0.0
	_event_queue.clear()

func world_event(id: String) -> void:
	if not _ok() or id.is_empty(): return
	_event_focus=id
	_event_caption_left=7.0
	if not journal.events.has(id) and id not in _intro_queue:
		_intro_queue.append(id)
	_show_next_event()
	_sfx("weather")

func _show_next_event() -> void:
	if _intro.visible or _intro_queue.is_empty() or not _ok(): return
	if sim.phase in ["win","loss"]:
		_intro_queue.clear()
		return
	if _menu_overlay.visible or _onboarding.visible or _confirm_open: return
	var id: String = _intro_queue.pop_front()
	if journal.discover_event(id):
		set_notice("")
		_intro.begin(self,id)
		_clear_event_banner()
		_update_topbar()

func _sync_graphics() -> void:
	var tier: int = _settings_store.get_int("graphics", "effects_level")
	if _quality == tier:
		return
	_quality = tier
	_sync_resolution()
	if DisplayServer.get_name() == "headless":
		return
	if tier == 2:
		_enemy_materials.setup(self)
		_tower_energy.setup(self)
		_combo_energy.setup(self)
	elif _enemy_materials.result:
		# Source is a child of result. Release full-size offscreen buffers too
		# when changing quality mid-match, without retaining old texture RIDs.
		_enemy_materials.result.queue_free()
		_tower_energy.atlas.queue_free()
		_combo_energy.atlas.queue_free()
		_enemy_materials = preload("res://scripts/ui/enemy_materials.gd").new()
		_tower_energy = preload("res://scripts/ui/tower_energy.gd").new()
		_combo_energy = preload("res://scripts/ui/combo_energy.gd").new()

func _sync_resolution() -> void:
	var win := get_window()
	if win == null or win.content_scale_size.x <= 0 or win.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED:
		return
	var cap := _quality == 0 and win.size.x > win.content_scale_size.x and win.size.y > win.content_scale_size.y
	var mode := Window.CONTENT_SCALE_MODE_VIEWPORT if cap else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if win.content_scale_mode != mode:
		win.content_scale_mode = mode


var _zoom_wait := 0.0
var _last_cell := -1.0

func _process(dt: float) -> void:
	var started := Time.get_ticks_usec() if _perf_log.recording else 0
	_sync_graphics()
	if _event_caption_left>0:
		_event_caption_left=maxf(0,_event_caption_left-dt)
	if _intro.visible:
		_intro.advance(dt)
		if not _intro.visible: refresh()
	_show_next_event()
	if _ok():
		var bwin := get_window()
		var bsig: Array = [sim.revision, _quality, _cell, bwin.size.x if bwin != null else 0, bwin.size.y if bwin != null else 0]
		if _last_cell != _cell:
			_zoom_wait = .14 if _last_cell > 0 else 0.
			_last_cell = _cell
		_zoom_wait = maxf(0., _zoom_wait - dt)
		if bsig != _bake_sig and _zoom_wait <= 0.:
			_bake_sig = bsig
			preload("res://scripts/ui/tower_bake.gd").ensure_bakes(self)
	else:
		_bake_sig = []
	if _ok() and sim.has_signal("formation_fired"):
		var audio = get_node_or_null("/root/AudioEngine")
		if audio!=null:
			audio.observe_battle(sim,dt)
		_bonds.tick(sim,0 if sim.paused else dt*minf(float(sim.speed),1.35),_selected)
		_world.tick(sim,0 if sim.paused else dt*sim.speed,not _reduced_effects,_settings_store.get_bool("effects","shot_effects"))
		_routes.tick(sim,0 if sim.paused else dt*sim.speed)
	_tick_aim(dt*float(sim.speed) if _ok() else dt)
	_tick_painted(dt)
	if _ok() and not sim.paused:
		var elapsed := dt * float(sim.speed)
		_anim_t += elapsed
		_tick_dying(elapsed)
		for id in _hit_clock.keys():
			_hit_clock[id] += elapsed
			if _hit_clock[id] >= 0.18:
				_hit_clock.erase(id)
	if _epoch_t>0: _epoch_t = maxf(0,_epoch_t-dt)
	if _event_t > 0.0:
		_event_t = maxf(0.0, _event_t - dt)
		if _event_t <= 0.0 and not _event_queue.is_empty():
			_begin_event(String(_event_queue.pop_front()))
	if _notice_t > 0.0:
		_notice_t -= dt
		if _notice_t <= 0.0 and _notice_panel:
			_notice_panel.visible = false
	queue_redraw()
	if started:
		_perf_log.hud_elapsed(started)

func _on_vp_resized() -> void:
	_sync_resolution()
	_relayout()

# ==========================================================================
# node construction (fully programmatic — no .tscn)
# ==========================================================================
func _setup_nodes() -> void:
	_sky.setup(self)
	_light.setup(self)
	Widgets.setup_nodes(self)
	_sync_graphics()
	_btn_wave.pressed.connect(_start_wave)

func _start_wave() -> void:
	if not _ok():
		return
	if _btn_wave.disabled:
		return
	if sim.start_wave():
		_sfx("wave_start")
	else:
		set_notice(String(sim.last_error))
		_sfx("ui_error")
	refresh()

# ==========================================================================
# drawing
# ==========================================================================
func _perf_frame() -> void:
	if _perf_log.recording:
		_perf_log.frame(self, Time.get_ticks_usec())

func _draw() -> void:
	var started := Time.get_ticks_usec() if _perf_log.recording else 0
	var W := _W
	var H := _H
	if not _sky.prepare(self):
		draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)), C_BG, true)

	# S7: the whole band between the command bar and the shop is the painted
	# glade, drawn once (no repeated grass squares, no seam). The board keeps its
	# coordinates and is drawn on top of it.
	_light.begin(self)
	_board_backdrop()
	_draw_board()
	if _ok():
		_draw_path()
		_sky.weather(self)
		if _settings_store.get_bool("graphics", "show_grid"):
			_draw_grid()
		# Reduced-effects mode drops decorative overlays only — entities, path,
		# grid and selection feedback stay, so play remains fully legible.
		_draw_ranges()
		_draw_expedition_world()
		# 1.0.1: direct anchors of every BUILT loop come from sim.portal_endpoints()
		_draw_built_portals()
		# Long-lived zones/mines are gameplay-critical, so they render in every mode.
		_draw_zones()
		_draw_mines()
		_draw_links()
		_draw_towers()
		WeatherArt.currents(self)
		if _settings_store.get_bool("effects","shot_effects"):
			_bonds.draw_preparation(self,_reduced_effects)
			for event in _bonds.casts:
				_bonds.draw_cast(self,event,_reduced_effects)
		_draw_combat_layers()
		_draw_preview()
		if sim.has_method("try_combo"):
			var dragging_laser := _drag_on and _drag_type=="laser"
			var ghost := _drag_cell if dragging_laser else _hover
			if dragging_laser or (_build_type=="laser" and not _drag_on):
				if _in_board(ghost) and sim.build_error(ghost,"laser")=="":
					LaserArt.hint(self,ghost,true)
			elif _selected.x>=0 and sim.towers.has(_selected) and sim.towers[_selected].id=="laser":
				LaserArt.hint(self,_selected,false)

	_draw_bars(W, H)
	if _ok() and (_event_t > 0.0 or _epoch_t > 0.0): WeatherArt.title(self)
	if _ok() and (_perf_log.recording or _settings_store.get_bool("graphics", "show_fps")):
		draw_string(_font_mono, Vector2(PAD, H - PALETTE_H - 8), "%d FPS" % Engine.get_frames_per_second() + ("  REC" if _perf_log.recording else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_PAPER)

	# Exactly one modal draws at a time, mirroring _sync_modals()/_active_modal():
	# confirm > end. The end panel is a child Control and needs
	# no canvas dim; the others are drawn here.
	match _active_modal():
		MODAL_CONFIRM:
			_draw_dim(W, H)
		_:
			pass

	if started:
		_perf_log.draw_elapsed(started)

func _draw_towers() -> void:
	Actors.draw_towers(self)

func _draw_enemies() -> void:
	Actors.draw_enemies(self)

# Stable entry points for scenes, callbacks and tests.

# HudControls
func _on_formation(shot: Dictionary) -> void: HudControls._on_formation(self, shot)
func _on_launch(number: int) -> void: HudControls._on_launch(self, number)
func _toggle_pause() -> void: HudControls._toggle_pause(self)
func _toggle_speed() -> void: HudControls._toggle_speed(self)
func _cycle_mode() -> void: HudControls._cycle_mode(self)
func _menu_expedition() -> void: HudControls._menu_expedition(self)
func _open_menu() -> void: HudControls._open_menu(self)
func _menu_continue() -> void: HudControls._menu_continue(self)
func _menu_new_game(map_id: String, game_mode: String) -> void: HudControls._menu_new_game(self, map_id, game_mode)
func _menu_exit() -> void: HudControls._menu_exit(self)
func _show_onboarding() -> void: HudControls._show_onboarding(self)
func _onboarding_finished() -> void: HudControls._onboarding_finished(self)
func _input(event: InputEvent) -> void:
	if _intro.visible:
		get_viewport().set_input_as_handled()
		return
	HudControls.input_cb(self, event)
func _ask_reset() -> void: HudControls._ask_reset(self)
func _hide_confirm() -> void: HudControls._hide_confirm(self)
func _do_reset_confirm() -> void: HudControls._do_reset_confirm(self)

# HudRuntime
func _apply_settings_to_audio() -> void: HudRuntime._apply_settings_to_audio(self)
func _track_enemy_deaths() -> void: HudRuntime._track_enemy_deaths(self)
func _tick_dying(dt: float) -> void: HudRuntime._tick_dying(self, dt)
func _detect_battle_events() -> void: HudRuntime._detect_battle_events(self)
func _flat(bg: Color, border: Color, radius: int = 8, bw: int = 1) -> StyleBoxFlat: return HudRuntime._flat(self, bg, border, radius, bw)
func _build_styles() -> void: HudRuntime._build_styles(self)
func _build_theme() -> void: HudRuntime._build_theme(self)
func _sb_grab(highlight: bool = false) -> StyleBoxFlat: return HudRuntime._sb_grab(self, highlight)
func _ovf(node: Control, font: Font, size_px: int, col: Color) -> void: HudRuntime._ovf(self, node, font, size_px, col)
func _sfx(name: String) -> void: HudRuntime._sfx(self, name)
func _sim_mode() -> String: return HudRuntime._sim_mode(self)
func _integrity_cap() -> int: return HudRuntime._integrity_cap(self)
func _ok() -> bool: return HudRuntime._ok(self)
func _phase() -> String: return HudRuntime._phase(self)
func _active_modal() -> String: return HudRuntime._active_modal(self)
func _sync_modals() -> void: HudRuntime._sync_modals(self)
func _load_settings() -> void: HudRuntime._load_settings(self)
func _save_settings() -> void: HudRuntime._save_settings(self)
func reduced_effects() -> bool: return HudRuntime.reduced_effects(self)
func set_reduced_effects(on: bool) -> void: HudRuntime.set_reduced_effects(self, on)
func _catalog_script(): return HudRuntime._catalog_script(self)
func _sim_const(name: String, default = null): return HudRuntime._sim_const(self, name, default)
func _cat_const(name: String, default = null): return HudRuntime._cat_const(self, name, default)
func _c(name: String, default = null): return HudRuntime._c(self, name, default)
func _types() -> Dictionary: return HudRuntime._types(self)
func _factions_source(): return HudRuntime._factions_source(self)
func _role_ids(name: String) -> Array: return HudRuntime._role_ids(self, name)
func _catalog_factions() -> Array: return HudRuntime._catalog_factions(self)
func _chaos_name(kind: String) -> String: return HudRuntime._chaos_name(self, kind)
func _chaos_desc(kind: String) -> String: return HudRuntime._chaos_desc(self, kind)
func _lore(id: String) -> String: return HudRuntime._lore(self, id)
func _type_name(id: String) -> String: return HudRuntime._type_name(self, id)
func _stat_label(st: String) -> String: return HudRuntime._stat_label(self, st)
func _phase_label(phase: String) -> String: return HudRuntime._phase_label(self, phase)
func _recipe_name() -> String: return HudRuntime._recipe_name(self)
func _is_attacker(id: String) -> bool: return HudRuntime._is_attacker(self, id)
func _role_of(id: String) -> String: return HudRuntime._role_of(self, id)
func _role_color(id: String) -> Color: return HudRuntime._role_color(self, id)
func _shop_icon(path: String) -> Texture2D: return HudRuntime._shop_icon(self, path)
func _type_glyph(id: String) -> String: return HudRuntime._type_glyph(self, id)

# HudLayout
func _build_palette() -> void: HudLayout._build_palette(self)
func _select_faction(idx: int) -> void: HudLayout._select_faction(self, idx)
func _rebuild_tower_buttons() -> void: HudLayout._rebuild_tower_buttons(self)
func _relayout() -> void: HudLayout._relayout(self)
func _place_wave_strip(W: float) -> void: HudLayout._place_wave_strip(self, W)
func _place_topbar(W: float) -> void: HudLayout._place_topbar(self, W)
func _title_w() -> float: return HudLayout._title_w(self)
func _stat_block_w(lines: Array) -> float: return HudLayout._stat_block_w(self, lines)
func _widest_mat_lines() -> Array: return HudLayout._widest_mat_lines(self)
func _widest_wave_lines() -> Array: return HudLayout._widest_wave_lines(self)
func _place_palette(W: float, H: float) -> void: HudLayout._place_palette(self, W, H)
func _place_overlays(W: float, H: float) -> void: HudLayout._place_overlays(self, W, H)
func _center(node: Control, W: float, H: float) -> void: HudLayout._center(self, node, W, H)
func _sync_board_size() -> void: HudLayout._sync_board_size(self)
func _board_viewport() -> Rect2: return HudLayout._board_viewport(self)
func _fit_inspector_view() -> void: HudLayout._fit_inspector_view(self)
func _clamp_view() -> void: HudLayout._clamp_view(self)
func _zoom_at(pivot: Vector2, factor: float) -> void: HudLayout._zoom_at(self, pivot, factor)
func _pan_by(delta: Vector2) -> void: HudLayout._pan_by(self, delta)
func _reset_view() -> void: HudLayout._reset_view(self)
func position_action_panel_and_enemy() -> void: HudLayout.position_action_panel_and_enemy(self)
func _cell_center(c: Vector2i) -> Vector2: return HudLayout._cell_center(self, c)
func _w2s(v: Vector2) -> Vector2: return HudLayout._w2s(self, v)
func _pos_to_cell(p: Vector2) -> Vector2i: return HudLayout._pos_to_cell(self, p)
func _in_board(c: Vector2i) -> bool: return HudLayout._in_board(self, c)
func _tower_at(c: Vector2i) -> Dictionary: return HudLayout._tower_at(self, c)
func _enemy_at(p: Vector2) -> Dictionary: return HudLayout._enemy_at(self, p)
func _find_enemy(id: int) -> Dictionary: return HudLayout._find_enemy(self, id)
func _inspect_enemy(e: Dictionary) -> void: HudLayout._inspect_enemy(self, e)
func _update_enemy_panel() -> void: HudLayout._update_enemy_panel(self)
func _position_enemy_panel(e: Dictionary) -> void: HudLayout._position_enemy_panel(self, e)

# Info
func _enemy_text(e: Dictionary) -> String: return Info.enemy_text(self, e)

# HudInput
func _notification(what: int) -> void: HudInput.notification_cb(self, what)
func _reset_board_gesture() -> void: HudInput._reset_board_gesture(self)
func _camera_locked() -> bool: return HudInput._camera_locked(self)
func _gui_input(event: InputEvent) -> void: HudInput.gui_input_cb(self, event)
func _on_mouse_button(e: InputEventMouseButton) -> void: HudInput._on_mouse_button(self, e)
func _on_mouse_motion(e: InputEventMouseMotion) -> void: HudInput._on_mouse_motion(self, e)
func _on_screen_touch(e: InputEventScreenTouch) -> void: HudInput._on_screen_touch(self, e)
func _on_screen_drag(e: InputEventScreenDrag) -> void: HudInput._on_screen_drag(self, e)
func _two_dist() -> float: return HudInput._two_dist(self)
func _two_mid() -> Vector2: return HudInput._two_mid(self)
func _update_hover(p: Vector2) -> void: HudInput._update_hover(self, p)
func _handle_tap(p: Vector2) -> void: HudInput._handle_tap(self, p)
func _on_palette(id: String) -> void: HudInput._on_palette(self, id)
func _describe(id: String) -> String: return HudInput._describe(self, id)
func _show_palette_desc(id: String) -> void: HudInput._show_palette_desc(self, id)
func _hide_palette_desc() -> void: HudInput._hide_palette_desc(self)
func _position_palette_desc() -> void: HudInput._position_palette_desc(self)
func _do_build(c: Vector2i, id: String = "") -> void: HudInput._do_build(self, c, id)
func _build_message(c: Vector2i, id: String) -> String: return HudInput._build_message(self, c, id)
func _on_palette_gui(ev: InputEvent, sid: String, btn: Button) -> void: HudInput._on_palette_gui(self, ev, sid, btn)
func _palette_blocked() -> bool: return HudInput._palette_blocked(self)
func _reset_palette_drag() -> void: HudInput._reset_palette_drag(self)
func _move_palette_drag(p: Vector2, sid: String) -> void: HudInput._move_palette_drag(self, p, sid)
func _pal_gui_pos(btn: Button, local: Vector2) -> Vector2: return HudInput._pal_gui_pos(self, btn, local)
func _end_palette_drag() -> void: HudInput._end_palette_drag(self)
func _select(c: Vector2i) -> void: HudInput._select(self, c)
func _clear_selection() -> void: HudInput._clear_selection(self)

# HudUpgrade
func _do_upgrade() -> void: HudUpgrade._do_upgrade(self)
func _upgrade_rows(s) -> Dictionary: return HudUpgrade._upgrade_rows(self, s)
func _stat_row_text(st: String, row: Dictionary) -> String: return HudUpgrade._stat_row_text(self, st, row)
func _stat_preview_text(row: Dictionary) -> String: return HudUpgrade._stat_preview_text(self, row)
func _stat_unit_caption(unit: String) -> String: return HudUpgrade._stat_unit_caption(self, unit)
func _stat_value_text(v: float) -> String: return HudUpgrade._stat_value_text(self, v)
func _is_modifier(id: String) -> bool: return HudUpgrade._is_modifier(self, id)
func _link_row_lines(mid: String, eff: String) -> Array[String]: return HudUpgrade._link_row_lines(self, mid, eff)
func _mod_bonus_text(id: String) -> String: return HudUpgrade._mod_bonus_text(self, id)
func _action_panel_band_height() -> float: return HudUpgrade._action_panel_band_height(self)
func _fit_action_panel() -> void: HudUpgrade._fit_action_panel(self)
func _learn_talent() -> void: HudUpgrade._learn_talent(self)
func _do_upgrade_stat(st: String) -> void: HudUpgrade._do_upgrade_stat(self, st)
func _do_sell() -> void: HudUpgrade._do_sell(self)
func _start_attach() -> void: HudUpgrade._start_attach(self)
func _confirm_attach(host: Vector2i) -> void: HudUpgrade._confirm_attach(self, host)
func _do_detach() -> void: HudUpgrade._do_detach(self)
func _cycle_priority() -> void: HudUpgrade._cycle_priority(self)
func _priority_name(mode: int) -> String: return HudUpgrade._priority_name(self, mode)
func _do_toggle_recipe() -> void: HudUpgrade._do_toggle_recipe(self)
func _bind_stat_rows(rows: Dictionary) -> void: HudUpgrade._bind_stat_rows(self, rows)
func _update_recipe_section(id: String) -> void: HudUpgrade._update_recipe_section(self, id)
func _recipe_diagnosis(leader: Vector2i) -> Dictionary: return HudUpgrade._recipe_diagnosis(self, leader)
func _member_near(leader: Vector2i, id: String) -> bool: return HudUpgrade._member_near(self, leader, id)
func _recipe_component(leader: Vector2i) -> Array: return HudUpgrade._recipe_component(self, leader)
func _avoid_notice_overlap() -> void: HudUpgrade._avoid_notice_overlap(self)
func _position_action_panel() -> void: HudUpgrade._position_action_panel(self)
func _clamp_panel_pos(p: Vector2) -> Vector2: return HudUpgrade._clamp_panel_pos(self, p)
func _on_panel_handle_gui(ev: InputEvent) -> void: HudUpgrade._on_panel_handle_gui(self, ev)

# Bag
func _expedition_field() -> bool: return Bag.expedition_field(self)
func _supply_title(id: String) -> String: return Bag.supply_title(self, id)
func _supply_slots() -> Array: return Bag.supply_slots(self)
func _freeze_for_supply() -> void: Bag.freeze_for_supply(self)
func _cancel_supply_mode(restore_pause: bool = true) -> void: Bag.cancel_supply_mode(self, restore_pause)
func _toggle_bag() -> void: Bag.toggle_bag(self)
func _begin_supply(uid: String) -> void: Bag.begin_supply(self, uid)
func _select_ashes_wave(wave_no: int) -> void: Bag.select_ashes_wave(self, wave_no)
func _supply_can_confirm() -> bool: return Bag.supply_can_confirm(self)
func _confirm_supply() -> void: Bag.confirm_supply(self)
func _handle_supply_tap(p: Vector2) -> void: Bag.handle_supply_tap(self, p)
func _toggle_axis_mode() -> void: Bag.toggle_axis_mode(self)
func _handle_axis_tap(p: Vector2) -> void: Bag.handle_axis_tap(self, p)
func _clear_mirror_axis_ui() -> void: Bag.clear_mirror_axis_ui(self)
func _clear_bag_box() -> void: Bag.clear_bag_box(self)
func _rebuild_bag_panel() -> void: Bag.rebuild_bag_panel(self)
func _refresh_supply_ui() -> void: Bag.refresh_supply_ui(self)

# WaveBar
func _forecast(flying: bool) -> String: return WaveBar.forecast(self, flying)
func _update_topbar() -> void: WaveBar.update_topbar(self)

# HudPanels
func _update_palette() -> void: HudPanels._update_palette(self)
func _update_action_panel() -> void: HudPanels._update_action_panel(self)

# HudDraw
func _board_backdrop_rect() -> Rect2: return HudDraw._board_backdrop_rect(self)
func _draw_links() -> void: HudDraw._draw_links(self)
func _draw_enemy_hp_over_fx() -> void: HudDraw._draw_enemy_hp_over_fx(self)
func _get_tooltip(at_position: Vector2) -> String: return HudDraw.get_tooltip_cb(self, at_position)
func _draw_bars(W: float, H: float) -> void: HudDraw._draw_bars(self, W, H)
func _chip(lbl: Label, sb: StyleBox) -> void: HudDraw._chip(self, lbl, sb)
func theme_meters() -> Array: return HudDraw.theme_meters(self)
func _draw_tree_mark(c: Vector2, s: float) -> void: HudDraw._draw_tree_mark(self, c, s)
func _draw_dim(W: float, H: float, a: float = 0.6) -> void: HudDraw._draw_dim(self, W, H, a)
func _text_c(font: Font, center: Vector2, s: String, size_px: int, col: Color) -> void: HudDraw._text_c(self, font, center, s, size_px, col)

# Terrain
func _board_backdrop() -> void: Terrain.board_backdrop(self)
func _draw_board() -> void: Terrain.draw_board(self)
func _grid_building() -> bool: return Terrain.grid_building(self)
func _draw_grid() -> void: Terrain.draw_grid(self)
func _road_layout() -> Dictionary: return Terrain.road_layout(self)
func _road_tiles() -> Array: return Terrain.road_tiles(self)
func _draw_path() -> void: Terrain.draw_path(self)
func _draw_ranges() -> void: Terrain.draw_ranges(self)

# SupplyArt
func _draw_expedition_world() -> void: SupplyArt.draw_expedition_world(self)

# Shots
func _draw_combo(event: Dictionary) -> void: Shots.draw_combo(self, event)
func _draw_chorus_names() -> void: Shots.draw_chorus_names(self)
func _draw_shots() -> void: Shots.draw_shots(self)
func _should_draw_legacy_marker(s: Dictionary) -> bool: return Shots.should_draw_legacy_marker(self, s)
func _painted_kind(kind: String) -> bool: return Shots.painted_kind(self, kind)
func _tick_painted(dt: float) -> void: Shots.tick_painted(self, dt)
func _painted_seek(frac: float) -> void: Shots.painted_seek(self, frac)
func _draw_painted_fx() -> void: Shots.draw_painted_fx(self)

# Trails
func _draw_shot_marker(s: Dictionary) -> void: Trails.draw_shot_marker(self, s)
func _shot_fx_primitives(shots: Array) -> Array: return Trails.shot_fx_primitives(self, shots)
func _shot_ttl_max() -> float: return Trails.shot_ttl_max(self)
func _draw_fx_primitives(prims: Array) -> void: Trails.draw_fx_primitives(self, prims)
func _uses_static_line(s: Dictionary) -> bool: return Trails.uses_static_line(self, s)
func _shot_visual(s: Dictionary) -> Dictionary: return Trails.shot_visual(self, s)
func _draw_zones() -> void: Trails.draw_zones(self)
func _draw_painted_zones(zones: Array) -> void: Trails.draw_painted_zones(self, zones)
func _draw_mines() -> void: Trails.draw_mines(self)
func _zone_visual(z: Dictionary) -> Dictionary: return Trails.zone_visual(self, z)
func _mine_visual(_m: Dictionary) -> Dictionary: return Trails.mine_visual(self, _m)
func _shot_color(kind: String) -> Color: return Trails.shot_color(self, kind)

# Actors
func _tick_aim(dt: float) -> void: Actors.tick_aim(self, dt)
func _draw_assembly(c: Vector2i,t: Dictionary,center: Vector2) -> void: Actors.draw_assembly(self, c, t, center)
func _charge_bar(p: Vector2, unit: float, fill: float, color: Color) -> void: Actors.charge_bar(self, p, unit, fill, color)
func _draw_satellite(p: Vector2,angle: float,factor := 1.0) -> void: Actors.draw_satellite(self, p, angle, factor)
func _draw_talent(ev: Dictionary) -> void: Actors.draw_talent(self, ev)
func _actor_scale(e: Dictionary,form: String) -> float: return Actors.actor_scale(self, e, form)
func _lane_position(e: Dictionary) -> Vector2: return Actors.lane_position(self, e)
func _enemy_draw_pos(e: Dictionary) -> Vector2: return Actors.enemy_draw_pos(self, e)
func _enemy_marks(e: Dictionary) -> Array: return Actors.enemy_marks(self, e)
func _enemy_form(e: Dictionary) -> String: return Actors.enemy_form(self, e)
func _enemy_dir(e: Dictionary) -> String: return Actors.enemy_dir(self, e)
func _draw_chaos_marker(c: Vector2, r: float, kind: String, col: Color) -> void: Actors.draw_chaos_marker(self, c, r, kind, col)

# Ghost
func _draw_preview() -> void: Ghost.draw_preview(self)
func _draw_built_portals() -> void: Ghost.draw_built_portals(self)
func _portal_allowed_cells() -> Array: return Ghost.portal_allowed_cells(self)
func _portal_reason(cell: Vector2i) -> String: return Ghost.portal_reason(self, cell)
func _portal_endpoints(cell: Vector2i) -> Dictionary: return Ghost.portal_endpoints(self, cell)
func _normalise_portal_anchor(pv: Dictionary) -> Dictionary: return Ghost.normalise_portal_anchor(self, pv)
func _portal_cell(v) -> Vector2i: return Ghost.portal_cell(self, v)


func _draw_combat_layers() -> void:
	_draw_enemies()
	_draw_front_vines()
	# S6: эффекты атак рисуются ПОВЕРХ тел (брызги попадания не должны прятаться
	# за силуэтом монстра) и всегда, но сокращённый режим обходится без частиц
	# (см. _shot_fx_primitives -> attack_fx.build(reduced=true)).
	_draw_shots()
	if _settings_store.get_bool("effects","shot_effects"):
		for event in _bonds.casts:
			_draw_combo(event)
		_draw_chorus_names()
	# HP — поверх эффектов: полоска здоровья всегда читается в бою.
	_light.finish()
	if not _light.active:
		_draw_enemy_hp_over_fx()

func _draw_front_vines() -> void:
	_vines.draw_bank(self,_origin,_cell,true)
