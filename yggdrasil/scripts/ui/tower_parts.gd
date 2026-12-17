extends RefCounted

# Each moving part is isolated, so mip levels never sample adjacent pieces.
const Growth := preload("res://scripts/ui/tower_growth.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const SHEET := preload("res://assets/sprites/assemblies.png")
const SUPPORT := preload("res://assets/sprites/artifacts.png")
const FOUNDATIONS := preload("res://assets/sprites/foundations.png")
# Transparent gutters measured on the painted sheet. The two stems at either
# edge of a foundation must not bleed into its neighbour when zoomed out.
const PLINTH := {
	"turret":Rect2i(12,35,317,218), "laser":Rect2i(333,40,318,215), "rocket":Rect2i(654,40,317,211),
	"tentacles":Rect2i(976,40,312,211), "curse":Rect2i(1293,40,326,215), "link":Rect2i(1621,40,318,212),
	"fire":Rect2i(7,295,323,215), "cold":Rect2i(333,295,318,219), "electric":Rect2i(652,295,322,215),
	"slow":Rect2i(975,295,316,214), "haste":Rect2i(1295,295,319,214), "portal":Rect2i(1618,295,322,216),
	"roots":Rect2i(8,556,323,215), "seeds":Rect2i(332,557,321,213), "collector":Rect2i(654,557,319,216),
	"poison":Rect2i(974,557,315,215), "transmute":Rect2i(1293,557,324,215), "expander":Rect2i(1620,557,317,220)
}
const FOOT := ["_brass","_veil","_ice","_leaf"]
const PARTS := {
	"_brass":Rect2i(12,48,302,231), "_veil":Rect2i(322,25,298,256),
	"_ice":Rect2i(633,34,302,250), "_leaf":Rect2i(948,33,302,245),
	"turret":Rect2i(1,328,311,258), "rocket":Rect2i(316,327,297,260),
	"laser":Rect2i(627,310,308,290), "electric":Rect2i(938,296,316,306),
	"fire":Rect2i(5,609,306,318), "cold":Rect2i(313,608,299,312),
	"curse":Rect2i(615,645,337,250), "tentacles":Rect2i(954,605,298,304),
	"roots":Rect2i(2,930,300,318), "seeds":Rect2i(313,926,296,315),
	"poison":Rect2i(643,918,283,320), "slow":Rect2i(964,913,270,318)
}
const AUX := ["portal","haste","link","collector","transmute","expander"]
static var _cache := {}

static func part(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var image: Image
	if PARTS.has(id):
		image = SHEET.get_image().get_region(PARTS[id])
	else:
		var i := AUX.find(id)
		if i < 0:
			return null
		image = SUPPORT.get_image().get_region(Rect2i(i%3*512, floori(i/3.0)*512,512,512))
	image.generate_mipmaps()
	_cache[id] = ImageTexture.create_from_image(image)
	return _cache[id]

static func base(id: String, learned: bool = false) -> Texture2D:
	if learned and PLINTH.has(id):
		var key := "foundation/"+id
		if not _cache.has(key):
			var image := FOUNDATIONS.get_image().get_region(PLINTH[id])
			image.generate_mipmaps()
			_cache[key] = ImageTexture.create_from_image(image)
		return _cache[key]
	match id:
		"tentacles","curse","link","portal": return part(FOOT[1])
		"cold","electric","laser","slow","haste": return part(FOOT[2])
		"roots","seeds","collector","poison","expander": return part(FOOT[3])
		_: return part(FOOT[0])

static func _draw_base(c: CanvasItem, id: String, center: Vector2, cell: float,
		tint: Color, learned: bool) -> void:
	var plinth := base(id,learned)
	var dest := Rect2(center+Vector2(-0.41,-0.43)*cell,Vector2(0.82,0.60)*cell)
	if not learned or not PLINTH.has(id):
		c.draw_texture_rect(plinth,dest,false,tint)
		return
	# The upgraded paintings have a thicker skirt. Give the top disk the
	# same ground-plane pitch as the carriage while keeping the foot fixed.
	var source := plinth.get_size()
	var rim := roundf(source.y*0.48)
	var top := 0.374*cell
	c.draw_texture_rect_region(plinth,Rect2(dest.position,Vector2(dest.size.x,top)),
		Rect2(0,0,source.x,rim),tint)
	c.draw_texture_rect_region(plinth,Rect2(dest.position+Vector2(0,top),Vector2(dest.size.x,dest.size.y-top)),
		Rect2(0,rim,source.x,source.y-rim),tint)


static var _shadow: GradientTexture2D

static func _contact() -> GradientTexture2D:
	if not _shadow:
		_shadow = GradientTexture2D.new()
		_shadow.width = 128
		_shadow.height = 64
		_shadow.fill = GradientTexture2D.FILL_RADIAL
		_shadow.fill_from = Vector2(0.5,0.5)
		_shadow.fill_to = Vector2(1,0.5)
		_shadow.gradient = Gradient.new()
		_shadow.gradient.offsets = PackedFloat32Array([0.0,0.5,1.0])
		_shadow.gradient.colors = PackedColorArray([Color("060b09db"),Color("05110dad"),Color("05110d00")])
	return _shadow

static func shadow(canvas: CanvasItem, p: Vector2, unit: float) -> void:
	canvas.draw_texture_rect(_contact(),Rect2(p+Vector2(-0.57,-0.21)*unit,Vector2(1.22,0.58)*unit),false)


const BRASS := Color("b5813e")
const GOLD := Color("efc478")
const ICE := Color("cbebe7")
const AMETHYST := Color("ddb2e2")
const MOSS := Color("b4bd68")
const DARK := Color("392616")
const SIDES := [-1.0, 1.0]

# Clip a painted component in UV coordinates. The joints stay in local space
# even on a foreshortened, rotating carriage.
static func _piece(c: CanvasItem, tex: Texture2D, body: Rect2, uv: Rect2,
		pin: Vector2, angle: float, shift: Vector2, ink: Color) -> void:
	if is_zero_approx(angle):
		var dest := Rect2(body.position+uv.position*body.size+shift,body.size*uv.size)
		var crop := Rect2(uv.position*tex.get_size(),uv.size*tex.get_size())
		c.draw_texture_rect_region(tex,dest,crop,ink)
		return
	var source := PackedVector2Array([uv.position, Vector2(uv.end.x,uv.position.y),
		uv.end, Vector2(uv.position.x,uv.end.y)])
	var points := PackedVector2Array()
	for p in source:
		var q := body.position+body.size*p
		points.append(pin+(q-pin).rotated(angle)+shift)
	c.draw_polygon(points,PackedColorArray([ink]),source,tex)


# Turn just the whirlpool within an immobile arch.
static func _dial(c: CanvasItem, tex: Texture2D, body: Rect2, p: Vector2,
		r: float, rotation: float, ink: Color) -> void:
	var points := PackedVector2Array()
	var source := PackedVector2Array()
	for i in 24:
		var d := Vector2.from_angle(TAU*i/24.0)*r
		points.append(p+d)
		source.append((p+d.rotated(-rotation)-body.position)/body.size)
	c.draw_polygon(points,PackedColorArray([ink]),source,tex)


static func draw(canvas: CanvasItem,id: String,center: Vector2,cell: float,hub: Vector2,
		angle: float,time: float,flash: float,kick: float,tint: Color = Color.WHITE,
		resonance: float = 0.0,learned: bool = false,tower: Dictionary = {},visual_ranks := Vector3(-1,-1,-1)) -> Vector2:
	var tex := part(id)
	if not tex:
		return hub
	var g := Growth.ranks(id,tower,learned) if visual_ranks.x<0 else visual_ranks
	_draw_base(canvas,id,center,cell,tint,learned)
	canvas.draw_texture_rect(_contact(),Rect2(center+Vector2(-0.238,-0.338)*cell,
		Vector2(0.52,0.262)*cell),false,tint)
	var moving := time > 0.0
	var offset := 0.0 if id=="slow" else float(id.hash()%127)*0.18
	var phase := time*(2.8+0.63*g.y)+offset if moving else 0.0
	var charge := smoothstep(0.0,1.0,resonance)
	# One shot starts at kick=1. Keep the first compression short and the
	# return stroke longer. The continuous prism holds its aperture open.
	var k := clampf(kick,0,1) if moving else 0.0
	var strike := k*(0.14+5.95*k*(1.0-k))
	var spring := sin(TAU*k)*sin(PI*k)
	if id=="laser":
		strike = smoothstep(0.0,0.074,k)
		spring = 0.0
	var flare := clampf(flash,0,1)
	var active := maxf(maxf(charge,4.0*flare*(1.0-flare)),strike) if moving else 0.0
	var axis := Vector2.from_angle(angle)
	var scale := Vector2.ONE
	var body := Rect2(-0.34,-0.34,0.68,0.68)
	var at := hub
	# Bearing pins join the upright artifacts to the top face.
	if id in ["laser","link","curse","haste","slow","expander","electric"]:
		var mounts := [-0.205,0.205] if id in ["link","electric"] else [0.0]
		for x: float in mounts:
			var pin := center+Vector2(x,-0.20)*cell
			Growth.spindle(canvas,part("turret"),pin,cell,tint)
	var turn := 0.0
	var sway := sin(phase) if moving else 0.0
	var ink := tint*Color(1+charge*0.17,1+charge*0.12,1+charge*0.045)
	if id in ["turret","rocket"]:
		_carriage(canvas,tex,id,hub,cell,angle,ink,strike,phase,active,g)
		canvas.draw_set_transform(Vector2.ZERO)
		return hub
	match id:
		"laser":
			turn = 0.10*sway+0.19*active*axis.x
		"fire":
			# A flame leans into the shot and springs back into its hearth.
			at += cell*(Vector2(0,0.02*sway)+axis*(0.069*strike-0.047*spring))
			turn = 0.15*sway+0.19*axis.x*active
			scale = Vector2(1-0.09*strike,1+0.12*strike+0.05*sin(phase*1.7))
		"electric":
			body = Rect2(-0.39,-0.31,0.78,0.62)
			turn = 0.073*spring*axis.x
		"tentacles","roots","seeds","collector":
			# The stalk flexes around its foot which stays fixed to the plinth.
			turn = (0.09 if id=="tentacles" else 0.048)*sway
			if id=="roots":
				scale = Vector2(1+0.052*strike,1-0.088*strike+0.022*spring)
			elif id=="tentacles":
				turn += axis.x*(0.082*active-0.11*spring)
			elif id=="collector":
				scale = Vector2(1.0+0.10*active,1.0-0.105*active)
			else:
				turn += axis.x*(0.15*active-0.20*spring)
				scale = Vector2(1-0.066*spring,1+0.135*spring-0.06*active)
			var stalk := Vector2.DOWN*0.28*cell
			at += stalk-(stalk*scale).rotated(turn)
		"curse","link":
			body = Rect2(-0.41,-0.29,0.82,0.58)
			at.y += cell*(0.018*sway-0.038*active)
			if id=="curse":
				at += axis*cell*(0.043*strike-0.022*spring)
		"slow":
			# Keep the orientation after each flip, including odd cycles.
			var cycle := time*0.25
			turn = PI*(floorf(cycle)+smoothstep(0.70,1.0,fposmod(cycle,1.0)))+0.17*active
		"portal","transmute","expander","haste":
			body = Rect2(-0.37,-0.37,0.74,0.74)
			if id=="haste":
				turn = -0.31*active
			elif id=="expander":
				scale = Vector2(1+0.116*active,1-0.052*active)
		"cold":
			at += (Vector2.UP*0.026*active+axis*(0.067*strike-0.049*spring))*cell
			turn = -0.145*spring*axis.x
		"poison":
			turn = 0.045*sway+axis.x*(0.33*strike-0.19*spring)
			scale = Vector2(1+0.11*strike,1-0.10*strike)
			var foot := Vector2.DOWN*0.26*cell
			at += foot-(foot*scale).rotated(turn)
	if id=="slow" and g.z>0:
		# Fixed frame, freely turning hourglass.
		canvas.draw_set_transform(at,0,Vector2.ONE*cell)
		Growth.backdrop(canvas,id,tex,g,ink,phase,active)
	if id not in ["tentacles","roots","laser"]:
		var size := 0.81+0.24*g.x
		body = Rect2(body.position*size+Vector2.DOWN*0.10*(1-size),body.size*size)
	canvas.draw_set_transform(at,turn,scale*cell)
	_assembly(canvas,id,tex,body,ink,phase,angle-turn,active,spring,cell,g)
	canvas.draw_set_transform(Vector2.ZERO)
	return at


static func _carriage(c: CanvasItem, tex: Texture2D, id: String, hub: Vector2,
		cell: float, angle: float, ink: Color, kick: float, t: float, power: float,g: Vector3) -> void:
	var axis := Fx.axle(angle)*cell
	var plane := Vector2(1,Fx.FORESHORTEN)
	var pose := Transform2D(axis*plane,-axis.orthogonal()*plane,hub)
	var gun := id=="turret"
	var body := Rect2(-0.35 if gun else -0.31,-0.36,0.86,0.72)
	for layer in range(4,-1,-1):
		pose.origin = hub + Vector2.DOWN*cell*layer*0.026
		c.draw_set_transform_matrix(pose)
		var shade := 0.77-layer*0.10
		var color := ink if layer==0 else ink*Color(shade,shade*0.87,shade*0.72)
		if gun:
			# The brass collar travels with the tube, not with the turntable.
			_piece(c,tex,body,Rect2(0.69,0,0.31,1),Vector2.ZERO,0,Vector2.LEFT*kick*0.133,color)
			_piece(c,tex,body,Rect2(0,0,0.695,1),Vector2.ZERO,0,Vector2.ZERO,color)
		else:
			# Three independently loaded rails. The sleeve covers the joints.
			for i in 3:
				if i!=1 and g.x==0:
					continue
				var feed := sin(t*1.6-i*1.4)*0.012+power*(0.012 if i==1 else -0.020)
				if i!=1:
					feed -= (1.0-g.x)*0.145
				var offset := Vector2(feed-kick*(0.219 if i==1 else 0.025),0)
				var hinge := Vector2(0.10,(i-1)*0.206)
				_piece(c,tex,body,Rect2(0.493,i/3.0,0.507,1.0/3),hinge,(i-1)*0.102*kick,offset,color)
			_piece(c,tex,body,Rect2(0,0,0.542,1),Vector2.ZERO,0,Vector2.ZERO,color)
	if gun:
		# The sliding breech runs lengthwise along two brass guides.
		for s: float in SIDES:
			var a := Vector2(0.069,s*0.060)
			var b := a+Vector2.RIGHT*0.179
			c.draw_line(a,b,DARK*ink,0.026,true)
			c.draw_line(a,b,GOLD*ink,0.011,true)
			var slide := b.lerp(a,0.08+kick*0.86)
			c.draw_line(slide-Vector2.RIGHT*0.043,slide,BRASS*ink,0.034,true)
	else:
		var lift := 0.05+power*0.035
		for s: float in SIDES:
			c.draw_line(Vector2(-0.018,s*lift),Vector2(0.068,s*(lift+0.08)),GOLD*ink,0.016,true)
	if g!=Vector3.ZERO:
		Growth.carriage(c,id,part("turret"),part("rocket"),g,ink,kick,t)


static func _assembly(c: CanvasItem, id: String, tex: Texture2D, body: Rect2,
		ink: Color, t: float, bearing: float, power: float, spring: float, unit: float,g: Vector3) -> void:
	var thin := maxf(0.009,0.72/unit)
	var facing := Vector2.from_angle(bearing)
	if id=="tentacles":
		Growth.tentacles(c,tex,g,ink,t,power,facing)
		return
	if id=="roots":
		Growth.roots(c,g,ink,t,power)
		return
	if id not in ["laser","slow"] and g!=Vector3.ZERO:
		Growth.backdrop(c,id,tex,g,ink,t,power)
	match id:
		"laser":
			Growth.laser(c,tex,g,ink,t,power)
		"poison":
			# The stopper rises on a brass neck under pressure.
			var neck := Vector2(0,-0.171)
			var lift := power*0.078
			c.draw_line(neck,neck+Vector2.UP*(0.061+lift),DARK,0.082,true)
			c.draw_line(neck,neck+Vector2.UP*(0.061+lift),BRASS,0.038,true)
			_piece(c,tex,body,Rect2(0,0.176,1,0.824),Vector2.ZERO,0,Vector2.ZERO,ink)
			_piece(c,tex,body,Rect2(0,0,1,0.191),Vector2.ZERO,0,Vector2.UP*lift,ink)
		"collector":
			# Golden petals unfold when a tribute arrives.
			for side: float in SIDES:
				var petal := Rect2(0 if side<0 else 0.638,0,0.362,0.71)
				_piece(c,tex,body,petal,Vector2(side*0.093,0.107),side*power*0.27,Vector2.ZERO,ink)
			c.draw_texture_rect(tex,body,false,ink)
		"curse":
			# The wing roots are hidden behind the central bezel.
			for side: float in SIDES:
				var cut := Rect2(0 if side<0 else 0.608,0,0.392,1)
				var hinge := Vector2(side*0.11,-0.066)
				_piece(c,tex,body,cut,hinge,side*(0.14*sin(t*1.6)-power*0.26+spring*0.49),Vector2.ZERO,ink)
			_piece(c,tex,body,Rect2(0.296,0,0.408,1),Vector2.ZERO,0,Vector2.ZERO,ink)
			var pupil := facing*(0.018+0.025*power)+Vector2(0,0.038)
			var r := (0.065+power*0.026)*(1-0.91*smoothstep(0.925,1.0,cos(t*0.64))*(1-power))
			c.draw_line(pupil-Vector2.UP*r,pupil+Vector2.UP*r,Color("36162f"),0.044,true)
			c.draw_circle(pupil+Vector2(0.014,-r*0.5),0.013,Color("ffe4cd"))
		"link":
			_twin_shards(c,tex,body,ink,t,power,thin)
		"electric":
			# Coils slide on their ferrules while the globe stays centered.
			var gap := 0.008*sin(t*2.2)-power*0.058+spring*0.031
			_piece(c,tex,body,Rect2(0.21,0,0.58,1),Vector2.ZERO,0,Vector2.ZERO,ink)
			for side: float in SIDES:
				var trim := Rect2(0.755 if side>0 else 0,0,0.245,1)
				_piece(c,tex,body,trim,Vector2.ZERO,0,Vector2(side*gap,0),ink)
		"cold":
			# Raise the middle facets from inside the painted cluster.
			for i in 3:
				var shard := Rect2(-0.228,-0.228,0.456,0.456) if i!=1 else body
				var depth := 0.033+0.029*sin(t+i*2.1)+0.093*power
				var drift := Vector2((i-1)*(0.070+0.054*power),-depth)
				_piece(c,tex,shard,Rect2(0.372,0,0.256,0.72),Vector2.ZERO,(i-1)*(0.337+0.18*power),drift,ink)
			c.draw_texture_rect(tex,body,false,ink)
		"transmute":
			# Each vessel rises to the spout in its turn.
			for side: float in SIDES:
				var flask := Rect2(0.541 if side>0 else 0,0.48,0.459,0.52)
				var dy := 0.017*side*sin(t*1.57)-power*0.052
				_piece(c,tex,body,flask,Vector2.ZERO,0,Vector2(0,dy),ink)
			_piece(c,tex,body,Rect2(0.431,0.48,0.138,0.52),Vector2.ZERO,0,Vector2.ZERO,ink)
			_piece(c,tex,body,Rect2(0,0,1,0.53),Vector2.ZERO,0,Vector2.ZERO,ink)
		"seeds":
			# Ripe kernels grow in a cluster cradled by the opening sepals.
			if g.y>0 or power>0:
				var center := Vector2(0,-0.076-0.059*g.y-0.064*power)
				var blooms := PackedVector2Array()
				for i in 3+roundi(4*g.y):
					var offset := Vector2.from_angle(i*2.4+0.1*sin(t))*0.028*sqrt(i)
					blooms.append(center+offset)
					c.draw_line(Vector2(0,0.086),center+offset,BRASS,0.014)
				for i in blooms.size():
					_jewel(c,blooms[i],0.031-i*0.001,GOLD)
			for s: float in SIDES:
				var cut := Rect2(0.499 if s>0 else 0,0,0.501,0.617)
				_piece(c,tex,body,cut,Vector2(0,0.071),s*(0.014+g.y*0.235+0.012*sin(t)+power*0.26),Vector2.ZERO,ink)
			_piece(c,tex,body,Rect2(0,0.553,1,0.447),Vector2.ZERO,0,Vector2.ZERO,ink)
		_:
			c.draw_texture_rect(tex,body,false,ink)
	match id:
		"laser":
			var p := facing*(0.121+0.042*power)
			c.draw_line(-p,p,Color(ICE,0.47),thin,true)
			c.draw_line(Vector2.ZERO,p,Color(ICE,0.52*power),thin*2.1,true)
			_jewel(c,p,0.032+power*0.022,ICE)
		"fire":
			# Embers rise from the hearth and follow an outgoing gust.
			for i in 4:
				var u := fposmod(t*0.32+i*0.25,1.0)
				var gust := facing*power*u*0.20
				var p := Vector2(0.155*sin(i*2.3+t*1.4),-0.103-u*0.264)+gust
				c.draw_line(p,p+Vector2(0.018,0.055)-gust*0.15,Color(GOLD,sin(u*PI)),thin*1.5,true)
		"electric":
			# The filaments run from one coil to the other along two arcs.
			for s: float in SIDES:
				var arc := PackedVector2Array()
				for i in 15:
					var u := i/14.0
					var h := sin(PI*u)*(0.065+power*0.053+0.026*sin(i*1.5+t*2.4+s*2))
					arc.append(Vector2(lerpf(-0.149,0.149,u),s*h))
				c.draw_polyline(arc,Color("ba6b26a0"),thin*2.2,true)
				c.draw_polyline(arc,Color("fff1bfbc"),thin,true)
		"collector":
			for i in 5:
				var u := fposmod(t*0.18+i*0.2,1.0)
				var ray := Vector2.from_angle(-PI+(i+0.5)*PI/5+sin(t*0.53)*0.30)
				var p := Vector2(0,-0.025)+ray*(0.34-0.29*u)
				c.draw_circle(p,0.022+power*0.008,Color(GOLD,sin(PI*u)))
				c.draw_circle(p+Vector2(-0.006,-0.006),0.011,Color(ICE,sin(PI*u)))
		"poison":
			_brew(c,t,power,thin)
		"transmute":
			_distill(c,t,power,thin)
		"portal":
			var eye := Vector2(0.004,0.053)
			_dial(c,tex,body,eye,0.146,-t*0.56-power*1.32,ink)
		"slow":
			_hourglass(c,t,power,thin)
		"haste":
			_orrery(c,t,power,thin)
		"expander":
			_aperture(c,t,power)


static func _jewel(c: CanvasItem, p: Vector2, r: float, color: Color) -> void:
	c.draw_circle(p,r*1.2,DARK)
	c.draw_circle(p,r,BRASS)
	c.draw_circle(p,r*0.73,color)
	c.draw_circle(p-r*Vector2(0.28,0.3),r*0.26,Color("fff8d5"))


static func _twin_shards(c: CanvasItem, tex: Texture2D, body: Rect2, ink: Color, t: float, power: float, thin: float) -> void:
	for s: float in SIDES:
		var cut := Rect2(0 if s<0 else 0.49,0,0.51,1)
		var drift := Vector2(s*0.014*sin(t)-s*power*0.060,0.032*sin(t+s))
		_piece(c,tex,body,cut,Vector2(s*0.205,0.15),s*0.045*cos(t),drift,ink)
		var arc := PackedVector2Array()
		for i in 13:
			var u := i/12.0
			arc.append(Vector2(lerpf(-0.156,0.156,u),0.012+s*0.047*sin(PI*u)*sin(t*1.8+u*TAU)))
		c.draw_polyline(arc,AMETHYST,thin,true)
		var pos := Vector2(0.149*sin(t*1.7)*s,0.012)
		c.draw_circle(pos,0.018+power*0.009,Color("ffe9c9"))


static func _brew(c: CanvasItem, t: float, power: float, thin: float) -> void:
	for i in 4:
		var u := fposmod(t*0.22+i*0.25,1.0)
		var x := 0.10*sin(i*2.2+t*1.53)
		var p := Vector2(x,0.145-u*0.237)
		var r := 0.013+0.025*u
		c.draw_circle(p,r,Color("dbed94",sin(PI*u)),false,thin,true)
	for i in 2:
		var u := fposmod(t*0.27+i*0.5,1.0)
		var p := Vector2(0.052*sin(t+u*4),-0.29-u*(0.082+power*0.05))
		c.draw_circle(p,0.016+u*0.032,Color(MOSS,0.51*sin(PI*u)))


static func _distill(c: CanvasItem, t: float, power: float, thin: float) -> void:
	# A drop follows the curved copper still into each of the two flasks.
	for s: float in SIDES:
		var u := fposmod(t*0.25+0.25*s,1.0)
		var src := Vector2(0,-0.208)
		var dest := Vector2(0.178*s,0.088)
		var p := src.bezier_interpolate(Vector2(0.218*s,-0.30),Vector2(0.15*s,-0.037),dest,u)
		var color := GOLD if s>0 else MOSS
		c.draw_circle(p,0.022+power*0.015,Color(color,sin(PI*u)))
		var pool := dest+Vector2(0,0.035-0.071*power-0.022*sin(t*1.57+s))
		c.draw_line(pool-Vector2.RIGHT*0.046,pool+Vector2.RIGHT*0.046,Color(color,0.84),thin,true)


static func _hourglass(c: CanvasItem, t: float, power: float, thin: float) -> void:
	var cycle := t/11.2
	var orientation := 1.0 if floori(cycle)%2==0 else -1.0
	var u := fposmod(cycle,1.0)
	var flow := smoothstep(0.0,0.105,u)*(1.0-smoothstep(0.62,0.73,u))
	var p := Vector2(0,orientation*0.131)
	var r := (0.024+smoothstep(0,0.67,u)*0.046)*flow
	if flow>0.001:
		c.draw_line(Vector2.ZERO,p,Color(ICE,flow),thin,true)
		c.draw_circle(p, r, Color(ICE,flow*0.45))
		c.draw_circle(p*fposmod(t*0.88,1.0),0.017+power*0.011,Color(GOLD,flow))


static func _orrery(c: CanvasItem, t: float, power: float, thin: float) -> void:
	var phase := t*1.15+power*0.94
	var p := Vector2(0,-0.002)
	var arc := PackedVector2Array()
	for i in 18:
		var a := PI*i/17
		arc.append(p+Vector2(cos(a)*0.22,sin(a)*0.096).rotated(-0.38))
	c.draw_polyline(arc,Color("825021"),thin*2.7,true)
	c.draw_polyline(arc,GOLD,thin,true)
	var moon := Vector2(cos(phase)*0.22,sin(phase)*0.096).rotated(-0.38)
	var visibility := smoothstep(0.11,0.16,absf(moon.x)) if sin(phase)<0 else 1.0
	if visibility>0.01:
		_jewel(c,p+moon,visibility*(0.030+0.012*power),GOLD)


static func _aperture(c: CanvasItem, t: float, power: float) -> void:
	# The three bands carry matched stops along the front of the lens.
	for i in 3:
		var x := 0.093+0.037*sin(t+i*1.8)+0.077*power
		var y := (i-1)*0.147-0.006+0.045*sqrt(1.0-x*x/0.0713)
		for side: float in SIDES:
			var p := Vector2(x*side,y)
			c.draw_circle(p,0.018+power*0.007,Color("654420"))
			c.draw_circle(p,0.013+power*0.005,GOLD)
