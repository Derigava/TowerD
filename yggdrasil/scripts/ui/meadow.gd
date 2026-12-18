extends RefCounted

# A static triangle mesh in cell coordinates. The shader moves only the tips.
var layer: Node2D
var material := ShaderMaterial.new()
var points := PackedVector2Array()
var colors := PackedColorArray()
var weights := PackedVector2Array()
var rng := RandomNumberGenerator.new()
var generation := -1
var planting_size := Vector2.ZERO

func setup(h) -> void:
	if DisplayServer.get_name()=="headless":
		return
	layer = Node2D.new()
	layer.name = "Meadow"
	layer.show_behind_parent = true
	material.shader = preload("res://scripts/ui/meadow.gdshader")
	layer.material = material
	layer.draw.connect(_draw)
	h.add_child(layer)

func _tri(a: Vector2,b: Vector2,c: Vector2,base: Color,tip: Color,w: float,root := 0.,drop := 0.) -> void:
	points.append(a)
	points.append(b)
	points.append(c)
	colors.append(base)
	colors.append(base)
	colors.append(tip)
	weights.append(Vector2(root,0))
	weights.append(Vector2(root,0))
	weights.append(Vector2(w,drop))

func _shade(p: Vector2,size: Vector2,opacity: float) -> void:
	var edge := Color("061c22",0.)
	for i in 10:
		_tri(p+Vector2.from_angle(i*TAU/10)*size,p+Vector2.from_angle((i+1)*TAU/10)*size,p,edge,Color("061c22",opacity),0.)

func _clump(p: Vector2,s: float,gold: float,flower: bool) -> void:
	var light := Color("63ae78").lerp(Color("c8bd54"),gold)
	var dark := Color("205940")
	_shade(p,Vector2(1.42,.41)*s,.30)
	for i in rng.randi_range(5,9):
		var spread := rng.randf_range(-1.,1.)
		var foot := p+Vector2(spread*.35,rng.randf_range(-.06,.06))*s
		var height := s*rng.randf_range(.48,1.26)*(1.-absf(spread)*.32)
		var tip := foot+Vector2(spread*s*.55,-height)
		var width := Vector2(s*rng.randf_range(.104,.177),0)
		_tri(foot-width,foot+width,tip,dark,light.lerp(dark,rng.randf_range(.0,.55)),height*.34,0.,height)
	if flower:
		var tip := p-Vector2(0,s*1.29)
		var w := Vector2(.011,0)
		_tri(p-w,p+w,tip,dark,light,s*.43,0.,s*1.29)
		var petal := Color("ffcf62") if gold>.45 else Color("bbeee0")
		_tri(tip-Vector2(.029,.017),tip+Vector2(.027,-.026),tip+Vector2(0,.022),petal,Color("f59632"),s*.43,s*.43,s*1.29)

func _fir(p: Vector2,h: float,light: Color) -> void:
	var lean := rng.randf_range(-.075,.075)
	var axis := Vector2(lean,-1.)*h
	var deep := Color("092e30")
	_shade(p+Vector2(-.13,.01)*h,Vector2(.56,.19)*h,.79)
	_shade(p,Vector2(.29,.078)*h,.88)
	_tri(p-Vector2(.043,0)*h,p+Vector2(.036,0)*h,p+axis,Color("4f3725"),deep,h*.05)
	# Each whorl has a dark underside and split sprays catching the light.
	for j in 8:
		var t := .18+j*.104
		var joint := p+axis*t
		var reach := h*(1.-t)*.51
		var sway := t*t*h*.055
		_tri(joint+Vector2(-reach*.68,.025*h),joint+Vector2(reach*.68,.025*h),joint+axis*.20,deep,light.lerp(deep,.46),sway+.01,sway)
		for side in [-1,1]:
			var shade := .2 if side==1 else .47
			for k in 5:
				var f := rng.randf_range(.46,1.13)
				var end := joint+Vector2(side*reach*f,h*rng.randf_range(.032,.115))
				var top := joint+axis*rng.randf_range(.06,.145)
				var middle := joint.lerp(end,.48)
				var tone := light.lerp(deep,clampf(shade+rng.randf_range(-.27,.3)-.19*t,0.,1.))
				_tri(joint,top,end,deep,tone,sway+.013,sway)
				_tri(middle,top,end-Vector2(0,h*.026),tone.lerp(deep,.46),tone.lightened(.07),sway+.013,sway)
	_tri(p+axis*.86-Vector2(.045,0)*h,p+axis*.86+Vector2(.045,0)*h,p+axis*1.06,deep,light.lightened(.18),h*.063,h*.043)

func _grow(forest,dims: Vector2) -> void:
	points.clear()
	colors.clear()
	weights.clear()
	rng.seed = hash(forest._route)
	var trees := []
	# Irregular groves along the banks, leaving the centre free for construction.
	for bank in 2:
		for i in 6:
			var x := (i+rng.randf_range(.18,.82))*dims.x/6.
			var y := rng.randf_range(.65,1.29) if bank==0 else dims.y+rng.randf_range(-.08,.45)
			var height := rng.randf_range(.98,1.72)
			for j in rng.randi_range(3,6):
				var p := Vector2(x,y)+Vector2(rng.randf_range(-.8,.8),rng.randf_range(-.27,.27))
				var h := height if j==0 else height*rng.randf_range(.45,.87)
				if forest._near_path(p,.72) or forest._near_path(p-Vector2(0,h*.62),.61):
					continue
				trees.append([p,h])
	for i in int(dims.x*dims.y*1.8):
		var p := Vector2(rng.randf()*dims.x,rng.randf()*dims.y)
		var edge := 1.-smoothstep(0.,1.8,minf(p.y,dims.y-p.y))
		var gold := rng.randf()
		for j in rng.randi_range(2,8):
			var q := p+Vector2(rng.randfn(0,.29),rng.randfn(0,.14))
			if not forest._near_path(q,.24):
				_clump(q,rng.randf_range(.079,.155)*(1.+edge*.63),gold,rng.randf()<.085)
	trees.sort_custom(func(a,b): return a[0].y<b[0].y)
	for tree in trees:
		# Leave both streams and their rocky banks visible at all aspect ratios.
		var edge: float = absf(tree[0].x-dims.x*.5)+tree[1]*.25
		if edge>planting_size.x*.39:
			continue
		_fir(tree[0],tree[1],Color("308778").lerp(Color("abc255"),rng.randf()*.78))
		for j in 5:
			_clump(tree[0]+Vector2(rng.randf_range(-.37,.37),.035),rng.randf_range(.09,.23),rng.randf(),false)
	layer.queue_redraw()

func _draw() -> void:
	if not points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(layer.get_canvas_item(),PackedInt32Array(),points,colors,weights)

func update(h,forest,building: bool) -> void:
	if not layer:
		return
	layer.visible = true
	layer.material = material if h._quality == 2 else null
	var frame: Rect2 = h._board_backdrop_rect()
	var extent: Vector2 = (frame.size/h._cell).snapped(Vector2.ONE*.001)
	if generation!=forest._generation or planting_size!=extent:
		planting_size = extent
		_grow(forest,Vector2(h._bw,h._bh))
		generation = forest._generation
	layer.position = h._origin
	layer.scale = Vector2.ONE*h._cell
	layer.modulate.a = .33 if building else 1.
	material.set_shader_parameter("tint",Color.WHITE.lerp(h._sky.road_light,.57))
