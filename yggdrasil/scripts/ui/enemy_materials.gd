extends RefCounted
## Pack only affected poses into a pair of shared render targets. The finished
## tiles go back into the original Y-sorted draw list before hits and HP bars.
const TILE := 140
const SIDE := 8
const PAD := Vector2(20,32.5)
const INNER := Vector2(100,97.5)
var source: SubViewport
var result: SubViewport
var bodies: Node2D
var effects: Node2D
var shader := ShaderMaterial.new()
var used := 0
var enabled := false
var tile := Vector2.ZERO
var frame := Rect2()
var status := Color.TRANSPARENT
var indices := PackedInt32Array([0,1,2,0,2,3])

func _target(h: Node) -> SubViewport:
	var v := SubViewport.new()
	v.size = Vector2i.ONE*TILE*SIDE
	v.disable_3d = true
	v.transparent_bg = true
	v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	h.add_child(v)
	return v

func setup(h) -> void:
	if DisplayServer.get_name()=="headless":
		return
	result = _target(h)
	source = _target(result)
	bodies = Node2D.new()
	source.add_child(bodies)
	effects = Node2D.new()
	shader.shader = preload("res://scripts/ui/enemy_materials.gdshader")
	shader.set_shader_parameter("atlas_extent",float(TILE*SIDE))
	shader.set_shader_parameter("side",float(SIDE))
	effects.material = shader
	result.add_child(effects)

func begin(h) -> void:
	used = 0
	enabled = result!=null and h._quality == 2 and not h._reduced_effects and h._settings_store.get_bool("effects","shot_effects")
	if enabled:
		RenderingServer.canvas_item_clear(bodies.get_canvas_item())
		RenderingServer.canvas_item_clear(effects.get_canvas_item())
		shader.set_shader_parameter("clock",h._anim_t)

static func channels(e: Dictionary) -> Color:
	var holds: Dictionary = e.get("holds",{})
	var frozen := float(holds.get("ice",e.get("frozen",0.) if holds.is_empty() else 0.))
	var ice := maxf(smoothstep(0.,.14,frozen),.68*smoothstep(0.,1.,float(e.get("frost",0.))))
	var charge := maxf(float(e.get("charge",0.)),float(holds.get("shock",0.)))
	return Color(ice,smoothstep(0.,.32,float(e.get("burn",0.))),
		smoothstep(0.,.32,float(e.get("poison",0.))),smoothstep(0.,.19,charge))

func select_actor(e: Dictionary) -> bool:
	if not enabled or used>=SIDE*SIDE:
		return false
	status = channels(e)
	if status==Color(0,0,0,0):
		return false
	if used==0:
		source.render_target_update_mode = SubViewport.UPDATE_ONCE
		result.render_target_update_mode = SubViewport.UPDATE_ONCE
	tile = Vector2(used%SIDE,floori(float(used)/SIDE))*TILE
	used += 1
	return true

func piece(sheet: Texture2D,region: Rect2) -> void:
	var ratio := INNER/frame.size
	var dest := Rect2(tile+PAD+(region.position-frame.position)*ratio,region.size*ratio)
	RenderingServer.canvas_item_add_texture_rect_region(bodies.get_canvas_item(),dest,sheet.get_rid(),region)

func paint(c: CanvasItem,pivot: Vector2,tint: Color,id: int) -> void:
	var rect := Rect2(tile,Vector2.ONE*TILE)
	var pts := PackedVector2Array([tile,tile+Vector2(TILE,0),rect.end,tile+Vector2(0,TILE)])
	# Pixel positions supply atlas coordinates. UV carries stable per-actor phase.
	var phase := Vector2(posmod(id,97),0)
	var uvs := PackedVector2Array([phase,phase,phase,phase])
	var colors := PackedColorArray([status,status,status,status])
	RenderingServer.canvas_item_add_triangle_array(effects.get_canvas_item(),indices,pts,colors,uvs,
		PackedInt32Array(),PackedFloat32Array(),source.get_texture().get_rid())
	var scale := frame.size/INNER
	c.draw_texture_rect_region(result.get_texture(),Rect2(frame.position-pivot-PAD*scale,rect.size*scale),rect,tint)
