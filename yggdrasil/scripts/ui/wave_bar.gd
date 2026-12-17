extends RefCounted

static func forecast(h, flying: bool) -> String:
	if not h.sim.has_method("wave_config"):
		h._forecast_detail = h.sim.wave_preview()
		return h._forecast_detail
	var n: int = h.sim.next_wave()
	var adaptive: bool = h.sim.has_method("adaptive") and h.sim.adaptive()
	var key = [n,h.sim.wave_seed,h.sim.map_id,h.sim.phase,h.sim.mode,flying,h.journal.enemies.keys(),h._W,h.sim.memory if adaptive else null,h.sim.memory.pending if adaptive else "",h.sim.memory.revision if adaptive else 0]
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
		if cfg.has("formation"): caption += " · "+cfg.formation
		var full := caption+" · "+" · ".join(known)
		h._forecast_detail = caption+" · Здоровье %d · Интервал %.2f с"%[roundi(cfg.hp),cfg.interval]
		if cfg.has("phases"):
			var sizes := PackedStringArray()
			for i in cfg.phases.size():
				var end: int = cfg.phases[i+1].first if i+1<cfg.phases.size() else cfg.count
				sizes.append(str(end-cfg.phases[i].first))
			h._forecast_detail = caption+" · Здоровье %d"%roundi(cfg.hp)+"\nОтряды: "+" → ".join(sizes)
		for j in range(0,known.size(),3):
			h._forecast_detail += "\n"+" · ".join(known.slice(j,j+3))
		var free = maxf(100,h._W-370)
		while known.size()>1 and h._font_body.get_string_size(full,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>free:
			known.resize(known.size()-1)
			full = caption+" · "+" · ".join(known)+" …"
		h._forecast_line = full
	if flying:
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
	h._lbl_mat.text = "%s %d\n%s %d/%d" % [h.tr("МАТЕРИЯ"),int(h.sim.material), h.tr("ЦЕЛОСТНОСТЬ"), int(h.sim.integrity), integrity_cap]
	var phase = String(h.sim.phase)
	var flying: bool = h.sim.has_method("waves_in_flight") and h.sim.waves_in_flight()
	var shown = int(h.sim.wave) - (1 if flying or phase == "win" or phase == "loss" else 0)
	var goal = "/%d" % int(h._sim_const("CAMPAIGN_WAVES", 50)) if h._sim_mode() == "campaign" else ""
	if h.expedition_session:
		goal = "/8"
	h._lbl_mat.text += "\n%s %d%s" % [h.tr("ВОЛНА"),maxi(1,shown),goal]
	if h._epoch_slots!=h.WeatherArt.count(h): h._place_wave_strip(h._W)
	if not h._mobile and h.sim.has_method("wave_config") and not h.expedition_session:
		forecast(h,flying)
		h._btn_wave.tooltip_text = "W · Начать волну\n"+h._forecast_detail
	else:
		h._btn_wave.tooltip_text = "" if h._mobile else "W"
	h._btn_speed.text = "×0" if h.sim.paused else "×%d" % h.sim.speed
	var bonus = int(h.sim.early_start_bonus()) if h.sim.has_method("early_start_bonus") else 0
	var ready: bool = h.sim.can_start() if h.sim.has_method("can_start") else phase == "prep"
	h._btn_wave.text = "%s %d · +%d" % [h.tr("Волна"),h.sim.next_wave(),bonus] if ready and bonus > 0 else "Волна"
	h._btn_wave.disabled = not ready or bool(h.sim.paused)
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
