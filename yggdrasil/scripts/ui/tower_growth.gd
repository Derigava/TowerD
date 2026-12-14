extends RefCounted

## Normalised growth is read straight from the three bought tracks.
## Damage, rate and reach respectively control the heart, moving feed
## and outer appendages. No extra state is needed in saved games.
const SIDES := [-1.0,1.0]
const CURL := preload("res://assets/sprites/towers/detail/curl.svg")
const JAW := preload("res://assets/sprites/towers/detail/maw.svg")
const WOOD := preload("res://assets/sprites/towers/nature/nature.roots.png")
const CROWNS := preload("res://assets/animation/thickets.png")
const FRAME := preload("res://assets/sprites/towers/elemental/elemental.fire.png")
const BRACKET := preload("res://assets/sprites/towers/chrono/chrono.slow.png")
const GATE := preload("res://assets/sprites/towers/chrono/chrono.portal.png")
const STILL := preload("res://assets/sprites/towers/alchemy/alchemy.transmute.png")
const GOLD := Color("f1c780")
const BRONZE := Color("926039")
const EDGE := Color("342119")

static func _growth(level: int) -> float:
	# The first upgrades are the most visible. Extra levels refine the fittings.
	return clampf((level-1.0)/(level+1.68)*1.14,0.0,1.0)

static func ranks(id: String,tower: Dictionary,learned: bool) -> Vector3:
	# The chronicle presents a mature specimen. Building previews show a young one.
	if tower.is_empty():
		return Vector3.ONE*0.76 if learned else Vector3.ZERO
	if id=="portal":
		return Vector3(0.5*(tower.get("level",1)-1),0,0)
	var track: Dictionary = tower.get("track",{})
	return Vector3(_growth(track.get("damage",1)),_growth(track.get("rate",1)),_growth(track.get("range",1)))

## Stamps are drawn in the existing part transform. Mirrored pairs have the
## same root pivot, including while the mount turns and recoils.
static func stamp(c: CanvasItem,tex: Texture2D,anchor: Vector2,size: Vector2,turn: float,ink: Color,
		window := Rect2(0,0,1,1),pivot := Vector2(0.5,0.5)) -> void:
	var corners := PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for q in corners:
		points.append(anchor+((q-pivot)*size).rotated(turn))
		uv.append(window.position+q*window.size)
	c.draw_polygon(points,PackedColorArray([ink]),uv,tex)


# A small inset gemstone, lit from the top left.
static func gem(c: CanvasItem,p: Vector2,r: float,hue: Color) -> void:
	c.draw_circle(p,r*1.2,EDGE)
	c.draw_circle(p,r,GOLD)
	c.draw_circle(p,r*0.81,hue.darkened(0.46))
	c.draw_circle(p-Vector2(0.08,0.08)*r,r*0.59,hue)
	c.draw_circle(p-Vector2(0.24,0.32)*r,r*0.25,Color("fff2cf"))


static func _brace(c: CanvasItem,a: Vector2,b: Vector2,width: float) -> void:
	c.draw_line(a,b,EDGE,width*1.35)
	c.draw_line(a,b,BRONZE,width)
	var off := a.direction_to(b).orthogonal()*width*0.27
	c.draw_line(a+off,b+off,GOLD,width*0.19)



## The tuft and crystal are cut on the silhouette, including the concave
## space inside a curl. A plain square crop would expose the surrounding rim.
const CURL_CUT := [
	Vector2(37,2),Vector2(113,2),Vector2(168,39),Vector2(173,82),
	Vector2(145,113),Vector2(130,152),Vector2(130,165),Vector2(122,171),
	Vector2(107,174),Vector2(94,171),Vector2(86,165),
	Vector2(81,154),Vector2(90,119),Vector2(100,104),Vector2(107,87),
	Vector2(96,107),Vector2(72,118),Vector2(44,103),Vector2(26,63)
]
const PRISM := [Vector2(0,-0.50),Vector2(0.5,0),Vector2(0,0.50),Vector2(-0.5,0)]
const FACETS := [Vector2(0.507,0.304),Vector2(0.743,0.482),Vector2(0.508,0.628),Vector2(0.280,0.482)]
const FROST := [Vector2(0.498,0.061),Vector2(0.624,0.268),Vector2(0.498,0.498),Vector2(0.369,0.279)]
const BEZEL := [Vector2(0.507,0.023),Vector2(0.581,0.12),Vector2(0.507,0.206),Vector2(0.430,0.12)]

static func _arm(c: CanvasItem,tex: Texture2D,p: Vector2,size: Vector2,angle: float,ink: Color) -> void:
	var nodes := PackedVector2Array()
	var uv := PackedVector2Array()
	for point: Vector2 in CURL_CUT:
		nodes.append(p+((point-Vector2(111,173))*size/Vector2(137,162)).rotated(angle))
		uv.append(point/tex.get_size())
	c.draw_polygon(nodes,PackedColorArray([ink]),uv,tex)


static func _prism(c: CanvasItem,tex: Texture2D,p: Vector2,size: Vector2,angle: float,ink: Color,ice: bool=false) -> void:
	var points := PackedVector2Array()
	for q: Vector2 in PRISM:
		points.append(p+(q*size).rotated(angle))
	c.draw_polygon(points,PackedColorArray([ink]),PackedVector2Array(FROST if ice else FACETS),tex)
	points.append(points[0])
	c.draw_polyline(points,Color("8ad7f5")*ink,0.009,true)
	c.draw_line(points[0],points[3],Color("eefbff")*ink,0.014,true)


static func spindle(c: CanvasItem,tex: Texture2D,pin: Vector2,cell: float,ink: Color) -> void:
	# Painted brass sleeves and rivets connect each relic to its foot.
	c.draw_set_transform(pin,-PI/2,Vector2.ONE*cell)
	stamp(c,tex,Vector2(0.125,0),Vector2(0.292,0.15),0,ink,Rect2(0.493,0.368,0.49,0.26))
	# The cast bearing is round. A rectangular stamp would leave black corners.
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in 16:
		var d := Vector2.from_angle(TAU*i/16)
		points.append(d*Vector2(0.071,0.097))
		uv.append(Vector2(0.405,0.504)+d*Vector2(0.101,0.122))
	c.draw_polygon(points,PackedColorArray([ink]),uv,tex)
	c.draw_set_transform(Vector2.ZERO)

static func tentacles(c: CanvasItem,tex: Texture2D,g: Vector3,ink: Color,t: float,force: float,facing: Vector2) -> void:
	var age := maxf(g.x,maxf(g.y,g.z))
	var jaws := age>=0.72 or g.x+g.y+g.z>=1.42
	# The side arms remain articulated at the socket. Their turns are slightly
	# out of phase, so the living mass never stretches like a rubber decal.
	for side: float in SIDES:
		if g.y>0:
			var angle := side*(0.49+0.14*sin(t*(0.57+g.y)+side*1.12)+force*0.23)
			var h := 0.33+g.y*0.36
			var rear := Vector2(0.058*side,0.153)
			_arm(c,tex,rear,Vector2(-h*0.56*side,h),angle,ink*Color("bdaebd"))
		if g.z>0:
			var sweep := side*(1.19+0.20*cos(t*0.67+side)-force*0.37)
			var h := 0.23+0.21*g.z
			var front := Vector2(side*0.022,0.146)
			stamp(c,CURL,front,Vector2(-side*h*0.63,h),sweep,ink,Rect2(0,0,1,1),Vector2(0.5,0.92))
	var height := 0.49+g.x*0.24
	var lean := 0.136*sin(t*0.64)+facing.x*force*0.33
	_arm(c,tex,Vector2(0,0.24),Vector2(height*(0.79+0.10*g.x),height),lean+0.11,ink)
	if g.x>=0.50:
		stamp(c,CURL,Vector2(-0.07,0.18),Vector2(-0.26,0.34+0.15*g.x),
			-0.37+0.17*cos(t*0.79+1.66)-force*0.18,ink,Rect2(0,0,1,1),Vector2(0.5,0.92))
	if not jaws:
		return
	var iris := facing*0.029*force+Vector2(0,0.018)
	var gape := 0.010*sin(t*1.17)+0.056*force
	var radius := 0.122+0.027*age
	c.draw_circle(iris,radius+0.04*force,Color("3d1229"))
	c.draw_circle(iris,radius*0.78,Color("7d2548"))
	c.draw_circle(iris,radius*(0.52+0.24*force),Color("100b20"))
	for side: float in SIDES:
		stamp(c,JAW,iris+Vector2(0,side*(0.076+gape)),Vector2(radius*2.6,-side*radius*1.10),0,ink)


# Bind the painted crown to living branches and let the roots spread out
# along the ground. Only the trunk of the old tree is sampled; the original
# square plinth never crosses the current footprint.
static func roots(c: CanvasItem,g: Vector3,ink: Color,t: float,force: float) -> void:
	var bulk := maxf(g.x,maxf(g.y,g.z))
	var trunk := 0.26+0.24*g.x+0.14*bulk
	var spread := 0.085+0.135*g.z+0.063*g.x
	var tip := Vector2(0,0.235-trunk)
	var heart := Vector2(0,0.226)
	var green := ink*Color(1.08,1.23,0.94)
	for side: float in SIDES:
		if g.z>0.0:
			var r := Vector2((0.29+0.23*g.z)*side,0.121+0.07*g.z)
			stamp(c,CROWNS,heart+Vector2(side*0.042,0.0),r,side*(0.38-0.10*force),
				ink,Rect2(0.339,0.731,0.322,0.181),Vector2(0.12,0.50))
	if bulk>=0.30:
		var box := Rect2(-0.5*(0.37+0.28*g.x),tip.y,0.37+0.28*g.x,trunk+0.064)
		var shape := PackedVector2Array([Vector2(0.08,0),Vector2(0.91,0),Vector2(0.91,0.49),Vector2(0.79,0.63),Vector2(0.54,0.717),Vector2(0.35,0.77),Vector2(0.16,0.62),Vector2(0.08,0.48)])
		var vertices := PackedVector2Array()
		for v in shape:
			vertices.append(box.position+v*box.size*Vector2(1,1.29))
		c.draw_polygon(vertices,PackedColorArray([ink]),shape,WOOD)
	else:
		stamp(c,CROWNS,heart,Vector2(0.19,0.073),0,ink,Rect2(0.34,0.731,0.32,0.18))
		var stem := PackedVector2Array([heart,heart.lerp(tip,0.54)+Vector2(-0.026,0),tip])
		c.draw_polyline(stem,Color("3d2716"),0.060,true)
		c.draw_polyline(stem,Color("918443"),0.037,true)
		c.draw_polyline(stem,Color("d6ca78"),0.009,true)
	for side: float in SIDES:
		var wind := sin(t*0.78+side*0.9)*0.025
		var arm := tip+Vector2(side*(spread+0.045*force),trunk*(0.24+side*0.088)+wind)
		c.draw_line(heart.lerp(tip,0.55),arm,EDGE,0.039,true)
		c.draw_line(heart.lerp(tip,0.55),arm,Color("987441"),0.023,true)
		if bulk>=0.30:
			stamp(c,CROWNS,arm,Vector2(side*(0.30+0.157*bulk),0.172+0.115*bulk),side*(-0.21-0.07*force)+wind,green,Rect2(0.339,0.35,0.322,0.291))
		else:
			stamp(c,CROWNS,arm,Vector2(0.24*side,0.132),side*0.25,green,Rect2(0.339,0.35,0.322,0.291))
		if g.y>0:
			for i in (2 if g.y>0.6 else 1):
				var bloom := arm+Vector2(side*(0.046-i*0.14),0.033+i*0.054+0.016*cos(t*1.3+i))
				var r := 0.054+0.065*g.y+0.012*force
				stamp(c,WOOD,bloom,Vector2.ONE*r,side*0.30,ink,Rect2(0.533,0.187,0.118,0.115))
	var size := Vector2(0.223+bulk*0.298,0.156+0.118*bulk)
	stamp(c,WOOD,tip+Vector2(0,0.012),size,0.11*cos(t*0.69),ink,Rect2(0.188,0.005,0.262,0.169))


# Modules on a rotating carriage share its foreshortened transform. Nothing
# extends the barrel past the combat muzzle or changes the launch origin.
static func carriage(c: CanvasItem,id: String,gun: Texture2D,launcher: Texture2D,
		g: Vector3,ink: Color,kick: float,t: float) -> void:
	if id=="turret":
		if g.x>0:
			# A ribbed sleeve and wider bore, through which the original barrel slides.
			stamp(c,gun,Vector2(0.488-kick*0.133,0),Vector2(0.189+g.x*0.106,0.148+0.156*g.x),
				0,ink,Rect2(0.73,0.367,0.268,0.258),Vector2(1,0.5))
		for s: float in SIDES:
			if g.y>0:
				var feed := Vector2(-0.074,s*(0.19+0.036*g.y))
				stamp(c,gun,feed,Vector2(0.18+0.15*g.y,0.19+0.112*g.y),0,ink,Rect2(0.017,0.063,0.75,0.88))
				var u := kick*0.26+0.18*sin(t*1.18)
				var n := 2+roundi(4*g.y)
				for i in n:
					var pos := feed+Vector2.from_angle(TAU*i/n+u)*(0.064+0.043*g.y)
					c.draw_circle(pos,0.019,EDGE)
					c.draw_circle(pos,0.012,GOLD)
		if g.z>0:
			var sight := Vector2(-0.023,-0.109-0.031*g.z)
			_brace(c,sight,sight+Vector2(0.18+0.12*g.z,0),0.056+0.044*g.z)
			gem(c,sight+Vector2(0.154+0.12*g.z,0),0.046+g.z*0.023,Color("74c5ca"))
		return
	# The two loaders slide into the breech between launches.
	for side: float in SIDES:
		if g.y>0:
			var shift := Vector2(-0.019+0.123*kick,side*(0.128-0.038*kick))
			stamp(c,launcher,shift,Vector2(0.171+0.169*g.y,0.109+0.075*g.y),-side*0.22*kick,
				ink,Rect2(0.505,0.369,0.484,0.254),Vector2(0.92,0.5))
		if g.z>0:
			var tip := Vector2(-0.064,side*(0.238+0.145*g.z))
			_brace(c,Vector2(-0.172,side*0.153),tip,0.066)
			gem(c,tip,0.031+0.024*g.z,Color("eb7657"))
	if g.x>0.69:
		stamp(c,launcher,Vector2(-0.087,0),Vector2(0.33,0.288),0,ink,Rect2(0.10,0.30,0.409,0.40))


static func laser(c: CanvasItem,tex: Texture2D,g: Vector3,ink: Color,t: float,power: float) -> void:
	# A faceted raw stone grows into the central prism. Auxiliary prisms
	# swing apart to converge at the same focal point during a beam.
	if g.y>0:
		for side: float in SIDES:
			var q := Vector2(side*(0.20+0.095*g.y+0.04*power),0.023*sin(t*1.17+side*1.86)-0.067*power)
			_brace(c,Vector2(0.0,0.143),q,0.038+0.014*g.y)
			var pivot := side*(0.346-0.426*power)
			var size := Vector2(side*(0.12+0.118*g.y),0.214+0.145*g.y)
			_prism(c,tex,q,size,pivot,ink)
	if g.z>0:
		for side: float in SIDES:
			var p := Vector2(side*(0.155+0.091*g.z),-0.15-g.z*0.11)
			var q := Vector2(side*0.09,0.096)
			_brace(c,q,p,0.03+0.031*g.z)
			var edge := PackedVector2Array()
			for v: Vector2 in PRISM:
				edge.append(p+v*Vector2(0.12+0.07*g.z,0.15+0.09*g.z))
			c.draw_polygon(edge,PackedColorArray([ink]),PackedVector2Array(BEZEL),tex)
	var width := 0.43+0.3*g.x
	var height := width+0.061*g.x
	if g.x+g.z>=0.3:
		stamp(c,tex,Vector2.ZERO,Vector2(width,height),0,ink)
	else:
		_prism(c,tex,Vector2.ZERO,Vector2(0.34,0.446),0,ink)


static func backdrop(c: CanvasItem,id: String,tex: Texture2D,g: Vector3,ink: Color,t: float,power: float) -> void:
	# Parts mounted behind the principal moving assembly.
	if id=="link" and g.x>0:
		# Keep the whole electric bridge so the two uprights always meet.
		var crest := Vector2(0,-0.132-0.097*g.x+0.017*cos(t))
		stamp(c,tex,crest,Vector2(0.47+0.226*g.x,0.305+0.207*g.x),0.035*sin(t),ink)
		return
	for side: float in SIDES:
		match id:
			"fire":
				if g.z>0:
					var foot := Vector2(side*0.216,0.19)
					stamp(c,FRAME,foot,Vector2(-side*(0.115+0.069*g.z),0.331+0.31*g.z),
						side*(0.12+0.102*power),ink,Rect2(0.101,0.091,0.246,0.53),Vector2(0.43,0.88))
				if g.y>0:
					var flame := Vector2(side*(0.171+0.074*g.y),-0.098+0.049*sin(t*1.78+1.1*side)-power*0.083)
					stamp(c,tex,flame,Vector2(0.145+0.109*g.y,0.256+0.173*g.y),side*0.38,ink*Color("f6b285"))
			"cold":
				if g.z>0:
					var crystal := Vector2(side*(0.181+0.10*g.z),0.071+0.018*cos(t+side))
					stamp(c,tex,crystal,Vector2(0.179+0.125*g.z,0.307+0.16*g.z),side*(0.73+0.18*power),ink)
				if g.y>0:
					var u := t*1.03+side*1.25
					var spike := Vector2(side*(0.18+0.082*g.y),-0.169-g.y*0.129+0.054*sin(u))
					_prism(c,tex,spike,Vector2(0.055+0.086*g.y,0.102+0.113*g.y),0.21*side*cos(u),ink,true)
			"electric":
				if g.z>0:
					var pin := Vector2(0.295*side,0.16)
					var tip := Vector2(side*(0.267+0.105*g.z),-0.156-0.19*g.z)
					_brace(c,pin,tip,0.038+0.026*g.z)
					# Take only the tapered coil, stopping just before the globe.
					var electrode := Vector2(0.13+0.05*g.z,0.12+0.059*g.z)
					stamp(c,tex,tip,electrode,PI/2,ink,Rect2(0.012,0.29,0.241,0.447))
					gem(c,pin,0.039,Color("fdbd65"))
					if power>0.4:
						c.draw_polyline(PackedVector2Array([tip,tip*0.55+Vector2(0.043*side,0),Vector2.ZERO]),Color("fadd86"),0.018,true)
				if g.y>0:
					for i in (2 if g.y>0.61 else 1):
						var p := Vector2(side*(0.173+0.035*sin(t+side)),(i*2-1)*(0.125+0.115*g.y))
						stamp(c,tex,p,Vector2(0.34,0.31),side*(i*2-1)*0.79,ink*Color("e6be95"))
			"curse":
				if g.z>0:
					var span := 0.13+0.109*g.z
					stamp(c,tex,Vector2(0.24*side,0.041+0.028*sin(t*1.37+side)),Vector2(-side*span,0.323+0.193*g.z),-side*0.79,ink*Color("ac7a9b"),Rect2(0,0,0.355,0.975))
				if g.y>0:
					var hook := Vector2(side*0.159,0.057)
					var h := 0.168+0.195*g.y
					stamp(c,CURL,hook,Vector2(-side*h*0.51,-h),-side*(0.74+0.22*sin(t*g.y+side)),ink*Color("be7999"),Rect2(0,0,1,1),Vector2(0.5,0.937))
			"slow":
				if g.z>0:
					var eave := Vector2(side*(0.216+0.095*g.z),0)
					stamp(c,BRACKET,eave,Vector2(-side*0.232,0.48+0.24*g.z),side*0.086*sin(t*0.63),ink,Rect2(0.176,0.044,0.22,0.506))
			"haste":
				if g.z>0:
					var brace := Vector2(side*(0.259+0.083*g.z),0.008)
					stamp(c,BRACKET,brace,Vector2(-side*0.164,0.435+0.166*g.z),-side*0.331,ink,Rect2(0.189,0.056,0.188,0.502))
			"portal":
				if g.x>0:
					var spire := Vector2(side*(0.228+0.091*g.x),0.213)
					stamp(c,GATE,spire,Vector2(-side*0.167,0.421+g.x*0.256),0,ink,Rect2(0.236,0.057,0.151,0.599),Vector2(0.5,1))
			"seeds","collector":
				var rank := g.z if id=="collector" else g.x
				if rank>0:
					var bud := Vector2(side*(0.181+0.078*rank),0.111+side*0.031+0.023*sin(t+side))
					var height := 0.21+rank*0.125
					stamp(c,tex,bud,Vector2(side*height,height),side*(0.73-0.183*power),ink)
			"poison":
				if g.z>0:
					var ampoule := Vector2(side*(0.191+0.104*g.z),-0.024-0.075*g.z+0.034*cos(t+side))
					_brace(c,Vector2(side*0.148,0.124),ampoule,0.056)
					stamp(c,tex,ampoule,Vector2(0.136+0.102*g.z,0.275+0.13*g.z),side*(0.315+0.273*power),ink)
			"expander":
				if g.x>0:
					var stop := Vector2(side*(0.197+0.118*g.x+0.021*power),0.058)
					stamp(c,GATE,stop,Vector2(-side*0.145,0.308+0.227*g.x),side*(0.237-0.25*power),ink*Color("cdef9b"),Rect2(0.243,0.05,0.141,0.587))
			"transmute":
				if g.y>0:
					var vial := Vector2(side*(0.217+0.084*g.y),-0.115-0.086*g.y+0.047*sin(t*1.73+side))
					_brace(c,Vector2(0,-0.07),vial,0.048)
					stamp(c,STILL,vial,Vector2(0.126+0.085*g.y,0.284+0.148*g.y),0,ink,
						Rect2(0.142 if side<0 else 0.611,0.159,0.236,0.438))
	if id=="portal" and g.x>0.5:
		stamp(c,GATE,Vector2(0,-0.336+0.032*cos(t)),Vector2(0.20,0.164),0,ink,Rect2(0.41,0.014,0.196,0.149))
	if id=="transmute" and g.x>0:
		stamp(c,STILL,Vector2(0,-0.041-0.079*g.x),Vector2(0.248+0.096*g.x,0.48+0.178*g.x),0,ink,Rect2(0.344,0.013,0.302,0.571))
