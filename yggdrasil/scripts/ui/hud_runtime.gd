extends RefCounted
# generated module: hud_runtime.gd

## Push the persisted SettingsStore audio section into the AudioEngine autoload.
static func _apply_settings_to_audio(_hudr) -> void:
	var eng = _hudr.get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("apply_settings") and _hudr._settings_store != null:
		eng.apply_settings(_hudr._settings_store)

## Preserve the last visible form, facing and stride when the sim releases an
## enemy. Both the live and dying sprites sample the same distance-based pose.
static func _track_enemy_deaths(_hudr) -> void:
	var live = {}
	var absorbed = {}
	_hudr._warden = {}
	for e in _hudr.sim.enemies:
		var id = int(e.get("id",-1))
		if id<0:
			continue
		if e.has("warden") and (_hudr._warden.is_empty() or e.windup < _hudr._warden.windup):
			_hudr._warden = e
		var hp = float(e.get("hp",0.0))
		for lost in e.get("merged_ids",[]):
			absorbed[lost] = true
			if lost == _hudr._enemy_id:
				_hudr._enemy_id = id
		var previous: Dictionary = _hudr._prev_enemy_pos.get(id,{})
		var taking_damage = hp<float(previous.get("hp",hp))-0.001
		if taking_damage and not previous.get("taking_damage",false) and not _hudr._hit_clock.has(id):
			_hudr._hit_clock[id] = 0.0
		var form = _hudr._enemy_form(e)
		var stride: float = {"small":0.44,"medium":0.53,"large":0.66}[form]
		live[id] = {
			"key": e.get("warden",e.get("kind","normal")), "form": form,
			"pos": _hudr._lane_position(e), "scale": _hudr._actor_scale(e,form), "dir": _hudr._enemy_dir(e),
			"pose": 0.0 if _hudr._reduced_effects else float(e.progress)/stride*0.6+0.217*id,
			"hp": hp, "taking_damage": taking_damage
		}
		_hudr._dying.erase(id)
	for id in _hudr._prev_enemy_pos:
		if not live.has(id) and not absorbed.has(id):
			var rec: Dictionary = _hudr._prev_enemy_pos[id]
			rec.t = 0.0
			_hudr._dying[id] = rec
	_hudr._prev_enemy_pos = live



## Advance the death-animation clock and drop finished clips. Called from _process.
static func _tick_dying(_hudr, dt: float) -> void:
	for id in _hudr._dying.keys():
		_hudr._dying[id]["t"] = float(_hudr._dying[id]["t"]) + dt
		var dur: float = 0.8
		if float(_hudr._dying[id]["t"]) >= dur:
			_hudr._dying.erase(id)



## M6 audio: one-shot sounds driven by state TRANSITIONS, so they fire exactly once
## per event (not once per frame). Detection reads public sim state only.
static func _detect_battle_events(_hudr) -> void:
	var integ: int = int(_hudr.sim.integrity)
	var ph: String = String(_hudr.sim.phase)
	if _hudr._last_integrity >= 0 and integ < _hudr._last_integrity:
		_hudr._sfx("danger")
	if _hudr._last_phase != "" and _hudr._last_phase != ph:
		if ph == "win":
			_hudr._sfx("victory")
		elif ph == "loss":
			_hudr._sfx("defeat")
	_hudr._last_integrity = integ
	_hudr._last_phase = ph

# ==========================================================================
# font / theme helpers
# ==========================================================================
static func _flat(_hudr, bg: Color, border: Color, radius: int, bw: int) -> StyleBoxFlat:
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

static func _build_styles(_hudr) -> void:
	# Styleboxes come from the shared theme so the bars, the action card and the
	# overlays cannot drift apart: pine plates, gold incisions, turquoise actives.
	_hudr._sb_panel = _hudr.WorldTheme.panel_style()
	_hudr._sb_bar = _hudr.WorldTheme.bar_style()
	_hudr._sb_chip = _hudr.WorldTheme.chip_style(_hudr.C_MATTER)      # material, in gold
	_hudr._sb_wave_chip = _hudr.WorldTheme.chip_style(_hudr.C_WAVE)   # the wave keeps its own ink
	_hudr._sb_notice = _hudr.WorldTheme.notice_style()

static func _build_theme(_hudr) -> void:
	# One Theme for the whole HUD (labels, buttons, panels, scrollbar) built by
	# the shared northern-fantasy module. Selectors are unchanged from before.
	_hudr.set("theme", _hudr.WorldTheme.theme(_hudr._font_body, _hudr._font_mono))



## Thin palette-coloured grabber for the action-panel scrollbar.
static func _sb_grab(_hudr, highlight: bool) -> StyleBoxFlat:
		return _hudr.WorldTheme.grabber_style(highlight)

static func _ovf(_hudr, node: Control, font: Font, size_px: int, col: Color) -> void:
	_hudr.ComboKit.style_text(node,font,size_px,col)



## Play a sound through the AudioEngine autoload when it is present. A no-op in
## headless/legacy contexts where the autoload is absent, so the HUD never
## hard-depends on audio (sprint §7, Phase D).
static func _sfx(_hudr, name: String) -> void:
	if name.begins_with("ui_") and _hudr._settings_store != null and not _hudr._settings_store.get_bool("audio", "ui_sounds"):
		return
	var eng = _hudr.get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("play"):
		eng.play(name)



## The current game mode ("endless" by default). Robust against mock/legacy sims
## that have no `mode` property (returns the key only when it is a real mode).
static func _sim_mode(_hudr) -> String:
	if not _hudr._ok():
		return "endless"
	var m = _hudr.sim.get("mode")
	if m is String and (m == "campaign" or m == "endless"):
		return m
	return "endless"

static func _integrity_cap(_hudr) -> int:
	if _hudr._ok() and _hudr.sim.has_method("integrity_cap"):
		return int(_hudr.sim.integrity_cap())
	return int(_hudr._sim_const("MAX_INTEGRITY", 20))



static func _ok(_hudr) -> bool:
	return _hudr.sim != null and is_instance_valid(_hudr.sim)

static func _phase(_hudr) -> String:
	return String(_hudr.sim.phase) if _hudr._ok() else ""



## The one modal that currently owns input and drawing ("" = none).
static func _active_modal(_hudr) -> String:
	if _hudr._expedition_overlay != null and _hudr._expedition_overlay.visible:
		return _hudr.MODAL_NONE # The expedition screen owns input, including terminal battles.
	if _hudr._confirm_open:
		return _hudr.MODAL_CONFIRM
	var ph = _hudr._phase()
	if ph == "win" or ph == "loss":
		return _hudr.MODAL_END
	if _hudr._ok() and bool(_hudr.sim.paused) and ph == "active" and _hudr._supply_mode == "" and not _hudr._axis_mode:
		return _hudr.MODAL_PAUSE
	return _hudr.MODAL_NONE



## Make exactly one modal visible: everything below the active one is hidden so
## the panels can never overlap (the reset confirmation must be the only window).
static func _sync_modals(_hudr) -> void:
	var m = _hudr._active_modal()
	if _hudr._confirm_panel:
		_hudr._confirm_panel.visible = m == _hudr.MODAL_CONFIRM
	if _hudr._end_panel:
		_hudr._end_panel.visible = m == _hudr.MODAL_END
		if m == _hudr.MODAL_END:
			var won = _hudr._phase() == "win"
			_hudr._lbl_end.text = "ПОБЕДА" if won else "ПОРАЖЕНИЕ"
			# M6: a readable record line (reached wave + local best), never a tooltip.
			if _hudr._lbl_end_record:
				var mode_label = "бесконечный" if _hudr._sim_mode() == "endless" else "кампания"
				if _hudr._ok() and int(_hudr.sim.get("best_wave")) > 0:
					_hudr._lbl_end_record.text = "Волна %d · режим: %s" % [int(_hudr.sim.get("best_wave")), mode_label]
				else:
					_hudr._lbl_end_record.text = "Режим: %s" % mode_label
			if _hudr.sim.has_method("cast_roots"):
				_hudr._lbl_end_record.text += "\n%s  ·  Башен: %d  ·  Целостность: %d/%d" % [_hudr.sim.Maps.resolve(_hudr.sim.map_id).name, _hudr.sim.towers.size(), _hudr.sim.integrity, _hudr._integrity_cap()]
			_hudr._center(_hudr._end_panel, _hudr._W, _hudr._H)
	if m == _hudr.MODAL_CONFIRM and _hudr._confirm_panel:
		_hudr._center(_hudr._confirm_panel, _hudr._W, _hudr._H)
	if m != _hudr.MODAL_NONE and _hudr._action_panel:
		_hudr._action_panel.visible = false
	if m != _hudr.MODAL_NONE and _hudr._enemy_panel:
		_hudr._enemy_panel.visible = false
	# the wave preview is a child Label (drawn above _draw), so hide it while a
	# modal owns the screen — a modal must never overlap it (§17.3 / M4 gate).
	if _hudr._lbl_wave_preview:
		_hudr._lbl_wave_preview.visible = m == _hudr.MODAL_NONE and _hudr._settings_store.get_bool("interface", "show_wave_strip")
		_hudr._btn_roots.visible = m == _hudr.MODAL_NONE and _hudr._ok() and _hudr.sim.has_method("cast_roots")
		_hudr._btn_auto.visible = _hudr._btn_roots.visible
	# the pre-purchase description belongs to an active palette selection only,
	# and is never drawn under a modal
	if _hudr._desc_panel:
		if m != _hudr.MODAL_NONE or _hudr._build_type == "":
			_hudr._desc_panel.visible = false



# ----------------------------------------------------------------- settings
## Reduced-effects mode is presentation-only: it never touches sim state.
static func _load_settings(_hudr) -> void:
	var cf = ConfigFile.new()
	if cf.load(_hudr.settings_path) == OK:
		_hudr._reduced_effects = bool(cf.get_value("hud", "reduced_effects", false))

static func _save_settings(_hudr) -> void:
	var cf = ConfigFile.new()
	cf.set_value("hud", "reduced_effects", _hudr._reduced_effects)
	# A failed write must not crash the game; the mode simply is not persisted.
	cf.save(_hudr.settings_path)

static func reduced_effects(_hudr) -> bool:
	return _hudr._reduced_effects

static func set_reduced_effects(_hudr, on: bool) -> void:
	_hudr._reduced_effects = on
	_hudr._save_settings()
	_hudr.queue_redraw()

static func _catalog_script(_hudr):
	# The M2 catalog lives in its own module (no class_name, preload-accessible).
	# Loading it lazily lets the HUD render the full 6-faction roster even before
	# sim integration, while never hard-failing when the module is absent.
	if _hudr._catalog == null:
		var p = "res://scripts/m2/tower_catalog.gd"
		if ResourceLoader.exists(p):
			_hudr._catalog = load(p)
	return _hudr._catalog

static func _sim_const(_hudr, name: String, default):
	# Constants are not object properties — read the script constant map.
	if not _hudr._ok():
		return default
	var sc = _hudr.sim.get_script()
	while sc != null:
		var constants: Dictionary = sc.get_script_constant_map()
		if constants.has(name):
			return constants[name]
		sc = sc.get_base_script()
	return default

static func _cat_const(_hudr, name: String, default):
	var cs = _hudr._catalog_script()
	if cs == null:
		return default
	return (cs.get_script_constant_map() as Dictionary).get(name, default)

static func _c(_hudr, name: String, default):
	# Prefer the sim's own constant, fall back to the catalog module.
	var v = _hudr._sim_const(name, "__MISSING__")
	if v != "__MISSING__" and v != null:
		return v
	return _hudr._cat_const(name, default)

static func _types(_hudr) -> Dictionary:
	# Merge: M1 ids from sim.gd, M2 ids from the catalog; sim wins on overlap.
	var out: Dictionary = {}
	var ct = _hudr._cat_const("TYPES")
	if ct is Dictionary:
		for k in ct:
			out[k] = ct[k]
	var st = _hudr._sim_const("TYPES")
	if st is Dictionary:
		for k in st:
			out[k] = st[k]
	return out

static func _factions_source(_hudr):
	var f = _hudr._sim_const("FACTIONS")
	if f is Dictionary and not (f as Dictionary).is_empty():
		return f
	return _hudr._cat_const("FACTIONS", {})

static func _role_ids(_hudr, name: String) -> Array:
	var out: Array = []
	for src in [_hudr._sim_const(name), _hudr._cat_const(name)]:
		if src is Array:
			for id in src:
				if not out.has(String(id)):
					out.append(String(id))
	return out

static func _catalog_factions(_hudr) -> Array:
	var out: Array = []
	var types = _hudr._types()
	if types.is_empty():
		return out
	var facs = _hudr._factions_source()
	if facs is Dictionary and not (facs as Dictionary).is_empty():
		for name in (facs as Dictionary).keys():
			var ids: Array = []
			for id in facs[name]:
				if types.has(String(id)) and (not _hudr.sim.has_method("tower_allowed") or _hudr.sim.tower_allowed(String(id))):
					ids.append(String(id))
			if not ids.is_empty():
				out.append({"name": String(name), "ids": ids})
		if not out.is_empty():
			return out
	# Fallback: group known ids by HUD defaults, keep only those present.
	var seen = {}
	for grp in _hudr.FACTION_DEFAULTS:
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

static func _chaos_name(_hudr, kind: String) -> String:
	var key = "enemy.name." + kind
	var tr = _hudr.L10n.t(key)
	if tr != key:
		return tr
	for row in _hudr.CHAOS_TYPES:
		if String(row[0]) == kind:
			return String(row[1])
	return kind

static func _chaos_desc(_hudr, kind: String) -> String:
	var key = "enemy.desc." + kind
	var tr = _hudr.L10n.t(key)
	if tr != key:
		return tr
	for row in _hudr.CHAOS_TYPES:
		if String(row[0]) == kind:
			return String(row[2])
	return ""

static func _enemy_text(_hudr, e: Dictionary) -> String:
	return _hudr.Info.enemy_text(_hudr, e)


static func _lore(_hudr, id: String) -> String:
	return _hudr.Lore.tower(id)

static func _type_name(_hudr, id: String) -> String:
	# Prefer the localised tower name (l10n.gd), falling back to the sim's Russian
	# name when the key is absent or a legacy sim has no TYPES entry.
	var key = "tower.name." + id
	var tr = _hudr.L10n.t(key)
	if tr != key:
		return tr
	return String(_hudr._types().get(id, {}).get("name", id))



## Localised stat label (rate/damage/range) with a fixed Russian fallback.
static func _stat_label(_hudr, st: String) -> String:
	var tr = _hudr.L10n.t("stat.name." + st)
	if tr != "stat.name." + st:
		return tr
	return String(_hudr.STAT_LABEL.get(st, st))



## Localised phase caption with a fixed Russian fallback.
static func _phase_label(_hudr, phase: String) -> String:
	var tr = _hudr.L10n.t("ui.phase." + phase)
	if tr != "ui.phase." + phase:
		return tr
	return {"prep": "подготовка", "active": "идёт", "win": "😄 победа", "loss": "😟 поражение"}.get(phase, phase)



## Localised recipe name with a fixed Russian fallback.
static func _recipe_name(_hudr) -> String:
	var tr = _hudr.L10n.t("recipe.name")
	if tr != "recipe.name":
		return tr
	return _hudr.RECIPE_NAME



# ----------------------------------------------------------------- roles
static func _is_attacker(_hudr, id: String) -> bool:
	var atk = _hudr._role_ids("ATTACKERS")
	if not atk.is_empty():
		return atk.has(id)
	return ["turret", "laser", "tentacles", "poison", "rocket", "curse", "fire", "cold", "electric", "roots", "seeds"].has(id)

static func _role_of(_hudr, id: String) -> String:
	var is_atk: bool = _hudr._role_ids("ATTACKERS").has(id)
	var is_mod: bool = _hudr._role_ids("MODIFIERS").has(id)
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

static func _role_color(_hudr, id: String) -> Color:
	match id:
		"laser", "electric", "transmute":
			return _hudr.C_PAPER
		"fire", "curse":
			return _hudr.C_ENEMY
		"portal":
			return _hudr.C_DEEP.lightened(0.45)
		"poison", "seeds", "roots", "collector", "haste":
			return _hudr.C_OK
		_:
			return _hudr.C_ACCENT



## Текстура иконки магазина, ровно одна загрузка на путь за всю сессию.
## null кешируется тоже: нечитаемый файл не превращается в попытку чтения
## с диска на каждом пересборе палитры. Карта тогда показывает глиф.
static func _shop_icon(_hudr, path: String) -> Texture2D:
	if _hudr._shop_icon_cache.has(path):
		return _hudr._shop_icon_cache[path]
	var id = _hudr.SHOP_ICONS.find_key(path)
	if id != null and _hudr.Parts.part(id) != null:
		_hudr._shop_icon_cache[path] = _hudr.Parts.part(id)
		return _hudr._shop_icon_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path) or FileAccess.file_exists(path):
		var img: Image = load(path).get_image() if ResourceLoader.exists(path) else Image.load_from_file(path)
		if img != null and not img.is_empty():
			# мип-уровни: 128 px ужимаются до 40 px на карте без мерцания тонких линий
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_hudr._shop_icon_cache[path] = tex
	return tex

static func _type_glyph(_hudr, id: String) -> String:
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
