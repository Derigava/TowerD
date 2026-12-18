extends RefCounted

# Both banks of the thicket are anchored to paving stones. Even a crowd
# disturbs one patch of undergrowth, never an extra sprite per creature.
const Terrain := preload("res://scripts/ui/living_world.gd")
const SHEET := preload("res://assets/animation/thickets.png")
const TOP := [90,357,748]
const HEIGHT := [170,298,186]
# Use a fixed mip per zoom band to keep fine twigs legible without changing
# filtering on the whole HUD or sampling tiny leaf highlights as it sways.
static var _mips := {}
static func _sheet(level: int) -> Texture2D:
	if not _mips.has(level):
		var source := SHEET.get_image()
		if source==null or source.get_mipmap_count()<=level:
			return SHEET
		var data := source.get_data().slice(source.get_mipmap_offset(level),source.get_mipmap_offset(level+1))
		var mip := Image.create_from_data(source.get_width()>>level,source.get_height()>>level,false,source.get_format(),data)
		_mips[level] = ImageTexture.create_from_image(mip)
	return _mips[level]

var _source := []
var _contacts := preload("res://scripts/ui/road_contacts.gd").new()
var _beds := []
var _strength := {}
var _caught := {}
var _time := 0.0

func prepare(strokes: Array,clock: float) -> void:
	_strength.clear()
	_caught.clear()
	_time = clock
	if is_same(strokes,_source):
		return
	_source = strokes
	_beds.clear()
	_contacts.clear()
	for line: PackedVector2Array in strokes:
		var length := 0.0
		for i in range(1,line.size()):
			length += line[i].distance_to(line[i-1])
		var n := maxi(1,roundi(length/0.48))
		var idx := 1
		var passed := 0.0
		for k in n:
			var offset := length*(k+0.5)/n
			while idx<line.size()-1 and passed+line[idx-1].distance_to(line[idx])<offset:
				passed += line[idx-1].distance_to(line[idx])
				idx += 1
			var tangent := line[idx-1].direction_to(line[idx])
			var point := line[idx-1]+tangent*(offset-passed)
			# A fixed seed prevents a different bush popping in during renewal.
			var seed := point.dot(Vector2(13.7,37.3))
			var side := tangent.orthogonal()
			if side.y>0 or (side.y==0 and side.x>0):
				side = -side
			var cs := cos(seed)
			var sn := sin(seed)
			_contacts.register(point, 0.61, _beds.size())
			_beds.append({"point":point,"bank":side,"seed":seed,"tilt":atan2(side.x,-side.y),
					"variant":posmod(int(seed*23),3),
					"cos_seed":cs,"sin_seed":sn,
					"tilt_base":atan2(side.x,-side.y)+(0.055+0.065*absf(side.x))*cs,
					"width_base":0.70+0.10*sin(seed*3.0),
					"sin091":sin(seed*0.91),
					"sin2":sin(seed*2.0),
					"light_base":0.93+0.10*sin(seed*1.35),
					"flip":cs>0})

func grow(center: Vector2,radius: float,opacity: float) -> void:
	if radius<=0 or opacity<=0:
		return
	for i in _beds.size():
		var d := center.distance_to(_beds[i].point)
		if d>radius:
			continue
		var depth := smoothstep(0.04,0.33,radius-d)
		var strength := smoothstep(0.38*d/radius,1.0,opacity)*depth
		if strength>0.025:
			_strength[i] = maxf(strength,_strength.get(i,0.0))

func has_growth() -> bool:
	return not _strength.is_empty()

func catch_at(foot: Vector2,held: float,global_bind: float) -> void:
	# The player's world-tree ability may grow a new patch. Ordinary snaring
	# only parts the foliage of an existing thicket inside the tower's range.
	if global_bind>0:
		grow(foot,0.71,global_bind)
	for i in _contacts.near(foot):
		if not _strength.has(i):
			continue
		var weight := 1.0-smoothstep(0.22,0.61,foot.distance_to(_beds[i].point))
		var lift := weight*maxf(global_bind,0.63+0.37*held)
		_caught[i] = maxf(lift,_caught.get(i,0.0))

func draw_bank(c: CanvasItem,origin: Vector2,unit: float,front: bool) -> void:
	if not has_growth():
		return
	var sheet := _sheet(1 if unit>=108 else 2)
	var scale := sheet.get_width()/float(SHEET.get_width())
	var st := sin(_time*1.66)
	var ct := cos(_time*1.66)
	for i in _strength:
		var b: Dictionary = _beds[i]
		var a: float = _strength[i]
		var lift: float = _caught.get(i,0.0)
		var vertical: float = absf(b.bank.x)
		var drift: float = float(b.sin_seed)*ct+float(b.cos_seed)*st
		var pos: Vector2 = origin+unit*b.point
		var tilt: float = float(b.tilt_base)+0.015*drift
		var width: float = float(b.width_base)
		var row := 0
		var col: int = b.variant
		if not front:
			# The slabs part first. The two banks then grow over the fracture.
			var stone := pos+Vector2.UP*unit*(0.046*a+0.023*lift)
			Terrain.stamp(c,6+col,stone,unit*(0.43+0.20*a),float(b.tilt)+0.13*float(b.sin_seed)*a,minf(0.54,a*0.84))
		if front:
			# Branches extend over the near edge of the road as a snare closes.
			row = 2
			col = (col+1)%3
			pos -= unit*b.bank*(0.170+0.023*vertical+0.026*float(b.sin091)-0.022*lift)
			pos += unit*b.bank.orthogonal()*0.065*float(b.cos_seed)
			width *= 0.91+0.09*lift
		else:
			pos += unit*b.bank*(0.146+0.031*vertical+0.031*float(b.cos_seed))
			if float(b.sin2)>0.51 and vertical<0.65:
				row = 1
				width *= 0.86
		var h: float = width*HEIGHT[row]/496.0*(1.0-0.18*vertical)
		var size := Vector2(width,h)*unit*(0.64+0.36*a)
		size.y *= (0.72 if front else 0.82)*(0.72+0.28*a)*(1+0.025*drift+lift*(0.12 if front else 0.08))
		pos.y += unit*(0.055 if front else 0.012)*(1.0-vertical)
		var src := Rect2(8+512*col,TOP[row],496,HEIGHT[row])
		var light: float = float(b.light_base)+0.24*lift
		var ink := Color(light,light*1.06,light*1.14,smoothstep(0.0,0.61,a))
		c.draw_set_transform(pos,tilt,Vector2(-1 if b.flip else 1,1))
		c.draw_texture_rect_region(sheet,Rect2(-size*Vector2(0.5,0.66-0.16*vertical),size),Rect2(src.position*scale,src.size*scale),ink)
	c.draw_set_transform(Vector2.ZERO)
