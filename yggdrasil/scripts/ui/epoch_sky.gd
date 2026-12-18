extends RefCounted
const Grade := preload("res://scripts/ui/epoch_sky.gdshader")
const Glow := preload("res://scripts/ui/bond_art.gd")
const FLAKE_SEG := 8
static var _flake_cos := PackedFloat32Array()
static var _flake_sin := PackedFloat32Array()

static func _ensure_flake_lut() -> void:
	if _flake_cos.size() == FLAKE_SEG:
		return
	_flake_cos.resize(FLAKE_SEG)
	_flake_sin.resize(FLAKE_SEG)
	for i in FLAKE_SEG:
		var a := TAU * float(i) / float(FLAKE_SEG)
		_flake_cos[i] = cos(a)
		_flake_sin[i] = sin(a)

func _frost_batch(h, box: Rect2, t: float) -> void:
	_ensure_flake_lut()
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in 64:
		var depth := 0.4 + 0.6 * fposmod(i * 0.618, 1.0)
		var speed := 0.035 * depth
		var v := fposmod(i * 0.3819 + t * speed * 2.6, 1.0)
		var u := fposmod(i * 0.729 + t * speed * 1.6 + 0.011 * sin(t * 0.86 + i), 1.0)
		var p := box.position + box.size * Vector2(u, v)
		var a := smoothstep(0.0, 0.09, minf(minf(u, 1.0 - u), minf(v, 1.0 - v))) * depth
		var color := Color("f2fcff", 0.85 * a)
		var radius := 2.3 * depth
		var base := pts.size()
		pts.append(p)
		cols.append(color)
		for k in FLAKE_SEG:
			pts.append(p + Vector2(_flake_cos[k] * radius, _flake_sin[k] * radius))
			cols.append(color)
		for k in FLAKE_SEG:
			idx.append(base)
			idx.append(base + 1 + k)
			idx.append(base + 1 + ((k + 1) % FLAKE_SEG))
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(), idx, pts, cols)
# Shadow, highlights, sunlight, moving shadow contrast, reflected road light.
const PALETTE := {
	"fire":["311d26","ff964a",0.23,0.69,"ffbc86"],
	"roots":["12281b","bfce59",0.42,0.64,"dddf99"],
	"frost":["18345a","d8f8ff",0.21,0.25,"bbdfff"],
	"charge":["101631","757fbc",0.04,0.91,"a2b2e1"],
	"gold":["42251e","ffd169",0.51,0.28,"ffdf94"],
	"venom":["362141","cdcd69",0.05,0.61,"ddda8b"],
	"loop":["23183a","b578dc",0.14,0.40,"dbadf4"],
	"beam":["11314a","7adad9",0.64,0.32,"b4fafa"]
}
var climate := preload("res://scripts/ui/ground_climate.gd").new()
var meadow := preload("res://scripts/ui/meadow.gd").new()
var layer: TextureRect
var grade := ShaderMaterial.new()
var active := ""
var road_light := Color.WHITE
var start := 0.0
var last := ""
var last_mix := -1.0

func setup(h) -> void:
	layer = TextureRect.new()
	layer.name = "EpochSky"
	layer.show_behind_parent = true
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grade.shader = Grade
	layer.material = grade
	layer.visible = false
	h.add_child(layer)
	meadow.setup(h)
	climate.setup(h)

func prepare(h) -> bool:
	var id: String = h.sim.memory.active if h.WeatherArt.count(h)>0 else ""
	if id!=active:
		last = active
		active = id
		start = h._anim_t
		last_mix = -1
	if meadow.layer and not h._ok():
		meadow.layer.hide()
	var reduced: bool = h._reduced_effects or not h._settings_store.get_bool("effects","shot_effects")
	if h._quality < 2:
		if meadow.layer and (h._quality == 0 or not h._ok()):
			meadow.layer.hide()
		layer.material = null
		if layer.texture == null:
			layer.texture = h.GroveUI.texture(h.GroveUI.GLADE)
			grade.set_shader_parameter("clearing",layer.texture)
		var plain: Rect2 = h._board_backdrop_rect()
		layer.position = plain.position
		layer.size = plain.size
		layer.visible = h._ok() and layer.texture != null
		road_light = Color.WHITE if id.is_empty() else Color.WHITE.lerp(Color(PALETTE[id][4]), .42)
		layer.modulate = Color.WHITE.lerp(road_light,.55)
		last_mix = -1.
		return layer.visible
	layer.material = grade
	layer.modulate = Color.WHITE
	var moving: bool = not reduced and h._ok() and h._light.surface!=null and h._light.enabled
	if id=="":
		road_light = Color.WHITE
		if not h._ok() or not h._light.surface:
			layer.hide()
			return false
	if layer.texture==null:
		layer.texture = h.GroveUI.texture(h.GroveUI.GLADE)
		grade.set_shader_parameter("clearing",layer.texture)
	if layer.texture==null: return false
	var frame: Rect2 = h._board_backdrop_rect()
	layer.position = frame.position
	layer.size = frame.size
	layer.visible = true
	grade.set_shader_parameter("clock",0.0 if reduced else h._anim_t)
	grade.set_shader_parameter("moving",moving)
	if id=="":
		grade.set_shader_parameter("strength",0.)
		return true
	var blend := 1.0 if reduced or h._epoch_t<=0 else smoothstep(0.0,1.8,h._anim_t-start)
	if blend!=last_mix:
		var a: Array = PALETTE.get(last,PALETTE[id])
		var b: Array = PALETTE[id]
		grade.set_shader_parameter("shade",Color(a[0]).lerp(Color(b[0]),blend))
		grade.set_shader_parameter("light_ink",Color(a[1]).lerp(Color(b[1]),blend))
		grade.set_shader_parameter("cloud_depth",lerpf(a[3],b[3],blend))
		grade.set_shader_parameter("shafts",lerpf(a[2],b[2],blend))
		grade.set_shader_parameter("strength",0.89*(blend if last=="" else 1.0))
		var old := Color.WHITE if last=="" else Color(a[4])
		road_light = Color.WHITE.lerp(old.lerp(Color(b[4]),blend),0.55)
		last_mix = blend
	return true

func weather(h) -> void:
	if active=="" or h._reduced_effects or not h._settings_store.get_bool("effects","shot_effects"): return
	var box: Rect2 = h._board_viewport().grow(-6)
	var t: float = h._anim_t
	if active == "frost":
		_frost_batch(h, box, t)
		return
	var count := 64 if active in ["frost","charge"] else 31
	var glow := Color(PALETTE[active][1])
	for i in count:
		var depth := 0.4+0.6*fposmod(i*0.618,1.0)
		var speed := 0.035*depth
		var fall := 1.0
		var wind := 0.45
		match active:
			"fire","gold": fall = -2.0
			"charge":
				fall = 29.0
				wind = -4.2
			"roots","frost":
				fall = 2.6
				wind = 1.6
			"loop":
				fall = -1.0 if i%2==0 else 1.0
				wind = -0.6
			"venom": fall = -0.4
		var v := fposmod(i*0.3819+t*speed*fall,1.0)
		var u := fposmod(i*0.729+t*speed*wind+0.011*sin(t*0.86+i),1.0)
		var p := box.position+box.size*Vector2(u,v)
		var a := smoothstep(0,0.09,minf(minf(u,1-u),minf(v,1-v)))*depth
		match active:
			"charge": h.draw_line(p,p+Vector2(-4,12)*depth,Color("cee3fb",0.39*a),1.15,true)
			"frost": h.draw_circle(p,2.3*depth,Color("f2fcff",0.85*a),true,-1,true)
			"roots":
				var leaf := Vector2.from_angle(i+t*1.4)*depth*3.3
				h.draw_line(p-leaf,p+leaf,Color("e1b954",0.72*a),2.5*depth,true)
			"fire":
				var color := Color("25181c") if i%3 else glow
				h.draw_line(p,p+Vector2(sin(i+t),3)*depth,Color(color,0.86*a),2*depth,true)
				if i%3==0: Glow.light(h,p,7,glow,0.5*a)
			"venom":
				if i%3==0: Glow.light(h,p,box.size.y*0.48,glow,0.33*a)
				h.draw_circle(p,1.7*depth,Color("e5e793",0.7*a))
			_:
				var shine := a*pow(0.5+0.5*sin(i+t*1.7),2)
				Glow.light(h,p,12,glow,shine*0.5)
				h.draw_line(p-Vector2(0,3),p+Vector2(0,3),Color(glow,shine),1.5,true)
				if active=="beam": h.draw_line(p-Vector2(6,0),p+Vector2(6,0),Color(1,1,1,shine),1,true)

func environment(h) -> void:
	if not meadow.layer:
		return
	var animated: bool = not h._reduced_effects and h._settings_store.get_bool("effects","shot_effects")
	climate.update(h,self,animated)
	var power := 0.0
	if animated:
		power = 1.48 if active=="charge" else (.6 if active=="frost" else 1.)
	var waves := PackedVector4Array()
	if animated:
		for i in range(h._world.gusts.size()-1,-1,-1):
			var wave: Vector4 = h._world.gusts[i]
			wave.z = h._world.age-wave.z
			if wave.z>=0:
				waves.append(wave)
				if waves.size()==8:
					break
	var count := waves.size()
	waves.resize(8)
	var box: Rect2 = h._board_viewport()
	if not box.has_area():
		return
	var offset: Vector2 = (h._origin-box.position)/box.size
	var scale: Vector2 = Vector2.ONE*h._cell/box.size
	for mat in [grade,meadow.material]:
		mat.set_shader_parameter("ground_origin",(layer.position-h._origin)/h._cell)
		mat.set_shader_parameter("ground_size",layer.size/h._cell)
		mat.set_shader_parameter("wind",power)
		mat.set_shader_parameter("clock",h._anim_t if animated else 0.)
		mat.set_shader_parameter("impulse_count",count)
		if count>0:
			mat.set_shader_parameter("impulses",waves)
		mat.set_shader_parameter("responding",h._light.active and animated)
		mat.set_shader_parameter("to_field",Vector4(scale.x,scale.y,offset.x,offset.y))
		mat.set_shader_parameter("light_field",h._light.field.get_texture())
