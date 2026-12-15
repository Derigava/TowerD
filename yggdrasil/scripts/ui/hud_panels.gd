extends RefCounted
# generated module: hud_panels.gd

static func _forecast(_hudr, flying: bool) -> String:
	return _hudr.WaveBar.forecast(_hudr, flying)

static func _update_topbar(_hudr) -> void:
	_hudr.WaveBar.update_topbar(_hudr)

static func _update_palette(_hudr) -> void:
	if _hudr._pal_drag_pressed and _hudr._palette_blocked():
		_hudr._reset_palette_drag()
	if not _hudr._ok():
		return
	var types = _hudr._types()
	for d in _hudr._palette:
		var id: String = d["id"]
		var cost = int(types.get(id, {}).get("cost", 0))
		var b: Button = d["button"]
		var affordable = int(_hudr.sim.material) >= cost
		b.disabled = not affordable
		b.button_pressed = _hudr._build_type == id
		if d.icon != null:
			d.icon.modulate = Color.WHITE if affordable else Color(0.55,0.64,0.68)
		var nl: Label = d["name_label"]
		nl.add_theme_color_override("font_color", _hudr.C_ACCENT if _hudr._build_type == id else (_hudr.C_PAPER if affordable else _hudr.C_MUTED))

static func _update_action_panel(_hudr) -> void:
	# Any active modal (confirm / end / pause / legend) sits above the action
	# panel, so it must not draw over it.
	if not _hudr._ok() or _hudr._selected.x < 0 or _hudr._tower_at(_hudr._selected).is_empty() or _hudr._active_modal() != _hudr.MODAL_NONE:
		if _hudr._action_panel:
			_hudr._action_panel.visible = false
		return
	var t = _hudr._tower_at(_hudr._selected)
	var id = String(t.get("id", ""))
	var lvl = int(t.get("level", 1))
	_hudr._lbl_action_title.text = _hudr._type_name(id)

	var lines: Array[String] = []
	var info: Dictionary = _hudr._types().get(id, {})
	lines.append(String(info.get("description", "")))
	var host = t.get("host", Vector2i(-1, -1))
	var mods: Array = t.get("mods", [])
	if host is Vector2i and host.x >= 0:
		lines.append("Носитель: %s" % _hudr._type_name(_hudr._tower_at(host).get("id", "?")))
	# 1.1: a link is only worth a slot when the player knows what it DOES, so the
	# host panel names each connected modifier AND its effect on this tower. The
	# caption replaces the old bare name list — nothing is said twice.
	for m in mods:
		var mt = _hudr._tower_at(m)
		if mt.is_empty():
			continue            # stale cell (host sold) — never a ghost row
		var mid = String(mt.get("id", "?"))
		var eff = _hudr._mod_bonus_text(mid)
		if eff == "":
			# unknown modifier: fall back to its real catalogue line, then the name
			eff = String(_hudr._types().get(mid, {}).get("description", ""))
		if eff == "":
			lines.append("Связь: %s" % _hudr._type_name(mid))
		else:
			for ln in _hudr._link_row_lines(mid, eff):
				lines.append(ln)
	# Range and role share one row: the panel is height-bound, and a host with two
	# links must still show its stat rows without scrolling at 1152×648.
	var role = _hudr._role_of(id)
	if role != "":
		lines.append("Роль: %s · Дальность: %.1f" % [role, float(_hudr.sim.tower_range(_hudr._selected))])
	else:
		lines.append("Дальность: %.1f" % float(_hudr.sim.tower_range(_hudr._selected)))
	# 1.0.1: a manual modifier always advertises its concrete next step. 1.1 reads
	# the LIVE modifier list, so fire/electric (newly promoted) are covered and a
	# pure attacker is never told about connecting.
	var is_mod: bool = _hudr._is_modifier(id)
	var connected: bool = host is Vector2i and host.x >= 0
	if is_mod:
		if not connected:
			lines.append("Действие: нажмите «Соединить с…» и выберите соседнюю атаку.")
		else:
			lines.append("Действие: связано с носителем. Можно переподключить через «Соединить с…».")
	# Legacy HUD fixtures can expose upgrade rows without the talent system.
	var rows: Dictionary = _hudr._upgrade_rows(_hudr.sim)
	if not rows.is_empty():
		if _hudr.sim.has_method("cast_roots"):
			if not _hudr.sim.ATTACKERS.has(id):
				lines.append("Поддержка комбо · нужен III уровень" if lvl < 3 else "Поддержка комбо готова")
		else:
			lines.append("За максимум ветки особого бонуса нет.")
		var capped = 0
		for row in rows.values():
			if int(row.get("target", 0)) > 0 and int(row.level) >= int(row.target):
				capped += 1
		if capped > 0 and not _hudr.sim.has_method("cast_roots"):
			lines.append("Условие выполнено для веток: %d из %d" % [capped, rows.size()])
	if _hudr.sim.has_method("special_ready") and _hudr.sim.has_method("cast_roots"):
		var skill: Array = _hudr.Talents.DATA[id]
		var status_skill = _hudr.Talents.hint(id)
		if _hudr.sim.special_ready(_hudr._selected):
			var delay = maxf(t.get("skill_cd",0),t.get("combo_cd",0))
			status_skill = "🙂 готово" if delay <= 0 else "%.1f с" % delay
		lines.append("%s · %s" % [skill[0],status_skill])
		lines.append(skill[3])
	if t.get("combo_cd",0)>0 and _hudr.Combos.TABLE.has(t.get("last_combo","")):
		var formation_role = "Ведущая" if t.combo_lead==_hudr._selected else "Помощник"
		lines.append("%s · %s · %.1f с" % [formation_role,_hudr.Combos.TABLE[t.last_combo][0],t.combo_cd])
	_hudr._lbl_action_info.text = _hudr._lore(id)
	_hudr._lbl_action_info.mouse_filter = Control.MOUSE_FILTER_PASS
	_hudr._lbl_action_info.tooltip_text = "\n".join(lines)

	# Upgrade control: per-stat rows when the sim exposes independent tracks,
	# otherwise the single legacy group button (fixed-geometry roles / M2 sims).
	var has_rows: bool = not rows.is_empty()
	_hudr._btn_learn.visible = false
	if _hudr.sim.has_method("talent_plan"):
		var plan: Dictionary = _hudr.sim.talent_plan(_hudr._selected)
		if not plan.is_empty():
			_hudr._btn_learn.visible = true
			_hudr._btn_learn.disabled = plan.cost > _hudr.sim.material
			_hudr._btn_learn.text = "%s · %d мат." % [_hudr.Talents.DATA[id][0],plan.cost]
			_hudr._btn_learn.tooltip_text = "Открыть способность. " + _hudr.Talents.DATA[id][3] if not _hudr._btn_learn.disabled else "Не хватает %d материи" % (plan.cost-_hudr.sim.material)
	_hudr._btn_upgrade.visible = not has_rows
	if not has_rows:
		var uc: int = int(_hudr.sim.upgrade_cost(_hudr._selected))
		_hudr._btn_upgrade.text = ("Улучшить · %d" % uc) if uc >= 0 else "Улучшить (макс.)"
		_hudr._btn_upgrade.disabled = uc < 0 or int(_hudr.sim.material) < uc
	_hudr._bind_stat_rows(rows)
	_hudr._lbl_stat_hint.hide()
	var sv: int = int(_hudr.sim.sell_value(_hudr._selected))
	_hudr._btn_sell.text = "Продать · +%d" % sv
	_hudr._btn_sell.disabled = sv < 0
	_hudr._btn_sell.tooltip_text = "Продать башню"
	if _hudr.sim.has_method("sell_error"):
		var sell_reason = String(_hudr.sim.sell_error(_hudr._selected))
		_hudr._btn_sell.disabled = sell_reason != ""
		if sell_reason != "":
			_hudr._btn_sell.tooltip_text = sell_reason
	# 1.1: the connection controls belong to actual modifiers only.
	_hudr._btn_connect.visible = is_mod
	_hudr._btn_detach.visible = is_mod and connected
	if _hudr._btn_connect != null:
		var attach_blocked: bool = _hudr.sim.has_method("attach_allowed") and not bool(_hudr.sim.attach_allowed())
		_hudr._btn_connect.disabled = attach_blocked
		_hudr._btn_connect.tooltip_text = "Разобщение: подключение модификаторов запрещено" if attach_blocked else "Подключить модификатор к носителю"
	# M6 target priority: only when the sim exposes the API; the button shows the mode.
	if _hudr._btn_priority:
		var has_prio: bool = _hudr.sim.has_method("set_target_priority") and _hudr.sim.has_method("target_priority")
		_hudr._btn_priority.visible = has_prio
		if has_prio:
			var mode = int(_hudr.sim.target_priority(_hudr._selected))
			_hudr._btn_priority.text = "Цель · " + ["У корня","Первый","Слабейший","Сильнейший"][mode]
			_hudr._btn_priority.tooltip_text = _hudr._priority_name(mode)

	_hudr._update_recipe_section(id)

	_hudr._action_panel.visible = _hudr._attach_src.x < 0
	_hudr._position_action_panel()


