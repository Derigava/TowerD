extends RefCounted

static func _do_upgrade(hud) -> void:
	if not hud._ok() or hud._selected.x < 0:
		return
	if hud.sim.upgrade(hud._selected):
		hud.set_notice("Улучшено до ур. %d" % int(hud.sim.towers.get(hud._selected, {}).get("level", 1)))
		hud._sfx("tower_upgrade")
	else:
		hud.set_notice(String(hud.sim.last_error) if String(hud.sim.last_error) != "" else "Улучшение недоступно")
		hud._sfx("ui_error")
	hud._update_action_panel()
	hud.queue_redraw()

# ------------------------------------------------- per-stat upgrade tracks (1.1)
## The sim's independent upgrade rows for a cell, or {} when the sim predates the
## 1.1 contract (no upgrade_tracks) — the HUD then keeps its single group button.
static func _upgrade_rows(hud, s) -> Dictionary:
	if s == null or not is_instance_valid(s) or not s.has_method("upgrade_tracks"):
		return {}
	var rows = s.upgrade_tracks(hud._selected)
	if rows is Dictionary:
		return rows
	return {}

## One per-stat row's caption: effect, current level, the value the row has and the
## one a purchase grants, then the price or the threshold. Every number comes from
## the sim's row (current/next/unit): the HUD never recomputes a formula, so the
## forecast cannot drift from the fight. A row without those fields keeps the old
## caption, and at the row maximum the sim omits `next`, so no arrow is drawn.
static func _stat_row_text(hud, st: String, row: Dictionary) -> String:
	var label = hud._stat_label(st)
	var lvl: int = int(row.get("level", 1))
	var target: int = int(row.get("target", 0))
	var cost: int = int(row.get("cost", -1))
	var head = "%s · ур. %d/%d" % [label, lvl, target] if target > 0 else "%s · ур. %d" % [label, lvl]
	var preview = hud._stat_preview_text(row)
	if preview != "":
		head += " · " + preview
	if cost < 0:
		return head + " · порог достигнут"
	return head + " · %d" % cost

## «4 → 6 урона» — the magnitude the row has and the one the next level grants, in
## the unit the sim reported. No current/next means the mechanic has no honest
## number here (a beam's interval, an aura strength), so nothing is printed; at the
## maximum only the current value remains, without an arrow.
static func _stat_preview_text(hud, row: Dictionary) -> String:
	var cur = row.get("current")
	if typeof(cur) != TYPE_INT and typeof(cur) != TYPE_FLOAT:
		return ""
	var unit = hud._stat_unit_caption(String(row.get("unit", "")))
	var text = hud._stat_value_text(float(cur))
	var nxt = row.get("next")
	if typeof(nxt) == TYPE_INT or typeof(nxt) == TYPE_FLOAT:
		text += " → " + hud._stat_value_text(float(nxt))
	return text + unit

## Russian suffix for the sim's unit, so «4 → 6 урона» reads as a quantity and not
## as a bare unit label. Unknown units stay as given — never silently dropped.
static func _stat_unit_caption(hud, unit: String) -> String:
	match unit:
		"":
			return ""
		"урон":
			return " урона"
	return " " + unit

## A row magnitude for the button caption: integers without a fraction, otherwise
## up to two decimals with a Russian comma and no trailing zeros (4 → 6, 2,5 → 2,88).
static func _stat_value_text(hud, v: float) -> String:
	var rounded = roundf(v)
	if absf(v - rounded) < 0.0005:
		return str(int(rounded))
	var s = "%.2f" % v
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", ",")

## True when the live sim role list (not a hard-coded 1.0.1 one) calls this id a
## modifier — so a newly-promoted modifier (fire/electric, 1.1) is recognised and
## the connection controls are never shown for a non-modifier.
static func _is_modifier(hud, id: String) -> bool:
	return hud._role_ids("MODIFIERS").has(id)

## One link's caption, wrapped at a word boundary when it would not fit a readable
## panel line. The continuation line does NOT repeat the «Связь» prefix, so the
## panel still shows exactly one link row (the effect is wrapped, never cloned).
static func _link_row_lines(hud, mid: String, eff: String) -> Array[String]:
	var prefix = "Связь «%s»: " % hud._type_name(mid)
	var out: Array[String] = []
	var rest = eff
	while prefix.length() + rest.length() > hud.LINK_LINE_MAX:
		var cut = rest.rfind(" ", hud.LINK_LINE_MAX - prefix.length())
		if cut <= 0:
			break
		out.append(prefix + rest.substr(0, cut))
		rest = rest.substr(cut + 1).strip_edges()
		prefix = ""
	if rest != "":
		out.append(prefix + rest)
	return out

## What a CONNECTED modifier adds to its host, in one short Russian row. Wording
## follows the live mechanics of scripts/m2/tower_effects.gd: on-hit statuses
## (poison pool with a rate-limited burst on an already poisoned target, frost mark
## consumed by the next hit, burning, charge, curse), the expander's range bonus and
## the link's damage transfer. Deliberately no numbers — the tuning is an experiment
## (docs/planning/merge.md §Границы) — and no copy of the catalogue blurb, so the
## host panel never repeats itself.
static func _mod_bonus_text(hud, id: String) -> String:
	match id:
		"poison":
			return "повторные удары по отравленной цели дают доп. урон с ограничением частоты"
		"cold":
			return "обморожение усиливает следующее попадание"
		"expander":
			return "радиус атаки увеличен"
		"fire":
			return "попадания поджигают цель"
		"electric":
			return "попадания заряжают цель"
		"curse":
			return "проклятие повторяет часть урона через секунду"
		"link":
			return "часть урона переходит другим врагам"
	return ""

## Tallest size the action panel may take inside the play band (below the KPI
## bars, above the palette). The top PAD is not reserved: _position_action_panel
## already starts the panel below the top bar, so the panel may use the full
## distance down to the palette edge. Used by _fit_action_panel().
static func _action_panel_band_height(hud) -> float:
	return hud._H - hud.PALETTE_H - hud.PAD - (hud.TOPBAR_H + hud.WAVE_STRIP_H)

## Keep the action panel inside the play band. On a tall screen the middle block
## shows in full; on a short one (960×540) it is capped and scrolls, so the
## pinned footer and the connection controls stay reachable instead of the panel
## sliding off the top edge. Presentation only — never the sim.
static func _fit_action_panel(hud) -> void:
	if not hud._action_panel or not hud._scroll_body:
		return
	var vbox = hud._scroll_body.get_parent() as VBoxContainer
	var body = hud._scroll_body.get_child(0) as Control
	if vbox == null or body == null:
		return
	var max_h = _action_panel_band_height(hud)
	var sep = float(vbox.get_theme_constant("separation"))
	var frame = float(hud._action_panel.get_theme_stylebox("panel").get_minimum_size().y)
	# Fixed rows: the header (title + drag handle) and the pinned footer. Only the
	# middle block gives way, so the controls that decide the match never move.
	var fixed = 0.0
	var fixed_gaps = 0
	for c in vbox.get_children():
		var ctl = c as Control
		if ctl == null or not ctl.visible or ctl == hud._scroll_body:
			continue
		fixed += ctl.get_combined_minimum_size().y
		fixed_gaps += 1
	var budget = max_h - frame - fixed - sep * float(fixed_gaps)
	# Natural height of the middle block: info text + stat rows + priority + recipe.
	var body_sep = sep
	if body is VBoxContainer:
		body_sep = float((body as VBoxContainer).get_theme_constant("separation"))
	var natural = 0.0
	var body_rows = 0
	for c in body.get_children():
		var bctl = c as Control
		if bctl == null or not bctl.visible:
			continue
		natural += bctl.get_combined_minimum_size().y
		body_rows += 1
	natural += body_sep * float(maxi(body_rows - 1, 0))
	# AUTO leaves the block at its natural height; the custom minimum is what turns
	# it into a scroll area when the play band is too short for it.
	hud._scroll_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	hud._scroll_body.custom_minimum_size.y = minf(natural, maxf(24.0, budget))
	hud._action_panel.reset_size()

static func _learn_talent(hud) -> void:
	if not hud._ok() or not hud.sim.towers.has(hud._selected):
		return
	if hud.sim.learn_talent(hud._selected):
		hud._sfx("tower_upgrade")
		hud.set_notice("Открыто · " + hud.Talents.DATA[hud.sim.towers[hud._selected].id][0])
	else:
		hud.set_notice(hud.sim.last_error)
	hud.refresh()

static func _do_upgrade_stat(hud, st: String) -> void:
	if not hud._ok() or hud._selected.x < 0 or not hud.sim.has_method("upgrade_stat"):
		return
	if bool(hud.sim.upgrade_stat(hud._selected, st)):
		var row: Dictionary = hud._upgrade_rows(hud.sim).get(st, {})
		hud.set_notice("%s: ур. %d" % [hud._stat_label(st), int(row.get("level", 1))])
		hud._sfx("tower_upgrade")
	else:
		var le = String(hud.sim.last_error)
		hud.set_notice(le if le != "" else "Улучшение недоступно")
		hud._sfx("ui_error")
	hud._update_action_panel()
	hud.queue_redraw()

static func _do_sell(hud) -> void:
	if not hud._ok() or hud._selected.x < 0:
		return
	var refund: int = hud.sim.sell_value(hud._selected)
	if hud.sim.sell(hud._selected):
		hud.set_notice("Продано, возвращено %d материи" % refund)
		hud._sfx("tower_sell")
		hud._clear_selection()
	else:
		hud.set_notice(String(hud.sim.last_error))
		hud._sfx("ui_error")
	hud.queue_redraw()

static func _start_attach(hud) -> void:
	if not hud._ok() or hud._selected.x < 0:
		return
	hud._attach_src = hud._selected
	hud._action_panel.visible = false
	hud.set_notice("Соединение: выберите башню-носитель")
	hud.queue_redraw()

static func _confirm_attach(hud, host: Vector2i) -> void:
	if not hud._ok():
		hud._clear_selection()
		return
	if hud._tower_at(host).is_empty():
		hud.set_notice("Нужна башня-носитель")
		return
	var src = hud._attach_src
	var err = String(hud.sim.attach_error(src, host))
	if err != "":
		hud.set_notice("Нельзя соединить: " + err)
		hud._attach_src = Vector2i(-1, -1)
		hud.queue_redraw()
		return
	if hud.sim.attach(src, host):
		hud.set_notice("Соединено: %s → %s" % [hud._type_name(hud._tower_at(src).get("id", "")), hud._type_name(hud._tower_at(host).get("id", ""))])
		hud._sfx("link_connect")
		hud._selected = host
	else:
		hud.set_notice(String(hud.sim.last_error) if String(hud.sim.last_error) != "" else "Соединение невозможно")
	hud._attach_src = Vector2i(-1, -1)
	hud._update_action_panel()
	hud.queue_redraw()

static func _do_detach(hud) -> void:
	if not hud._ok() or hud._selected.x < 0:
		return
	if hud.sim.detach(hud._selected):
		hud.set_notice("Соединение удалено")
	else:
		hud.set_notice(String(hud.sim.last_error))
	hud._update_action_panel()
	hud.queue_redraw()

## M6: cycle the selected tower's target priority through the four modes.
static func _cycle_priority(hud) -> void:
	if not hud._ok() or hud._selected.x < 0:
		return
	if not (hud.sim.has_method("set_target_priority") and hud.sim.has_method("target_priority")):
		return
	var next_mode: int = (int(hud.sim.target_priority(hud._selected)) + 1) % 4
	if bool(hud.sim.set_target_priority(hud._selected, next_mode)):
		hud.set_notice("Приоритет: %s" % hud._priority_name(next_mode))
	hud._sfx("ui_click")
	hud._update_action_panel()
	hud.queue_redraw()

## Russian name of a priority mode id (falls back to the mode number).
static func _priority_name(hud, mode: int) -> String:
	# The four names are stable (GDD §9.3 / sim.TARGET_PRIORITIES); prefer the sim's
	# own table when readable, otherwise the fixed Russian labels.
	if hud.sim != null:
		var prios: Variant = hud.sim.get("TARGET_PRIORITIES") if hud.sim.get("TARGET_PRIORITIES") != null else []
		if prios is Array and mode >= 0 and mode < (prios as Array).size() and ((prios as Array)[mode] is Dictionary):
			return String((prios as Array)[mode].get("name", str(mode)))
	return ["Ближайший к Иггдрасилю", "Первый вошедший", "Минимальное здоровье", "Максимальное здоровье"][clampi(mode, 0, 3)]

static func _do_toggle_recipe(hud) -> void:
	if not hud._ok() or hud._selected.x < 0:
		return
	if not hud.sim.has_method("toggle_recipe"):
		hud.set_notice("Рецепты недоступны")
		return
	if hud.sim.toggle_recipe(hud._selected):
		hud.set_notice("Рецепт «%s» активирован" % hud._recipe_name())
		hud._sfx("recipe_activate")
	else:
		var le = String(hud.sim.last_error)
		hud.set_notice(le if le != "" else "Рецепт «%s» отключён" % hud._recipe_name())
	hud._update_action_panel()
	hud.queue_redraw()

## Fill the per-stat upgrade buttons from the sim's track rows (1.1). A stat with
## no row is hidden, so a non-attacking role never shows a deceptive parameter.
static func _bind_stat_rows(hud, rows: Dictionary) -> void:
	for st in hud.STAT_ORDER:
		if not hud._stat_buttons.has(st):
			continue
		var b: Button = hud._stat_buttons[st]
		if not rows.has(st):
			b.visible = false
			continue
		var row: Dictionary = rows[st]
		b.visible = true
		b.text = hud._stat_label(st)
		var price = b.get_node("Price") as Label
		price.text = "%d мат." % row.cost if row.cost>=0 else ("✕" if bool(row.get("locked", false)) else "✓")
		price.modulate = Color.WHITE if row.cost<=hud.sim.material else hud.C_ENEMY
		var cost: int = int(row.get("cost", -1))
		b.disabled = cost < 0 or int(hud.sim.material) < cost
		b.tooltip_text = hud._stat_row_text(st,row)
		if bool(row.get("locked", false)):
			b.tooltip_text = String(row.get("reason", "Параметр закрыт веригой"))
		if cost > hud.sim.material:
			b.tooltip_text += "\nНе хватает %d материи" % (cost-hud.sim.material)
		b.add_theme_color_override("font_disabled_color", hud.C_TURQ if cost < 0 else hud.C_MUTED)

static func _update_recipe_section(hud, id: String) -> void:
	if not hud._lbl_recipe or not hud._btn_recipe:
		return
	if not (hud._ok() and hud.sim.has_method("recipe_cells") and hud.sim.has_method("recipe_active")):
		hud._lbl_recipe.visible = false
		hud._btn_recipe.visible = false
		return
	var active: bool = bool(hud.sim.recipe_active(hud._selected))
	var cells: Array = hud.sim.recipe_cells(hud._selected)
	# The recipe is led by the seeds tower: toggle_recipe is only usable at the
	# leader (§6.2), so a member that belongs to a recipe gets the indication but
	# never a dead-end button. 1.0.1 adds a CONCRETE diagnosis on the leader: the
	# missing towers/levels/adjacency are named, not just "unavailable".
	hud._lbl_recipe.tooltip_text = ""
	var is_leader = id == "seeds"
	if active and is_leader:
		hud._lbl_recipe.text = "Рецепт «%s»: активен" % hud._recipe_name()
		hud._lbl_recipe.visible = true
		hud._btn_recipe.text = "Отключить рецепт"
		hud._btn_recipe.visible = true
	elif active:
		hud._lbl_recipe.text = "«%s» · Семена" % hud._recipe_name()
		hud._lbl_recipe.visible = true
		hud._btn_recipe.visible = false
	elif is_leader:
		var diag = hud._recipe_diagnosis(hud._selected)
		hud._lbl_recipe.tooltip_text = String(diag["text"])
		if bool(diag["can_activate"]):
			hud._lbl_recipe.text = hud._recipe_name()
			hud._lbl_recipe.visible = true
			hud._btn_recipe.text = "Активировать рецепт"
			hud._btn_recipe.visible = true
		else:
			hud._lbl_recipe.visible = false
			hud._lbl_action_info.tooltip_text += "\n" + String(diag["text"])
			hud._btn_recipe.visible = false
	elif not cells.is_empty():
		hud._lbl_recipe.text = "«%s» · Семена" % hud._recipe_name()
		hud._lbl_recipe.visible = true
		hud._btn_recipe.visible = false
	else:
		hud._lbl_recipe.visible = false
		hud._btn_recipe.visible = false

## Concrete «Корни-сборщики» guidance for a seeds leader (1.0.1): names the
## missing towers / levels / adjacency. Presentation-only and tolerant of a sim
## that lacks the recipe API (falls back to "unavailable").
static func _recipe_diagnosis(hud, leader: Vector2i) -> Dictionary:
	var cells: Array = []
	if hud._ok() and hud.sim.has_method("recipe_cells"):
		cells = hud.sim.recipe_cells(leader)
	var can: bool = cells.size() == 3
	var missing: Array[String] = []
	var lt = hud._tower_at(leader)
	if lt.is_empty() or String(lt.get("id", "")) != "seeds":
		missing.append("лидер «Семена»")
	elif int(lt.get("level", 1)) < 3:
		missing.append("Семена до III уровня")
	if not hud._member_near(leader, "roots"):
		missing.append("Корни III рядом")
	if not hud._member_near(leader, "collector"):
		missing.append("Сборщик III рядом")
	var text: String
	if can:
		text = "Лидер — «Семена». «Корни» и «Сборщик» III уровня связаны соседством."
	else:
		text = "Лидер — «Семена». Не хватает: " + ", ".join(missing) + ". Нужны III уровень и соседство."
	return {"can_activate": can, "missing": missing, "text": text}

## True when a level-III member of `id` is reachable from `leader` through the
## member-only 8-neighbourhood graph (mirrors board_rules locality, read-only).
static func _member_near(hud, leader: Vector2i, id: String) -> bool:
	for cell in hud._recipe_component(leader):
		if String(hud._tower_at(cell).get("id", "")) == id:
			return true
	return false

static func _recipe_component(hud, leader: Vector2i) -> Array:
	var out: Array = []
	if not hud._ok() or hud._tower_at(leader).is_empty():
		return out
	var seen = {leader: true}
	var queue: Array = [leader]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		out.append(cur)
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var nb = Vector2i(cur.x + dx, cur.y + dy)
				if seen.has(nb):
					continue
				var t = hud._tower_at(nb)
				if t.is_empty():
					continue
				if int(t.get("level", 1)) < 3:
					continue
				if not ["seeds", "roots", "collector"].has(String(t.get("id", ""))):
					continue
				seen[nb] = true
				queue.append(nb)
	return out

static func _avoid_notice_overlap(hud) -> void:
	if not hud._notice_panel or not hud._notice_panel.visible or not hud._action_panel.visible:
		return
	var panel = hud._action_panel.get_rect().grow(8)
	var notice = hud._notice_panel.get_rect()
	if panel.intersects(notice):
		hud._notice_panel.position.x = panel.end.x if panel.end.x+notice.size.x+hud.PAD <= hud._W else maxf(hud.PAD,panel.position.x-notice.size.x)

static func _position_action_panel(hud) -> void:
	if not hud._action_panel or not hud._action_panel.visible or hud._selected.x < 0:
		return
	_fit_action_panel(hud)
	hud._action_panel.reset_size()
	# a user-moved panel keeps its stored position (clamped), surviving refresh()
	if hud._panel_dragged:
		hud._panel_pos = hud._clamp_panel_pos(hud._panel_pos)
		hud._action_panel.position = hud._panel_pos
		_avoid_notice_overlap(hud)
		return
	hud._fit_inspector_view()
	var x = hud._W-hud.PAD-hud._action_panel.size.x
	if not is_equal_approx(hud._view_zoom,1.0) and hud._cell_center(hud._selected).x > x-hud._cell:
		x = hud.PAD
	hud._action_panel.position = hud._clamp_panel_pos(Vector2(x,hud._board_viewport().get_center().y-hud._action_panel.size.y*0.5))
	_avoid_notice_overlap(hud)

## Keep the panel inside the play band: below the KPI bars, above the palette.
static func _clamp_panel_pos(hud, p: Vector2) -> Vector2:
	if not hud._action_panel:
		return p
	var pw = hud._action_panel.size.x
	var ph = hud._action_panel.size.y
	var top = hud.TOPBAR_H + hud.WAVE_STRIP_H + hud.PAD
	var bottom = hud._H - hud.PALETTE_H - ph - hud.PAD
	var x = clampf(p.x, hud.PAD, maxf(hud.PAD, hud._W - pw - hud.PAD))
	var y = clampf(p.y, top, maxf(top, bottom))
	return Vector2(x, y)

## The panel's explicit handle: a deliberate grab moves the window; the panel
## body never moves it, so a stray touch on a button cannot displace it.
static func _on_panel_handle_gui(hud, ev: InputEvent) -> void:
	if not hud._action_panel or not hud._action_panel.visible:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			hud._panel_drag_active = true
			hud._panel_dragged = true
			hud._fit_inspector_view()
			hud._panel_pos = hud._action_panel.position
			hud._panel_drag_grab = hud._pal_gui_pos(hud._panel_handle, ev.position) - hud._panel_pos
		else:
			hud._panel_drag_active = false
		hud._panel_handle.accept_event()
		return
	if ev is InputEventMouseMotion and hud._panel_drag_active:
		var p = hud._pal_gui_pos(hud._panel_handle, ev.position)
		hud._panel_pos = hud._clamp_panel_pos(p - hud._panel_drag_grab)
		hud._action_panel.position = hud._panel_pos
		hud._panel_handle.accept_event()
		hud.queue_redraw()
