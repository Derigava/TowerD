extends RefCounted

const Sheet := preload("res://assets/animation/scars.png")
const Magic := preload("res://scripts/ui/invocation.gd")
const Chorus := preload("res://scripts/ui/chorus.gd")
const Art := preload("res://scripts/ui/bond_art.gd")
const MAX_PATCHES := 28
static var tiles: Array[Texture2D] = []
var patches := []
# Unlike scorch decals, successive impacts at one position must not merge.
var gusts := PackedVector4Array()

func _gust(p: Vector2,delay: float,force: float) -> void:
	if gusts.size()>=24:
		gusts.remove_at(0)
	gusts.append(Vector4(p.x,p.y,age+delay,force))

var _last := []
var _board := {}
var feet := {}
var health := 1.0
var recovery := 0.0
var wound := 0.0
var age := 0.0
var stage := 0
var pressure := 0.0

# The original sheet has a translucent paper wash even between motifs.
# Remove the wash once at load time and keep only nine small, mipmapped tiles.
static func prepare() -> void:
	if not tiles.is_empty():
		return
	var sheet := Sheet.get_image()
	if sheet==null or sheet.is_empty():
		return
	for row in 3:
		for col in 3:
			var img := sheet.get_region(Rect2i(col*512+6,[109,404,714][row],500,214))
			img.resize(200,86,Image.INTERPOLATE_LANCZOS)
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x,y)
					var edge := minf(mini(x,199-x),mini(y,85-y))
					var coverage := smoothstep(0.56,0.95,c.a)
					if row==1:
						coverage *= smoothstep(0.0,0.12,c.b-c.r+0.025)
					else:
						coverage *= 1.0-smoothstep(0.68,0.95,c.g)
					c.a = coverage*smoothstep(0.0,6.0,edge)
					img.set_pixel(x,y,c)
			img.fix_alpha_edges()
			img.generate_mipmaps()
			tiles.append(ImageTexture.create_from_image(img))

static func stamp(c: CanvasItem,idx: int,p: Vector2,w: float,tilt: float,alpha: float) -> void:
	if alpha<=0.01 or w<2 or idx>=tiles.size():
		return
	var size := Vector2(w,w*0.43)
	c.draw_set_transform(p,tilt)
	c.draw_texture_rect(tiles[idx],Rect2(-size*0.5,size),false,Color(Color.WHITE,alpha))
	c.draw_set_transform(Vector2.ZERO)

func _mark(p: Vector2,ice: bool,delay: float,strong: bool) -> void:
	_gust(p,delay,(-1.0 if ice else 1.0)*(1.32 if strong else .24))
	var seed := int(p.x*419+p.y*37)
	var life := (6.0 if ice else 9.0)+(2.0 if strong else 0.0)
	for mark in patches:
		# Ordinary fire must never refresh a combo-sized scar.
		if mark.big==strong and mark.ice==ice and p.distance_squared_to(mark.p)<0.18:
			# The old mark remains unchanged until the projectile arrives.
			var hits: Array = mark.pending
			if hits.size()>=12:
				hits.pop_front()
			hits.append([age+delay,life])
			return
	if patches.size()>=MAX_PATCHES:
		patches.pop_front()
	patches.append({"p":p,"ice":ice,"big":strong,"idx":posmod(seed,3)+(3 if ice else 0),
		"tilt":0.24*sin(seed),"start":age+delay,"last_hit":age+delay,"pending":[],"until":age+delay+life})

func _observe(shots: Array) -> void:
	# Shots are appended in order. A long combo can outlast fast projectiles
	# from the same position, so compare surviving objects, never coordinates.
	var first := 0
	for seen in _last:
		if first==shots.size():
			break
		if is_same(shots[first],seen):
			first += 1
	if first==shots.size():
		if shots.is_empty():
			_last.clear()
		return
	_last = shots.duplicate()
	for i in range(first,shots.size()):
		var shot: Dictionary = shots[i]
		var kind: String = shot.get("kind","")
		if kind not in ["fire","cold","rocket","combo","nova","electric","resonance"] or not shot.has("to"):
			continue
		var source: Vector2 = shot.from
		var dst: Vector2 = shot.to
		var dist := source.distance_to(dst)
		if kind in ["electric","resonance"]:
			_gust(dst,0,.17)
		elif kind=="combo":
			var code: String = shot.get("code","")
			if code.contains("I"):
				_mark(dst+Vector2(0.18,0.06),true,Chorus.IMPACT,true)
			if code.contains("F") and not code.begins_with("R"):
				_mark(dst-Vector2(0.11,0.03),false,Chorus.IMPACT,true)
		elif kind=="nova":
			_mark(dst,false,0,true)
		elif kind=="rocket":
			_mark(dst,false,clampf(.25*clampf(dist/3.,.78,1.15),.20,.30),false)
		else:
			_mark(dst,kind=="cold",clampf(dist*0.055,0.065,0.19),false)

func tick(s,dt: float,animated: bool,fx: bool) -> void:
	var cap := float(s.integrity_cap()) if s.has_method("integrity_cap") else float(s.MAX_INTEGRITY)
	var hp := clampf(float(s.integrity)/maxf(1.0,cap),0.0,1.0)
	var tier := clampi(floori((s.wave-1)/10.0),0,5)
	if not is_same(_board,s.towers):
		_board = s.towers
		patches.clear()
		gusts.clear()
		_last.clear()
		feet.clear()
		health = hp
		wound = 0
		recovery = 0
		age = 0
		pressure = tier/5.0
	stage = tier
	if dt<=0:
		return
	age += dt
	for i in range(gusts.size()-1,-1,-1):
		if age-gusts[i].z>1.45:
			gusts.remove_at(i)
	recovery = 1.0 if hp>health else maxf(0,recovery-dt*0.69)
	wound = 1.0 if hp<health else maxf(0,wound-dt*0.87)
	health = hp
	pressure = move_toward(pressure,stage/5.0,dt*0.24)
	feet.clear()
	if animated:
		# Each moving foot presses a small patch of verge. Index by half tile
		# so foliage cost does not multiply by the number of enemies.
		for enemy in s.enemies:
			if enemy.get("frozen",0.0)>0:
				continue
			var pos: Vector2 = s.enemy_position(enemy)*2
			var key := Vector2i(pos.floor())
			for dx in range(-1,2):
				for dy in range(-1,2):
					var cell := key+Vector2i(dx,dy)
					var amount := 1-smoothstep(0.27,1.17,(Vector2(cell)+Vector2.ONE*0.5).distance_to(pos))
					if amount>0:
						feet[cell] = maxf(feet.get(cell,0.0),amount)
	if fx:
		_observe(s.shots)
	for i in range(patches.size()-1,-1,-1):
		var mark: Dictionary = patches[i]
		var hits: Array = mark.pending
		for j in range(hits.size()-1,-1,-1):
			var hit: Array = hits[j]
			if hit[0]>age:
				continue
			mark.last_hit = maxf(mark.last_hit,hit[0])
			mark.start = minf(mark.start,hit[0])
			mark.until = maxf(mark.until,hit[0]+hit[1])
			hits.remove_at(j)
		if mark.until<=age and hits.is_empty():
			patches.remove_at(i)

func ground(c: CanvasItem,origin: Vector2,u: float,reduced: bool) -> void:
	for mark in patches:
		var elapsed: float = age-mark.start
		if elapsed<=0:
			continue
		var alpha := smoothstep(0,0.19,elapsed)*smoothstep(0,2.9,mark.until-age)
		var size := u*(1.35 if mark.big else 0.53)*(0.68+0.32*smoothstep(0,0.44,elapsed))
		var p: Vector2 = origin+mark.p*u
		stamp(c,mark.idx,p,size,mark.tilt,alpha*(1.0 if mark.big else .54)*(0.49 if reduced else 0.79))
		if mark.big and not reduced and elapsed<1.85:
			var strength := (1-smoothstep(0.08,1.85,elapsed))*alpha
			if mark.ice:
				Magic.paint(c,Magic.ICE,p-Vector2(0,u*0.07),size*0.21,strength*0.63)
			else:
				Art.light(c,p,u*0.26,Color("ee7d42"),strength*0.41)

func rift(c: CanvasItem,p: Vector2,u: float,reduced: bool) -> void:
	var t := 0.0 if reduced else age
	for i in stage:
		var strength := smoothstep(i/5.0,(i+1)/5.0,pressure)
		var axis := Vector2.from_angle(-0.62+2.4*i)
		var root := p+axis*Vector2(0.49,0.31)*u*(0.76+strength*0.24)
		Magic.paint(c,Magic.BRIAR,root,u*(0.46+0.16*strength),strength*0.82,axis.angle()+PI/2,i%2==1,Color("c58092"))
		var tip := root+axis*u*(0.21+0.023*sin(t*2.5+i))
		Art.light(c,tip,0.16*u,Color("d38598"),strength*(0.31+0.13*sin(t*1.8+i)))

func tree(c: CanvasItem,rect: Rect2,tex: Texture2D,unit: float,reduced: bool) -> void:
	var t := 0.0 if reduced else age
	var crown := rect.get_center()-Vector2(0,unit*0.15)
	var color := Color("99695a").lerp(Color(1.38,1.27,1.08),health)
	var shock := 0.0 if reduced else wound
	rect.position.x += sin(shock*24)*shock*shock*unit*0.036
	c.draw_texture_rect(tex,rect,false,color.lerp(Color("f89d64"),shock*0.61))
	Art.light(c,crown,unit*0.68,Color("ffe194"),health*(0.28+0.047*sin(t*2)))
	if recovery > 0 and not reduced:
		Art.light(c,crown,unit*0.92,Color("98ffd2"),recovery*0.64)
		for i in 5:
			var bud := crown + Vector2((i-2)*0.14, recovery*0.8-0.46+0.1*sin(t*4+i))*unit
			Magic.paint(c,Magic.LEAF,bud,unit*0.18,recovery,t+i,i%2==0,Color("b6ff89"))
	if health <= 0.25:
		Art.light(c,crown+Vector2.DOWN*unit*0.33,unit*0.7,Color("ff5736"),0.42+0.16*sin(t*4))
	if health<0.99:
		for i in ceili((1.0-health)*7):
			var k := fposmod(i*0.618+t*0.36,1.0)
			var drift := Vector2(sin(i*2.4)*0.38+0.22*sin(k*3.1+i),k*0.99-0.24)
			Magic.paint(c,Magic.LEAF,crown+drift*unit,unit*0.165,sin(PI*k)*0.94,k*3.4+i,i%2==0,Color("e29345"))
	if health<0.56:
		for i in [1,-1]:
			Magic.paint(c,Magic.BRIAR,crown+Vector2(i*0.16,0.43)*unit,unit*(0.76-health*0.48),0.82-health,i*0.32,i<0,Color("af7688"))
