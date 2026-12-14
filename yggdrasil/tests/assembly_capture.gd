extends SceneTree
# Enlarged motion proof using the same renderer and pivots as the HUD.
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Parts := preload("res://scripts/ui/tower_parts.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Sim := preload("res://scripts/sim.gd")
const Field := preload("res://assets/grove/glade.png")
const ITEMS := ["turret","laser","rocket","tentacles","curse","link",
	"fire","cold","electric","slow","haste","portal",
	"roots","seeds","collector","poison","transmute","expander"]
var canvas := Control.new()
var frame := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.add_child(canvas)
	canvas.draw.connect(paint)
	for i in 180:
		frame = i
		canvas.queue_redraw()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if i==15:
			image.save_png("user://assemblies.png")
		image.save_jpg("user://frame%04d.jpg"%i,0.98)
	quit()

func paint() -> void:
	var area := Vector2(root.size)
	canvas.draw_texture_rect(Field,Rect2(Vector2(-area.x*0.18,0),area*Vector2(1.36,1)),false,Color(0.42,0.57,0.52))
	var slot := area/Vector2(6,3)
	var unit := slot.y*0.62
	var t := (frame+1)/30.0
	for i in ITEMS.size():
		var id: String = ITEMS[i]
		var p := Vector2(i%6+0.5,floori(i/6.0)+0.64)*slot
		Parts.shadow(canvas,p,unit)
		var aim := t*TAU/6+i*0.28
		var pulse := maxf(0,1-fposmod(t+i*0.12,1.86)*4)
		var hub := p+Fx.pivot(id)*unit/Fx.SCALE
		Parts.draw(canvas,id,p,unit,hub,aim,t,pulse,pulse)
		var font := Kit.font_body()
		var label: String = Sim.TYPES[id].name
		var w := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
		canvas.draw_string(font,p+Vector2(-w*0.5,unit*0.43),label,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Kit.C_GOLD)
