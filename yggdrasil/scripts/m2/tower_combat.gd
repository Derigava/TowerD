extends RefCounted

const Pressure := preload("res://scripts/m2/campaign_pressure.gd")
const Talents = preload("res://scripts/m2/talents.gd")
const Roles := preload("res://scripts/m2/roles.gd")
const Combos = preload("res://scripts/m2/combos.gd")

static func update_towers(s, dt: float) -> void:
	var cells = s._sorted_cells()
	s.lasers.prepare(s,dt)
	# Advance all clocks before arbitration. Earlier entry into range wins,
	# with stable board order for simultaneous shots.
	for cell in cells:
		var tower: Dictionary = s.towers[cell]
		if tower.has("combo_cd"):
			tower.combo_cd = maxf(0,tower.combo_cd - dt)
		s._cd[cell] = maxf(0.0, float(s._cd.get(cell,0.0)) - dt)
	for cell in cells:
		var t: Dictionary = s.towers[cell]
		if t.has("unsealed"):
			t.unsealed-=dt
			if t.unsealed<=0: t.erase("unsealed")
		if t.has("bound"):
			t.bound_age=minf(1,t.get("bound_age",0.0)+dt)
			continue
		if s.memory.world.currents.relays.has(cell): continue
		Talents.tick(s,cell,t,dt)
		var id: String = t.id
		if id=="laser" and s.lasers.feeds.has(cell):
			# A relay does not also deal normal local beam damage. It may
			# still lead a different formation if a local target is available.
			if t.learned and t.get("skill_cd",0)<=0 and not Combos.formation(s,cell,true).is_empty():
				var local = s._targets_in_range(s._center(cell),s.tower_range(cell),"single",s.target_priority(cell))
				if not local.is_empty():
					s.try_combo(cell,local[0])
			continue
		if s._M1_ATTACKERS.has(id):
			update_m1_tower(s,cell, t, id, dt)
		elif s._M2_ATTACKERS.has(id):
			update_m2_tower(s,cell, t, id, dt)

static func update_m1_tower(s, cell: Vector2i, t: Dictionary, id: String, dt: float) -> void:
	var atk: Dictionary = s.BASE_ATTACK[id]
	var kind: String = atk["kind"]
	var dmg: float = s._tower_damage(cell)
	var radius: float = s.tower_range(cell)
	var origin: Vector2 = s._center(cell)
	if kind == "beam":
		do_beam(s,cell, dt, dmg, radius, origin)
		return
	if s._cd[cell] > 0.0:
		return
	var targets: Array = s._targets_in_range(origin, radius, kind, s.target_priority(cell))
	if targets.is_empty():
		return
	var fired = s.try_combo(cell,targets[0])
	s._cd[cell] = s._tower_interval(cell)
	if fired:
		return
	if id == "tentacles" and targets.size() > 5:
		dmg *= Pressure.crowd_scale(targets.size(), Pressure.strength(s, s._last_started))
	for e in targets:
		if id=="turret":
			Roles.turret(s,cell,e,dmg)
		else:
			var hit := Roles.repeated(s,e,id,dmg)
			s._damage(e,hit)
			if id=="poison":
				Roles.poison(s,e)
			s._fx.on_hit(s,cell,e,hit)
		s._emit_shot(origin, s._e_pos(e), id)
		if id=="tentacles":
			s.shots.back().victim = e.id

static func update_m2_tower(s, cell: Vector2i, t: Dictionary, id: String, dt: float) -> void:
	if s._cd[cell] > 0.0:
		return
	if id in ["seeds","roots"]:
		s._cd[cell] = s._tower_interval(cell)
		s._fx.attack(s,cell,[],dt)
		return
	var targets: Array = s._targets_in_range(s._center(cell),s.tower_range(cell),"single",s.target_priority(cell))
	if targets.is_empty():
		return
	var fired: bool = s.try_combo(cell,targets[0])
	s._cd[cell] = s._tower_interval(cell)
	if fired:
		return
	s._fx.attack(s, cell, targets, dt)

static func do_beam(s, cell: Vector2i, dt: float, dmg: float, radius: float, origin: Vector2) -> void:
	var targets: Array = s._targets_in_range(origin, radius, "single", s.target_priority(cell))
	if targets.is_empty():
		s._ramp.erase(cell)
		return
	var e: Dictionary = targets[0]
	var chain: Dictionary = s.lasers.active.get(cell,{})
	var cast = s.try_combo(cell,e)
	if not chain.is_empty():
		s.lasers.charge(s,cell,e,cast)
	if cast or e.hp<=0:
		return
	var st: Dictionary = s._ramp.get(cell, {"id": -1, "time": 0.0})
	if st.id==e.id:
		st.time += dt
	else:
		st = {"id": e.id, "time": 0.0}
	s._ramp[cell] = st
	var heat: float = st.time
	var dps = s._beam_power(cell,dmg,heat)
	if not chain.is_empty():
		# The crystals keep part of their heat when switching targets.
		heat = maxf(heat,minf(1.1,chain.age*0.65))
		dps = s.lasers.collect(s,cell,heat)
		dps *= s.lasers.gain(chain.order.size())
	Roles.laser(s,cell,e,dt,dps,heat)
	s._emit_shot(origin, s._e_pos(e), "laser")
