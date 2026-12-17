extends RefCounted
const Art := preload("res://scripts/ui/bond_art.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Geo := preload("res://scripts/m2/placement.gd")
const JADE := Color("72dbac")
const GOLD := Color("ffda65")
const COPPER := Color("ff893b")
const CRIMSON := Color("ff4538")

## Use the simulation's output per second, not the frame's damage packet.
## Keep mid-level changes visible without clipping high-level prisms.
static func ink(dps: float) -> Color:
	if dps<60:
		return JADE.lerp(GOLD,smoothstep(5,60,dps))
	if dps<180:
		return GOLD.lerp(COPPER,smoothstep(60,180,dps))
	return COPPER.lerp(CRIMSON,smoothstep(180,520,dps))

static func point(h,c: Vector2i) -> Vector2:
	return h._w2s(Geo.point(c)+Fx.LASER_OFFSET)

static func stream(h,a: Vector2,b: Vector2,dps: float,alpha: float,relay := false) -> void:
	if alpha<=0 or a.distance_squared_to(b)<1:
		return
	var hot := clampf(log(1.0+dps/15.0)/4.3,0,1)
	var col := ink(dps)
	if h._light.active:
		h._light.beam(a,b,h._cell*(.46+.34*hot),col,alpha*(.42+.32*hot))
		h._light.point(b,h._cell*1.06,col,alpha*.55)
	var w := maxf(1.1,h._cell*(0.019+0.033*hot)*(0.72 if relay else 1.0))
	if not h._reduced_effects:
		h.draw_line(a,b,Color(col,alpha*0.17),w*5.3,true)
	h.draw_line(a,b,Color(col,alpha*0.87),w*2.4,true)
	h.draw_line(a,b,Color("ffffed",alpha),w*0.78,true)
	if not h._reduced_effects:
		var phase := fposmod(h._painted_fx.clock*2.6,1.0)
		var pulse := a.lerp(b,phase)
		var fade := sin(phase*PI)*alpha
		h.draw_line(a.lerp(b,maxf(0,phase-.18)),pulse,Color(col,fade*.52),w*3.4,true)
		h.draw_circle(pulse,w*1.28,Color("fffbdc",fade),true,-1,true)
	Art.light(h,b,h._cell*(0.12+0.14*hot),col,0.71*alpha)

static func links(h,lasers) -> void:
	for chain in lasers.active.values():
		if not chain.has("target"):
			continue
		var order: Array = chain.order
		var phase: float = fposmod(chain.age*1.32,1)
		for i in order.size()-1:
			var a := point(h,order[i])
			var b := point(h,lasers.feeds[order[i]])
			var dps: float = lasers.power.get(order[i],5.0)
			stream(h,a,b,dps,0.94,true)
			if h._reduced_effects:
				continue
			# The pulse leaves each lens as it arrives at the preceding one.
			var stage: int = chain.span-chain.depth[order[i]]
			var t := fposmod(phase*2.0-stage*0.32,1.0)
			if chain.pulse>0:
				t = clampf((1.0-chain.pulse/0.46)*chain.span-stage,0.0,1.0)
			var p := a.lerp(b,t)
			Art.light(h,p,h._cell*0.17,ink(dps),0.83*sin(t*PI))
			var step := a.direction_to(b)*minf(h._cell*0.07,a.distance_to(b)*0.09)
			var wing := step.orthogonal()*0.56
			var dart := PackedVector2Array([p+step,p-step+wing,p-step*0.45,p-step-wing])
			h.draw_colored_polygon(dart,Color("fff9da",sin(t*PI)))

static func hint(h,cell: Vector2i,ghost: bool) -> void:
	var path: Array = h.sim.lasers.line(h.sim,cell,ghost)
	if path.size()<2:
		return
	var pct := roundi((h.sim.lasers.gain(path.size())-1.0)*100)
	for c in path:
		var a := point(h,c)
		Art.light(h,a,h._cell*0.25,GOLD,0.48)
		for other in h.sim.lasers.neighbours(c,ghost):
			if c>other:
				continue
			var b := point(h,other)
			h.draw_line(a,b,Color("362013b0"),4.0,true)
			h.draw_line(a,b,Color("ffdd8fd9"),1.6,true)
	var title := "Цепь ×%d   +%d%%" % [path.size(),pct]
	var width: float = h._font_head.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+14
	var pos := point(h,cell)-Vector2(0,h._cell*0.38+16)
	var bounds: Rect2 = h._board_viewport().grow(-6)
	pos.x = clampf(pos.x,bounds.position.x+width/2,bounds.end.x-width/2)
	# Leave every nearby crystal visible, including the far end of a bend.
	var low: float = h._cell_center(cell).y+h._cell*0.42+13
	for c in path:
		var hub := point(h,c)
		if absf(hub.x-pos.x)<width*0.5+h._cell*0.31:
			pos.y = minf(pos.y,hub.y-h._cell*0.31-14)
			low = maxf(low,hub.y+h._cell*0.66+14)
	if pos.y<bounds.position.y+12:
		pos.y = minf(low,bounds.end.y-12)
	h.draw_style_box(h._sb_chip,Rect2(pos-Vector2(width*0.5,11),Vector2(width,22)))
	h._text_c(h._font_head,pos,title,13,Art.PALE)
