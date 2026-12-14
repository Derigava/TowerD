extends SceneTree
# Export the game's combinations as one 12-column texture with a stable name index.
const Art := preload("res://tests/spell_painter.gd")
const Combos := preload("res://scripts/m2/combos.gd")
const Unit := 160
var view := SubViewport.new()
var canvas := Node2D.new()
var index := {}

func _initialize():
	call_deferred("run")

func run():
	view.size = Vector2i(Unit*12,Unit*10)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(view)
	view.add_child(canvas)
	canvas.draw.connect(render)
	canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	var dest := "res://assets/animation/"
	var img := view.get_texture().get_image()
	assert(index.size()<=120 and img.get_used_rect().size.x>1500)
	assert(img.save_png(dest+"sigils.png")==OK)
	var file := FileAccess.open(dest+"sigils.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(index,"\t"))
	file.close()
	print(index.size()," illustrations saved")
	quit()

func slot(key: String) -> Vector2:
	var i := index.size()
	index[key] = i
	return Vector2(i%12+0.5,floori(i/12.0)+0.5)*Unit

func render():
	index.clear()
	for code in Combos.TABLE:
		var p := slot("combo/"+code)
		var effect: String = Combos.TABLE[code][2]
		var color: Color = Combos.COLORS[code[0]]
		var offset := float(code.hash()%50)/50.0
		Art.stamp(canvas,Art.MARK[effect],p,76,offset,1)
		for i in code.length():
			var a: float = TAU*i/code.length()-PI/2+offset
			var q := p+Vector2.from_angle(a)*48
			canvas.draw_line(p,q,Color(color,0.75),2,true)
			Art.stamp(canvas,Art.ELEMENT[code[i]],q,31 if i==0 else 24,a,1)
		canvas.draw_circle(p,9,color)
		canvas.draw_circle(p,5,Color.WHITE)
	for effect in Art.MARK:
		var p := slot("effect/"+effect)
		Art.stamp(canvas,Art.MARK[effect],p,78,0,1)
		var spokes := 3+int(effect.hash()%6)
		for i in spokes:
			var a: float = TAU*i/spokes+0.1
			canvas.draw_arc(p,34,a,a+PI/spokes,10,Color("ffedbe"),2,true)
			canvas.draw_circle(p+Vector2.from_angle(a)*34,3,Color.WHITE)
	for key in Art.ELEMENT:
		var p := slot("tower/"+Combos.TYPES[key])
		Art.stamp(canvas,Art.ELEMENT[key],p,77,0,1)
		var col: Color = Combos.COLORS.get(key,Color("e6c07d"))
		canvas.draw_arc(p,42,0,TAU,48,col,2,true)
		Art.stamp(canvas,{"h":9,"x":5,"a":1,"e":3,"t":12,"m":7}.get(key,Art.ELEMENT[key]),p,32,0,0.9)
