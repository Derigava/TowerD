extends RefCounted
## Projectiles and strikes use simulation time. Keep each beam attached to its
## source for the full exposure, even when the source is itself a projectile.
const Optics := preload("res://scripts/ui/laser_art.gd")
const Combo := preload("res://scripts/ui/combo_art.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const Art := preload("res://scripts/ui/bond_art.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Tendril := preload("res://scripts/ui/tendril.gd")
const Impacts := preload("res://scripts/ui/impacts.gd")
const JADE := Color("9edab6")
const AMBER := Color("f5a751")

static func _beam(c,a: Vector2,b: Vector2,unit: float,amount: float,ink: Color) -> void:
	if amount<=0 or a.is_equal_approx(b):
		return
	c.draw_line(a,b,Color(ink,amount*0.19),unit*0.127,true)
	c.draw_line(a,b,Color(ink,amount*0.80),unit*0.061,true)
	c.draw_line(a,b,Color("fffadf",amount),maxf(1,unit*0.024),true)
	Art.light(c,b,unit*0.24,ink,amount*0.68)

static func _jet(c, loc: Vector2, angle: float, span: float, age: float, jade: bool) -> void:
	var back := -Vector2.from_angle(angle)
	var nozzle := loc + back * span * .083
	var pulse := sin(age * 51.) * .15 + sin(age * 83.) * .09
	var length := span * (.19 + pulse * .21)
	var tilt := angle - PI * .5 + .09 * sin(age * 39.)
	var color := Color("92ffe6") if jade else Color("ff9c42")
	Art.light(c, nozzle, span * .125, color, .64)
	Magic.paint(c, Magic.FLAME, nozzle + back * length * .38, length, .86, tilt)
	Art.light(c, nozzle, span * .048, Color("fffacf"), .94)

static func _missile(c,a: Dictionary,u: float,reduced: bool) -> void:
	var loc: Vector2 = c._w2s(a.p)
	if a.mode=="shell":
		var armed: bool = a.get("armed",false)
		if not reduced:
			_jet(c,loc,a.angle,u*(1.54 if armed else 1.0),a.get("age",0.),"G" in a.get("recipe",""))
		if armed:
			Art.light(c,loc,u*0.26,JADE if "G" in a.get("recipe","") else AMBER,0.75)
		c._draw_satellite(loc,a.angle,1.54 if armed else 1.0)
		return
	var charge := smoothstep(0.12,0.54,a.age)
	var jade: bool = a.prism
	var ink := JADE if jade else AMBER
	var size := 1+charge*(1.32 if jade else 0.76)
	if jade and a.age<0.59 and is_same(c.sim.towers.get(a.lens.cell),a.lens.ref):
		var src: Vector2 = c._w2s(a.lens.pos+Fx.LASER_OFFSET)
		var alpha := smoothstep(0.03,0.14,a.age)*(1-smoothstep(0.43,0.59,a.age))
		_beam(c,src,loc,u,alpha,JADE)
		Magic.paint(c,Magic.SPARK,loc,u*0.44,alpha)
	if not reduced:
		for i in range(0, a.tail.size()-1, 3):
			var f: float = float(i+1) / a.tail.size()
			var p: Vector2 = c._w2s(a.tail[i])
			Magic.paint(c, Magic.SMOKE, p, u * (.30-.16*f), f*.26, a.angle+i)
		_jet(c,loc,a.angle,u*size,a.age,jade)
	Art.light(c,loc,u*0.43,ink,charge*0.66)
	c._draw_satellite(loc,a.angle,size)
	if jade:
		var nose := loc+Vector2.from_angle(a.angle)*u*size*0.070
		Magic.paint(c,Magic.SHARD,nose,u*size*0.135,charge,a.angle+PI/3.0,false,JADE)
		Art.light(c,nose,u*0.15,JADE,charge)

static func draw(c,v,reduced: bool) -> void:
	var u: float = c._cell
	for b in v.beams.values():
		if b[0]!=b[1]:
			Optics.stream(c,c._w2s(b[0]+Fx.HIT_OFFSET),c._w2s(b[1]+Fx.HIT_OFFSET),b[3],b[2]*0.78,true)
		for hit in b[4]:
			var mark: Vector2 = c._w2s(hit+Fx.HIT_OFFSET)
			Magic.paint(c,Magic.SPARK,mark,u*0.23,b[2]*0.85,0,false,Optics.ink(b[3]))
	for field in v.stasis:
		c.draw_arc(c._w2s(field.p),1.16*u,0,TAU,40,Color("bedff3",minf(0.55,field.ttl)),1.4,true)
	for a in v.running:
		if a.mode in ["shell","orbit"]:
			_missile(c,a,u,reduced)
		elif a.mode=="sequence":
			Combo.draw(c,a,u,reduced)
	for f in v.flashes:
		var k: String = f.kind
		var progress: float = 1-f.ttl/f.life
		var alpha := 1-smoothstep(0.30,1.0,progress)
		var p: Vector2 = c._w2s(f.from+Fx.HIT_OFFSET)
		var q: Vector2 = c._w2s(f.to+Fx.HIT_OFFSET)
		if f.get("ground",false) and k=="current":
			p = c._w2s(f.from)
		if f.has("hit_id"):
			q = c._victim_points.get(f.hit_id,q)
		if f.has("carrier"):
			p = c._w2s(f.carrier.p)
		if f.has("carrier_end"):
			q = c._w2s(f.carrier_end.p)
		match k:
			"burrow":
				preload("res://scripts/ui/epoch_ground.gd").burrow(c,f,progress,reduced)
			"ray":
				Optics.stream(c,p,q,f.get("power",5),alpha)
			"breach":
				var end := q+p.direction_to(q)*u*0.16
				var start := p.lerp(end,progress*0.93)
				c.draw_line(start,end,Color(AMBER,0.7*alpha),u*0.047,true)
				c.draw_line(start,end,Color(Art.PALE,alpha),maxf(1.0,u*0.021),true)
				Magic.paint(c,Magic.SPARK,q,u*0.26,alpha)
			"debt":
				if not p.is_equal_approx(q):
					Art.thread(c,p,q,"curse",u,alpha,progress,progress,true)
				Magic.paint(c,Magic.CLAW,q,u*(0.47-0.24*progress),alpha,0,false,Color("dbacd6"))
			"join":
				if not reduced:
					Art.light(c,p.lerp(q,progress),u*0.22,Art.PALE,alpha)
			"shard","venom","pod":
				var tile: int = {"shard":Magic.SHARD,"venom":Magic.ACID,"pod":Magic.LEAF}[k]
				var point := p.lerp(q,progress)-Vector2(0,u*0.22*sin(PI*progress))
				Magic.paint(c,tile,point,u*0.29,alpha,0.68*progress)
			"current":
				if p.distance_squared_to(q)>1:
					Magic._bolt(c,p,q,AMBER,progress,alpha)
				Magic.paint(c,Magic.SPARK,q,u*0.29,alpha)
			"grip":
				Tendril.draw(c,{"start":c._w2s(f.from+Fx.pivot("tentacles")),"goal":q,"phase":progress},u,reduced)
			"flare":
				Magic.paint(c,Magic.EMBER,q,u*0.37,alpha,0.3)
			"rocket_boom":
				if not reduced:
					Art.light(c,q,u*(0.58+0.22*(1.0-progress)),Color("ff8829"),0.5*alpha)
					if c._light.active:
						c._light.ripple(q,u*1.05,progress)
				Impacts.draw_blast(c,q,u,progress,reduced)
			"nova":
				Art.light(c,q,u*1.25,AMBER,0.68*alpha)
				Magic.paint(c,Magic.SMOKE,q-Vector2(0,u*progress*0.35),u*(0.65+progress*0.95),alpha*0.82)
				Magic.paint(c,Magic.SPARK,q,u*(0.65+sin(PI*progress)*0.61),alpha)
				if not reduced:
					Magic._burst(c,Magic.EMBER,q,u*1.35,progress,10,alpha)
			_:
				Combo.flash(c,f,p,q,u,progress,alpha,reduced)
