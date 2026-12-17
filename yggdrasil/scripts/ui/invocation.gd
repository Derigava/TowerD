extends RefCounted

# Atlas motifs belong to the world. The book's gold seals never appear as hits.
enum {ICE, SHARD, FLAME, EMBER, BOLT, GRIP, FEATHER, CLAW, ROOT, BRIAR, ACID, SMOKE, SPARK, SPIKES, GOLD, LEAF}
const ELEMENT := {"B":SPARK,"R":EMBER,"G":SHARD,"Y":BOLT,"F":FLAME,"I":ICE,
	"C":FEATHER,"T":GRIP,"D":ROOT,"S":LEAF,"P":ACID,"a":SHARD,"h":SPARK,
	"p":FEATHER,"x":CLAW,"m":LEAF,"e":SHARD,"t":GOLD}
const Table := preload("res://scripts/m2/combos.gd")
const Art := preload("res://scripts/ui/bond_art.gd")
static var _tiles := {}

static func paint(c: CanvasItem, tile: int, p: Vector2, height: float, alpha: float,
		angle := 0.0, flip := false, color := Color.WHITE) -> void:
	if alpha<=0.003 or height<1:
		return
	var image := texture(tile)
	var size := image.get_size()*height/image.get_height()
	c.draw_set_transform(p,angle,Vector2(-1,1) if flip else Vector2.ONE)
	c.draw_texture_rect(image,Rect2(-size*0.5,size),false,Color(color,clampf(alpha,0,1)))
	c.draw_set_transform(Vector2.ZERO)

static func bolt_point(a: Vector2,b: Vector2,k: int,t: float) -> Vector2:
	var side := a.direction_to(b).orthogonal()*minf(a.distance_to(b)*0.1,12)
	var x := k/9.0
	return a.lerp(b,x)+side*sin(PI*x)*sin(k*2.45+t*13)

static func _bolt(c: CanvasItem,a: Vector2,b: Vector2,ink: Color,t: float,alpha: float) -> void:
	var points := PackedVector2Array()
	for k in 10:
		points.append(bolt_point(a,b,k,t))
	c.draw_polyline(points,Color(ink,alpha*0.32),5,true)
	c.draw_polyline(points,Color(Art.PALE,alpha),1.5,true)

static func _burst(c: CanvasItem,tile: int,p: Vector2,cell: float,t: float,count: int,alpha: float) -> void:
	for i in count:
		var x := i/maxf(count-1,1.0)*2.0-1.0
		var dx := x*cell*t*(0.85+0.36*cos(i))
		var y := cell*((1.3+0.3*sin(i*2.7))*t-1.18*t*t)
		var h := cell*(0.25+0.13*cos(i*3.0))
		paint(c,tile,p+Vector2(dx,-y),h,alpha,x*0.98-0.65+t*0.58,i%2==0)

static func _rise(c: CanvasItem,tile: int,ground: Vector2,cell: float,t: float,alpha: float,flip: bool) -> void:
	var h := cell*smoothstep(0,0.32,t)*(1.0-0.25*smoothstep(0.65,1,t))
	paint(c,tile,ground-Vector2(0,h*0.42),h,alpha,0.0,flip)

static func combo(c: CanvasItem,ev: Dictionary,p: Vector2,start: Vector2,unit: float,t: float,
		hits: PackedVector2Array,reduced: bool) -> void:
	var code: String = ev.code
	var effect: String = Table.TABLE[code][2]
	var base := Art.ink(Table.TYPES[code[0]])
	var fade := smoothstep(0,0.12,t)*(1.0-smoothstep(0.43,1.0,t))
	var count := mini(hits.size(),7)
	var down := Vector2.DOWN*unit*0.22
	var rise := sin(PI*t)
	if reduced:
		paint(c,ELEMENT[code[0]],p,unit*0.62,fade*0.7)
		return
	var points := hits.slice(0,count)
	if points.is_empty():
		points.append(p)
	# A pair with reversed roles uses a different accent at the source.
	for j in range(1,code.length()):
		var v := clampf((t-0.038*j)*1.95,0,1)
		var edge := (start-p).normalized().orthogonal()
		var q := start.lerp(p,v)+edge*unit*sin(PI*v)*(j*0.20-0.11*code.length())
		paint(c,ELEMENT[code[j]],q,unit*0.28,sin(PI*v)*0.86,(p-start).angle()+1.3)
	match effect:
		"share","hex","execute":
			var previous := p
			for i in points.size():
				var hit := points[i]
				var local := maxf(0,t-i*0.037)
				if effect=="share":
					# The braid follows each victim, including those who left the impact site.
					Art.thread(c,previous,hit,"link",unit,fade,local*1.28,local*3,true)
					paint(c,FEATHER,hit-Vector2(0,unit*0.28*rise),unit*0.39,fade,-0.28+i*0.1)
				elif effect=="hex":
					paint(c,FEATHER,hit-Vector2(sin(local*7+i)*0.15,0.90-0.82*local)*unit,unit*0.65,fade,-0.8+local)
				else:
					paint(c,CLAW,hit+Vector2(0.32,-0.6)*unit*(1-smoothstep(0,0.35,local)),unit*0.86,fade,0.15,i%2==1)
				previous = hit
		"bind","sprout","mine","trap":
			var tile: int = {"bind":BRIAR,"sprout":ROOT,"mine":SPIKES,"trap":SPIKES}[effect]
			for i in points.size():
				var hit := points[i]
				_rise(c,tile,hit+down,unit*(0.74+0.17*sin(i*4.0)),maxf(0,t-i*0.025),fade,i%2==0)
				if effect=="trap":
					paint(c,BOLT,hit-Vector2.DOWN*unit*0.32,unit,fade*0.75)
			if effect=="sprout":
				_burst(c,LEAF,p,unit,t,5,fade)
		"pull","void","rewind":
			for i in points.size():
				var hit := points[i]
				var original: Vector2 = ev.hits[i]
				var old: Vector2 = c._w2s(original)+Vector2.UP*unit*0.22
				if effect=="pull":
					paint(c,GRIP,hit+down*0.4,unit*(0.5+0.43*rise),fade,0.36*sin(t*PI+i),i%2==0)
					Art.thread(c,old,p,"tentacles",unit,fade,t,2*t,true)
				elif effect=="void":
					_rise(c,ICE,hit+down,unit*0.83,t,fade,i%2==1)
					paint(c,CLAW,hit-Vector2.DOWN*unit*(1-rise*0.6),unit*0.66,fade,0.28,true)
				else:
					for k in 3:
						var amount := clampf(t*1.55-k*0.12,0,1)
						paint(c,SHARD,old.lerp(hit,amount),unit*0.3,fade*(0.76-k*0.18),old.angle_to_point(hit)+0.8)
		"blast","wave","cluster","flash":
			var tile := EMBER if effect=="blast" else (ACID if effect=="flash" else SPARK)
			paint(c,tile,p-Vector2(0,0.18)*unit*t,unit*(0.7+0.46*rise),fade)
			_burst(c,SHARD if code=="FI" else SPARK,p,unit*1.35,t,7,fade)
			for hit in points:
				var dir := p.direction_to(hit)
				var front := p.lerp(hit,1.0-pow(1.0-t,4))
				if effect=="cluster":
					front.y -= unit*0.62*rise
				if effect=="wave":
					c.draw_line(front-dir*unit*0.32,front,Color(base,fade),2.4,true)
				paint(c,tile,front,unit*0.47,fade*0.83,dir.angle())
		"beam","rays","prism":
			var tip: Vector2 = c._w2s(ev.end) if effect=="beam" else p
			var side := start.direction_to(tip).orthogonal()
			for k in 3:
				var hue: Color = [Color("fbb477"),Color("aedbb3"),Color("b5c2fe")][k]
				var delta := side*(k-1)*rise*unit*0.07
				c.draw_line(start,tip+delta,Color(hue,fade*0.72),4.0,true)
			c.draw_line(start,tip,Color(Color.WHITE,fade),1.5,true)
			for i in points.size():
				var hit := points[i]
				if effect!="beam":
					c.draw_line(p,hit,Color(base,fade),2.5,true)
				paint(c,SHARD,hit,unit*0.37,fade,i*0.75)
			if effect=="prism":
				_rise(c,ICE,p+down,unit*0.92,t,fade,false)
		"storm","stun","haste":
			var previous := p
			if effect=="storm":
				paint(c,BOLT,p-Vector2.DOWN*unit*0.72,unit*1.95,fade)
			for i in points.size():
				var hit := points[i]
				_bolt(c,previous,hit,base,t,fade)
				paint(c,BOLT,hit-Vector2.DOWN*unit*0.24,unit*(0.61+0.33*rise),fade,i*0.28)
				previous = hit
			if effect=="haste":
				_burst(c,SPARK,start,unit,t,4,fade)
		"shatter":
			_rise(c,ICE,p+down,unit*0.95,t,fade*(1-smoothstep(0.21,0.43,t)),false)
			_burst(c,SHARD,p,unit*1.65,maxf(0,t-0.2)*1.25,9,fade)
		"fire":
			# Continuous tongues come exclusively from road_fire.gd.
			paint(c,EMBER,p,unit*0.42,fade*0.6)
		"gas","venom":
			for i in points.size():
				var hit := points[i]
				var drift := Vector2(sin(t*5+i)*0.12,-0.48*t)*unit
				var tile := SMOKE if effect=="gas" else ACID
				paint(c,tile,hit+drift,unit*(0.52+0.36*rise),fade*0.86,0.18*cos(i),i%2==0)
			if effect=="venom":
				_burst(c,EMBER,p,unit*0.48,t,3,fade)
		"gold","harvest":
			for i in points.size():
				var hit := points[i]
				var delta := Vector2(0.22*sin(t*4+i),-0.85*t)*unit
				paint(c,GOLD if effect=="gold" else LEAF,hit+delta,unit*0.46,fade,0.45*sin(t*6+i))
			_burst(c,SPARK if effect=="gold" else LEAF,p,unit,t,4,fade)

static func talent(c: CanvasItem,id: String,from: Vector2,p: Vector2,unit: float,t: float,reduced: bool) -> void:
	var alpha := smoothstep(0,0.13,t)*(1-smoothstep(0.4,1,t))
	if reduced:
		return
	match id:
		"turret","rocket","laser","electric","link","expander","haste":
			# Their barrels, orbiting satellites, stream and relays tell the story.
			return
		"cold","slow":
			_rise(c,ICE,p+Vector2.DOWN*unit*0.2,unit*0.77,t,alpha,false)
			if id=="cold":
				_burst(c,SHARD,p,unit,t,4,alpha)
		"tentacles","curse":
			_rise(c,GRIP if id=="tentacles" else CLAW,p+Vector2.DOWN*unit*0.28,unit*0.84,t,alpha,false)
		"fire","poison":
			paint(c,FLAME if id=="fire" else ACID,p+Vector2.UP*unit*t*0.39,unit*0.76,alpha)
		"seeds":
			_burst(c,LEAF,p,unit,t,4,alpha)
		"collector","transmute":
			paint(c,GOLD,from-Vector2(0,0.52+t*0.42)*unit,unit*0.37,alpha)
		"portal":
			paint(c,FEATHER,p+Vector2(0.18*sin(t*4),-0.52*t)*unit,unit*0.59,alpha)

static func zone(c: CanvasItem,kind: String,p: Vector2,radius: float,unit: float,t: float,alpha: float) -> void:
	var tile := SMOKE if kind=="gas" else (BRIAR if kind=="bind" else (ROOT if kind=="sprout" else FLAME))
	var broad := tile==SMOKE
	var size := minf(unit*0.83,radius*0.88)
	for i in 7:
		var off := Vector2(sin(i*17.97),cos(i*1.43))*radius*(0.42 if broad else 0.65)
		var v := sin(3.5*t+2.3*i)
		if broad:
			off += Vector2(v*0.12,-0.1)*unit
		var height := size*(1.5 if broad else 0.67)*(1.0+0.14*v)
		paint(c,tile,p+off-Vector2.DOWN*height*0.18,height,alpha*(0.29 if broad else 0.59),v*0.06,i%2==0)

const SHEET := preload("res://assets/animation/invocation.png")

static func texture(tile: int) -> Texture2D:
	if not _tiles.has(tile):
		var size := SHEET.get_size()/4.0
		var tex := AtlasTexture.new()
		tex.atlas = SHEET
		tex.region = Rect2(Vector2(tile%4,floori(tile/4.0))*size,size).grow(-3)
		tex.filter_clip = true
		_tiles[tile] = tex
	return _tiles[tile]
