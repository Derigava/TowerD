extends RefCounted
const Art := preload("res://scripts/ui/bond_art.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const Tendril := preload("res://scripts/ui/tendril.gd")
const Leaves := Color("ceed87")
const Ice := Color("c2e8ff")
const Coal := Color("ffc36b")
const Wine := Color("c897d9")

static func _body(c,a: Dictionary) -> Vector2:
	return c._victim_points.get(a.target,c._w2s(a.p+Fx.HIT_OFFSET))

static func draw(c,a: Dictionary,u: float,reduced: bool) -> void:
	var alpha := smoothstep(0.06,0.29,a.age)*(1-smoothstep(a.life-0.26,a.life,a.age))
	var t := 0.0 if reduced else float(a.age)
	var p: Vector2 = c._w2s(a.p)
	match a.style:
		"gate":
			var left: Vector2 = c._w2s(a.gate.from)
			var right: Vector2 = c._w2s(a.gate.to)
			if a.code=="TT":
				var phase := 0.49*smoothstep(0.0,0.23,t)+0.51*smoothstep(a.life-0.29,a.life,t) if not reduced else 0.5
				for hand in [-1,1]:
					var start: Vector2 = (left if hand<0 else right)+Fx.pivot("tentacles")*u
					Tendril.draw(c,{"start":start,"goal":p,"phase":phase,"hand":hand},u,reduced)
			elif a.code=="BB":
				_jaws(c,left,right,u,alpha,0.0)
			else:
				c.draw_line(left,right,Color("e05a29",alpha*0.52),u*0.08,true)
				c.draw_line(left,right,Color(Coal,alpha),1.4,true)
				Art.light(c,p,u*(0.44+0.04*sin(15*t)),Coal,alpha)
		"grasp","seal","spore":
			if a.victim.is_empty():
				return
			var q := _body(c,a)
			if a.style=="grasp":
				var phase := 0.45*smoothstep(0.0,0.41,a.age)+0.10*smoothstep(0.41,1.56,a.age)+0.45*smoothstep(1.56,1.88,a.age)
				var base: Vector2 = c._w2s(a.origin+Fx.pivot("tentacles"))
				Tendril.draw(c,{"start":base,"goal":q,"phase":phase},u,reduced)
				if a.code=="TT":
					var other: Vector2 = c._w2s(a.helpers[0].pos+Fx.pivot("tentacles"))
					Tendril.draw(c,{"start":other,"goal":q,"phase":phase,"hand":-1.0},u,reduced)
				if phase>=0.45 and phase<0.56:
					var color := Art.ink(a.helpers[0].ref.id)
					Art.light(c,q,u*0.28,color,alpha*0.9)
					if not reduced:
						var spine := Tendril.spine(base,q,u,phase)
						var i := floori(fposmod((a.age-0.4)*2.35,1.0)*Tendril.STEPS)
						Art.light(c,spine[i],u*0.13,color,alpha)
			else:
				var seal: bool = a.style=="seal"
				var ink := Wine if seal else Leaves
				var height := u*(0.26+0.09*minf(1.0,a.charge/(a.power if seal else 3.0)))
				# Carry the seal just behind the victim, below its status row.
				var tip := q+Vector2(-0.28,-0.11+0.035*sin(t*6))*u
				Art.thread(c,tip,q,"curse" if seal else "poison",u,alpha*0.64,t,t)
				Art.light(c,tip,height*0.85,ink,alpha*0.64)
				Magic.paint(c,Magic.FEATHER if seal else Magic.ACID,tip,height,alpha,-0.28)
				if not seal and "F" in a.code:
					Magic.paint(c,Magic.EMBER,tip-Vector2(0,height*0.41),height*0.48,alpha)
		"storm":
			var q := p-Vector2(0,0.56+sin(t*5)*0.04)*u
			Art.light(c,q,u*0.39,Ice,alpha*0.85)
			if "I" in a.code:
				Magic.paint(c,Magic.SHARD,q,u*0.41,alpha,0.56)
			Magic.paint(c,Magic.BOLT,q,u*0.40,alpha,0.17*sin(t*9))
			if not reduced:
				Magic._bolt(c,q,p+Fx.HIT_OFFSET*u,Coal,t,alpha*0.71)
		"front","hedge":
			# The actual fire and thickets are painted by the road layer.
			if not reduced:
				var tile := Magic.EMBER if a.style=="front" else Magic.LEAF
				Magic.paint(c,tile,p-Vector2(0,0.1)*u,u*0.32,alpha,0.24*sin(t*8))
		"mirror":
			if a.beat>0:
				var pos := p+Fx.HIT_OFFSET*u
				Art.light(c,pos,u*0.34,Ice,alpha)
				Magic.paint(c,Magic.ICE,pos,u*0.49,alpha,0.54)
				Magic.paint(c,Magic.SPARK,pos,u*0.29,alpha)
		"ice","wire":
			for node in a.nodes:
				if node.left<=0:
					continue
				var q: Vector2 = c._w2s(node.p)
				var grow := smoothstep(0,0.28,node.age)
				if a.style=="ice":
					_crystal(c,q,u,grow,alpha)
				else:
					var b: Vector2 = c._w2s(node.end)
					_jaws(c,q,b,u,grow*alpha,0)
					Art.light(c,q.lerp(b,fposmod(t*1.5,1))+Vector2.UP*u*0.14,u*0.084,Coal,alpha)

static func _jaws(c,a: Vector2,b: Vector2,u: float,alpha: float,close: float) -> void:
	if alpha<=0 or a.distance_squared_to(b)<0.1:
		return
	var n := a.direction_to(b).orthogonal()*u*(0.19-0.14*close)
	for signum in [-1,1]:
		var left: Vector2 = a+signum*n
		var right: Vector2 = b+signum*n
		c.draw_line(left,right,Color("30150a",alpha),maxf(2.1,u*0.049),true)
		c.draw_line(left,right,Color(Coal,alpha),maxf(1,u*0.022),true)
		for foot in [left,right]:
			Magic.paint(c,Magic.SPIKES,foot,u*0.225,alpha,a.angle_to_point(b),signum==1)
			Art.light(c,foot,u*0.094,Coal,alpha)

static func _crystal(c,pos: Vector2,u: float,grow: float,alpha: float) -> void:
	for i in [-1,1,0]:
		var h := u*grow*(0.4 if i==0 else 0.24)
		Magic.paint(c,Magic.ICE,pos+Vector2(i*h*0.42,-h*0.42),h,alpha,0.39*i,i==-1)

static func flash(c,f: Dictionary,p: Vector2,q: Vector2,u: float,t: float,alpha: float,reduced: bool) -> void:
	match f.kind:
		"clamp":
			_jaws(c,p-Fx.HIT_OFFSET*u,q-Fx.HIT_OFFSET*u,u,alpha,sin(PI*t))
			Magic.paint(c,Magic.SPARK,c._w2s(f.contact+Fx.HIT_OFFSET),u*0.45,alpha)
		"facet":
			Magic.paint(c,Magic.SPARK,p,u*0.37,alpha)
			Magic.paint(c,Magic.SPARK,q,u*0.24,alpha)
		"infuse":
			if reduced:
				return
			var src: Vector2 = c._w2s(f.from+Fx.pivot(f.id))
			if f.get("ground",false):
				q = c._w2s(f.to)
			var ink := Art.ink(f.id)
			var x := smoothstep(0,0.81,t)
			var point := src.lerp(q,x)+Vector2.UP*u*sin(x*PI)*0.24
			if f.letter=="Y":
				Magic._bolt(c,src,q,ink,t,alpha)
			elif f.letter=="G":
				Art.thread(c,src,q,f.id,u,alpha,x,t,true)
			else:
				Art.light(c,point,u*0.17,ink,alpha)
				Magic.paint(c,Magic.ELEMENT[f.letter],point,u*0.26,alpha,t*0.7)
		"siphon":
			Art.thread(c,p,q,"curse",u,alpha,t,t,true)
			Magic.paint(c,Magic.FEATHER,p.lerp(q,t),u*0.22,alpha,0.5-t)
		"return":
			Art.thread(c,p,q,"portal",u,alpha,t,t,true)
			Magic.paint(c,Magic.SHARD,p.lerp(q,t),u*0.33,alpha,t*2)
		"gold":
			Magic.paint(c,Magic.GOLD,p.lerp(q,t)+Vector2.UP*sin(t*PI)*u*0.27,u*0.26,alpha)
		"icebud":
			_crystal(c,q-Fx.HIT_OFFSET*u,u,smoothstep(0,0.43,t),alpha)
		"steam":
			Magic.paint(c,Magic.SMOKE,q-Vector2(0,u*t*0.44),u*(0.5+0.47*t),0.76*alpha,0,false,Ice)
			if not reduced:
				Magic._burst(c,Magic.SHARD,q,u*0.72,t,4,alpha)
