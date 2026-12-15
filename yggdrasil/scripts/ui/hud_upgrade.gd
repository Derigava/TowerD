extends RefCounted
# generated module: hud_upgrade.gd

static func _do_upgrade(_hudr) -> void:
	if not _hudr._ok() or _hudr._selected.x < 0:
		return
	if _hudr.sim.upgrade(_hudr._selected):
		_hudr.set_notice("Улучшено до ур. %d" % int(_hudr.sim.towers.get(_hudr._selected, {}).get("level", 1)))
		_hudr._sfx("tower_upgrade")
	else:
		_hudr.set_notice(String(_hudr.sim.last_error) if String(_hudr.sim.last_error) != "" else "Улучшение недоступно")
		_hudr._sfx("ui_error")
	_hudr._update_action_panel()
	_hudr.queue_redraw()



# ------------------------------------------------- per-stat upgrade tracks (1.1)
## The sim's independent upgrade rows for a cell, or {} when the sim predates the
## 1.1 contract (no upgrade_tracks) — the HUD then keeps its single group button.
static func _upgrade_rows(_hudr, s) -> Dictionary:
	if s == null or not is_instance_valid(s) or not s.has_method("upgrade_tracks"):
		return {}
	var rows = s.upgrade_tracks(_hudr._selected)
	if rows is Dictionary:
		return rows
	return {}



## One per-stat row's caption: effect, current level, the value the row has and the
## one a purchase grants, then the price or the threshold. Every number comes from
## the sim's row (current/next/unit): the HUD never recomputes a formula, so the
## forecast cannot drift from the fight. A row without those fields keeps the old
## caption, and at the row maximum the sim omits `next`, so no arrow is drawn.
static func _stat_row_text(_hudr, st: String, row: Dictionary) -> String:
	var label = _hudr._stat_label(st)
	var lvl: int = int(row.get("level", 1))
	var target: int = int(row.get("target", 0))
	var cost: int = int(row.get("cost", -1))
	var head = "%s · ур. %d/%d" % [label, lvl, target] if target > 0 else "%s · ур. %d" % [label, lvl]
	var preview = _hudr._stat_preview_text(row)
	if preview != "":
		head += " · " + preview
	if cost < 0:
		return head + " · порог достигнут"
	return head + " · %d" % cost



## «4 → 6 урона» — the magnitude the row has and the one the next level grants, in
## the unit the sim reported. No current/next means the mechanic has no honest
## number here (a beam's interval, an aura strength), so nothing is printed; at the
## maximum only the current value remains, without an arrow.
static func _stat_preview_text(_hudr, row: Dictionary) -> String:
	var cur = row.get("current")
	if typeof(cur) != TYPE_INT and typeof(cur) != TYPE_FLOAT:
		return ""
	var unit = _hudr._stat_unit_caption(String(row.get("unit", "")))
	var text = _hudr._stat_value_text(float(cur))
	var nxt = row.get("next")
	if typeof(nxt) == TYPE_INT or typeof(nxt) == TYPE_FLOAT:
		text += " → " + _hudr._stat_value_text(float(nxt))
	return text + unit



## Russian suffix for the sim's unit, so «4 → 6 урона» reads as a quantity and not
## as a bare unit label. Unknown units stay as given — never silently dropped.
static func _stat_unit_caption(_hudr, unit: String) -> String:
	match unit:
		"":
			return ""
		"урон":
			return " урона"
	return " " + unit



## A row magnitude for the button caption: integers without a fraction, otherwise
## up to two decimals with a Russian comma and no trailing zeros (4 → 6, 2,5 → 2,88).
static func _stat_value_text(_hudr, v: float) -> String:
	var rounded = roundf(v)
	if absf(v - rounded) < 0.0005:
		return str(int(rounded))
	var s = "%.2f" % v
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", ",")



## True when the live sim role list (not a hard-coded 1.0.1 one) calls this id a
## modifier — so a newly-promoted modifier (fire/electric, 1.1) is recognised and
## the connection controls are never shown for a non-modifier.
static func _is_modifier(_hudr, id: String) -> bool:
	return _hudr._role_ids("MODIFIERS").has(id)



## One link's caption, wrapped at a word boundary when it would not fit a readable
## panel line. The continuation line does NOT repeat the «Связь» prefix, so the
## panel still shows exactly one link row (the effect is wrapped, never cloned).
static func _link_row_lines(_hudr, mid: String, eff: String) -> Array[String]:
	var prefix = "Связь «%s»: " % _hudr._type_name(mid)
	var out: Array[String] = []
	var rest = eff
	while prefix.length() + rest.length() > _hudr.LINK_LINE_MAX:
		var cut = rest.rfind(" ", _hudr.LINK_LINE_MAX - prefix.length())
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
static func _mod_bonus_text(_hudr, id: String) -> String:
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
static func _action_panel_band_height(_hudr) -> float:
	return _hudr._H - _hudr.PALETTE_H - _hudr.PAD - (_hudr.TOPBAR_H + _hudr.WAVE_STRIP_H)



## Keep the action panel inside the play band. On a tall screen the middle block
## shows in full; on a short one (960×540) it is capped and scrolls, so the
## pinned footer and the connection controls stay reachable instead of the panel
## sliding off the top edge. Presentation only — never the sim.
static func _fit_action_panel(_hudr) -> void:
	if not _hudr._action_panel or not _hudr._scroll_body:
		return
	var vbox = _hudr._scroll_body.get_parent() as VBoxContainer
	var body = _hudr._scroll_body.get_child(0) as Control
	if vbox == null or body == null:
		return
	var max_h = _hudr._action_panel_band_height()
	var sep = float(vbox.get_theme_constant("separation"))
	var frame = float(_hudr._action_panel.get_theme_stylebox("panel").get_minimum_size().y)
	# Fixed rows: the header (title + drag handle) and the pinned footer. Only the
	# middle block gives way, so the controls that decide the match never move.
	var fixed = 0.0
	var fixed_gaps = 0
	for c in vbox.get_children():
		var ctl = c as Control
		if ctl == null or not ctl.visible or ctl == _hudr._scroll_body:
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
	_hudr._scroll_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_hudr._scroll_body.custom_minimum_size.y = minf(natural, maxf(24.0, budget))
	_hudr._action_panel.reset_size()

static func _learn_talent(_hudr) -> void:
	if not _hudr._ok() or not _hudr.sim.towers.has(_hudr._selected):
		return
	if _hudr.sim.learn_talent(_hudr._selected):
		_hudr._sfx("tower_upgrade")
		_hudr.set_notice("Открыто · " + _hudr.Talents.DATA[_hudr.sim.towers[_hudr._selected].id][0])
	else:
		_hudr.set_notice(_hudr.sim.last_error)
	_hudr.refresh()

static func _do_upgrade_stat(_hudr, st: String) -> void:
	if not _hudr._ok() or _hudr._selected.x < 0 or not _hudr.sim.has_method("upgrade_stat"):
		return
	if bool(_hudr.sim.upgrade_stat(_hudr._selected, st)):
		var row: Dictionary = _hudr._upgrade_rows(_hudr.sim).get(st, {})
		_hudr.set_notice("%s: ур. %d" % [_hudr._stat_label(st), int(row.get("level", 1))])
		_hudr._sfx("tower_upgrade")
	else:
		var le = String(_hudr.sim.last_error)
		_hudr.set_notice(le if le != "" else "Улучшение недоступно")
		_hudr._sfx("ui_error")
	_hudr._update_action_panel()
	_hudr.queue_redraw()

static func _do_sell(_hudr) -> void:
	if not _hudr._ok() or _hudr._selected.x < 0:
		return
	var refund: int = _hudr.sim.sell_value(_hudr._selected)
	if _hudr.sim.sell(_hudr._selected):
		_hudr.set_notice("Продано, возвращено %d материи" % refund)
		_hudr._sfx("tower_sell")
		_hudr._clear_selection()
	else:
		_hudr.set_notice(String(_hudr.sim.last_error))
		_hudr._sfx("ui_error")
	_hudr.queue_redraw()

static func _start_attach(_hudr) -> void:
	if not _hudr._ok() or _hudr._selected.x < 0:
		return
	_hudr._attach_src = _hudr._selected
	_hudr._action_panel.visible = false
	_hudr.set_notice("Соединение: выберите башню-носитель")
	_hudr.queue_redraw()

static func _confirm_attach(_hudr, host: Vector2i) -> void:
	if not _hudr._ok():
		_hudr._clear_selection()
		return
	if _hudr._tower_at(host).is_empty():
		_hudr.set_notice("Нужна башня-носитель")
		return
	var src = _hudr._attach_src
	var err = String(_hudr.sim.attach_error(src, host))
	if err != "":
		_hudr.set_notice("Нельзя соединить: " + err)
		_hudr._attach_src = Vector2i(-1, -1)
		_hudr.queue_redraw()
		return
	if _hudr.sim.attach(src, host):
		_hudr.set_notice("Соединено: %s → %s" % [_hudr._type_name(_hudr._tower_at(src).get("id", "")), _hudr._type_name(_hudr._tower_at(host).get("id", ""))])
		_hudr._sfx("link_connect")
		_hudr._selected = host
	else:
		_hudr.set_notice(String(_hudr.sim.last_error) if String(_hudr.sim.last_error) != "" else "Соединение невозможно")
	_hudr._attach_src = Vector2i(-1, -1)
	_hudr._update_action_panel()
	_hudr.queue_redraw()

static func _do_detach(_hudr) -> void:
	if not _hudr._ok() or _hudr._selected.x < 0:
		return
	if _hudr.sim.detach(_hudr._selected):
		_hudr.set_notice("Соединение удалено")
	else:
		_hudr.set_notice(String(_hudr.sim.last_error))
	_hudr._update_action_panel()
	_hudr.queue_redraw()



## M6: cycle the selected tower's target priority through the four modes.
static func _cycle_priority(_hudr) -> void:
	if not _hudr._ok() or _hudr._selected.x < 0:
		return
	if not (_hudr.sim.has_method("set_target_priority") and _hudr.sim.has_method("target_priority")):
		return
	var next_mode: int = (int(_hudr.sim.target_priority(_hudr._selected)) + 1) % 4
	if bool(_hudr.sim.set_target_priority(_hudr._selected, next_mode)):
		_hudr.set_notice("Приоритет: %s" % _hudr._priority_name(next_mode))
	_hudr._sfx("ui_click")
	_hudr._update_action_panel()
	_hudr.queue_redraw()



## Russian name of a priority mode id (falls back to the mode number).
static func _priority_name(_hudr, mode: int) -> String:
	# The four names are stable (GDD §9.3 / sim.TARGET_PRIORITIES); prefer the sim's
	# own table when readable, otherwise the fixed Russian labels.
	if _hudr.sim != null:
		var prios: Variant = _hudr.sim.get("TARGET_PRIORITIES") if _hudr.sim.get("TARGET_PRIORITIES") != null else []
		if prios is Array and mode >= 0 and mode < (prios as Array).size() and ((prios as Array)[mode] is Dictionary):
			return String((prios as Array)[mode].get("name", str(mode)))
	return ["Ближайший к Иггдрасилю", "Первый вошедший", "Минимальное здоровье", "Максимальное здоровье"][clampi(mode, 0, 3)]

static func _do_toggle_recipe(_hudr) -> void:
	if not _hudr._ok() or _hudr._selected.x < 0:
		return
	if not _hudr.sim.has_method("toggle_recipe"):
		_hudr.set_notice("Рецепты недоступны")
		return
	if _hudr.sim.toggle_recipe(_hudr._selected):
		_hudr.set_notice("Рецепт «%s» активирован" % _hudr._recipe_name())
		_hudr._sfx("recipe_activate")
	else:
		var le = String(_hudr.sim.last_error)
		_hudr.set_notice(le if le != "" else "Рецепт «%s» отключён" % _hudr._recipe_name())
	_hudr._update_action_panel()
	_hudr.queue_redraw()

## Fill the per-stat upgrade buttons from the sim's track rows (1.1). A stat with
## no row is hidden, so a non-attacking role never shows a deceptive parameter.
static func _bind_stat_rows(_hudr, rows: Dictionary) -> void:
	for st in _hudr.STAT_ORDER:
		if not _hudr._stat_buttons.has(st):
			continue
		var b: Button = _hudr._stat_buttons[st]
		if not rows.has(st):
			b.visible = false
			continue
		var row: Dictionary = rows[st]
		b.visible = true
		b.text = _hudr._stat_label(st)
		var price = b.get_node("Price") as Label
		price.text = "%d мат." % row.cost if row.cost>=0 else ("✕" if bool(row.get("locked", false)) else "✓")
		price.modulate = Color.WHITE if row.cost<=_hudr.sim.material else _hudr.C_ENEMY
		var cost: int = int(row.get("cost", -1))
		b.disabled = cost < 0 or int(_hudr.sim.material) < cost
		b.tooltip_text = _hudr._stat_row_text(st,row)
		if bool(row.get("locked", false)):
			b.tooltip_text = String(row.get("reason", "Параметр закрыт веригой"))
		if cost > _hudr.sim.material:
			b.tooltip_text += "\nНе хватает %d материи" % (cost-_hudr.sim.material)
		b.add_theme_color_override("font_disabled_color", _hudr.C_TURQ if cost < 0 else _hudr.C_MUTED)

static func _update_recipe_section(_hudr, id: String) -> void:
	if not _hudr._lbl_recipe or not _hudr._btn_recipe:
		return
	if not (_hudr._ok() and _hudr.sim.has_method("recipe_cells") and _hudr.sim.has_method("recipe_active")):
		_hudr._lbl_recipe.visible = false
		_hudr._btn_recipe.visible = false
		return
	var active: bool = bool(_hudr.sim.recipe_active(_hudr._selected))
	var cells: Array = _hudr.sim.recipe_cells(_hudr._selected)
	# The recipe is led by the seeds tower: toggle_recipe is only usable at the
	# leader (§6.2), so a member that belongs to a recipe gets the indication but
	# never a dead-end button. 1.0.1 adds a CONCRETE diagnosis on the leader: the
	# missing towers/levels/adjacency are named, not just "unavailable".
	_hudr._lbl_recipe.tooltip_text = ""
	var is_leader = id == "seeds"
	if active and is_leader:
		_hudr._lbl_recipe.text = "Рецепт «%s»: активен" % _hudr._recipe_name()
		_hudr._lbl_recipe.visible = true
		_hudr._btn_recipe.text = "Отключить рецепт"
		_hudr._btn_recipe.visible = true
	elif active:
		_hudr._lbl_recipe.text = "«%s» · Семена" % _hudr._recipe_name()
		_hudr._lbl_recipe.visible = true
		_hudr._btn_recipe.visible = false
	elif is_leader:
		var diag = _hudr._recipe_diagnosis(_hudr._selected)
		_hudr._lbl_recipe.tooltip_text = String(diag["text"])
		if bool(diag["can_activate"]):
			_hudr._lbl_recipe.text = _hudr._recipe_name()
			_hudr._lbl_recipe.visible = true
			_hudr._btn_recipe.text = "Активировать рецепт"
			_hudr._btn_recipe.visible = true
		else:
			_hudr._lbl_recipe.visible = false
			_hudr._lbl_action_info.tooltip_text += "\n" + String(diag["text"])
			_hudr._btn_recipe.visible = false
	elif not cells.is_empty():
		_hudr._lbl_recipe.text = "«%s» · Семена" % _hudr._recipe_name()
		_hudr._lbl_recipe.visible = true
		_hudr._btn_recipe.visible = false
	else:
		_hudr._lbl_recipe.visible = false
		_hudr._btn_recipe.visible = false



## Concrete «Корни-сборщики» guidance for a seeds leader (1.0.1): names the
## missing towers / levels / adjacency. Presentation-only and tolerant of a sim
## that lacks the recipe API (falls back to "unavailable").
static func _recipe_diagnosis(_hudr, leader: Vector2i) -> Dictionary:
	var cells: Array = []
	if _hudr._ok() and _hudr.sim.has_method("recipe_cells"):
		cells = _hudr.sim.recipe_cells(leader)
	var can: bool = cells.size() == 3
	var missing: Array[String] = []
	var lt = _hudr._tower_at(leader)
	if lt.is_empty() or String(lt.get("id", "")) != "seeds":
		missing.append("лидер «Семена»")
	elif int(lt.get("level", 1)) < 3:
		missing.append("Семена до III уровня")
	if not _hudr._member_near(leader, "roots"):
		missing.append("Корни III рядом")
	if not _hudr._member_near(leader, "collector"):
		missing.append("Сборщик III рядом")
	var text: String
	if can:
		text = "Лидер — «Семена». «Корни» и «Сборщик» III уровня связаны соседством."
	else:
		text = "Лидер — «Семена». Не хватает: " + ", ".join(missing) + ". Нужны III уровень и соседство."
	return {"can_activate": can, "missing": missing, "text": text}



## True when a level-III member of `id` is reachable from `leader` through the
## member-only 8-neighbourhood graph (mirrors board_rules locality, read-only).
static func _member_near(_hudr, leader: Vector2i, id: String) -> bool:
	for cell in _hudr._recipe_component(leader):
		if String(_hudr._tower_at(cell).get("id", "")) == id:
			return true
	return false

static func _recipe_component(_hudr, leader: Vector2i) -> Array:
	var out: Array = []
	if not _hudr._ok() or _hudr._tower_at(leader).is_empty():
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
				var t = _hudr._tower_at(nb)
				if t.is_empty():
					continue
				if int(t.get("level", 1)) < 3:
					continue
				if not ["seeds", "roots", "collector"].has(String(t.get("id", ""))):
					continue
				seen[nb] = true
				queue.append(nb)
	return out

static func _avoid_notice_overlap(_hudr) -> void:
	if not _hudr._notice_panel or not _hudr._notice_panel.visible or not _hudr._action_panel.visible:
		return
	var panel = _hudr._action_panel.get_rect().grow(8)
	var notice = _hudr._notice_panel.get_rect()
	if panel.intersects(notice):
		_hudr._notice_panel.position.x = panel.end.x if panel.end.x+notice.size.x+_hudr.PAD <= _hudr._W else maxf(_hudr.PAD,panel.position.x-notice.size.x)

static func _position_action_panel(_hudr) -> void:
	if not _hudr._action_panel or not _hudr._action_panel.visible or _hudr._selected.x < 0:
		return
	_hudr._fit_action_panel()
	_hudr._action_panel.reset_size()
	# a user-moved panel keeps its stored position (clamped), surviving refresh()
	if _hudr._panel_dragged:
		_hudr._panel_pos = _hudr._clamp_panel_pos(_hudr._panel_pos)
		_hudr._action_panel.position = _hudr._panel_pos
		_hudr._avoid_notice_overlap()
		return
	_hudr._fit_inspector_view()
	var x = _hudr._W-_hudr.PAD-_hudr._action_panel.size.x
	if not is_equal_approx(_hudr._view_zoom,1.0) and _hudr._cell_center(_hudr._selected).x > x-_hudr._cell:
		x = _hudr.PAD
	_hudr._action_panel.position = _hudr._clamp_panel_pos(Vector2(x,_hudr._board_viewport().get_center().y-_hudr._action_panel.size.y*0.5))
	_hudr._avoid_notice_overlap()



## Keep the panel inside the play band: below the KPI bars, above the palette.
static func _clamp_panel_pos(_hudr, p: Vector2) -> Vector2:
	if not _hudr._action_panel:
		return p
	var pw = _hudr._action_panel.size.x
	var ph = _hudr._action_panel.size.y
	var top = _hudr.TOPBAR_H + _hudr.WAVE_STRIP_H + _hudr.PAD
	var bottom = _hudr._H - _hudr.PALETTE_H - ph - _hudr.PAD
	var x = clampf(p.x, _hudr.PAD, maxf(_hudr.PAD, _hudr._W - pw - _hudr.PAD))
	var y = clampf(p.y, top, maxf(top, bottom))
	return Vector2(x, y)



## The panel's explicit handle: a deliberate grab moves the window; the panel
## body never moves it, so a stray touch on a button cannot displace it.
static func _on_panel_handle_gui(_hudr, ev: InputEvent) -> void:
	if not _hudr._action_panel or not _hudr._action_panel.visible:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_hudr._panel_drag_active = true
			_hudr._panel_dragged = true
			_hudr._fit_inspector_view()
			_hudr._panel_pos = _hudr._action_panel.position
			_hudr._panel_drag_grab = _hudr._pal_gui_pos(_hudr._panel_handle, ev.position) - _hudr._panel_pos
		else:
			_hudr._panel_drag_active = false
		_hudr._panel_handle.accept_event()
		return
	if ev is InputEventMouseMotion and _hudr._panel_drag_active:
		var p = _hudr._pal_gui_pos(_hudr._panel_handle, ev.position)
		_hudr._panel_pos = _hudr._clamp_panel_pos(p - _hudr._panel_drag_grab)
		_hudr._action_panel.position = _hudr._panel_pos
		_hudr._panel_handle.accept_event()
		_hudr.queue_redraw()
