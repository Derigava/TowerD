extends SceneTree
## Visual regression sheet in upgrade order. Pass -- --movie for 30 fps frames.
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Parts := preload("res://scripts/ui/tower_parts.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Sim := preload("res://scripts/sim.gd")
const Field := preload("res://assets/grove/glade.png")
const STAGES := [1,2,Sim.MAX_LEVEL]
const TITLES := ["Первые ростки", "Пробуждение", "Расцвет"]
const SPAN := 90
var canvas := Control.new()
var frame := 0
var stage := 0
var sim := Sim.new()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if DisplayServer.get_name()=="headless":
		printerr("This capture requires a display.")
		quit(1)
		return
	root.add_child(canvas)
	canvas.draw.connect(paint)
	var movie := OS.get_cmdline_user_args().has("--movie")
	for step in STAGES.size():
		stage = step
		for i in SPAN:
			if not movie and i!=18:
				continue
			frame = step*SPAN+i
			canvas.queue_redraw()
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			if i==18:
				picture.save_png("user://evo%d.png"%(step+1))
			if movie:
				picture.save_jpg("user://evolve%04d.jpg"%frame,0.98)
	quit()

func label(text: String,p: Vector2,size: int) -> void:
	var font := Kit.font_body()
	var w := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var left := p-Vector2(w*0.5,0)
	canvas.draw_string_outline(font,left,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,4,Color("1c2018"))
	canvas.draw_string(font,left,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Kit.C_GOLD)

func paint() -> void:
	var area := root.get_visible_rect().size
	canvas.draw_texture_rect(Field,Rect2(Vector2(-area.x*0.18,0),area*Vector2(1.36,1)),false,Color(0.42,0.57,0.52))
	label(TITLES[stage],Vector2(area.x*0.5,30),27)
	var slot := (area-Vector2(0,36))/Vector2(6,3)
	var unit := slot.y*0.62
	var t := (frame+1)/30.0
	var ids := Parts.PLINTH.keys()
	for i in ids.size():
		var id: String = ids[i]
		var p := Vector2(i%6+0.5,floori(i/6.0)+0.63)*slot+Vector2(0,36)
		Parts.shadow(canvas,p,unit)
		var aim := t*TAU/4.5+i*0.28
		var age := fposmod(t+float(i%6)*0.177,1.11)
		var kick := maxf(0,1-age/0.18)
		if id=="laser":
			kick = 0.2 if age<0.68 else 0.0
		if id not in Sim.ATTACKERS:
			kick = 0.0
		var pulse := maxf(0,1-age/0.36)
		var hub := p+Fx.pivot(id)*unit/Fx.SCALE
		var tower := sim._make_tower(id,STAGES[stage])
		if stage==2:
			for stat in tower.track:
				tower.track[stat] = Sim.UPGRADE_THRESHOLDS[id][stat]
		var charge := smoothstep(0.04,1.0,sin(t*TAU/3-i*0.12))
		Parts.draw(canvas,id,p,unit,hub,aim,t,pulse,kick,Color.WHITE,charge,stage==2,tower)
		label(Sim.TYPES[id].name,p+Vector2(0,unit*0.47),17)
