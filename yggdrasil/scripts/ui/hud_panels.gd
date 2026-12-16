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
	var rows: Dictionary = hud._upgrade_rows(hud.sim)
	hud._lbl_action_info.text = "Проклятие оков" if t.has("bound") else ""
	hud._lbl_action_info.visible = t.has("bound")
	hud._lbl_action_title.tooltip_text = "\n".join(lines)

	# Upgrade control: per-stat rows when the sim exposes independent tracks,
	# otherwise the single legacy group button (fixed-geometry roles / M2 sims).
	var has_rows: bool = not rows.is_empty()
	hud._btn_learn.visible = false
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
