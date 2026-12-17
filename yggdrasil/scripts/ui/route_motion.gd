extends RefCounted

const Art := preload("res://scripts/ui/bond_art.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const DURATIONS := {"portal":0.52,"seeds":0.37,"electric":0.21,"resonance":0.33}
var _active := []
var _board := {}

func tick(s,dt: float) -> void:
	if not is_same(s.towers,_board):
		_active.clear()
		_board = s.towers
	for i in range(_active.size()-1,-1,-1):
		var ev: Dictionary = _active[i]
		ev.age += dt
		if ev.age>=ev.life:
			_active.remove_at(i)
	for shot in s.shots:
		if DURATIONS.has(shot.kind) and not _active.any(func(item): return is_same(item.shot,shot)):
			_active.append({"age":0.0,"shot":shot,"life":DURATIONS[shot.kind]})
			if _active.size()>32:
				_active.pop_front()

# Sample the rollback in route order rather than crossing the inside of a bend.
static func position(points: PackedVector2Array,progress: float) -> Vector2:
	var x := clampf(progress,0,1)*(points.size()-1)
	var at := roundi(x)
	if at>0 and at<points.size()-1 and absf(x-at)<0.30:
		var p := points[at]
		var s := (x-at+0.3)/0.6
		return p+0.3*((points[at-1]-p)*(1-s)*(1-s)+(points[at+1]-p)*s*s)
	var i := mini(floori(x),points.size()-2)
	return points[i].lerp(points[i+1],x-i)

# At a corner the centre of the painted arc sits just inside the grid vertex.
static func on_road(points: PackedVector2Array,strokes: Array) -> PackedVector2Array:
	var aligned := points.duplicate()
	for i in [0,-1]:
		var snap := preload("res://scripts/m2/placement.gd").nearest_road(points[i],strokes,0.19)
		if snap.is_finite():
			aligned[i] = snap
	return aligned

static func trace(c,points: PackedVector2Array,clock: float,alpha: float) -> void:
	if points.size()<2:
		return
	var n := (points.size()-1)*12
	var path := PackedVector2Array()
	for i in n+1:
		path.append(c._w2s(position(points,float(i)/n)))
	var ink := Color("f5d596")
	c.draw_polyline(path,Color(Color("1d1426"),0.76*alpha),4.4,true)
	c.draw_polyline(path,Color(ink,0.84*alpha),1.55,true)
	for i in points.size()-1:
		var t := (i+0.2+0.6*fposmod(clock*0.88,1.0))/(points.size()-1)
		var a: Vector2 = c._w2s(position(points,t-0.012))
		var b: Vector2 = c._w2s(position(points,t))
		var v := a.direction_to(b)*clampf(c._cell*0.095,3.0,8.0)
		var side := v.orthogonal()*0.63
		c.draw_polyline(PackedVector2Array([b-v-side,b,b-v+side]),Color(ink,alpha),2,true)

func draw(c,reduced: bool) -> void:
	var unit: float = c._cell
	for ev in _active:
		var s: Dictionary = ev.shot
		var a: Vector2 = c._w2s(s.from)
		var b: Vector2 = c._w2s(s.to)
		var u: float = ev.age/ev.life
		var opacity := smoothstep(0.0,0.12,u)*(1-smoothstep(0.52,1.0,u))
		match s.kind:
			"portal":
				var points: PackedVector2Array = s.get("points",PackedVector2Array([s.from,s.to]))
				if points.size()<2:
					continue
				points = on_road(points,c.sim.road_strokes)
				var pulse: Vector2 = c._w2s(position(points,u))
				c._light.point(pulse,unit*1.45,Color("68baff"),opacity)
				Art.light(c,pulse,unit*0.34,Color("caddea"),opacity)
				if not reduced:
					for j in range(1,8):
						var pos: Vector2 = c._w2s(position(points,maxf(0,u-0.024*j)))
						Art.light(c,pos,unit*0.24,Color("a0bbdf"),opacity*(1-j*0.12))
			"seeds":
				var source := a-Vector2.DOWN*unit*0.32
				var seed := source.lerp(b,u)-Vector2.DOWN*unit*(0.66*sin(PI*u))
				Magic.paint(c,Magic.LEAF,seed,unit*0.25,opacity,0.85*u)
			"electric","resonance":
				a += Vector2.UP*unit*0.36
				b += Vector2.UP*unit*0.24
				c._light.beam(a,b,unit*.85,Color("a5cfff"),opacity*.54)
				c._light.point(b,unit*1.8,Color("acdeff"),opacity*.62)
				if not reduced:
					Magic._bolt(c,a,b,Color("ffb548"),u,opacity)
					if c._combat_atlas.baked:
						# Anchor the branch to vertex 6 of the main bolt.
						var fork := Magic.bolt_point(a,b,6,u)
						var side := a.direction_to(b).orthogonal()*unit*.19
						Magic._bolt(c,fork,b+side,Color("ffcf68"),u*.7,opacity*.53)
						c._combat_atlas.stamp(c,c._combat_atlas.SPARK,b,unit*.86,u,opacity)
						continue
				Magic.paint(c,Magic.BOLT,b-Vector2.DOWN*unit*0.15,unit*0.55,opacity*0.82)
