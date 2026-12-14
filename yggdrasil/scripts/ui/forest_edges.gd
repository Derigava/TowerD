extends RefCounted

const Atlas := preload("res://assets/grove/undergrowth.png")
const Geo := preload("res://scripts/m2/placement.gd")
const Road := preload("res://scripts/ui/road_layout.gd")
static var props: Array[Texture2D] = []
var _route: Array = []
var _decor: Array = []
var _tufts: Array = []
var _paths: Array = []

func _init() -> void:
	if props.is_empty():
		var sheet := Atlas.get_image()
		for i in 6:
			var piece := sheet.get_region(Rect2i(i%3*512,floori(i/3.0)*512,512,512))
			piece.generate_mipmaps()
			props.append(ImageTexture.create_from_image(piece))

func _near_path(p: Vector2, radius: float) -> bool:
	for line: PackedVector2Array in _paths:
		if p.distance_squared_to(line[0]) > 4:
			continue
		for i in range(1,line.size()):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,line[i-1],line[i])) < radius:
				return true
	return false

# Seeded in world coordinates. Zoom and UI changes must not replant the meadow.
func prepare(layout: Dictionary, dimensions: Vector2) -> void:
	var key := [layout.cells,layout.edges,dimensions]
	if key == _route:
		return
	_route = key
	_paths = Road.strokes(layout)
	_decor.clear()
	_tufts.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(layout.cells)
	for line: PackedVector2Array in _paths:
		for i in range(1,line.size()):
			var a := line[i-1]
			var b := line[i]
			var normal := a.direction_to(b).orthogonal()
			for side in [-1,1]:
				var n := roundi(a.distance_to(b)*9.0)
				for j in n:
					var p: Vector2 = a.lerp(b,(j+rng.randf())/n)+normal*side*rng.randf_range(0.184,0.224)
					if rng.randf()<0.54 or _near_path(p,0.18):
						continue
					var length := rng.randf_range(0.033,0.107)
					var across: Vector2 = normal*side*rng.randf_range(0.009,0.029)
					var along := normal.orthogonal()*length
					var patch := PackedVector2Array([p-along,p-along*0.56-across*0.6,p+along*0.42-across,p+along,p+across*1.6,p-along*0.63+across])
					_tufts.append([patch,rng.randf(),Vector2i((p*2).floor()),normal*side])
					if rng.randf()<0.066:
						_decor.append([1 if rng.randf()<0.85 else 2,p+normal*side*0.04,rng.randf_range(0.18,0.35)])
	for side in [0,1]:
		for j in 7:
			var x := (j+rng.randf_range(0.1,0.9))*dimensions.x/7.0
			var pos := Vector2(x,rng.randf_range(0.22,0.88) if side==0 else dimensions.y-rng.randf_range(0.01,0.56))
			if _near_path(pos,1.02):
				continue
			var index: int = [3,0,1,4,5,0,2,1,3,0][(j+side*4)%10]
			_decor.append([index,pos,rng.randf_range(0.68,1.32)])
			for n in rng.randi_range(1,3):
				var q := pos+Vector2(rng.randf_range(-0.69,0.69),rng.randf_range(0,0.19))
				_decor.append([rng.randi_range(0,2),q,rng.randf_range(0.25,0.65)])
	for i in 20:
		var p := Vector2(rng.randf_range(0.4,dimensions.x-0.4),rng.randf_range(0.9,dimensions.y-0.75))
		if not _near_path(p,0.8):
			_decor.append([rng.randi_range(0,2),p,rng.randf_range(0.3,0.57)])
	_decor.sort_custom(func(a,b): return a[1].y < b[1].y)

func ground(canvas: CanvasItem, origin: Vector2, unit: float) -> void:
	for line: PackedVector2Array in _paths:
		var pts := PackedVector2Array()
		for p in line:
			pts.append(origin+p*unit)
		canvas.draw_polyline(pts,Color("11262044"),unit*0.52,true)
		canvas.draw_polyline(pts,Color("3b301ec0"),unit*0.44,true)

func foliage(canvas: CanvasItem, origin: Vector2, unit: float, towers: Dictionary, time: float, building: bool, feet := {}, pressure := 0.0) -> void:
	canvas.draw_set_transform(origin,0,Vector2.ONE*unit)
	for tuft in _tufts:
		var patch: PackedVector2Array = tuft[0]
		var moss := Color("284334bf").lerp(Color("889b46ba"),tuft[1])
		moss = moss.lerp(Color("874d49b7"),pressure*maxf(0,tuft[1]*1.9-0.95))
		canvas.draw_colored_polygon(patch,moss)
		if tuft[1]>0.51:
			var base := patch[4]
			var weight: float = feet.get(tuft[2],0.0)
			var sway := 0.026*sin(time*2.2+base.x*1.3+base.y)
			var tip: Vector2 = base+Vector2(sway,-0.079+weight*0.054)+tuft[3]*(0.039+weight*0.062)
			var mid := base.lerp(tip,0.60)-Vector2(0.012,0.01)
			canvas.draw_line(base,mid,moss,0.026,true)
			canvas.draw_line(mid,tip,Color(moss.lightened(0.3),0.74),0.015,true)
		canvas.draw_line(patch[5],patch[4],Color(moss.lightened(0.21),0.61),0.012,true)
	canvas.draw_set_transform(Vector2.ZERO)
	for plant in _decor:
		var p: Vector2 = plant[1]
		var w: float = plant[2]
		var size := Vector2.ONE*w*unit
		var pos := origin+p*unit
		var alpha := 0.31 if building else (0.81 if w>0.65 else 0.58)
		if w > 0.34:
			for c in towers:
				if (p-Vector2(0,w*0.20)).distance_squared_to(Geo.point(c)) < pow(0.29+0.38*w,2):
					alpha = 0.10
					break
		canvas.draw_texture_rect(props[plant[0]],Rect2(pos-size*Vector2(0.5,0.72),size),false,Color(0.73,0.86,0.81,alpha).lerp(Color(0.88,0.49,0.57,alpha),pressure*clampf(sin(p.x*1.8)*0.55+0.41,0,1)))
		if time>0 and w>0.8 and alpha>0.8:
			var phase := p.x*9+time*1.17
			var light := pos+Vector2(cos(phase*0.7)*0.22,-0.36+sin(phase)*0.22)*unit
			var pulse := 0.5+0.5*sin(phase*1.7)
			canvas.draw_circle(light,unit*0.068,Color(1,0.8,0.36,0.13*pulse))
			canvas.draw_circle(light,unit*0.019,Color(1,0.91,0.54,0.84*pulse))
