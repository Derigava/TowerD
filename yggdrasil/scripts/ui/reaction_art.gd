extends RefCounted
const Ink=preload("res://scripts/ui/bond_art.gd")
const DARK=Color("20152d")
const GOLD=Color("f7c878")
const LILAC=Color("deb6ff")

static func seal(h,t,p: Vector2,u: float) -> void:
	var time: float=0 if h._reduced_effects else h._anim_t
	if t.has("discord"):
		var fade := smoothstep(0,0.4,minf(t.discord,5-t.discord))
		Ink.light(h,p,u,Color("392557"),0.85*fade)
		for j in 3:
			var a := time*1.4+j*TAU/3
			var q := p+Vector2.from_angle(a)*u*0.12
			for k in 3:
				var start := a+k*0.48
				var r := u*(0.53+0.065*sin(time*6+j+k))
				h.draw_arc(q,r,start,start+0.38,6,Color(DARK,fade),4,true)
				h.draw_arc(q,r,start,start+0.38,6,Color(Color("8affef") if k==1 else LILAC,fade),1.7,true)
			var b := q+Vector2.from_angle(a)*u*0.6
			h.draw_polyline(PackedVector2Array([b,b+Vector2(3,-5),b+Vector2(-1,-6),b+Vector2(2,-11)]),Color(LILAC,fade),1.4,true)
		return
	var f: float = smoothstep(0,0.48,t.get("bound_age",1.0)) if t.has("bound") else t.unsealed/0.6
	if h._reduced_effects: f=1 if t.has("bound") else 0
	var radius := u*(0.57+0.3*(1-f))
	h.draw_circle(p,u*0.54,Color(DARK,0.79*f))
	for side in [-1,1]:
		var d := Vector2(side,0.72).normalized()
		for i in range(-4,5):
			var q := p+d*radius*i*0.26
			var v := d*radius*0.18
			var b := v.orthogonal()*(0.35 if i%2 else 0.63)
			var loop := PackedVector2Array([q-v,q-b,q+v,q+b,q-v])
			h.draw_polyline(loop,Color(DARK,f),3.6,true)
			h.draw_polyline(loop,Color(LILAC,f),1.35,true)
	Ink.light(h,p,u*0.43,LILAC,f*(0.7+0.21*sin(time*4)))
	h.draw_circle(p,u*0.18,Color(DARK,f))
	h.draw_arc(p,u*0.18,0,TAU,14,Color(GOLD,f),1.6,true)
	h.draw_line(p-Vector2.DOWN*u*0.1,p+Vector2.DOWN*u*0.1,Color(LILAC,f),2,true)

static func beast_box(p: Vector2,u: float) -> Rect2:
	return Rect2(p-Vector2(0.97,1.25)*u,Vector2(1.94,1.33)*u)

static func dust(h,p: Vector2,u: float,clock: float) -> void:
	if h._reduced_effects: return
	for i in 9:
		var age := fposmod(clock*1.6+0.28*i,1.0)
		var mote := p+Vector2((i%2*2-1)*(0.16+0.45*age),-0.07*sin(PI*age))*u
		Ink.light(h,mote,u*0.15,Color("cea792"),0.47*sin(PI*age))

static func shaman_box(p: Vector2,u: float) -> Rect2:
	return Rect2(p-Vector2(0.69,1.34)*u,Vector2(1.38,1.4)*u)

static func ritual(h,p: Vector2,u: float,dir: String) -> void:
	if h._reduced_effects: return
	var t: float=h._anim_t
	var shoulder := p+Vector2(0,-0.78)*u
	var seals: Array=h.sim.memory.reactions.seals
	for i in mini(3,seals.size()):
		Ink.thread(h,shoulder,h._cell_center(seals[i]),"curse",u,0.56,fposmod(t*0.6,1),t)
	Ink.light(h,shoulder,u*0.79,Color("b44bf3"),0.42)
	if dir in ["w","e"]:
		var staff := p+Vector2(-0.52 if dir=="w" else 0.52,-1.10)*u
		Ink.light(h,staff,u*0.28,LILAC,0.7+0.15*sin(t*4))

static func rift(h,p: Vector2,u: float,age: float) -> void:
	var f := smoothstep(0,0.4,age)*smoothstep(0,1.0,4-age)
	var opening := smoothstep(0,1.1,age) if not h._reduced_effects else 1.0
	var core := p+Vector2.DOWN*u*0.06
	Ink.light(h,p,u*1.6,Color("ef693a"),f*0.65)
	for i in 8:
		var d := Vector2.from_angle(i*TAU/8+0.27)
		var tip := d*(0.98+0.23*sin(i*17.0))*opening
		var points := PackedVector2Array()
		for j in 6:
			var v := tip*(j/5.0)+d.orthogonal()*sin(i*7+j*9)*0.09
			points.append(core+v*Vector2(1,0.44)*u)
		h.draw_polyline(points,Color(DARK,f),u*0.085,true)
		h.draw_polyline(points,Color(Color("ff994e"),f),u*0.028,true)
	for side in [-1,1]:
		var eye := p+Vector2(side*0.23,-0.54)*u
		Ink.light(h,eye,u*0.42,Color("ff521b"),f)
		h.draw_line(eye,eye+Vector2(side*0.16,-0.07)*u,Color(GOLD,f),u*0.055,true)
	if not h._reduced_effects: dust(h,p,u,age)
