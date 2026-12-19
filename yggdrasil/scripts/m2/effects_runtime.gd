extends RefCounted

const Pressure := preload("res://scripts/m2/campaign_pressure.gd")

static func reset(effects) -> void:
	effects.zones.clear()
	effects.mines.clear()
	effects._trans_timer.clear()
	effects._trans_total = 0
	effects._collect_total = 0
	effects._recipe_awarded = 0
	effects._clock = 0.0
	effects._hit_stamp.clear()
	effects._cell_info_cache.clear()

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
	if effects.zones.is_empty():
		return
	var pending = effects.zones
	effects.zones = []
	var live_sim: bool = s.has_method("try_combo")
	# Позиции врагов в этой фазе не меняются: считаем один раз на все зоны.
	var live_enemies: Array = []
	var live_pos := PackedVector2Array()
	var all_enemies: Array = s.enemies
	for ei in all_enemies:
		if float(ei.get("hp", 0.0)) > 0.0:
			live_enemies.append(ei)
			live_pos.append(s._e_pos(ei))
	if live_enemies.is_empty():
		for z in pending:
			z["ttl"] = float(z["ttl"]) - dt
			if float(z["ttl"]) > 0.0:
				effects.zones.append(z)
		return
	for z in pending:
		z["ttl"] = float(z["ttl"]) - dt
		if float(z["ttl"]) <= 0.0:
			continue
		var pos: Vector2 = z["pos"]
		var radius: float = float(z["radius"])
		var dps: float = float(z["dps"])
		var recipe: bool = bool(z.get("recipe", false))
		var tower: Dictionary = s.towers.get(z.cell,{})
		if tower.has("bound"): continue
		if recipe and live_sim: recipe=s.recipe_active(z.cell)
		var roots: bool = live_sim and tower.get("id","")=="roots" and not z.get("combo",false)
		var ground: bool = live_sim and not z.get("rooted",false)
		# Plain roots have no on-hit additions. Recheck consumable marks per victim.
		var plain: bool = roots and tower.get("mods",[]).is_empty() and not effects._near_electric(s,z.cell)
		var aimed := false
		var last_pos := Vector2.ZERO
		var radius_sq := radius * radius
		var dmg := dps * dt
		if roots and live_pos.size() > 5 and s.has_method("expedition_active"):
			var pressure := Pressure.strength(s, s._last_started)
			if pressure > 0.0:
				var covered := 0
				for point in live_pos:
					if pos.distance_squared_to(point) <= radius_sq:
						covered += 1
				dmg *= Pressure.crowd_scale(covered, pressure)
		var effect_kind := String(z.get("effect", "fire"))
		var is_fire := ground and effect_kind == "fire"
		var is_gas := ground and effect_kind == "gas"
		var roots_known: bool = roots and ("roots" in s.memory.known)
		var cell_opt: Vector2i = z["cell"]
		var gas_exposed: Dictionary = z.get("exposed", {})
		var simple_roots: bool = false
		var tower_id := String(tower.get("id", ""))
		var mod_bits := 0
		for mcell in tower.get("mods", []):
			if live_sim and (not s.connected_tower(z.cell) or not s.connected_tower(mcell)): continue
			var mid := String((s.towers.get(mcell, {}) as Dictionary).get("id", ""))
			match mid:
				"poison": mod_bits |= 1
				"curse": mod_bits |= 2
				"cold": mod_bits |= 4
				"fire": mod_bits |= 8
				"electric": mod_bits |= 16
				"link": mod_bits |= 32
		var fast_zone: bool = (tower_id == "roots" or tower_id == "fire") and (mod_bits & (1 | 2 | 32)) == 0
		var own_electric: bool = tower_id == "electric" or (mod_bits & 16) != 0
		var near_e: bool = effects._near_electric(s, cell_opt) if (fast_zone and not own_electric) else false
		var add_cold: bool = (mod_bits & 4) != 0
		var add_fire: bool = (mod_bits & 8) != 0
		var frost_max: float = effects.FROST_MAX
		var charge_step: float = effects.CHARGE_STEP
		var charge_cap: float = effects.CHARGE_CAP
		var on_hit_interval: float = effects.ON_HIT_MIN_INTERVAL
		var clock: float = effects._clock
		var hit_cell_key: int = (cell_opt.x << 32) | (cell_opt.y & 0xffffffff)
		var stamps: Dictionary = effects._hit_stamp
		for li in live_enemies.size():
			var e: Dictionary = live_enemies[li]
			if float(e.get("hp", 0.0)) <= 0.0:
				continue
			var at: Vector2 = live_pos[li]
			var dx := pos.x - at.x
			var dy := pos.y - at.y
			if dx * dx + dy * dy <= radius_sq:
				if not z.get("combo",false) and ((is_fire and e.has("cinder")) or (roots and e.has("dig")) or (is_gas and e.has("filter"))): continue
				if roots_known:
					var site: Dictionary = s.memory.world.road.under(e, true)
					if not site.has("scorch"): site.root = 1
				if roots:
					# A cast locks the tower for the tick. Aim still follows the last hit.
					if not aimed:
						s.try_combo(cell_opt, e)
						aimed = true
					last_pos = at
					# A burning traveller can set one small patch of each thicket alight.
					if float(e.get("burn", 0.0)) > 0.0 and not z.get("charred", false):
						z.charred = true
						effects._add_zone(at, 0.68, 4.0, 1.45, cell_opt)
						effects.zones.back().combo = true
						effects.zones.back().effect = "fire"
						s.volley.flash("flare", at, at, 0.25)
				if is_fire:
					var burn := float(e.get("burn", 0.0))
					if burn <= 0.0:
						if float(e.get("poison", 0.0)) > 0.0:
							effects.Roles.kindle(s, e)
						elif burn < 1.8:
							e["burn"] = 1.8
					elif burn < 1.8:
						e["burn"] = 1.8
				elif is_gas:
					# One dose per cloud, including arrivals after the initial blast.
					var eid := int(e.get("id", -1))
					if not gas_exposed.has(eid):
						gas_exposed[eid] = true
						z["exposed"] = gas_exposed
						s._apply_poison(e)
				var hp_before := float(e.get("hp", 0.0))
				var kind = e.get("kind", "normal")
				if kind != "conductor" and e.get("fn2", "") != "conductor":
					if hp_before > 0.0 and float(e.get("curse", 0.0)) > 0.0 and float(e.get("doom", 0.0)) > 0.0:
						e.debt = float(e.get("debt", 0.0)) + minf(dmg, hp_before) * 0.46
					e["hp"] = hp_before - dmg
				else:
					s._damage(e, dmg)
				if is_fire and hp_before > 0.0 and float(e.get("hp", 0.0)) <= 0.0:
					e.fire_kill = true
				# An actual zone hit routes through on_hit, so a modifier hosted
				# by the zone's tower (e.g. poison) applies to zone damage too.
				if not plain or float(e.get("frost", 0.0)) > 0.0 or float(e.get("charge", 0.0)) > 0.0:
					if fast_zone:
						var fr := float(e.get("frost", 0.0))
						if fr > 0.0:
							var fdamage := minf(fr, frost_max)
							var k0 = e.get("kind", "normal")
							if k0 != "conductor" and e.get("fn2", "") != "conductor":
								var h0 := float(e.get("hp", 0.0))
								if h0 > 0.0 and float(e.get("curse", 0.0)) > 0.0 and float(e.get("doom", 0.0)) > 0.0:
									e.debt = float(e.get("debt", 0.0)) + minf(fdamage, h0) * 0.46
								e["hp"] = h0 - fdamage
							else:
								s._damage(e, fdamage)
							e["frost"] = 0.0
						var ch := float(e.get("charge", 0.0))
						if ch > 0.0:
							var k1 = e.get("kind", "normal")
							if k1 != "conductor" and e.get("fn2", "") != "conductor":
								var h1 := float(e.get("hp", 0.0))
								if h1 > 0.0 and float(e.get("curse", 0.0)) > 0.0 and float(e.get("doom", 0.0)) > 0.0:
									e.debt = float(e.get("debt", 0.0)) + minf(ch, h1) * 0.46
								e["hp"] = h1 - ch
							else:
								s._damage(e, ch)
							e["charge"] = 0.0
							e.discharged = true
						var uid := int(e.get("id", -1))
						var hits: Variant = stamps.get(uid)
						if hits == null:
							if stamps.size() >= effects.MAX_HIT_STAMPS:
								stamps.erase(stamps.keys()[0])
							hits = {}
							stamps[uid] = hits
						var next_ok := float(hits.get(hit_cell_key, -1.0))
						if clock >= next_ok:
							hits[hit_cell_key] = clock + on_hit_interval
							if add_cold:
								e["frost"] = minf(float(e.get("frost", 0.0)) + effects.FROST_BONUS, frost_max)
							if add_fire:
								e["burn"] = minf(float(e.get("burn", 0.0)) + effects.BURN_TIME, effects.BURN_MAX)
							if own_electric or near_e:
								e["charge"] = minf(float(e.get("charge", 0.0)) + charge_step, charge_cap)
					else:
						effects.on_hit(s, cell_opt, e, dmg)
				if recipe:
					# Tag the struck enemy for the recipe, remembering WHICH
					# leader gated it so a deactivated recipe pays no ghost bonus.
					e["rc"] = effects.RECIPE_BONUS
					e["rc_cell"] = cell_opt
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
		if s.towers.get(m.cell,{}).has("bound"):
			effects.mines.append(m)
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
	var burn_dmg: float = effects.BURN_DPS * dt
	var can_combo: bool = s.has_method("try_combo")
	for e in s.enemies:
		var curse := float(e.get("curse", 0.0))
		if curse > 0.0:
			var doom := float(e.get("doom", 0.0))
			if doom > 0.0:
				doom = maxf(0.0, doom - dt)
				e["doom"] = doom
				if doom <= 0.0 or curse <= dt:
					if can_combo:
						effects.Roles.cash_out(s, e)
					else:
						s._damage(e, e.get("debt", 0))
						e.debt = 0.0
			e["curse"] = maxf(0.0, curse - dt)
		var burn := float(e.get("burn", 0.0))
		if e.has("cinder"): e.burn=0.0
		elif burn > 0.0:
			var alive: bool = float(e.get("hp", 0.0)) > 0.0
			var k = e.get("kind", "normal")
			if k != "conductor" and e.get("fn2", "") != "conductor":
				var hp := float(e.get("hp", 0.0))
				if hp > 0.0 and curse > 0.0 and float(e.get("doom", 0.0)) > 0.0:
					e.debt = float(e.get("debt", 0.0)) + minf(burn_dmg, hp) * 0.46
				e["hp"] = hp - burn_dmg
			else:
				s._damage(e, burn_dmg)
			if alive and float(e.get("hp", 0.0)) <= 0.0:
				e.fire_kill = true
			e["burn"] = maxf(0.0, burn - dt)
		var frost := float(e.get("frost", 0.0))
		if frost > 0.0:
			frost = maxf(0.0, frost - dt)
			e["frost"] = frost
			if frost <= 0.0:
				e.fracture = 0
		var charge := float(e.get("charge", 0.0))
		if charge > 0.0:
			e["charge"] = maxf(0.0, charge - dt)
		var res := float(e.get("res_mark", 0.0))
		if res > 0.0:
			e["res_mark"] = maxf(0.0, res - dt)

static func _tick_transmute(effects, s, dt: float) -> void:
	for cell in s.towers:
		if String(s.towers[cell]["id"]) != "transmute" or s.towers[cell].has("bound"):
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
			if not spent:
				if s.has_method("adaptive"):
					effects._trans_total+=s.memory.reactions.pay(s,amount)
				elif effects._trans_total<effects.TRANSMUTE_WAVE_CAP:
					var give := mini(amount,effects.TRANSMUTE_WAVE_CAP-effects._trans_total)
					s.material+=give
					effects._trans_total+=give
			timer += interval
		effects._trans_timer[cell] = timer

static func _add_zone(effects, pos: Vector2, radius: float, dps: float, life: float, cell: Vector2i, recipe: bool, rooted: bool) -> void:
	if effects.zones.size() >= effects.MAX_ZONES:
		effects.zones.pop_front()
	effects.zones.append({"pos": pos, "radius": radius, "dps": dps, "ttl": life, "lifetime": life, "cell": cell, "recipe": recipe, "rooted": recipe or rooted})
