extends RefCounted

enum { FLAME, IGNITION, BLAST, SPARK }
const TILE := 96
const FRAMES := 12
var texture: ViewportTexture
var baked := false

# One offscreen pass per HUD. Keep the viewport alive for its GPU texture.
func prepare(hud: CanvasItem) -> void:
	if DisplayServer.get_name()=="headless":
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(FRAMES,4)*TILE
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var surface := ColorRect.new()
	surface.size = viewport.size
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/ui/combat_atlas.gdshader")
	surface.material = mat
	viewport.add_child(surface)
	hud.add_child(viewport)
	texture = viewport.get_texture()
	RenderingServer.frame_post_draw.connect(_finish,CONNECT_ONE_SHOT)

func _finish() -> void:
	baked = true

func stamp(c: CanvasItem,row: int,p: Vector2,span: float,t: float,alpha: float,angle := 0.0) -> void:
	var frame := clampi(int(t*FRAMES),0,FRAMES-1)
	var region := Rect2(Vector2(frame,row)*TILE,Vector2.ONE*TILE)
	c.draw_set_transform(p,angle)
	c.draw_texture_rect_region(texture,Rect2(-Vector2.ONE*span*.5,Vector2.ONE*span),region,Color(Color.WHITE,alpha))
	c.draw_set_transform(Vector2.ZERO)
