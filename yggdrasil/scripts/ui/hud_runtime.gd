extends RefCounted

## Push the persisted SettingsStore audio section into the AudioEngine autoload.
static func _apply_settings_to_audio(hud) -> void:
	var eng = hud.get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("apply_settings") and hud._settings_store != null:
		eng.apply_settings(hud._settings_store)

## Preserve the last visible form, facing and stride when the sim releases an
## enemy. Both the live and dying sprites sample the same distance-based pose.
static func _track_enemy_deaths(hud) -> void:
	var live := {}
	var absorbed := {}
	var prev_map: Dictionary = hud._prev_enemy_pos
	var enemies: Array = hud.sim.enemies
	var count: int = enemies.size()
	var lane_scale: float = 0.069 * smoothstep(6.0, 14.0, float(count))
	var actors = hud.Actors
	var sim = hud.sim
	var has_route: bool = sim.has_method("route_of")
	hud._warden = {}
	for e in enemies:
		var id := int(e.get("id", -1))
		if id < 0:
			continue
		if e.has("warden") and (hud._warden.is_empty() or e.windup < hud._warden.windup):
			hud._warden = e
		var hp := float(e.get("hp", 0.0))
		for lost in e.get("merged_ids", []):
			absorbed[lost] = true
			if lost == hud._enemy_id:
				hud._enemy_id = id
		var rec: Dictionary = prev_map.get(id, {})
		if rec.is_empty():
			if e.has("warden"): hud.set_notice(hud.tr("Из разлома выходит %s") % hud.tr(String(e.warden)))
			elif e.has("colossus"): hud.set_notice("Волны сомкнулись · Колосс Хаоса")
			var form: String = hud._enemy_form(e)
			var stride: float = {"small": 0.44, "medium": 0.53, "large": 0.66}[form]
			rec = {
				"key": "colossus" if e.has("colossus") else e.get("warden", e.get("kind", "normal")),
				"form": form,
				"stride": stride,
				"scale": hud._actor_scale(e, form),
				"merge_count": int(e.get("merge_count", 1)),
				"pos": Vector2.ZERO,
				"dir": "e",
				"pose": 0.0,
				"hp": hp,
				"taking_damage": false,
			}
		else:
			var mc := int(e.get("merge_count", 1))
			if int(rec.get("merge_count", 1)) != mc or e.has("warden") != (String(rec.get("key", "")) in hud.Wardens.NAMES.values()):
				var form2: String = hud._enemy_form(e)
				rec.form = form2
				rec.key = "colossus" if e.has("colossus") else e.get("warden", e.get("kind", "normal"))
				rec.stride = {"small": 0.44, "medium": 0.53, "large": 0.66}[form2]
				rec.scale = hud._actor_scale(e, form2)
				rec.merge_count = mc
		var taking_damage: bool = hp < float(rec.get("hp", hp)) - 0.001
		if taking_damage and not rec.get("taking_damage", false) and not hud._hit_clock.has(id):
			hud._hit_clock[id] = 0.0
		var prog := float(e.get("progress", 0.0))
		var pos: Vector2 = sim.enemy_position(e)
		var route: Array = sim.route_of(e) if has_route else sim.path
		if not e.has("warden") and count > 6 and lane_scale > 0.0001:
			var lane: float = float((id * 3) % 5 - 2) * lane_scale
			var tang: Vector2 = actors.lane_tangent(route, prog)
			pos += tang.orthogonal() * lane
		rec.pos = pos
		rec.dir = actors.route_dir(route, prog)
		rec.pose = 0.0 if hud._reduced_effects else prog / float(rec.stride) * 0.6 + 0.217 * float(id)
		rec.hp = hp
		rec.taking_damage = taking_damage
		live[id] = rec
		hud._dying.erase(id)
	for id in prev_map:
		if not live.has(id) and not absorbed.has(id):
			var rec2: Dictionary = prev_map[id]
			rec2.t = 0.0
			hud._dying[id] = rec2
	hud._prev_enemy_pos = live

## Advance the death-animation clock and drop finished clips. Called from _process.
static func _tick_dying(hud, dt: float) -> void:
	for id in hud._dying.keys():
		hud._dying[id]["t"] = float(hud._dying[id]["t"]) + dt
		var dur: float = 0.8
		if float(hud._dying[id]["t"]) >= dur:
			hud._dying.erase(id)

## M6 audio: one-shot sounds driven by state TRANSITIONS, so they fire exactly once
## per event (not once per frame). Detection reads public sim state only.
static func _detect_battle_events(hud) -> void:
	if hud.sim.has_method("adaptive") and hud.sim.memory.reactions.message!="":
		var reactions = hud.sim.memory.reactions
		reactions.message=""
		hud.world_event(reactions.event_id)
		if reactions.event_id=="tithe" and "gold" in hud.sim.memory.known:
			# The tithe and the gold epoch arrive together. A single introduction covers both.
			hud.journal.discover_event("gold")
	var integ: int = int(hud.sim.integrity)
	var ph: String = String(hud.sim.phase)
	if hud._last_integrity >= 0 and integ < hud._last_integrity:
		hud._sfx("danger")
	if hud._last_phase != "" and hud._last_phase != ph:
		if ph == "win":
			hud._sfx("victory")
		elif ph == "loss":
			hud._sfx("defeat")
	hud._last_integrity = integ
	hud._last_phase = ph

# ==========================================================================
# font / theme helpers
# ==========================================================================
static func _flat(hud, bg: Color, border: Color, radius: int, bw: int) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

static func _build_styles(hud) -> void:
	# Styleboxes come from the shared theme so the bars, the action card and the
	# overlays cannot drift apart: pine plates, gold incisions, turquoise actives.
	hud._sb_panel = hud.WorldTheme.panel_style()
	hud._sb_bar = hud.WorldTheme.bar_style()
	hud._sb_chip = hud.WorldTheme.chip_style(hud.C_MATTER)      # material, in gold
	hud._sb_wave_chip = hud.WorldTheme.chip_style(hud.C_WAVE)   # the wave keeps its own ink
	hud._sb_notice = hud.WorldTheme.notice_style()

static func _build_theme(hud) -> void:
	# One Theme for the whole HUD (labels, buttons, panels, scrollbar) built by
	# the shared northern-fantasy module. Selectors are unchanged from before.
	hud.set("theme", hud.WorldTheme.theme(hud._font_body, hud._font_mono))

## Thin palette-coloured grabber for the action-panel scrollbar.
static func _sb_grab(hud, highlight: bool) -> StyleBoxFlat:
		return hud.WorldTheme.grabber_style(highlight)

static func _ovf(hud, node: Control, font: Font, size_px: int, col: Color) -> void:
	hud.ComboKit.style_text(node,font,size_px,col)

## Play a sound through the AudioEngine autoload when it is present. A no-op in
## headless/legacy contexts where the autoload is absent, so the HUD never
## hard-depends on audio (sprint §7, Phase D).
static func _sfx(hud, name: String) -> void:
	if name.begins_with("ui_") and hud._settings_store != null and not hud._settings_store.get_bool("audio", "ui_sounds"):
		return
	var eng = hud.get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("play"):
		eng.play(name)

## The current game mode ("endless" by default). Robust against mock/legacy sims
## that have no `mode` property (returns the key only when it is a real mode).
static func _sim_mode(hud) -> String:
	if not _ok(hud):
		return "endless"
	var m = hud.sim.get("mode")
	if m is String and (m == "campaign" or m == "endless"):
		return m
	return "endless"

static func _integrity_cap(hud) -> int:
	if _ok(hud) and hud.sim.has_method("integrity_cap"):
		return int(hud.sim.integrity_cap())
	return int(hud._sim_const("MAX_INTEGRITY", 20))

static func _ok(hud) -> bool:
	return hud.sim != null and is_instance_valid(hud.sim)

static func _phase(hud) -> String:
	return String(hud.sim.phase) if _ok(hud) else ""

## The one modal that currently owns input and drawing ("" = none).
static func _active_modal(hud) -> String:
	if hud._expedition_overlay != null and hud._expedition_overlay.visible:
		return hud.MODAL_NONE # The expedition screen owns input, including terminal battles.
	if hud._confirm_open:
		return hud.MODAL_CONFIRM
	var ph = _phase(hud)
	if ph == "win" or ph == "loss":
		return hud.MODAL_END
	return hud.MODAL_NONE

## Make exactly one modal visible: everything below the active one is hidden so
## the panels can never overlap (the reset confirmation must be the only window).
static func _sync_modals(hud) -> void:
	var m = _active_modal(hud)
	if hud._confirm_panel:
		hud._confirm_panel.visible = m == hud.MODAL_CONFIRM
	if hud._end_panel:
		hud._end_panel.visible = m == hud.MODAL_END
		if m == hud.MODAL_END:
			var won = _phase(hud) == "win"
			hud._lbl_end.text = "ПОБЕДА" if won else "ПОРАЖЕНИЕ"
			# M6: a readable record line (reached wave + local best), never a tooltip.
			if hud._lbl_end_record:
				var mode_label = "бесконечный" if _sim_mode(hud) == "endless" else "кампания"
				if _ok(hud) and int(hud.sim.get("best_wave")) > 0:
					hud._lbl_end_record.text = "Волна %d · режим: %s" % [int(hud.sim.get("best_wave")), mode_label]
				else:
					hud._lbl_end_record.text = "Режим: %s" % mode_label
			if hud.sim.has_method("integrity_cap"):
				hud._lbl_end_record.text += "\n%s  ·  Башен: %d  ·  Целостность: %d/%d" % [hud.sim.Maps.resolve(hud.sim.map_id).name, hud.sim.towers.size(), hud.sim.integrity, _integrity_cap(hud)]
			if not won and hud.sim.get("last_breach") and hud._lbl_end_record:
				var cause: String = hud.sim.last_breach
				var named := {"colossus":"Колосс","warden":"Страж","normal":"Обычный"}
				var enemy: String = named.get(cause,hud.sim.Chaos.NAMES.get(cause,"Хаос"))
				hud._lbl_end_record.text += "\nПрорывов за бой — %d · Последний удар — %s" % [hud.sim.leaks,enemy]
			hud._center(hud._end_panel, hud._W, hud._H)
	if m == hud.MODAL_CONFIRM and hud._confirm_panel:
		hud._center(hud._confirm_panel, hud._W, hud._H)
	if m != hud.MODAL_NONE and hud._action_panel:
		hud._action_panel.visible = false
	if m != hud.MODAL_NONE and hud._enemy_panel:
		hud._enemy_panel.visible = false
	# the wave preview is a child Label (drawn above _draw), so hide it while a
	# modal owns the screen — a modal must never overlap it (§17.3 / M4 gate).
	if hud._lbl_wave_preview:
		hud._lbl_wave_preview.hide()
	# the pre-purchase description belongs to an active palette selection only,
	# and is never drawn under a modal
	if hud._desc_panel:
		if m != hud.MODAL_NONE or hud._build_type == "":
			hud._desc_panel.visible = false

# ----------------------------------------------------------------- settings
## Reduced-effects mode is presentation-only: it never touches sim state.
static func _load_settings(hud) -> void:
	var cf = ConfigFile.new()
	if cf.load(hud.settings_path) == OK:
		hud._reduced_effects = bool(cf.get_value("hud", "reduced_effects", false))

static func _save_settings(hud) -> void:
	var cf = ConfigFile.new()
	cf.set_value("hud", "reduced_effects", hud._reduced_effects)
	# A failed write must not crash the game; the mode simply is not persisted.
	cf.save(hud.settings_path)

static func reduced_effects(hud) -> bool:
	return hud._reduced_effects

static func set_reduced_effects(hud, on: bool) -> void:
	hud._reduced_effects = on
	_save_settings(hud)
	hud.queue_redraw()

static func _catalog_script(hud):
	# The M2 catalog lives in its own module (no class_name, preload-accessible).
	# Loading it lazily lets the HUD render the full 6-faction roster even before
	# sim integration, while never hard-failing when the module is absent.
	if hud._catalog == null:
		var p = "res://scripts/m2/tower_catalog.gd"
		if ResourceLoader.exists(p):
			hud._catalog = load(p)
	return hud._catalog

static func _sim_const(hud, name: String, default):
	# Constants are not object properties — read the script constant map.
	if not _ok(hud):
		return default
	var sc = hud.sim.get_script()
	while sc != null:
		var constants: Dictionary = sc.get_script_constant_map()
		if constants.has(name):
			return constants[name]
		sc = sc.get_base_script()
	return default

static func _cat_const(hud, name: String, default):
	var cs = _catalog_script(hud)
	if cs == null:
		return default
	return (cs.get_script_constant_map() as Dictionary).get(name, default)

static func _c(hud, name: String, default):
	# Prefer the sim's own constant, fall back to the catalog module.
	var v = hud._sim_const(name, "__MISSING__")
	if v != "__MISSING__" and v != null:
		return v
	return hud._cat_const(name, default)

static func _types(hud) -> Dictionary:
	# Merge: M1 ids from sim.gd, M2 ids from the catalog; sim wins on overlap.
	var out: Dictionary = {}
	var ct = hud._cat_const("TYPES")
	if ct is Dictionary:
		for k in ct:
			out[k] = ct[k]
	var st = hud._sim_const("TYPES")
	if st is Dictionary:
		for k in st:
			out[k] = st[k]
	return out

static func _factions_source(hud):
	var f = hud._sim_const("FACTIONS")
	if f is Dictionary and not (f as Dictionary).is_empty():
		return f
	return hud._cat_const("FACTIONS", {})

static func _role_ids(hud, name: String) -> Array:
	var out: Array = []
	for src in [hud._sim_const(name), hud._cat_const(name)]:
		if src is Array:
			for id in src:
				if not out.has(String(id)):
					out.append(String(id))
	return out

static func _catalog_factions(hud) -> Array:
	var out: Array = []
	var types = _types(hud)
	if types.is_empty():
		return out
	var facs = _factions_source(hud)
	if facs is Dictionary and not (facs as Dictionary).is_empty():
		for name in (facs as Dictionary).keys():
			var ids: Array = []
			for id in facs[name]:
				if types.has(String(id)) and (not hud.sim.has_method("tower_allowed") or hud.sim.tower_allowed(String(id))):
					ids.append(String(id))
			if not ids.is_empty():
				out.append({"name": String(name), "ids": ids})
		if not out.is_empty():
			return out
	# Fallback: group known ids by HUD defaults, keep only those present.
	var seen = {}
	for grp in hud.FACTION_DEFAULTS:
		var ids: Array = []
		for id in grp["ids"]:
			if types.has(id):
				ids.append(id)
				seen[id] = true
		if not ids.is_empty():
			out.append({"name": String(grp["name"]), "ids": ids})
	# Anything left over (unknown ids) becomes a trailing group.
	var leftovers: Array = []
	for id in types.keys():
		if not seen.has(String(id)):
			leftovers.append(String(id))
	if not leftovers.is_empty():
		out.append({"name": "Прочее", "ids": leftovers})
	return out

static func _chaos_name(hud, kind: String) -> String:
	var key = "enemy.name." + kind
	var tr = hud.L10n.t(key)
	if tr != key:
		return tr
	for row in hud.CHAOS_TYPES:
		if String(row[0]) == kind:
			return String(row[1])
	return kind

static func _chaos_desc(hud, kind: String) -> String:
	var key = "enemy.desc." + kind
	var tr = hud.L10n.t(key)
	if tr != key:
		return tr
	for row in hud.CHAOS_TYPES:
		if String(row[0]) == kind:
			return String(row[2])
	return ""

static func _lore(hud, id: String) -> String:
	return hud.Lore.tower(id)

static func _type_name(hud, id: String) -> String:
	# Prefer the localised tower name (l10n.gd), falling back to the sim's Russian
	# name when the key is absent or a legacy sim has no TYPES entry.
	var key = "tower.name." + id
	var tr = hud.L10n.t(key)
	if tr != key:
		return tr
	return String(_types(hud).get(id, {}).get("name", id))

## Localised stat label (rate/damage/range) with a fixed Russian fallback.
static func _stat_label(hud, st: String) -> String:
	var tr = hud.L10n.t("stat.name." + st)
	if tr != "stat.name." + st:
		return tr
	return String(hud.STAT_LABEL.get(st, st))

## Localised phase caption with a fixed Russian fallback.
static func _phase_label(hud, phase: String) -> String:
	var tr = hud.L10n.t("ui.phase." + phase)
	if tr != "ui.phase." + phase:
		return tr
	return {"prep": "подготовка", "active": "идёт", "win": "😄 победа", "loss": "😟 поражение"}.get(phase, phase)

## Localised recipe name with a fixed Russian fallback.
static func _recipe_name(hud) -> String:
	var tr = hud.L10n.t("recipe.name")
	if tr != "recipe.name":
		return tr
	return hud.RECIPE_NAME

# ----------------------------------------------------------------- roles
static func _is_attacker(hud, id: String) -> bool:
	var atk = hud._role_ids("ATTACKERS")
	if not atk.is_empty():
		return atk.has(id)
	return ["turret", "laser", "tentacles", "poison", "rocket", "curse", "fire", "cold", "electric", "roots", "seeds"].has(id)

static func _role_of(hud, id: String) -> String:
	var is_atk: bool = hud._role_ids("ATTACKERS").has(id)
	var is_mod: bool = hud._role_ids("MODIFIERS").has(id)
	if is_atk and is_mod:
		return "атака + модификатор"
	if is_mod:
		return "модификатор"
	if is_atk:
		return "атака"
	match id:
		"portal":
			return "маршрутный триггер"
		"slow", "haste", "collector":
			return "аура"
		"transmute":
			return "доход"
		"expander":
			return "модификатор"
	return ""

static func _role_color(hud, id: String) -> Color:
	match id:
		"laser", "electric", "transmute":
			return hud.C_PAPER
		"fire", "curse":
			return hud.C_ENEMY
		"portal":
			return hud.C_DEEP.lightened(0.45)
		"poison", "seeds", "roots", "collector", "haste":
			return hud.C_OK
		_:
			return hud.C_ACCENT

## Текстура иконки магазина, ровно одна загрузка на путь за всю сессию.
## null кешируется тоже: нечитаемый файл не превращается в попытку чтения
## с диска на каждом пересборе палитры. Карта тогда показывает глиф.
static func _shop_icon(hud, path: String) -> Texture2D:
	if hud._shop_icon_cache.has(path):
		return hud._shop_icon_cache[path]
	var id = hud.SHOP_ICONS.find_key(path)
	if id != null and hud.Parts.part(id) != null:
		hud._shop_icon_cache[path] = hud.Parts.part(id)
		return hud._shop_icon_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path) or FileAccess.file_exists(path):
		var img: Image = load(path).get_image() if ResourceLoader.exists(path) else Image.load_from_file(path)
		if img != null and not img.is_empty():
			# мип-уровни: 128 px ужимаются до 40 px на карте без мерцания тонких линий
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	hud._shop_icon_cache[path] = tex
	return tex

static func _type_glyph(hud, id: String) -> String:
	match id:
		"turret": return "Т"
		"laser": return "Л"
		"rocket": return "Р"
		"tentacles": return "Щ"
		"link": return "С"
		"curse": return "К"
		"fire": return "О"
		"cold": return "Х"
		"electric": return "Э"
		"slow": return "З"
		"portal": return "В"
		"haste": return "У"
		"roots": return "И"
		"seeds": return "М"
		"collector": return "Б"
		"poison": return "Я"
		"expander": return "Ш"
		"transmute": return "Ц"
		_: return "?"
