extends RefCounted

# Collect light at the actual drawing sites, after aim, zoom and projectile arcs.
# One additive batch at quarter resolution, independent of window resolution.
const MAX_LIGHTS := 128
var field: SubViewport
var emitters: Node2D
var surface: ColorRect
var bars: Node2D
var grade := ShaderMaterial.new()
var enabled := true
var active := false
var box: Rect2
var scale: Vector2
var vertices := PackedVector2Array()
var uv := PackedVector2Array()
var colors := PackedColorArray()
var ripples := PackedVector4Array()
var indices := PackedInt32Array()

func setup(h) -> void:
	if DisplayServer.get_name()=="headless":
		return
	field = SubViewport.new()
	field.disable_3d = true
	field.transparent_bg = true
	field.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	h.add_child(field)
	emitters = Node2D.new()
	var add := ShaderMaterial.new()
	add.shader = preload("res://scripts/ui/radiance.gdshader")
	emitters.material = add
	field.add_child(emitters)
	surface = ColorRect.new()
	surface.name = "GladeLight"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.shader = preload("res://scripts/ui/glade_light.gdshader")
	grade.set_shader_parameter("radiance",field.get_texture())
	surface.material = grade
	h.add_child(surface)
	bars = Node2D.new()
	bars.draw.connect(h._draw_enemy_hp_over_fx)
	h.add_child(bars)
	h.move_child(surface,0)
	h.move_child(bars,1)
	surface.hide()
	bars.hide()

func begin(h) -> void:
	if not surface:
		return
	box = h._board_viewport()
	active = enabled and h._ok() and h._quality == 2 and not h._reduced_effects and box.has_area() and h._active_modal()==h.MODAL_NONE
	surface.visible = active
	bars.visible = active
	if not active:
		return
	bars.queue_redraw()
	surface.position = box.position
	surface.size = box.size
	var extent := Vector2i((box.size*.25).ceil()).maxi(2)
	if field.size!=extent:
		field.size = extent
	scale = Vector2(extent)/box.size
	ripples.clear()
	vertices.clear()
	uv.clear()
	colors.clear()
	indices.clear()
	grade.set_shader_parameter("clock",h._anim_t)
	grade.set_shader_parameter("world_origin",(box.position-h._origin)/h._cell)
	grade.set_shader_parameter("world_size",box.size/h._cell)
	grade.set_shader_parameter("sun",h._sky.road_light)
	grade.set_shader_parameter("daylight",1.0 if h._sky.active=="" else .46)
	for cell in h.sim.towers:
		var id: String = h.sim.towers[cell].id
		if id=="fire":
			var t: float = h._anim_t+cell.x*3.7+cell.y
			point(h._cell_center(cell)-Vector2.DOWN*h._cell*.29,h._cell*1.82,Color("ff7223"),.62+.07*sin(11*t)+.06*sin(17*t))

func point(p: Vector2,r: float,ink: Color,power: float) -> void:
	beam(p,p,r,ink,power)

func beam(a: Vector2,b: Vector2,r: float,ink: Color,power: float) -> void:
	if not active or power<=0 or r<1 or vertices.size()>=MAX_LIGHTS*4:
		return
	if not box.grow(r).intersects(Rect2(a,b-a).abs(),true):
		return
	var axis := a.direction_to(b) if a!=b else Vector2.RIGHT
	var v := axis.orthogonal()*r
	var start := a-axis*r
	var end := b+axis*r
	var length := a.distance_to(b)/r
	var base := vertices.size()
	for p in [start-v,end-v,end+v,start+v]:
		vertices.append((p-box.position)*scale)
		colors.append(Color(ink*power,length/64.0))
	uv.append_array(PackedVector2Array([Vector2(-1,-1),Vector2(length+1,-1),Vector2(length+1,1),Vector2(-1,1)]))
	indices.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))

# Positive phase expands a shock front. Negative phase twists a rift.
func ripple(p: Vector2,r: float,phase: float) -> void:
	if active and ripples.size()<6 and box.grow(r).has_point(p):
		var q := (p-box.position)/box.size
		ripples.append(Vector4(q.x,q.y,r/box.size.y,phase))

func finish() -> void:
	if not active:
		return
	grade.set_shader_parameter("count",ripples.size())
	if not ripples.is_empty():
		ripples.resize(6)
		grade.set_shader_parameter("ripples",ripples)
	var item := emitters.get_canvas_item()
	RenderingServer.canvas_item_clear(item)
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item,indices,vertices,colors,uv)
