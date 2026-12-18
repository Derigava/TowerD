extends RefCounted
## Keep vertex buffers in one owner. Extracting packed arrays from a Dictionary
## for every append previously copied the accumulated geometry.
const Fx := preload("res://scripts/ui/painted_fx.gd")
var _texture: Texture2D
var points := PackedVector2Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()

func append_sprite(canvas: CanvasItem, d: Dictionary) -> void:
	var tint: Color = d.tint
	if tint.a <= .02:
		return
	var texture: Texture2D = Fx.sheet_texture(d.book)
	if texture == null:
		return
	if _texture != texture:
		flush(canvas)
		_texture = texture
	var base := points.size()
	var center: Vector2 = d.center
	var axis := Vector2.from_angle(d.rot)
	var x: Vector2 = axis * (d.size.x * .5)
	var y: Vector2 = -axis.orthogonal() * (d.size.y * .5)
	points.append(center - x - y)
	points.append(center + x - y)
	points.append(center + x + y)
	points.append(center - x + y)
	for i in 4:
		_colors.append(tint)
	var size := texture.get_size()
	var lo := Vector2(Fx.EDGES[d.col], Fx.EDGES[d.row]) / size
	var hi := Vector2(Fx.EDGES[d.col+1], Fx.EDGES[d.row+1]) / size
	_uv.append(lo)
	_uv.append(Vector2(hi.x, lo.y))
	_uv.append(hi)
	_uv.append(Vector2(lo.x, hi.y))
	_indices.append_array(PackedInt32Array([base, base+1, base+2, base, base+2, base+3]))

func flush(canvas: CanvasItem) -> void:
	if _indices.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices,
		points, _colors, _uv, PackedInt32Array(), PackedFloat32Array(), _texture.get_rid())
	points.clear()
	_colors.clear()
	_uv.clear()
	_indices.clear()
	_texture = null
