extends Control

const Parts := preload("res://scripts/ui/tower_parts.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Geo := preload("res://scripts/m2/placement.gd")
const Art := preload("res://scripts/ui/bond_art.gd")
const Talents := preload("res://scripts/m2/talents.gd")
var tower := ""
var time := 0.0

func _init(id: String,moving: bool) -> void:
	tower = id
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(moving)

func _process(dt: float) -> void:
	if is_visible_in_tree():
		time += dt
		queue_redraw()

func _draw() -> void:
	var unit := minf(size.x*0.7,size.y*0.88)
	if tower=="rocket":
		# Keep the outer orbit between the tower tabs and the title.
		unit = minf(size.x*0.45,size.y*0.62)
	var p := Vector2(size.x*0.5,size.y*0.77)
	var hub := p+Fx.pivot(tower)*unit/Geo.ART_SCALE
	var charge := pow(maxf(0,sin(time*1.6)),3.0)
	var tint := Art.ink(tower)
	var axis := 0.25+0.36*sin(time*1.3)
	var kick := charge*pow(maxf(0,cos(time*24.0)),4)
	Parts.shadow(self,p,unit)
	for j in [-1,1]:
		var v: Vector2 = Vector2.RIGHT*j
		var start := hub+v*unit*0.64
		var end := Vector2(size.x*0.5,hub.y)+v*(size.x*0.5-6)
		draw_line(start,end,Color(tint,0.35),1,true)
		for i in 3:
			var pt := start+v*(5+i*10)
			draw_colored_polygon(PackedVector2Array([pt-v*3,pt+Vector2.UP*3,pt+v*3,pt+Vector2.DOWN*3]),Color(tint,0.86-0.21*i))
	Parts.draw(self,tower,p,unit,hub,axis,time,0,kick,Color.WHITE,charge,true)
	if tower=="rocket":
		var image := Fx.frame_texture(Fx.FLIGHT,Fx.R_ROCKET,int(time*9)%4)
		var now := {"spin":time*1.6}
		var ahead := {"spin":time*1.6+0.01}
		for i in 6:
			var offset := Talents.orbit(now,i)
			draw_set_transform(p+offset*unit/Geo.ART_SCALE,offset.angle_to_point(Talents.orbit(ahead,i)))
			draw_texture_rect(image,Rect2(-Vector2.ONE*unit*0.15,Vector2.ONE*unit*0.30),false)
		draw_set_transform(Vector2.ZERO)
