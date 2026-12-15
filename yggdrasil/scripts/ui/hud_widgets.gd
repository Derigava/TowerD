extends RefCounted

static func setup_nodes(h) -> void:
	readouts(h)
	controls(h)
	inspector(h)
	info_panels(h)
	modals(h)
	notices(h)
	menus(h)

static func readouts(h) -> void:
	# --- title ---
	# The wordmark sits in the topbar only while the stat blocks keep their best
	# size next to it (see _place_topbar); on 960×540 the tree mark alone brands
	# the bar so health/material/wave never lose width to the title.
	h._lbl_title = Label.new()
	h._lbl_title.text = "ИГГДРАСИЛЬ"
	h._ovf(h._lbl_title, h._font_head, 16, h.C_PAPER)
	h._lbl_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(h._lbl_title)

	# --- stat readouts (mono, two lines each) ---
	h._lbl_mat = Label.new()
	h._lbl_int = Label.new()
	h._lbl_wave = Label.new()
	for l in [h._lbl_mat, h._lbl_int, h._lbl_wave]:
		h._ovf(l, h._font_mono, h.STAT_FONT, h.C_PAPER)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# let the topbar honour the assigned width on narrow/wide phones (a
		# Label otherwise clamps size to its text's minimum width and overruns)
		l.clip_text = true
		h.add_child(l)
	# S6: material is written in gold, the wave in its own blue — the two inks
	# never mix, so a glance separates the economy from the threat.
	h._lbl_mat.add_theme_color_override("font_color", h.C_MATTER)
	h._lbl_wave.add_theme_color_override("font_color", h.C_WAVE)
	h._lbl_int.add_theme_color_override("font_color", h.C_HEALTH)
	h._lbl_int.visible = false

	# --- touch-readable wave preview line (M4 §11.1: text, not a tooltip) ---
	h._lbl_wave_preview = Label.new()
	h._ovf(h._lbl_wave_preview, h._font_body, 14, h.C_PAPER)
	h._lbl_wave_preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h._lbl_wave_preview.clip_text = true
	h._lbl_wave_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h._lbl_wave_preview.add_theme_constant_override("line_spacing", 0)
	h._lbl_wave_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h._lbl_wave_preview.text = "ВОЛНА —"
	h.add_child(h._lbl_wave_preview)
	for b in [h._btn_roots, h._btn_auto]:
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_color_override("font_color", h.C_TURQ)
		b.custom_minimum_size = Vector2(110, 34)
		h.add_child(b)
	h._btn_roots.tooltip_text = ("" if h._mobile else "R · ") + "Остановить всех врагов на 2,5 с. Заряд вернётся после полной зачистки."
	h._btn_roots.pressed.connect(h._cast_roots)
	h._btn_auto.tooltip_text = "После зачистки отсчитывать время до новой волны. Первую запустите вручную."
	h._btn_auto.pressed.connect(h._toggle_auto)


static func controls(h) -> void:
	# --- control buttons ---
	h._btn_pause = Button.new(); h._btn_pause.text = "Пауза"
	h._btn_speed = Button.new(); h._btn_speed.text = "×1"
	h._btn_wave = Button.new();  h._btn_wave.text = "Волна"
	h._btn_reset = Button.new(); h._btn_reset.text = "Сброс"
	h._btn_mode = Button.new();  h._btn_mode.text = "Режим: ∞"
	h._btn_menu = Button.new();  h._btn_menu.text = "Меню"
	h._btn_bag = Button.new(); h._btn_bag.text = "Сумка"
	h._btn_bag.visible = false
	h._btn_bag.tooltip_text = "Припасы экспедиции: выберите предмет, затем цель"
	h._btn_bag.add_theme_font_size_override("font_size", 13)
	h._btn_bag.add_theme_color_override("font_color", h.C_TURQ)
	h._btn_bag.custom_minimum_size = Vector2(78, 34)
	h._btn_mirror_axis = Button.new(); h._btn_mirror_axis.text = "Ось"
	h._btn_mirror_axis.visible = false
	h._btn_mirror_axis.tooltip_text = "Ось Зеркала: коснитесь двух точек поля до первой волны"
	h._btn_mirror_axis.add_theme_font_size_override("font_size", 13)
	h._btn_mirror_axis.add_theme_color_override("font_color", h.C_GOLD)
	h._btn_mirror_axis.custom_minimum_size = Vector2(78, 34)
	h.add_child(h._btn_bag)
	h.add_child(h._btn_mirror_axis)
	h._btn_bag.pressed.connect(h._toggle_bag)
	h._btn_mirror_axis.pressed.connect(h._toggle_axis_mode)
	h._bag_panel = PanelContainer.new()
	h._bag_panel.visible = false
	h._bag_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	h._bag_panel.add_theme_stylebox_override("panel", h.WorldTheme.panel_style(false, 150.0))
	h._bag_panel.z_index = 35
	h._bag_box = VBoxContainer.new()
	h._bag_box.add_theme_constant_override("separation", 6)
	h._bag_panel.add_child(h._bag_box)
	h.add_child(h._bag_panel)
	h._btn_pause.tooltip_text = "Пауза / продолжить" if h._mobile else "Пробел · Пауза / продолжить"
	h._btn_speed.tooltip_text = "Скорость ×1 / ×2" if h._mobile else "F · Скорость ×1 / ×2"
	h._btn_wave.tooltip_text = "Начать волну"
	h._btn_reset.tooltip_text = "Сбросить прогресс"
	h._btn_mode.tooltip_text = "Режим: бесконечный (∞) / кампания (50 волн до победы)"
	h._btn_menu.tooltip_text = "Главное меню: новая игра, карта, настройки"
	for b in [h._btn_pause, h._btn_speed, h._btn_wave, h._btn_reset, h._btn_mode, h._btn_menu]:
		h.add_child(b)
	h._btn_pause.pressed.connect(h._toggle_pause)
	h._btn_speed.pressed.connect(h._toggle_speed)
	h._btn_reset.pressed.connect(h._ask_reset)
	h._btn_mode.pressed.connect(h._cycle_mode)
	h._btn_menu.pressed.connect(h._open_menu)

	# --- mode toggles (bottom bar header) ---

static func inspector(h) -> void:
	# --- action panel (selected tower) ---
	h._action_panel = PanelContainer.new()
	h._action_panel.visible = false
	h._action_panel.visibility_changed.connect(h._fit_inspector_view)
	h._action_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	h._action_panel.add_theme_stylebox_override("panel", h.WorldTheme.panel_style(false, 150.0))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	h._action_panel.add_child(vbox)
	# header row: the title doubles as a label, with an EXPLICIT drag handle so
	# the panel can be moved by a deliberate grab (1.0.1) — never by dragging its
	# body, so a stray touch on a button never shifts the window.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	vbox.add_child(header)
	h._lbl_action_title = Label.new()
	h._ovf(h._lbl_action_title, h._font_head, 15, h.C_GOLD)
	h._lbl_action_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h._lbl_action_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h._lbl_action_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := Control.new()
	inset.custom_minimum_size.x = 10
	header.add_child(inset)
	header.add_child(h._lbl_action_title)
	h._panel_handle = Button.new()
	h._panel_handle.text = "⠿"
	h._panel_handle.tooltip_text = "Перетащите, чтобы переместить панель"
	h._panel_handle.custom_minimum_size = Vector2(h.PANEL_HANDLE_W, h.PANEL_HANDLE_H)
	h._panel_handle.focus_mode = Control.FOCUS_NONE
	h._panel_handle.mouse_filter = Control.MOUSE_FILTER_STOP
	h._panel_handle.gui_input.connect(h._on_panel_handle_gui)
	header.add_child(h._panel_handle)
	# Middle block: everything informational — plus the per-stat rows, the
	# priority cycle and the recipe section — lives in a scroll container. On a
	# tall (desktop) screen it simply takes its natural height; on a short one
	# _fit_action_panel() caps it, so the footer («Продать» / «Закрыть») and the
	# connection controls stay on screen instead of the panel sliding off the top.
	h._scroll_body = ScrollContainer.new()
	h._scroll_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# AUTO from the start: _fit_action_panel() owns the height via the custom
	# minimum, so the block never collapses before the first selection.
	h._scroll_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	h._scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(h._scroll_body)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h._scroll_body.add_child(body)
	h._lbl_action_info = Label.new()
	h._ovf(h._lbl_action_info, h._font_body, 14, h.C_GOLD)
	h._lbl_action_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h._lbl_action_info.custom_minimum_size = Vector2(200, 0)
	h._lbl_action_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(h._lbl_action_info)
	h._btn_learn = h.ComboKit.button("",Vector2(0,30),true)
	h._btn_learn.visible = false
	h._btn_learn.pressed.connect(h._learn_talent)
	body.add_child(h._btn_learn)
	h._btn_upgrade = Button.new(); body.add_child(h._btn_upgrade)
	# 1.1 independent upgrade tracks: one row per applicable stat (rate / damage /
	# range), each with its own level, price and threshold. A legacy sim (no
	# upgrade_tracks()) hides these and keeps the group button above.
	h._stat_buttons = {}
	for st in h.STAT_ORDER:
		var sb := Button.new()
		sb.visible = false
		sb.focus_mode = Control.FOCUS_NONE
		sb.pressed.connect(h._do_upgrade_stat.bind(st))
		body.add_child(sb)
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sb.custom_minimum_size.y = 31
		var price = h.ComboKit.label("",h._font_mono,14,h.C_GOLD,false)
		price.name = "Price"
		sb.add_child(price)
		price.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		price.offset_right = -12
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h._stat_buttons[st] = sb
	h._lbl_stat_hint = Label.new()
	h._ovf(h._lbl_stat_hint, h._font_body, 11, h.C_MUTED)
	h._lbl_stat_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h._lbl_stat_hint.custom_minimum_size = Vector2(200, 0)
	h._lbl_stat_hint.visible = false
	body.add_child(h._lbl_stat_hint)
	# M6 target priority: a single compact button cycles the four modes AND shows
	# the active one (GDD §9.3, sprint §6.1). Hidden for legacy sims without the API.
	h._btn_priority = Button.new()
	h._btn_priority.text = "Приоритет цели"
	h._btn_priority.focus_mode = Control.FOCUS_NONE
	h._btn_priority.pressed.connect(h._cycle_priority)
	body.add_child(h._btn_priority)
	# recipe section (§6.2, §11.1 "Комбинации") — contextual, so it scrolls with
	# the middle block instead of pushing the footer out of the band.
	h._lbl_recipe = Label.new()
	h._ovf(h._lbl_recipe, h._font_body, 12, h.C_OK)
	h._lbl_recipe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h._lbl_recipe.custom_minimum_size = Vector2(200, 0)
	h._lbl_recipe.visible = false
	body.add_child(h._lbl_recipe)
	h._btn_recipe = Button.new()
	h._btn_recipe.visible = false
	body.add_child(h._btn_recipe)
	# Pinned footer: selling and closing are always one tap away.
	h._btn_sell = Button.new()
	h._btn_sell.add_theme_color_override("font_color",h.C_ENEMY)
	h._btn_sell.add_theme_stylebox_override("normal",h.WorldTheme.surface(Color("3b241b"),Color("8d5944")))
	vbox.add_child(h._btn_sell)
	h._btn_connect = Button.new(); h._btn_connect.text = "Соединить с…"
	vbox.add_child(h._btn_connect)
	h._btn_detach = Button.new(); h._btn_detach.text = "Отсоединить"
	vbox.add_child(h._btn_detach)
	h._btn_close = Button.new(); h._btn_close.text = "Закрыть"
	vbox.add_child(h._btn_close)
	h._btn_upgrade.pressed.connect(h._do_upgrade)
	h._btn_sell.pressed.connect(h._do_sell)
	h._btn_connect.pressed.connect(h._start_attach)
	h._btn_detach.pressed.connect(h._do_detach)
	h._btn_recipe.pressed.connect(h._do_toggle_recipe)
	h._btn_close.pressed.connect(h._clear_selection)
	h.add_child(h._action_panel)


static func info_panels(h) -> void:
	# --- pre-purchase description panel (1.0.1: readable on touch, not a hover) ---
	# Shown the moment a palette button is tapped, so a player learns what a tower
	# does BEFORE spending material. Never a modal; it sits in the board band.
	h._desc_panel = PanelContainer.new()
	h._desc_panel.visible = false
	h._desc_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h._lbl_desc = Label.new()
	h._ovf(h._lbl_desc, h._font_body, 13, h.C_PAPER)
	h._lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h._lbl_desc.custom_minimum_size = Vector2(300, 0)
	h._lbl_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h._desc_panel.add_child(h._lbl_desc)
	h.add_child(h._desc_panel)

	# --- enemy inspection panel (M4 §11.1: tap an enemy for type + statuses) ---
	h._enemy_panel = PanelContainer.new()
	h._enemy_panel.visible = false
	h._enemy_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var evbox := VBoxContainer.new()
	evbox.add_theme_constant_override("separation", 4)
	h._enemy_panel.add_child(evbox)
	h._lbl_enemy = Label.new()
	h._ovf(h._lbl_enemy, h._font_body, 13, h.C_PAPER)
	h._lbl_enemy.custom_minimum_size = Vector2(254, 0)
	h._lbl_enemy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	evbox.add_child(h._lbl_enemy)
	h.add_child(h._enemy_panel)


static func modals(h) -> void:
	# --- reset confirmation ---
	h._confirm_panel = PanelContainer.new()
	h._confirm_panel.visible = false
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 12)
	h._confirm_panel.add_child(cv)
	var cl := Label.new()
	cl.text = "Сбросить прогресс?"
	h._ovf(cl, h._font_head, 15, h.C_PAPER)
	cv.add_child(cl)
	var cl2 := Label.new()
	cl2.text = "Текущая сессия и сохранение будут потеряны."
	h._ovf(cl2, h._font_body, 13, h.C_MUTED)
	cv.add_child(cl2)
	var chb := HBoxContainer.new()
	chb.add_theme_constant_override("separation", 10)
	cv.add_child(chb)
	var yes := Button.new(); yes.text = "Да, сбросить"
	yes.add_theme_color_override("font_color", h.C_ENEMY)
	var no := Button.new(); no.text = "Отмена"
	chb.add_child(yes); chb.add_child(no)
	yes.pressed.connect(h._do_reset_confirm)
	no.pressed.connect(h._hide_confirm)
	h.add_child(h._confirm_panel)
	h._confirm_panel.z_index = 20

	# --- end-of-game panel ---
	h._end_panel = PanelContainer.new()
	h._end_panel.visible = false
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 12)
	h._end_panel.add_child(ev)
	h._lbl_end = Label.new()
	h._ovf(h._lbl_end, h._font_head, 22, h.C_ACCENT)
	h._lbl_end.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(h._lbl_end)
	h._lbl_end_record = Label.new()
	h._ovf(h._lbl_end_record, h._font_body, 14, h.C_PAPER)
	h._lbl_end_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(h._lbl_end_record)
	h._btn_end = Button.new(); h._btn_end.text = "Начать заново"
	ev.add_child(h._btn_end)
	h._btn_end.pressed.connect(h._ask_reset)
	var choose := Button.new()
	choose.text = "Выбрать карту"
	choose.pressed.connect(func() -> void:
		h._menu_overlay.can_continue = true
		h._menu_overlay.open("maps"))
	ev.add_child(choose)
	h.add_child(h._end_panel)
	h._end_panel.z_index = 10


static func notices(h) -> void:
	# --- notice chip ---
	h._notice_panel = PanelContainer.new()
	h._notice_panel.visible = false
	h._notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h._notice_panel.add_theme_stylebox_override("panel", h._sb_notice)
	h._lbl_notice = Label.new()
	h._ovf(h._lbl_notice, h._font_body, 14, h.C_PAPER)
	h._lbl_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h._notice_panel.add_child(h._lbl_notice)
	h.add_child(h._notice_panel)
	h._notice_panel.z_index = 30


static func menus(h) -> void:
	# --- main menu / map select / settings overlay (M6) ---
	style_grove_controls(h)
	h._settings_store = h.SettingsStore.new()
	h._menu_overlay = h.MenuOverlay.new()
	h._menu_overlay.bind(h.sim, h._settings_store)
	h._menu_overlay.continue_requested.connect(h._menu_continue)
	h._menu_overlay.new_game_requested.connect(h._menu_new_game)
	h._menu_overlay.exit_requested.connect(h._menu_exit)
	h._menu_overlay.onboarding_requested.connect(h._show_onboarding)
	h._menu_overlay.expedition_requested.connect(h._menu_expedition)
	h.add_child(h._menu_overlay)
	h._expedition_overlay = h.ExpeditionOverlay.new()
	h.add_child(h._expedition_overlay)
	# --- onboarding overlay (M6) ---
	h._onboarding = h.Onboarding.new()
	h._onboarding.finished.connect(h._onboarding_finished)
	h.add_child(h._onboarding)
	h._menu_overlay.enemy_data = h.CHAOS_TYPES
	h._menu_overlay.journal = h.journal

static func style_grove_controls(h) -> void:
	for tool in [h._btn_menu,h._btn_reset,h._btn_mode,h._btn_speed,h._btn_pause,h._btn_roots,h._btn_auto,h._btn_bag,h._btn_mirror_axis]:
		tool.add_theme_stylebox_override("normal",h.WorldTheme.tab_style())
		tool.add_theme_stylebox_override("hover",h.WorldTheme.tab_style(false,true))
		tool.add_theme_color_override("font_color",h.C_PAPER)
	var call: Dictionary = h.WorldTheme.call_styles(36.0)
	if h._btn_wave != null and call.get("normal") != null:
		for k in ["normal", "hover", "pressed", "focus", "disabled"]:
			h._btn_wave.add_theme_stylebox_override(k, call[k])
		h._btn_wave.add_theme_color_override("font_color", h.C_NAVY_DEEP)
		h._btn_wave.add_theme_color_override("font_hover_color", h.C_NAVY_DEEP)
		h._btn_wave.add_theme_color_override("font_pressed_color", h.C_NAVY_DEEP)
		h._btn_wave.add_theme_color_override("font_disabled_color", h.C_MUTED)
		h._btn_wave.add_theme_font_size_override("font_size", 14)
		h._btn_wave.add_theme_constant_override("outline_size",0)
