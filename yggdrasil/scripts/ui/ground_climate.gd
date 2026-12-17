extends RefCounted

# A shared, low-resolution map for the grass vertices and the painted background.
# R = scorch, G = frost, B = embers. World coordinates keep the edges fixed on zoom.
var view: SubViewport
var brush := ShaderMaterial.new()
var winter := 0.0
var previous_time := 0.0
var board: Dictionary
var last_frame := []

func setup(h) -> void:
	if DisplayServer.get_name()=="headless":
		return
	view = SubViewport.new()
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	h.add_child(view)
	var rect := ColorRect.new()
	brush.shader = preload("res://scripts/ui/ground_climate.gdshader")
	rect.material = brush
	view.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func update(h,sky,animated: bool) -> void:
	var world = h._world
	if not is_same(board,h.sim.towers) or world.age<previous_time:
		board = h.sim.towers
		winter = 0.
		previous_time = world.age
		last_frame.clear()
	var dt := maxf(0,world.age-previous_time)
	previous_time = world.age
	var freezing: bool = sky.active=="frost"
	winter = move_toward(winter,1. if freezing else 0.,dt/(2.4 if freezing else 3.8))
	var on: bool = animated and (winter>0. or not world.patches.is_empty())
	for mat in [sky.grade,sky.meadow.material]:
		mat.set_shader_parameter("climate_on",on)
		if on:
			mat.set_shader_parameter("climate",view.get_texture())
	if not on:
		last_frame.clear()
		return
	var origin: Vector2 = (sky.layer.position-h._origin)/h._cell
	var extent: Vector2 = sky.layer.size/h._cell
	var key := [world.age if not world.patches.is_empty() else 0.,winter,origin,extent,world.patches.size()]
	if key==last_frame:
		return
	last_frame = key
	var size := Vector2i((extent*20.).ceil()).clampi(16,640)
	if view.size!=size:
		view.size = size
	var marks := PackedVector4Array()
	var heat := PackedFloat32Array()
	# Draw the most recent contact last, even if projectiles overtook each other.
	var ordered: Array = world.patches.duplicate()
	ordered.sort_custom(func(a,b): return a.last_hit<b.last_hit)
	for mark in ordered:
		var elapsed: float = world.age-mark.start
		if elapsed<=0:
			continue
		var strength := smoothstep(0.,.3,elapsed)*smoothstep(0.,3.6,mark.until-world.age)
		var radius := .56 if mark.ice else .43
		if mark.big:
			radius = (1.75 if mark.ice else 1.19)*1.32
		radius *= lerpf(.28,1.,smoothstep(0.,.67,elapsed))
		marks.append(Vector4(mark.p.x,mark.p.y,radius,-strength if mark.ice else strength))
		heat.append((1. if mark.big else .12)*(1.-smoothstep(.22,2.4,world.age-mark.last_hit)))
	brush.set_shader_parameter("count",marks.size())
	if not marks.is_empty():
		marks.resize(world.MAX_PATCHES)
		heat.resize(world.MAX_PATCHES)
		brush.set_shader_parameter("marks",marks)
		brush.set_shader_parameter("heat",heat)
	brush.set_shader_parameter("origin",origin)
	brush.set_shader_parameter("extent",extent)
	brush.set_shader_parameter("winter",winter)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
