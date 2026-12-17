extends RefCounted

## Screen-space flight. All positions derive from the simulation clock, including
## the brass and smoke that briefly outlive the shot. No extra timers on pause.
const Fx := preload("res://scripts/ui/painted_fx.gd")
const ART := preload("res://assets/animation/invocation.png")
const HITS := preload("res://assets/animation/impacts.png")
const ROCKET := preload("res://assets/animation/flight.png")
const SHARD := Rect2(320,8,300,296)
const FLAME := Rect2(640,6,270,300)
const FEATHER := Rect2(636,319,288,300)
const DROP := Rect2(83,868,77,111)
const SMOKE := Rect2(775,1292,238,235)


static func draw(c: CanvasItem,d: Dictionary,unit: float,reduced: bool) -> bool:
	# Draw the remaining trail behind a hit, then leave the impact to its own pass.
	if d.tag == "impact" or d.tag == "boom":
		if not reduced:
			if d.kind == "turret":
				_brass(c,d,unit)
			elif d.kind == "rocket":
				_exhaust(c,d,unit)
		return false
	if d.tag != "comet" and d.tag != "rocket":
		return false
	var size_px := float(d.size.x)
	match d.kind:
		"turret":
			if not reduced:
				_brass(c,d,unit)
			_tracer(c,d,size_px)
		"rocket":
			if not reduced:
				_exhaust(c,d,unit)
			var frame := Rect2(Fx.EDGES[d.col],0,Fx.EDGES[d.col+1]-Fx.EDGES[d.col],Fx.EDGES[1])
			_stamp(c,ROCKET,frame,d.center,d.rot,d.size,Vector2(0.54,0.50))
		"cold":
			_icicle(c,d,size_px,reduced)
		"fire":
			_ember(c,d,size_px,reduced)
		"curse":
			_quill(c,d,size_px,reduced)
		"poison":
			_venom(c,d,maxf(8.0,size_px),reduced)
		_:
			return false
	return true


static func _stamp(c: CanvasItem,sheet: Texture2D,source: Rect2,p: Vector2,angle: float,
		extent: Vector2,anchor := Vector2(0.5,0.5),tint := Color.WHITE) -> void:
	c.draw_set_transform(p,angle)
	c.draw_texture_rect_region(sheet,Rect2(-anchor*extent,extent),source,tint)
	c.draw_set_transform(Vector2.ZERO)


static func _tracer(c: CanvasItem,d: Dictionary,s: float) -> void:
	var v := Vector2.from_angle(d.rot)
	var p: Vector2 = d.center
	var tail := minf(d.start.distance_to(p),s*2.05)
	var tip := p+v*s*0.39
	c.draw_line(p-v*tail,p,Color("db8e3985"),maxf(s*0.19,1.0),true)
	c.draw_line(p-v*s*0.37,tip,Color("ae5f22"),maxf(s*0.41,2.0),true)
	c.draw_line(p-v*s*0.23,tip,Color("fff3b8"),maxf(s*0.22,1.0),true)


static func _brass(c: CanvasItem,d: Dictionary,unit: float) -> void:
	var t := float(d.age)/0.29
	if t>=1.0:
		return
	var dir := Vector2.from_angle(d.rot)
	var port: Vector2 = d.start-Fx.barrel_vector("turret",d.rot)*unit*0.72
	var drift := dir.orthogonal()*0.42-dir*0.14
	# One short bounce after the spinning shell hits the ground.
	var u := minf(t/0.69,1.0)
	var height := 0.36*(1.0-u)+0.84*u*(1.0-u)
	if t>0.69:
		height = 0.055*sin(PI*(t-0.69)/0.31)
	var p := port+unit*(drift*t+Vector2.DOWN*(0.36-height))
	var axis := Vector2.from_angle(d.rot+10.7*t)*unit*0.044
	var alpha := 1.0-smoothstep(0.65,1.0,t)
	c.draw_line(p-axis,p+axis,Color(Color("743f18"),alpha),maxf(2,unit*0.051),true)
	c.draw_line(p-axis,p+axis,Color(Color("ffcd71"),alpha),maxf(1,unit*0.027),true)


static func _exhaust(c: CanvasItem,d: Dictionary,unit: float) -> void:
	var path: Vector2 = d.goal-d.start
	var span := path.length()
	if span<1.0:
		return
	var bend := Vector2(-path.y,path.x)/span*Fx.ARC*maxf(span,unit*0.5)
	var count := clampi(ceili(span/unit*5.0),3,18)
	# Sample actual points on the sin² trajectory, so bends stay visible as
	# the projectile accelerates. Each wisp is left in place after emission.
	for i in count:
		var f := (float(i)+0.5)/count
		var elapsed := float(d.age)-f*float(d.flight)
		if elapsed<=0.0:
			break
		var u := elapsed/0.22
		if u>=1.0:
			continue
		var curve := sin(PI*f)
		var p: Vector2 = d.start+path*f+bend*curve*curve
		p += unit*u*Vector2(0.05*sin(12.0*f),-0.19)
		var span_px := unit*(0.18+u*0.33)
		var alpha := 0.46*(1.0-smoothstep(0.12,1.0,u))
		_stamp(c,HITS,SMOKE,p,0.8*sin(i*1.7),Vector2.ONE*span_px,Vector2(0.5,0.5),
			Color(1.08,1.02,1.0,alpha))


static func _icicle(c: CanvasItem,d: Dictionary,s: float,reduced: bool) -> void:
	var dir := Vector2.from_angle(d.rot)
	var p: Vector2 = d.center
	if not reduced:
		var side := dir.orthogonal()
		for i in 3:
			var t := fposmod(float(d.phase)*2.0+0.333*i,1.0)
			var back := s*(0.45+t*1.3)
			if back>d.start.distance_to(p):
				continue
			var dust := p-dir*back+side*s*t*0.28*cos(i*3.0)
			c.draw_line(dust,dust+dir*s*0.33,Color(0.75,0.92,1.0,0.76*(1.0-t)),1.25,true)
	_stamp(c,ART,SHARD,p,d.rot+PI/4,Vector2.ONE*s*1.13)
	c.draw_line(p-dir*s*0.22,p+dir*s*0.29,Color("d4f4ffd0"),1.0,true)


static func _ember(c: CanvasItem,d: Dictionary,s: float,reduced: bool) -> void:
	var p: Vector2 = d.center
	var dir := Vector2.from_angle(d.rot)
	var side := dir.orthogonal()
	if not reduced:
		for i in 4:
			var u := fposmod(float(d.phase)*1.6+0.25*i,1.0)
			var gap := (0.44+u*1.15)*s
			if gap>d.start.distance_to(p):
				continue
			var ash := p-dir*gap+side*sin(i*5.2+u*3.0)*u*s*0.21+Vector2.UP*s*0.4*u*u
			c.draw_line(ash,ash+dir*s*0.16,Color(1.0,0.63,0.19,0.88*(1.0-u)),1.5,true)
	if not reduced and c._combat_atlas.baked:
		c._combat_atlas.stamp(c,c._combat_atlas.FLAME,p-dir*s*.31,s*1.45,d.phase,1.0,d.rot)
		return
	var wave := 0.0 if reduced else sin(d.phase*15.0)
	_stamp(c,ART,FLAME,p,d.rot-PI/2+wave*0.13,Vector2(0.61,1.05+0.12*wave)*s,Vector2(0.36,0.85))
	c.draw_circle(p,s*0.115,Color("ffe791"),true,-1,true)


static func _quill(c: CanvasItem,d: Dictionary,s: float,reduced: bool) -> void:
	var side := Vector2.from_angle(d.rot).orthogonal()
	var t := float(d.phase)
	var p: Vector2 = d.center
	var flutter := 0.0 if reduced else sin(t*TAU)*sin(t*PI)
	p += side*flutter*s*0.63
	var tilt := float(d.rot)+PI/4+0.33*flutter
	if not reduced:
		# Ink ribbon unwinds along the same serpentine path as the quill.
		var last := p
		for i in range(1,7):
			var u := maxf(0.0,t-i*0.048)
			var here: Vector2 = d.start.lerp(d.goal,u)+side*sin(u*TAU)*sin(u*PI)*s*0.63
			c.draw_line(last,here,Color(0.77,0.47,0.91,0.74-0.1*i),s*(0.20-i*0.025),true)
			if u<=0.0:
				break
			last = here
	_stamp(c,ART,FEATHER,p,tilt,Vector2.ONE*s*1.14,Vector2(0.47,0.54),Color(1.65,1.25,1.72))
	c.draw_line(p,p+Vector2.from_angle(tilt-PI/4)*s*0.44,Color("edb6f7"),1.2,true)


static func _venom(c: CanvasItem,d: Dictionary,s: float,reduced: bool) -> void:
	var t := float(d.phase)
	var path: Vector2 = d.goal-d.start
	var height := minf(s*2.25,path.length()*0.21)
	var p: Vector2 = d.center+Vector2.UP*height*(4.0*t*(1.0-t))
	var velocity := path+Vector2.UP*height*4.0*(1.0-2.0*t)
	if not reduced:
		for i in range(1,4):
			var u := t-0.074*i
			if u<=0.0:
				break
			var q: Vector2 = d.start+path*u+Vector2.UP*height*(4.0*u*(1.0-u))
			q.y += s*0.17*i*t
			c.draw_circle(q,s*(0.20-i*0.044),Color("d5ed60ba"),true,-1,true)
	_stamp(c,HITS,DROP,p,velocity.angle()-1.82,Vector2(0.84,1.3)*s,Vector2(0.46,0.71))
