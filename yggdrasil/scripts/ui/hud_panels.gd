extends RefCounted

static func _update_palette(hud) -> void:
	if hud._pal_drag_pressed and hud._palette_blocked():
		hud._reset_palette_drag()
	if not hud._ok():
		return
	var types = hud._types()
	for d in hud._palette:
		var id: String = d["id"]
		var cost = int(types.get(id, {}).get("cost", 0))
		var b: Button = d["button"]
		var affordable = int(hud.sim.material) >= cost
		b.disabled = not affordable
		b.button_pressed = hud._build_type == id
		if d.icon != null:
			d.icon.modulate = Color.WHITE if affordable else Color(0.55,0.64,0.68)
		var nl: Label = d["name_label"]
		nl.add_theme_color_override("font_color", hud.C_ACCENT if hud._build_type == id else (hud.C_PAPER if affordable else hud.C_MUTED))

static func _update_action_panel(hud) -> void:
	# Any active modal (confirm / end / pause / legend) sits above the action
	# panel, so it must not draw over it.
	if not hud._ok() or hud._selected.x < 0 or hud._tower_at(hud._selected).is_empty() or hud._active_modal() != hud.MODAL_NONE:
		if hud._action_panel:
			hud._action_panel.visible = false
		return
	var t = hud._tower_at(hud._selected)
	var id = String(t.get("id", ""))
	var lvl = int(t.get("level", 1))
	hud._lbl_action_title.text = hud._type_name(id)

	var lines: Array[String] = []
	var info: Dictionary = hud._types().get(id, {})
	lines.append(String(info.get("description", "")))
	var host = t.get("host", Vector2i(-1, -1))
	var mods: Array = t.get("mods", [])
	if host is Vector2i and host.x >= 0:
		lines.append("Носитель: %s" % hud._type_name(hud._tower_at(host).get("id", "?")))
	# 1.1: a link is only worth a slot when the player knows what it DOES, so the
	# host panel names each connected modifier AND its effect on this tower. The
	# caption replaces the old bare name list — nothing is said twice.
	for m in mods:
		var mt = hud._tower_at(m)
		if mt.is_empty():
			continue            # stale cell (host sold) — never a ghost row
		var mid = String(mt.get("id", "?"))
		var eff = hud._mod_bonus_text(mid)
		if eff == "":
			# unknown modifier: fall back to its real catalogue line, then the name
			eff = String(hud._types().get(mid, {}).get("description", ""))
		if eff == "":
			lines.append("Связь: %s" % hud._type_name(mid))
		else:
			for ln in hud._link_row_lines(mid, eff):
				lines.append(ln)
	# Range and role share one row: the panel is height-bound, and a host with two
	# links must still show its stat rows without scrolling at 1152×648.
	var role = hud._role_of(id)
	if role != "":
		lines.append("Роль: %s · Дальность: %.1f" % [role, float(hud.sim.tower_range(hud._selected))])
	else:
		lines.append("Дальность: %.1f" % float(hud.sim.tower_range(hud._selected)))
	# 1.0.1: a manual modifier always advertises its concrete next step. 1.1 reads
	# the LIVE modifier list, so fire/electric (newly promoted) are covered and a
	# pure attacker is never told about connecting.
	var is_mod: bool = hud._is_modifier(id)
	var connected: bool = host is Vector2i and host.x >= 0
	if is_mod:
		if not connected:
			lines.append("Действие: нажмите «Соединить с…» и выберите соседнюю атаку.")
		else:
			lines.append("Действие: связано с носителем. Можно переподключить через «Соединить с…».")
	if t.has("bound"):
		lines.append("Проклятие оков")
	# Legacy HUD fixtures can expose upgrade rows without the talent system.
	var rows: Dictionary = hud._upgrade_rows(hud.sim)
	var has_talents: bool = hud.sim.has_method("talent_plan") and hud.sim.has_method("special_ready")
	if not rows.is_empty():
		if has_talents:
			if not hud.sim.ATTACKERS.has(id):
				lines.append("Поддержка комбо · нужен III уровень" if lvl < 3 else "Поддержка комбо готова")
		else:
			lines.append("За максимум ветки особого бонуса нет.")
		var capped = 0
		for row in rows.values():
			if int(row.get("target", 0)) > 0 and int(row.level) >= int(row.target):
				capped += 1
		if capped > 0 and not has_talents:
			lines.append("Условие выполнено для веток: %d из %d" % [capped, rows.size()])
	if has_talents and hud.Talents.DATA.has(id):
		var skill: Array = hud.Talents.DATA[id]
		var status_skill = hud.Talents.hint(id)
		if hud.sim.special_ready(hud._selected):
			var delay = maxf(t.get("skill_cd",0),t.get("combo_cd",0))
			status_skill = "🙂 готово" if delay <= 0 else "%.1f с" % delay
		lines.append("%s · %s" % [skill[0],status_skill])
		lines.append(skill[3])
	if t.get("combo_cd",0)>0 and hud.Combos.TABLE.has(t.get("last_combo","")):
		var formation_role = "Ведущая" if t.combo_lead==hud._selected else "Помощник"
		lines.append("%s · %s · %.1f с" % [formation_role,hud.Combos.TABLE[t.last_combo][0],t.combo_cd])
	var tooltip_text = "\n".join(lines)
	hud._lbl_action_info.text = hud._lore(id)
	hud._lbl_action_info.visible = true
	hud._lbl_action_info.mouse_filter = Control.MOUSE_FILTER_PASS
	hud._lbl_action_info.tooltip_text = tooltip_text
	hud._lbl_action_title.tooltip_text = tooltip_text

	# Upgrade control: per-stat rows when the sim exposes independent tracks,
	# otherwise the single legacy group button (fixed-geometry roles / M2 sims).
	var has_rows: bool = not rows.is_empty()
	hud._btn_learn.visible = false
	if hud.sim.has_method("talent_plan"):
		var plan: Dictionary = hud.sim.talent_plan(hud._selected)
		if not plan.is_empty():
			hud._btn_learn.visible = true
			hud._btn_learn.disabled = plan.cost > hud.sim.material
			hud._btn_learn.text = "%s · %d мат." % [hud.Talents.DATA[id][0],plan.cost]
			hud._btn_learn.tooltip_text = "Открыть способность. " + hud.Talents.DATA[id][3] if not hud._btn_learn.disabled else "Не хватает %d материи" % (plan.cost-hud.sim.material)
	hud._btn_upgrade.visible = not has_rows
	if not has_rows:
		var uc: int = int(hud.sim.upgrade_cost(hud._selected))
		hud._btn_upgrade.text = ("Улучшить · %d" % uc) if uc >= 0 else "Улучшить (макс.)"
		hud._btn_upgrade.disabled = uc < 0 or int(hud.sim.material) < uc
	hud._bind_stat_rows(rows)
	hud._lbl_stat_hint.hide()
	var sv: int = int(hud.sim.sell_value(hud._selected))
	hud._btn_sell.text = "Продать · +%d" % sv
	hud._btn_sell.disabled = sv < 0
	hud._btn_sell.tooltip_text = "Продать башню"
	if hud.sim.has_method("sell_error"):
		var sell_reason = String(hud.sim.sell_error(hud._selected))
		hud._btn_sell.disabled = sell_reason != ""
		if sell_reason != "":
			hud._btn_sell.tooltip_text = sell_reason
	# 1.1: the connection controls belong to actual modifiers only.
	hud._btn_connect.visible = is_mod
	hud._btn_detach.visible = is_mod and connected
	if hud._btn_connect != null:
		var attach_blocked: bool = hud.sim.has_method("attach_allowed") and not bool(hud.sim.attach_allowed())
		hud._btn_connect.disabled = attach_blocked
		hud._btn_connect.tooltip_text = "Разобщение: подключение модификаторов запрещено" if attach_blocked else "Подключить модификатор к носителю"
	# M6 target priority: only when the sim exposes the API; the button shows the mode.
	if hud._btn_priority:
		var has_prio: bool = hud.sim.has_method("set_target_priority") and hud.sim.has_method("target_priority")
		hud._btn_priority.visible = has_prio
		if has_prio:
			var mode = int(hud.sim.target_priority(hud._selected))
			hud._btn_priority.text = "Цель · " + ["У корня","Первый","Слабейший","Сильнейший"][mode]
			hud._btn_priority.tooltip_text = hud._priority_name(mode)

	hud._update_recipe_section(id)

	hud._action_panel.visible = hud._attach_src.x < 0
	hud._position_action_panel()
