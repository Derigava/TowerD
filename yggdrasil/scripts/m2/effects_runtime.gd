extends RefCounted
# generated module: effects_runtime.gd

static func reset(_fxr) -> void:
	_fxr.zones.clear()
	_fxr.mines.clear()
	_fxr._trans_timer.clear()
	_fxr._trans_total = 0
	_fxr._collect_total = 0
	_fxr._recipe_awarded = 0
	_fxr._clock = 0.0
	_fxr._hit_stamp.clear()


# ---------------------------------------------------------------- tick
static func tick(_fxr, s, dt: float) -> void:
	if dt <= 0.0:
		return
	_fxr._clock += dt
	_fxr._tick_zones(s, dt)
	_fxr._tick_mines(s, dt)
	_fxr._tick_status(s, dt)
	_fxr._tick_transmute(s, dt)

static func _tick_zones(_fxr, s, dt: float) -> void:
	var pending = _fxr.zones
	_fxr.zones = []
	var live_sim: bool = s.has_method("try_combo")
	for z in pending:
		z["ttl"] = float(z["ttl"]) - dt
		if float(z["ttl"]) <= 0.0:
			continue
		var pos: Vector2 = z["pos"]
		var radius: float = float(z["radius"])
		var dps: float = float(z["dps"])
		var recipe: bool = bool(z.get("recipe", false))
		var tower: Dictionary = s.towers.get(z.cell,{})
		var roots: bool = live_sim and tower.get("id","")=="roots" and not z.get("combo",false)
		var ground: bool = live_sim and not z.get("rooted",false)
		# Plain roots have no on-hit additions. Recheck consumable marks per victim.
		var plain: bool = roots and tower.get("mods",[]).is_empty() and not _fxr._near_electric(s,z.cell)
		var aimed = false
		var last_pos = Vector2.ZERO
		for e in s.enemies:
			if float(e.get("hp", 0.0)) <= 0.0:
				continue
			var at: Vector2 = s._e_pos(e)
			if pos.distance_squared_to(at) <= radius*radius:
				if z.get("rooted",false) and e.get("adaptation","")=="roots": e.in_briar = true
				if roots:
					# A cast locks the tower for the tick. Aim still follows the last hit.
					if not aimed:
						s.try_combo(z.cell,e)
						aimed = true
					last_pos = at
					# A burning traveller can set one small patch of each thicket alight.
					if e.get("burn",0)>0 and not z.get("charred",false):
						z.charred = true
						_fxr._add_zone(at,0.68,4.0,1.45,z.cell)
						_fxr.zones.back().combo = true
						_fxr.zones.back().effect = "fire"
						s.volley.flash("flare",at,at,0.25)
				if ground:
					if z.get("effect","fire")=="fire":
						_fxr.Roles.kindle(s,e)
					elif z.effect=="gas":
						# One dose per cloud, including arrivals after the initial blast.
						if not z.has("exposed"):
							z.exposed = {}
						if not z.exposed.has(e.id):
							z.exposed[e.id] = true
							s._apply_poison(e)
				var burning: bool = ground and z.get("effect","fire")=="fire" and e.hp>0
				s._damage(e, dps * dt)
				if burning and e.hp<=0: e.fire_kill = true
				# An actual zone hit routes through on_hit, so a modifier hosted
				# by the zone's tower (e.g. poison) applies to zone damage too.
				if not plain or e.get("frost",0)>0 or e.get("charge",0)>0:
					_fxr.on_hit(s, z["cell"], e, dps * dt)
				if recipe:
					# Tag the struck enemy for the recipe, remembering WHICH
					# leader gated it so a deactivated recipe pays no ghost bonus.
					e["rc"] = _fxr.RECIPE_BONUS
					e["rc_cell"] = z["cell"]
		if aimed:
			tower.aim = last_pos
		_fxr.zones.append(z)
	if _fxr.zones.size() > _fxr.MAX_ZONES:
		_fxr.zones = _fxr.zones.slice(-_fxr.MAX_ZONES)

static func harvest_remaining(_fxr, s) -> void:
	for i in range(_fxr.mines.size()-1,-1,-1):
		if _fxr.mines[i].get("graft","")=="DSm":
			_fxr.Great.harvest(s,_fxr.mines[i])
			_fxr.mines.remove_at(i)

static func _tick_mines(_fxr, s, dt: float) -> void:
	var pending = _fxr.mines
	_fxr.mines = []
	for m in pending:
		m["ttl"] = float(m["ttl"]) - dt
		if float(m["ttl"]) <= 0.0:
			_fxr.Great.harvest(s,m)
			continue
		if m.get("arming",0)>0:
			m.arming -= dt
			if m.arming>0:
				_fxr.mines.append(m)
				continue
		var pos: Vector2 = m["pos"]
		var spent: bool = false
		for e in s.enemies:
			if float(e.get("hp", 0.0)) <= 0.0:
				continue
			if pos.distance_to(s._e_pos(e)) <= _fxr.MINE_TRIGGER:
				if _fxr.Mutations.disarm(e):
					spent = true
					break
				if s.has_method("adaptive") and s.adaptive(): s.memory.stats.mines += 1
				if s.has_method("try_combo") and s.towers.has(m.cell) and s.towers[m.cell].id == "seeds" and not m.get("combo",false):
					s.try_combo(m.cell,e)
				s._damage(e, float(m["damage"]))
				if s.has_method("try_combo"):
					_fxr.Roles.harvest_mine(s,e,m)
					if not m.has("graft"):
						for patch in _fxr.zones:
							if patch.get("rooted",false) and pos.distance_to(patch.pos)<=patch.radius:
								s.Talents.hold(e,"snare",0.58)
								break
					if m.has("graft"):
						s.volley.Living.germinate(s,m,e)
				# A mine's actual hit routes through on_hit (poison + host mods).
				_fxr.on_hit(s, m["cell"], e, float(m["damage"]))
				# «Корни-сборщики» (§6.2): while the recipe on the planting
				# SEEDS tower is active, a triggered seed also grows a damaging
				# roots zone at the struck point ("seeds grow roots").
				if _fxr._recipe_active_cell(s, m.get("cell", _fxr.SENTINEL)):
					var sprout: Vector2 = s._e_pos(e)
					# Actual sprouting: a triggered seed grows a roots zone. Emit a
					# `recipe_roots` event so the combo's payoff is visible in battle.
					_fxr._emit(s, m["pos"], sprout, "recipe_roots", _fxr.RADIUS_ROOTS)
					_fxr._add_zone(sprout, _fxr.RADIUS_ROOTS,
						_fxr.DPS_ROOTS, _fxr.LIFE_ROOTS, m["cell"], true)
				spent = true
				break
		if not spent:
			_fxr.mines.append(m)
	if _fxr.mines.size() > _fxr.MAX_MINES:
		_fxr.mines = _fxr.mines.slice(-_fxr.MAX_MINES)

static func _tick_status(_fxr, s, dt: float) -> void:
	for e in s.enemies:
		if float(e.get("curse", 0.0)) > 0.0:
			if e.get("doom",0)>0:
				e.doom = maxf(0,e.doom-dt)
				if e.doom<=0 or e.curse<=dt:
					if s.has_method("try_combo"):
						_fxr.Roles.cash_out(s,e)
					else:
						s._damage(e,e.get("debt",0))
						e.debt = 0.0
			e["curse"] = maxf(0.0, float(e["curse"]) - dt)
		# 1.1 burning (fire modifier): a bounded DoT status.
		if float(e.get("burn", 0.0)) > 0.0:
			var alive: bool = e.hp>0
			s._damage(e, _fxr.BURN_DPS * dt)
			if alive and e.hp<=0: e.fire_kill = true
			e["burn"] = maxf(0.0, float(e["burn"]) - dt)
		if float(e.get("frost", 0.0)) > 0.0:
			e["frost"] = maxf(0.0, float(e["frost"]) - dt)
			if e.frost<=0:
				e.fracture = 0
		if float(e.get("charge", 0.0)) > 0.0:
			e["charge"] = maxf(0.0, float(e["charge"]) - dt)
		# Resonance mark decay (consumed by detonation, else fades after its life).
		if float(e.get("res_mark", 0.0)) > 0.0:
			e["res_mark"] = maxf(0.0, float(e["res_mark"]) - dt)

static func _tick_transmute(_fxr, s, dt: float) -> void:
	for cell in s.towers:
		if String(s.towers[cell]["id"]) != "transmute":
			continue
		# rate row = production frequency (higher row -> shorter interval, floored);
		# damage row = effect strength (material per tick). The per-wave cap still
		# hard-bounds the output, so no rate battery can degenerate.
		var rlvl: int = _fxr._effect_level(s, cell, "rate")
		var dlvl: int = _fxr._effect_level(s, cell, "damage")
		var interval: float = maxf(_fxr.TRANSMUTE_INTERVAL * 0.5, _fxr.TRANSMUTE_INTERVAL - float(rlvl - 1) * 0.1)
		var amount: int = maxi(1, _fxr.TRANSMUTE_AMOUNT + int(floor(float(dlvl - 1) * 0.5)))
		var timer: float = float(_fxr._trans_timer.get(cell, interval)) - dt
		if timer <= 0.0:
			var lab: Dictionary = s.towers[cell]
			var spent = lab.has("stone") and _fxr.Great.distill(s,cell,lab)
			if not spent and _fxr._trans_total < _fxr.TRANSMUTE_WAVE_CAP:
				var give: int = mini(amount, _fxr.TRANSMUTE_WAVE_CAP - _fxr._trans_total)
				s.material += give
				_fxr._trans_total += give
			timer += interval
		_fxr._trans_timer[cell] = timer


static func _add_zone(_fxr, pos: Vector2, radius: float, dps: float, life: float, cell: Vector2i, recipe: bool, rooted: bool) -> void:
	if _fxr.zones.size() >= _fxr.MAX_ZONES:
		_fxr.zones.pop_front()
	_fxr.zones.append({"pos": pos, "radius": radius, "dps": dps, "ttl": life, "lifetime": life, "cell": cell, "recipe": recipe, "rooted": recipe or rooted})

