extends RefCounted

static func reset(effects) -> void:
	effects.zones.clear()
	effects.mines.clear()
	effects._trans_timer.clear()
	effects._trans_total = 0
	effects._collect_total = 0
	effects._recipe_awarded = 0
	effects._clock = 0.0
	effects._hit_stamp.clear()

# ---------------------------------------------------------------- tick
static func tick(effects, s, dt: float) -> void:
	if dt <= 0.0:
		return
	effects._clock += dt
	_tick_zones(effects, s, dt)
	_tick_mines(effects, s, dt)
	_tick_status(effects, s, dt)
	_tick_transmute(effects, s, dt)

static func _tick_zones(effects, s, dt: float) -> void:
	var pending = effects.zones
	effects.zones = []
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
		var plain: bool = roots and tower.get("mods",[]).is_empty() and not effects._near_electric(s,z.cell)
		var aimed = false
		var last_pos = Vector2.ZERO
		for e in s.enemies:
			if float(e.get("hp", 0.0)) <= 0.0:
				continue
			var at: Vector2 = s._e_pos(e)
			if pos.distance_squared_to(at) <= radius*radius:
				if roots and "roots" in s.memory.known:
					var site: Dictionary = s.memory.world.road.under(e,true)
					if not site.has("scorch"): site.root = 1
				if roots:
					# A cast locks the tower for the tick. Aim still follows the last hit.
					if not aimed:
						s.try_combo(z.cell,e)
						aimed = true
					last_pos = at
					# A burning traveller can set one small patch of each thicket alight.
					if e.get("burn",0)>0 and not z.get("charred",false):
						z.charred = true
						effects._add_zone(at,0.68,4.0,1.45,z.cell)
						effects.zones.back().combo = true
						effects.zones.back().effect = "fire"
						s.volley.flash("flare",at,at,0.25)
				if ground:
					if z.get("effect","fire")=="fire":
						effects.Roles.kindle(s,e)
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
					effects.on_hit(s, z["cell"], e, dps * dt)
				if recipe:
					# Tag the struck enemy for the recipe, remembering WHICH
					# leader gated it so a deactivated recipe pays no ghost bonus.
					e["rc"] = effects.RECIPE_BONUS
					e["rc_cell"] = z["cell"]
		if aimed:
			tower.aim = last_pos
		effects.zones.append(z)
	if effects.zones.size() > effects.MAX_ZONES:
		effects.zones = effects.zones.slice(-effects.MAX_ZONES)

static func harvest_remaining(effects, s) -> void:
	for i in range(effects.mines.size()-1,-1,-1):
		if effects.mines[i].get("graft","")=="DSm":
			effects.Great.harvest(s,effects.mines[i])
			effects.mines.remove_at(i)

static func _tick_mines(effects, s, dt: float) -> void:
	var pending = effects.mines
	effects.mines = []
	for m in pending:
		m["ttl"] = float(m["ttl"]) - dt
		if float(m["ttl"]) <= 0.0:
			effects.Great.harvest(s,m)
			continue
		if m.get("arming",0)>0:
			m.arming -= dt
			if m.arming>0:
				effects.mines.append(m)
				continue
		var pos: Vector2 = m["pos"]
		var spent: bool = false
		for e in s.enemies:
			if float(e.get("hp", 0.0)) <= 0.0:
				continue
			if pos.distance_to(s._e_pos(e)) <= effects.MINE_TRIGGER:
				if s.has_method("try_combo") and s.towers.has(m.cell) and s.towers[m.cell].id == "seeds" and not m.get("combo",false):
					s.try_combo(m.cell,e)
				s._damage(e, float(m["damage"]))
				if s.has_method("try_combo"):
					effects.Roles.harvest_mine(s,e,m)
					if not m.has("graft"):
						for patch in effects.zones:
							if patch.get("rooted",false) and pos.distance_to(patch.pos)<=patch.radius:
								s.Talents.hold(e,"snare",0.58)
								break
					if m.has("graft"):
						s.volley.Living.germinate(s,m,e)
				# A mine's actual hit routes through on_hit (poison + host mods).
				effects.on_hit(s, m["cell"], e, float(m["damage"]))
				# «Корни-сборщики» (§6.2): while the recipe on the planting
				# SEEDS tower is active, a triggered seed also grows a damaging
				# roots zone at the struck point ("seeds grow roots").
				if effects._recipe_active_cell(s, m.get("cell", effects.SENTINEL)):
					var sprout: Vector2 = s._e_pos(e)
					# Actual sprouting: a triggered seed grows a roots zone. Emit a
					# `recipe_roots` event so the combo's payoff is visible in battle.
					effects._emit(s, m["pos"], sprout, "recipe_roots", effects.RADIUS_ROOTS)
					effects._add_zone(sprout, effects.RADIUS_ROOTS,
						effects.DPS_ROOTS, effects.LIFE_ROOTS, m["cell"], true)
				spent = true
				break
		if not spent:
			effects.mines.append(m)
	if effects.mines.size() > effects.MAX_MINES:
		effects.mines = effects.mines.slice(-effects.MAX_MINES)

static func _tick_status(effects, s, dt: float) -> void:
	for e in s.enemies:
		if float(e.get("curse", 0.0)) > 0.0:
			if e.get("doom",0)>0:
				e.doom = maxf(0,e.doom-dt)
				if e.doom<=0 or e.curse<=dt:
					if s.has_method("try_combo"):
						effects.Roles.cash_out(s,e)
					else:
						s._damage(e,e.get("debt",0))
						e.debt = 0.0
			e["curse"] = maxf(0.0, float(e["curse"]) - dt)
		# 1.1 burning (fire modifier): a bounded DoT status.
		if float(e.get("burn", 0.0)) > 0.0:
			var alive: bool = e.hp>0
			s._damage(e, effects.BURN_DPS * dt)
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

static func _tick_transmute(effects, s, dt: float) -> void:
	for cell in s.towers:
		if String(s.towers[cell]["id"]) != "transmute":
			continue
		# rate row = production frequency (higher row -> shorter interval, floored);
		# damage row = effect strength (material per tick). The per-wave cap still
		# hard-bounds the output, so no rate battery can degenerate.
		var rlvl: int = effects._effect_level(s, cell, "rate")
		var dlvl: int = effects._effect_level(s, cell, "damage")
		var interval: float = maxf(effects.TRANSMUTE_INTERVAL * 0.5, effects.TRANSMUTE_INTERVAL - float(rlvl - 1) * 0.1)
		var amount: int = maxi(1, effects.TRANSMUTE_AMOUNT + int(floor(float(dlvl - 1) * 0.5)))
		var timer: float = float(effects._trans_timer.get(cell, interval)) - dt
		if timer <= 0.0:
			var lab: Dictionary = s.towers[cell]
			var spent = lab.has("stone") and effects.Great.distill(s,cell,lab)
			if not spent and effects._trans_total < effects.TRANSMUTE_WAVE_CAP:
				var give: int = mini(amount, effects.TRANSMUTE_WAVE_CAP - effects._trans_total)
				if s.has_method("adaptive") and "gold" in s.memory.known:
					s.memory.world.currents.income(s,0,0,give)
				else: s.material += give
				effects._trans_total += give
			timer += interval
		effects._trans_timer[cell] = timer

static func _add_zone(effects, pos: Vector2, radius: float, dps: float, life: float, cell: Vector2i, recipe: bool, rooted: bool) -> void:
	if effects.zones.size() >= effects.MAX_ZONES:
		effects.zones.pop_front()
	effects.zones.append({"pos": pos, "radius": radius, "dps": dps, "ttl": life, "lifetime": life, "cell": cell, "recipe": recipe, "rooted": recipe or rooted})
