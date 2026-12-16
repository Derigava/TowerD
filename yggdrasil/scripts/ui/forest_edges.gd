extends RefCounted

const Atlas := preload("res://assets/grove/undergrowth.png")
const Geo := preload("res://scripts/m2/placement.gd")
const Road := preload("res://scripts/ui/road_layout.gd")
static var props: Array[Texture2D] = []
var _route: Array = []
var _decor: Array = []
var _tufts: Array = []
var _paths: Array = []
var _prepared_ref: Dictionary = {}
var _prepared_dims := Vector2.ZERO
var _generation := 0
# Batched screen-space foliage cache (rebuilt on camera/layout/tower/pressure change).
var _foliage_key: Array = []
var _static_idx := PackedInt32Array()
var _static_pts := PackedVector2Array()
var _static_cols := PackedColorArray()
var _line_pts := PackedVector2Array()
var _line_cols := PackedColorArray()
var _decor_idx := PackedInt32Array()
var _decor_pts := PackedVector2Array()
var _decor_cols := PackedColorArray()
var _decor_uvs := PackedVector2Array()
var _stems: Array = []
var _stem_base := PackedVector2Array()
var _stem_rest := PackedVector2Array()
var _stem_w := PackedVector2Array()
var _stem_phase := PackedFloat32Array()
var _stem_unit := PackedFloat32Array()
var _stem_mid := PackedVector2Array()
var _stem_keys: Array = []
var _stem_thick_cols := PackedColorArray()
var _stem_thin_cols := PackedColorArray()
var _lights: Array = []
var _ground_key: Array = []
var _ground_idx := PackedInt32Array()
var _ground_pts := PackedVector2Array()
var _ground_cols := PackedColorArray()
static var _sheet_tex: Texture2D = null
static var _glow_tex: GradientTexture2D = null

static func _glow() -> GradientTexture2D:
	if _glow_tex == null:
		_glow_tex = GradientTexture2D.new()
		_glow_tex.width = 32
		_glow_tex.height = 32
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.gradient = Gradient.new()
		_glow_tex.gradient.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		_glow_tex.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
	return _glow_tex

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
	if not _prepared_ref.is_empty() and is_same(_prepared_ref, layout) and _prepared_dims == dimensions:
		return
	_prepared_ref = layout
	_prepared_dims = dimensions
	_generation += 1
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

func _build_ground(origin: Vector2, unit: float, key: Array) -> void:
	_ground_key = key
	_ground_idx = PackedInt32Array()
	_ground_pts = PackedVector2Array()
	_ground_cols = PackedColorArray()
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for line: PackedVector2Array in _paths:
		if line.size() < 2:
			continue
		var screen := PackedVector2Array()
		for p in line:
			screen.append(origin + p * unit)
		for layer in 2:
			var half: float = (unit * (0.52 if layer == 0 else 0.44)) * 0.5
			var col := Color("11262044") if layer == 0 else Color("3b301ec0")
			var base := pts.size()
			var n := screen.size()
			for i in n:
				var prev: Vector2 = screen[maxi(0, i - 1)]
				var next: Vector2 = screen[mini(n - 1, i + 1)]
				var tangent := prev.direction_to(next)
				if tangent == Vector2.ZERO:
					tangent = Vector2.RIGHT
				var normal := tangent.orthogonal() * half
				pts.append(screen[i] + normal)
				pts.append(screen[i] - normal)
				cols.append(col)
				cols.append(col)
			for i in range(n - 1):
				var a := base + i * 2
				idx.append(a)
				idx.append(a + 1)
				idx.append(a + 2)
				idx.append(a + 1)
				idx.append(a + 3)
				idx.append(a + 2)
	_ground_idx = idx
	_ground_pts = pts
	_ground_cols = cols

func ground(canvas: CanvasItem, origin: Vector2, unit: float) -> void:
	var key: Array = [origin, unit, _generation]
	if key != _ground_key:
		_build_ground(origin, unit, key)
	if not _ground_idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _ground_idx,
			_ground_pts, _ground_cols)

static func _sheet() -> Texture2D:
	if _sheet_tex == null:
		var img: Image = Atlas.get_image()
		if img != null and not img.is_empty():
			img = img.duplicate()
			img.generate_mipmaps()
			_sheet_tex = ImageTexture.create_from_image(img)
	return _sheet_tex

func _build_foliage(origin: Vector2, unit: float, towers: Dictionary, building: bool,
		pressure: float, key: Array) -> void:
	_foliage_key = key
	_static_idx = PackedInt32Array()
	_static_pts = PackedVector2Array()
	_static_cols = PackedColorArray()
	_line_pts = PackedVector2Array()
	_line_cols = PackedColorArray()
	_decor_idx = PackedInt32Array()
	_decor_pts = PackedVector2Array()
	_decor_cols = PackedColorArray()
	_decor_uvs = PackedVector2Array()
	_stems.clear()
	_stem_base = PackedVector2Array()
	_stem_rest = PackedVector2Array()
	_stem_w = PackedVector2Array()
	_stem_phase = PackedFloat32Array()
	_stem_unit = PackedFloat32Array()
	_stem_mid = PackedVector2Array()
	_stem_keys.clear()
	_stem_thick_cols = PackedColorArray()
	_stem_thin_cols = PackedColorArray()
	_lights.clear()
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for tuft in _tufts:
		var patch: PackedVector2Array = tuft[0]
		var tone: float = float(tuft[1])
		var moss: Color = Color("284334bf").lerp(Color("889b46ba"), tone)
		moss = moss.lerp(Color("874d49b7"), pressure * maxf(0.0, tone * 1.9 - 0.95))
		var tri: PackedInt32Array = Geometry2D.triangulate_polygon(patch)
		var base_i := pts.size()
		for vtx in patch:
			pts.append(origin + vtx * unit)
			cols.append(moss)
		for ti in tri:
			idx.append(base_i + ti)
		var p4: Vector2 = patch[4]
		var p5: Vector2 = patch[5]
		_line_pts.append(origin + p5 * unit)
		_line_pts.append(origin + p4 * unit)
		_line_cols.append(Color(moss.lightened(0.21), 0.61))
		if tone > 0.51:
			_stems.append(true)
			var base_p: Vector2 = origin + p4 * unit
			var dir_v: Vector2 = (tuft[3] as Vector2) * unit
			_stem_base.append(base_p)
			_stem_rest.append(base_p + Vector2(0.0, -0.079 * unit) + dir_v * 0.039)
			_stem_w.append(Vector2(0.0, 0.054 * unit) + dir_v * 0.062)
			_stem_phase.append(p4.x * 1.3 + p4.y)
			_stem_unit.append(unit)
			_stem_mid.append(Vector2(0.012, 0.01) * unit)
			_stem_keys.append(tuft[2])
			_stem_thick_cols.append(moss)
			_stem_thin_cols.append(Color(moss.lightened(0.3), 0.74))
	_static_idx = idx
	_static_pts = pts
	_static_cols = cols
	var dpts := PackedVector2Array()
	var dcols := PackedColorArray()
	var duvs := PackedVector2Array()
	var didx := PackedInt32Array()
	for plant in _decor:
		var p: Vector2 = plant[1]
		var w: float = float(plant[2])
		var size := Vector2.ONE * w * unit
		var pos := origin + p * unit
		var alpha := 0.31 if building else (0.81 if w > 0.65 else 0.58)
		if w > 0.34:
			for c in towers:
				if (p - Vector2(0, w * 0.20)).distance_squared_to(Geo.point(c)) < pow(0.29 + 0.38 * w, 2):
					alpha = 0.10
					break
		var color := Color(0.73, 0.86, 0.81, alpha).lerp(
			Color(0.88, 0.49, 0.57, alpha),
			pressure * clampf(sin(p.x * 1.8) * 0.55 + 0.41, 0.0, 1.0))
		var dest := pos - size * Vector2(0.5, 0.72)
		var bi := dpts.size()
		dpts.append(dest)
		dpts.append(dest + Vector2(size.x, 0.0))
		dpts.append(dest + size)
		dpts.append(dest + Vector2(0.0, size.y))
		for _k in 4:
			dcols.append(color)
		var kind := int(plant[0])
		var col_i := kind % 3
		var row_i := floori(float(kind) / 3.0)
		var uv0 := Vector2(col_i * 512.0 / 1536.0, row_i * 512.0 / 1024.0)
		var uv1 := Vector2((col_i + 1) * 512.0 / 1536.0, (row_i + 1) * 512.0 / 1024.0)
		duvs.append(uv0)
		duvs.append(Vector2(uv1.x, uv0.y))
		duvs.append(uv1)
		duvs.append(Vector2(uv0.x, uv1.y))
		didx.append_array(PackedInt32Array([bi, bi + 1, bi + 2, bi, bi + 2, bi + 3]))
		if w > 0.8 and alpha > 0.8:
			_lights.append([p.x * 9.0, pos, unit])
	_decor_idx = didx
	_decor_pts = dpts
	_decor_cols = dcols
	_decor_uvs = duvs

func foliage(canvas: CanvasItem, origin: Vector2, unit: float, towers: Dictionary, time: float,
		building: bool, feet := {}, pressure := 0.0, revision: int = -1) -> void:
	if _tufts.is_empty() and _decor.is_empty():
		return
	var occ: Variant = revision if revision >= 0 else towers.keys()
	var pkey := roundi(clampf(pressure, 0.0, 1.0) * 255.0)
	var key: Array = [origin, unit, building, pkey, occ, _generation]
	if key != _foliage_key:
		_build_foliage(origin, unit, towers, building, pressure, key)
	var ci := canvas.get_canvas_item()
	if not _static_idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, _static_idx, _static_pts, _static_cols)
	if not _line_pts.is_empty():
		canvas.draw_multiline_colors(_line_pts, _line_cols, maxf(1.0, 0.012 * unit), true)
	if not _stem_base.is_empty():
		var count := _stem_base.size()
		var thick_pts := PackedVector2Array()
		thick_pts.resize(count * 2)
		var thin_pts := PackedVector2Array()
		thin_pts.resize(count * 2)
		for i in count:
			var base: Vector2 = _stem_base[i]
			var unit_i: float = _stem_unit[i]
			var weight: float = float(feet.get(_stem_keys[i], 0.0))
			var sway := 0.026 * sin(time * 2.2 + _stem_phase[i]) * unit_i
			var tip: Vector2 = _stem_rest[i] + Vector2(sway, 0.0) + _stem_w[i] * weight
			var mid: Vector2 = base.lerp(tip, 0.60) - _stem_mid[i]
			thick_pts[i * 2] = base
			thick_pts[i * 2 + 1] = mid
			thin_pts[i * 2] = mid
			thin_pts[i * 2 + 1] = tip
		canvas.draw_multiline_colors(thick_pts, _stem_thick_cols, maxf(1.0, 0.026 * unit), true)
		canvas.draw_multiline_colors(thin_pts, _stem_thin_cols, maxf(1.0, 0.015 * unit), true)
	var sheet := _sheet()
	if not _decor_idx.is_empty() and sheet != null:
		RenderingServer.canvas_item_add_triangle_array(ci, _decor_idx, _decor_pts, _decor_cols,
			_decor_uvs, PackedInt32Array(), PackedFloat32Array(), sheet.get_rid())
	if time > 0.0 and not _lights.is_empty():
		var glow_tex := _glow()
		var lpts := PackedVector2Array()
		var lcols := PackedColorArray()
		var luvs := PackedVector2Array()
		var lidx := PackedInt32Array()
		for light_data in _lights:
			var phase: float = float(light_data[0]) + time * 1.17
			var pos: Vector2 = light_data[1]
			var cell: float = float(light_data[2])
			var lp := pos + Vector2(cos(phase * 0.7) * 0.22, -0.36 + sin(phase) * 0.22) * cell
			var pulse := 0.5 + 0.5 * sin(phase * 1.7)
			var base := lpts.size()
			var rh := cell * 0.09
			lpts.append(lp + Vector2(-rh, -rh))
			lpts.append(lp + Vector2(rh, -rh))
			lpts.append(lp + Vector2(rh, rh))
			lpts.append(lp + Vector2(-rh, rh))
			var col := Color(1, 0.82, 0.4, 0.16 * pulse)
			for _k in 4:
				lcols.append(col)
			luvs.append(Vector2.ZERO)
			luvs.append(Vector2(1.0, 0.0))
			luvs.append(Vector2.ONE)
			luvs.append(Vector2(0.0, 1.0))
			lidx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
			var base2 := lpts.size()
			var rc := cell * 0.032
			lpts.append(lp + Vector2(-rc, -rc))
			lpts.append(lp + Vector2(rc, -rc))
			lpts.append(lp + Vector2(rc, rc))
			lpts.append(lp + Vector2(-rc, rc))
			var col2 := Color(1, 0.93, 0.6, 0.9 * pulse)
			for _k in 4:
				lcols.append(col2)
			luvs.append(Vector2.ZERO)
			luvs.append(Vector2(1.0, 0.0))
			luvs.append(Vector2.ONE)
			luvs.append(Vector2(0.0, 1.0))
			lidx.append_array(PackedInt32Array([base2, base2 + 1, base2 + 2, base2, base2 + 2, base2 + 3]))
		RenderingServer.canvas_item_add_triangle_array(ci, lidx, lpts, lcols, luvs,
			PackedInt32Array(), PackedFloat32Array(), glow_tex.get_rid())
