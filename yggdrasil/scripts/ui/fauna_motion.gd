extends RefCounted
## A gait advances with distance walked. Combat gestures use simulation time
## instead, so a rooted creature can still flinch or have its cast broken.
const Wardens := preload("res://scripts/m2/wardens.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
const Light := preload("res://scripts/ui/bond_art.gd")
const Ink := preload("res://scripts/ui/invocation.gd")
# The green smoke in the spell atlas belongs to poison. The neutral soot
# from the impact sheet reads as dust even when enemies have no debuffs.
const IMPACTS := preload("res://assets/animation/impacts.png")
const DUST := Rect2(775,1292,238,235)
const FACING := {"n":Vector2.UP,"s":Vector2.DOWN,"e":Vector2.RIGHT,"w":Vector2.LEFT}
# Strides per clock cycle, clearance as a fraction of height, responsiveness.
const GAIT := {
	"Великий шаман":Vector3(0.79,0.038,0.46),
	"colossus":Vector3(0.61,0.035,0.38),
	"normal":Vector3(1.00,0.092,0.96),
	"healer":Vector3(0.91,0.122,0.80),
	"merge":Vector3(0.83,0.048,0.62),
	"split":Vector3(1.16,0.117,1.08),
	"parasite":Vector3(1.43,0.025,0.78),
	"incubator":Vector3(0.79,0.037,0.56),
	"conductor":Vector3(1.08,0.091,0.90),
	"agitator":Vector3(1.13,0.105,0.98),
	Wardens.NAMES[10]:Vector3(0.96,0.095,0.84),
	Wardens.NAMES[20]:Vector3(0.78,0.138,0.82),
	Wardens.NAMES[30]:Vector3(0.94,0.068,0.72),
	Wardens.NAMES[40]:Vector3(0.68,0.042,0.45),
	Wardens.NAMES[50]:Vector3(0.73,0.043,0.54)
}
const RELICS := {
	"Великий шаман":Ink.SHARD,
	"colossus":Ink.SHARD,
	"normal":Ink.EMBER,"healer":Ink.LEAF,"merge":Ink.SHARD,"split":Ink.EMBER,
	"parasite":Ink.GOLD,"incubator":Ink.SPIKES,"conductor":Ink.SPARK,"agitator":Ink.FLAME,
	Wardens.NAMES[10]:Ink.ICE,Wardens.NAMES[20]:Ink.FEATHER,Wardens.NAMES[30]:Ink.CLAW,
	Wardens.NAMES[40]:Ink.EMBER,Wardens.NAMES[50]:Ink.FLAME
}
const WARDEN_LIGHT := {10:Color("a9c5df"),20:Color("ece9c7"),30:Color("ed9665"),
	40:Color("ffbd65"),50:Color("ff8548")}


static func gesture(e: Dictionary) -> float:
	return clampf(1.0-float(e.get("act_left",0))/Chaos.ACT_DURATION,0,1)


# Offset (x,y) in body heights, pitch in radians. No stretching of artwork.
static func pose(v: Vector2,walk: float,gait: Vector3,e: Dictionary,hit: float,death: float) -> Vector3:
	var side := -1.0 if v.x<0 else 1.0
	var tilt := 0.0
	var offset := Vector2.ZERO
	var t := gesture(e)
	var lift := sin(PI*t)
	if death>=0:
		# A brief recoil precedes the collapse. The sprite is subsequently
		# clipped at its feet by the atlas renderer as it sinks into the soil.
		var fall := smoothstep(0.035,0.30,death)
		offset -= v*(1.0-fall)*0.035*gait.z
		offset.y -= 0.044*gait.z*sin(PI*fall)
		tilt = side*(0.50*fall-0.055*(1.0-fall))*gait.z
		offset.x -= sin(tilt)*0.33
		return Vector3(offset.x,offset.y,tilt)
	if v.x==0:
		offset.x += gait.z*0.032*sin(walk)
		offset.y -= gait.y*0.53*absf(sin(walk))
		tilt += gait.z*0.041*sin(walk)
	else:
		offset.y -= gait.y*maxf(0.0,cos(walk-PI*0.25))
		tilt += 0.022*gait.z*sin(walk-PI*0.25)*side
	if e.has("warden"):
		var brace := smoothstep(0.0,0.54,Wardens.WARNING-float(e.windup))
		offset -= v*0.042*brace
		tilt -= side*0.065*brace
	if hit<0.18:
		var kick := (1.0-smoothstep(0.028,0.18,hit))*gait.z
		offset -= v*kick*0.066
		tilt -= kick*0.102*side
	match String(e.get("act","")):
		"leap","hatch","split_left","split_right":
			offset.y -= lift*0.155
			tilt -= sin(t*TAU)*side*0.115
			if e.act.begins_with("split"):
				offset += v.orthogonal()*lift*(-0.31 if e.act=="split_left" else 0.31)
		"heal","howl","call","song","pulse":
			tilt -= side*0.14*lift
			offset.y -= 0.049*lift
		"merge","brood","rupture","share":
			tilt += side*0.107*sin(t*TAU)
			offset.y += 0.047*lift
		"siphon","devour":
			offset += v*lift*0.08
			tilt += side*0.10*lift
		"break":
			tilt -= side*0.16*lift
			offset -= v*lift*0.10
	return Vector3(offset.x,offset.y,tilt)


static func regalia(c: CanvasItem,e: Dictionary,feet: Vector2,v: Vector2,h: float,reduced: bool) -> void:
	var stage := int(e.stage)
	var warning := smoothstep(0.0,Wardens.WARNING,Wardens.WARNING-float(e.windup))
	var change := 0.0 if reduced else sin(PI*float(e.get("stage_left",0))/0.65)
	if stage<2 and warning<=0:
		return
	var hue: Color = Color("d397ff") if e.has("shaman") else WARDEN_LIGHT[e.get("warden_profile",e.wave)]
	var chest := feet+Vector2(v.x*0.16,-0.48+v.y*0.10)*h
	var beat := 0.0 if reduced else sin(float(e.windup)*TAU)*0.06
	Light.light(c,chest,h*(0.34+warning*0.2),hue,0.14*(stage-1)+warning*0.42+change*0.16+beat)
	if stage==3:
		Ink.paint(c,Ink.EMBER,chest,h*(0.30+beat),0.72)
	if change>0.02:
		for side in [-1.0,1.0]:
			var offset := Vector2(side*(0.21+0.37*change),-0.24*change)
			Ink.paint(c,RELICS[e.warden],chest+offset*h,h*0.36,change*0.78,side*0.42,side<0)


static func _dust(c: CanvasItem,p: Vector2,h: float,alpha: float) -> void:
	var size := Vector2(1.17,0.79)*h
	c.draw_texture_rect_region(IMPACTS,Rect2(p-size*0.5,size),DUST,Color(1.02,0.94,0.82,alpha))


static func traces(c: CanvasItem,key: String,feet: Vector2,v: Vector2,h: float,e: Dictionary,
		hit: float,death: float) -> void:
	var shoulder := feet+Vector2(0.19*v.x,-0.49+v.y*0.16)*h
	var side := -1.0 if v.x<0 else 1.0
	if death>=0:
		var fall := clampf(death/0.48,0,1)
		var fade := 1.0-smoothstep(0.27,1.0,fall)
		_dust(c,feet-Vector2(0,h*0.18),h*(0.44+0.61*fall),fade*0.73)
		for i in 3:
			var plume := Vector2((i-1)*(0.08+0.45*fall),-0.22-(0.35+0.17*float(i%2))*sin(PI*fall))
			Ink.paint(c,RELICS[key],feet+plume*h,h*(0.27-0.10*fall),fade*0.83,(i-1)*(0.5+fall),i==0)
		return
	if hit<0.135:
		var impact := hit/0.135
		Ink.paint(c,Ink.SPARK,shoulder-v*h*impact*0.11,h*(0.22+0.16*impact),0.88*(1.0-impact),side*0.62)
	if not e.has("act"):
		return
	var t := gesture(e)
	var a := sin(PI*t)*0.91
	match String(e.act):
		"heal","song":
			var tile := Ink.FEATHER if e.act=="song" else Ink.LEAF
			Light.light(c,shoulder,h*0.37,Color("cde693"),a*0.66)
			for i in [-1.0,1.0]:
				var pos := shoulder+Vector2(i*(0.18+t*0.42),-0.35*sin(PI*0.85*t))*h
				Ink.paint(c,tile,pos,h*0.42,a,i*(t-0.5),i<0)
		"merge","devour","siphon":
			var tile: int = Ink.GOLD if e.act=="siphon" else RELICS[key]
			for i in [-1.0,1.0]:
				var pos := shoulder+Vector2(i*(1.0-t)*0.66,-0.24*sin(PI*t))*h
				Ink.paint(c,tile,pos,h*(0.4-0.17*t),a,-i*t,i<0)
			Light.light(c,shoulder,h*0.32,Color("f8b05f"),a*t)
		"share":
			for i in [-1.0,1.0]:
				var pos := shoulder+Vector2(i*(0.2+t*0.36),0.08)*h
				Ink.paint(c,Ink.BOLT,pos,h*0.51,a,i*1.13,i<0)
		"howl","call":
			var jaw := shoulder+Vector2(v.x*0.31,-0.04+v.y*0.09)*h
			_dust(c,jaw+v*h*t*0.41,h*0.58,a*0.65)
			Ink.paint(c,Ink.CLAW,jaw+v*h*t*0.26,h*0.39,a,side*0.47,side<0)
		"brood","rupture","break":
			var tile := Ink.ICE if e.act=="break" else Ink.SPIKES
			for i in [-1.0,1.0]:
				var pos := feet+Vector2(i*(0.12+t*0.52),-0.21*a)*h
				Ink.paint(c,tile,pos,h*(0.35+a*0.17),a,i*0.6,i<0)
		"pulse":
			Light.light(c,shoulder,h*(0.24+t*0.44),Color("ffac61"),a)
			Ink.paint(c,Ink.FLAME,shoulder,h*(0.29+0.32*t),a)
		"leap","hatch","split_left","split_right":
			var pos := feet-v*h*(0.3+0.37*t)
			_dust(c,pos,h*(0.34+0.32*t),0.77*a)
