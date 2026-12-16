extends Control
const Events = preload("res://scripts/ui/world_events.gd")
const DURATION := 5.6
var elapsed := 0.0
var id := ""
var previous_pause := false
var owner_sim
var heading: Font
var body: Font

func begin(h,key: String) -> void:
	owner_sim=h.sim
	previous_pause=owner_sim.paused
	owner_sim.paused=true
	id=key
	elapsed=0
	heading=h._font_head
	body=h._font_body
	mouse_filter=Control.MOUSE_FILTER_STOP
	z_index=80
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_to_front()
	show()
	queue_redraw()

func finish() -> void:
	if owner_sim!=null:
		owner_sim.paused=previous_pause
	owner_sim=null
	hide()

func advance(dt: float) -> void:
	elapsed+=dt
	if elapsed>=DURATION: finish()
	else: queue_redraw()

func _draw() -> void:
	if id.is_empty(): return
	var alpha := smoothstep(0,0.55,elapsed)*smoothstep(0,0.75,DURATION-elapsed)
	var data := Events.entry(id)
	var center := size*0.5
	var width := minf(size.x-52,640)
	var fs := 20 if size.x>=900 else 17
	var title_size := 36 if size.x>=900 else 27
	var gold := Color("ffda86",alpha)
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.035,0.018,0.012,0.84*alpha))
	var glyph := center-Vector2(0,82)
	for side in [-1,1]:
		draw_line(glyph+Vector2(side*48,0),glyph+Vector2(side*width*0.36,0),Color("b88b47",alpha),1.4,true)
		draw_circle(glyph+Vector2(side*48,0),3,gold)
	draw_arc(glyph,36,0,TAU,64,gold,1.5,true)
	draw_arc(glyph,40,0,TAU,64,Color("ad804c",alpha),1,true)
	draw_texture_rect(Events.icon(id),Rect2(glyph-Vector2(29,29),Vector2(58,58)),false,Color(Color.WHITE,alpha))
	draw_string(heading,center+Vector2(-width/2,6),data[0],HORIZONTAL_ALIGNMENT_CENTER,width,title_size,gold)
	draw_multiline_string(body,center+Vector2(-width/2,46),data[3],HORIZONTAL_ALIGNMENT_CENTER,width,fs,-1,Color("ffe4b3",alpha))
