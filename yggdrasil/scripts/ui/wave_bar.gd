extends RefCounted

static func forecast(h, flying: bool) -> String:
	if not h.sim.has_method("wave_config"):
		h._forecast_detail = h.sim.wave_preview()
		return h._forecast_detail
	var n: int = h.sim.next_wave()
	var adaptive: bool = h.sim.has_method("adaptive") and h.sim.adaptive()
	var key = [n,h.sim.map_id,h.sim.phase,h.sim.mode,flying,h.journal.enemies.keys(),h._W,h.sim.memory if adaptive else null,h.sim.memory.pending if adaptive else "",h.sim.memory.active if adaptive else ""]
	if key==h._forecast_key:
		return h._forecast_line
	h._forecast_key = key
	h._forecast_detail = h.sim.wave_preview()
	h._forecast_line = h._forecast_detail
	if n<1 or not h._forecast_line.begins_with("Волна "):
		return h._forecast_line
	var cfg: Dictionary = h.sim.wave_config(n)
	var traits: Dictionary = cfg.specials.duplicate()
	if cfg.healers>0:
		traits["healer"] = cfg.healers
	var known := PackedStringArray()
	var hidden := 0
	for row in h.CHAOS_TYPES:
		var id: String = row[0]
		if not traits.has(id):
			continue
		if h.journal.enemies.has(id):
			known.append("%s ×%d" % [row[1],traits[id]])
		else:
			hidden += traits[id]
	if hidden>0:
		known.append("Неизвестные ×%d"%hidden)
	if not known.is_empty():
		var caption := "Волна %d · Врагов %d" % [n,cfg.count]
		if cfg.spike:
			caption += " · Натиск"
		var full := caption+" · "+" · ".join(known)
		h._forecast_detail = caption+" · Здоровье %d · Интервал %.2f с"%[roundi(cfg.hp),cfg.interval]
		for j in range(0,known.size(),3):
			h._forecast_detail += "\n"+" · ".join(known.slice(j,j+3))
		var free = maxf(100,h._W-370)
		while known.size()>1 and h._font_body.get_string_size(full,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>free:
			known.resize(known.size()-1)
			full = caption+" · "+" · ".join(known)+" …"
		h._forecast_line = full
	if adaptive:
		var memory = h.sim.memory
		var decision: Dictionary = memory.forecast(n,h.sim._build_spawn_plan(cfg))
		var hunt: Dictionary = decision.hunt
		var slots: Array = decision.mutations.keys()
		if not hunt.is_empty():
			h._forecast_line = hunt.name+" · "+h._forecast_line
			h._forecast_detail = hunt.name+" · "+h.Wardens.describe(hunt.profile)+"\n"+h._forecast_detail
			if not slots.is_empty():
				h._forecast_detail += "\nСвита · "+memory.EVENTS[hunt.escort].effect
		elif not decision.weather.is_empty():
			var rule: Dictionary = memory.EVENTS[memory.pending]
			var order := str(slots.front()+1)
			if slots.size()>1: order += " и "+str(slots.back()+1)
			h._forecast_line = memory.title()+" · "+h._forecast_line
			h._forecast_detail = memory.detail()+"\n"+rule.name+" · позиции "+order+"\n"+rule.hint+"\n"+h._forecast_detail
		if not memory.active.is_empty():
			var active: Dictionary = memory.EVENTS[memory.active]
			h._forecast_line = active.title+" · Далее  ·  "+h._forecast_line
			h._forecast_detail = "Сейчас · "+active.title+"\n"+active.effect+"\n"+active.hint+"\n"+h._forecast_detail
	if flying and (not adaptive or h.sim.memory.active.is_empty()):
		h._forecast_line = "Далее  ·  "+h._forecast_line
	return h._forecast_line

static func update_topbar(h) -> void:
	if not h._ok():
		h._lbl_mat.text = "МАТЕРИЯ —\nЦЕЛОСТНОСТЬ —"
		h._lbl_int.text = "ЦЕЛОСТНОСТЬ —"
		h._lbl_wave.text = "ВОЛНА —\n—"
		if h._lbl_wave_preview:
			h._lbl_wave_preview.text = "ВОЛНА —"
		return
	# Two lines per block: the numbers stay whole at 960×540, where one line of
	# «МАТЕРИЯ · ЦЕЛОСТНОСТЬ · ВОЛНА · фаза» cannot fit inside the topbar.
	var integrity_cap = int(h.sim.integrity_cap()) if h.sim.has_method("integrity_cap") else int(h.sim.MAX_INTEGRITY)
	h._lbl_mat.text = "МАТЕРИЯ %d\nЦЕЛОСТНОСТЬ %d/%d" % [int(h.sim.material), int(h.sim.integrity), integrity_cap]
	var phase = String(h.sim.phase)
	var phase_ru = h._phase_label(phase)
	var flying: bool = h.sim.has_method("waves_in_flight") and h.sim.waves_in_flight()
	var shown = int(h.sim.wave) - (1 if flying or phase == "win" or phase == "loss" else 0)
	var goal = "/%d" % int(h._sim_const("CAMPAIGN_WAVES", 50)) if h._sim_mode() == "campaign" else ""
	if h.expedition_session:
		goal = "/8"
	if phase == "active" and not flying:
		phase_ru = h._phase_label("prep")
	elif phase == "active" and flying:
		phase_ru = "На пути: %d" % h.sim.enemies.size()
	h._lbl_wave.text = "ВОЛНА %d%s\n%s" % [maxi(1, shown), goal, phase_ru]
	var preview = forecast(h, flying)
	if flying and h.sim.has_method("adaptive") and h.sim.adaptive():
		var risk: int = h.sim.fusion_risk()
		if risk>=2:
			preview = "Слияние ×%d · "%risk+preview
		for foe in h.sim.enemies:
			if foe.get("shell",0)>0:
				preview = "Панцирь ×%d · Убейте свиту, чтобы разрушить панцирь" % foe.merge_count
				break
	h._btn_wave.tooltip_text = ("" if h._mobile else "W · ") + h._forecast_detail
	if h._lbl_wave_preview:
		h._lbl_wave_preview.text = preview
		h._lbl_wave_preview.modulate = Color.WHITE
		if not h._warden.is_empty() and flying:
			var action: String = h.Wardens.caption(h._warden)
			var hint = "Оковы прервут приём" if not h.sim.roots_spent else "Оковы потрачены"
			if h.sim.roots_left >= h._warden.windup:
				hint = "Приём заблокирован"
			if h._warden.get("interrupted", false) and h._warden.windup > 4:
				hint = "Приём сорван!"
			h._lbl_wave_preview.text = "%s  ·  %d / %d  ·  %s через %.1f с  ·  %s" % [h._warden.warden, ceili(h._warden.hp), ceili(h._warden.max_hp), action, h._warden.windup, hint]
			h._lbl_wave_preview.modulate = Color("ffae88") if h._warden.windup < h.Wardens.WARNING else Color("ffe5a3")
		elif h._sim_mode() == "campaign" and h.sim.has_method("next_wave") and h.Wardens.NAMES.has(h.sim.next_wave()) and h.journal.enemies.has(h.Wardens.NAMES[h.sim.next_wave()]):
			h._lbl_wave_preview.text = "Страж: %s   ·   %s" % [h.Wardens.NAMES[h.sim.next_wave()], preview]
	if h.sim.has_method("cast_roots"):
		h._btn_roots.disabled = not h.sim.can_cast_roots()
		h._btn_roots.text = "Оковы" if h._mobile else "Оковы · R"
		if h.sim.has_method("roots_allowed") and not h.sim.roots_allowed():
			h._btn_roots.text = "Безмолвие"
		elif h.sim.roots_left > 0:
			h._btn_roots.text = "Оковы %.1f" % h.sim.roots_left
		elif h.sim.roots_spent:
			h._btn_roots.text = "Нет заряда"
		h._btn_auto.text = "Авто: вкл" if h.sim.auto_waves else "Авто: выкл"
		h._btn_auto.disabled = h.expedition_session and (h.sim.battle_context.get("vows", []) as Array).has("haste")
		if h._btn_auto.disabled:
			h._btn_auto.text = "Авто: обет"
		if h.sim.auto_waves and not flying and phase == "active" and h.sim.can_start():
			h._btn_auto.text = "Старт %d с" % ceili(h.sim.prep_timer)
	h._btn_pause.text = "Продолжить" if bool(h.sim.paused) else "Пауза"
	h._btn_speed.text = "×2" if int(h.sim.speed) == 2 else "×1"
	var bonus = int(h.sim.early_start_bonus()) if h.sim.has_method("early_start_bonus") else 0
	var ready: bool = h.sim.can_start() if h.sim.has_method("can_start") else phase == "prep"
	h._btn_wave.text = "Волна %d · +%d" % [h.sim.next_wave(),bonus] if ready and bonus > 0 else "Волна"
	h._btn_wave.disabled = not ready or bool(h.sim.paused) or (flying and bonus == 0)
	h._btn_pause.disabled = phase == "win" or phase == "loss"
	h._btn_speed.disabled = phase == "win" or phase == "loss"
	h._btn_reset.disabled = h.expedition_session
	h._btn_mode.disabled = h.expedition_session
	# M6 game mode: label the active mode; a campaign run shows its goal progress.
	if h._btn_mode:
		if h.expedition_session:
			h._btn_mode.text = "Экспедиция"
			h._btn_mode.tooltip_text = "Отдельный поход · обычная кампания и рекорды не изменяются"
		elif h._sim_mode() == "campaign":
			h._btn_mode.text = "Кампания"
			h._btn_mode.tooltip_text = "Кампания: победа после волны %d. Нажмите, чтобы сменить на бесконечный." % int(h._sim_const("CAMPAIGN_WAVES", 50))
		else:
			h._btn_mode.text = "Режим: ∞"
			h._btn_mode.tooltip_text = "Бесконечный режим: без искусственного поражения. Нажмите, чтобы сменить на кампанию."
