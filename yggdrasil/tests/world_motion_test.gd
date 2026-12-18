extends SceneTree

const Limb := preload("res://scripts/ui/tendril.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Vines := preload("res://scripts/ui/road_vines.gd")
const Motion := preload("res://scripts/ui/route_motion.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const Bestiary := preload("res://scripts/ui/bestiary.gd")
const Sim := preload("res://scripts/sim.gd")
const Placement := preload("res://scripts/m2/placement.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize():
	test_contact_grid()
	test_shot_batch()
	test_limb()
	test_growth()
	test_atlases()
	print("World motion errors ",failures)
	quit(int(failures>0))

func test_limb():
	var start := Vector2(270,333)
	for i in 16:
		for length: float in [20.0,92.0,271.0]:
			var goal := start+Vector2.from_angle(i*TAU/16)*length
			for frame in range(1,100):
				var t := float(frame)/100.0
				var points := Limb.spine(start,goal,100.0,t)
				check(points[0].distance_to(start)<0.001,"shoulder left its socket")
				var dist := goal.distance_to(points[-1])
				if frame in [45,50,55]:
					check(dist<0.001,"missed target during contact")
				if frame>94:
					check(points[-1].distance_to(start)<length*0.05,"retraction")
				var step := points[1].distance_to(points[0])
				if step<0.01:
					continue
				for j in range(2,points.size()):
					var a := points[j-1]-points[j-2]
					var b := points[j]-points[j-1]
					check(absf(a.angle_to(b))<0.09,"kink in moving limb")
					check(absf(step-b.length())<0.001,"irregular joint spacing")
	var fx := Fx.new()
	fx.observe([{"kind":"tentacles","from":Vector2(4,1),"to":Vector2(3.9,2),"victim":7}])
	fx.aim_lashes({7:{"pos":Vector2(4.1,2)}})
	check(fx.events[0].to==Vector2(4.1,2) and fx.events[0].hand<0,"stable bend when crossing centre")
	fx.aim_lashes({7:{"pos":Vector2(1,2)}})
	check(fx.events[0].to==Vector2(4.1,2),"no stretch through teleport")
	fx.advance(Fx.LASH_TIME)
	check(fx.events.is_empty(),"retraction finished")

func test_growth():
	var sim := Sim.new()
	var vines := Vines.new()
	for map in ["origin","serpentine","fork","root_bend","labyrinth"]:
		sim.new_game(map)
		vines.prepare(sim.road_strokes,0.0)
		var center := Placement.point(sim.path[3])
		vines.grow(center,1.55,1.0)
		var first := vines._strength.duplicate()
		check(first.size()>2,"empty patch on "+map)
		vines.grow(center,1.55,0.7)
		check(first==vines._strength,"overlapping thickets brighten the same patch")
		for id in first:
			var bed: Dictionary = vines._beds[id]
			var p: Vector2 = bed.point
			check(absf(Vector2.from_angle(bed.tilt).dot(bed.bank))<0.001,"runner across the road")
			check(p.distance_to(center)<=1.55,"growth outside range")
			check(Placement.nearest_road(p,sim.road_strokes,0.001).is_finite(),"growth off the paving stones")
		vines.catch_at(center,1.0,0.0)
		check(vines._caught.values().max()>0.75 and vines._strength==first,"catch uprooted thicket")
		vines.prepare(sim.road_strokes,1.0)
		check(not vines.has_growth() and vines._caught.is_empty(),"stale patch")
		vines.catch_at(center,0.0,1.0)
		check(vines.has_growth(),"world tree snare")
		if map=="serpentine":
			var path: PackedVector2Array = sim.portal_preview(Vector2i(4,0)).points
			var trace := Motion.on_road(path,sim.road_strokes)
			for i in 61:
				var p := Motion.position(trace,i/60.0)
				check(Placement.nearest_road(p,sim.road_strokes,0.11).is_finite(),"return cuts a corner")
			check(trace[0]!=path[0],"portal marker on a bend must snap to paving")

func test_atlases():
	check(Bestiary.ROWS.size()==15 and Bestiary.portrait("missing")==null,"enemy catalog")
	var count := 0
	for key in Bestiary.ROWS:
		var row: Array = Bestiary.ROWS[key]
		check(Bestiary.portrait(key)!=null,"missing portrait")
		for frame in row[3]:
			var region := Rect2(frame[0],frame[1],frame[2],frame[3])
			check(Rect2(Vector2.ZERO,row[0].get_size()).encloses(region),"pose outside sheet")
			count += 1
	check(count==96,"enemy poses")
	for tile in 16:
		check(Magic.texture(tile).get_size().x>0,"invocation tile")
	for level in [1,2]:
		var sheet := Vines._sheet(level)
		check(sheet!=null and sheet.get_width()==(1536>>level),"missing shrub mip")
	for row in 3:
		check(Vines.SHEET.get_size().y>=Vines.TOP[row]+Vines.HEIGHT[row],"unavailable bush")

func test_contact_grid() -> void:
	var grid := preload("res://scripts/ui/road_contacts.gd").new()
	for radius in [.61, sqrt(.18)]:
		for center in [Vector2(-.05, .8), Vector2(.99, .01), Vector2(1, -1)]:
			grid.register(center, radius, 7)
			for i in 32:
				var pt: Vector2 = center + Vector2.from_angle(TAU * i / 32) * (radius - .0001)
				check(7 in grid.near(pt), "missed contact at a tile seam")
			grid.clear()
			check(grid.near(center).is_empty(), "stale contact after changing maps")

func test_shot_batch() -> void:
	var batch := preload("res://scripts/ui/shot_batch.gd").new()
	var canvas := Node2D.new()
	var shot := {"center": Vector2(10,20), "size": Vector2(8,4), "rot": 0.,
		"tint": Color.WHITE, "book": Fx.FLIGHT, "col": 0, "row": 0}
	batch.append_sprite(canvas, shot)
	check(batch.points.size() == 4, "quad vertex count")
	check(batch.points[0] == Vector2(6,18) and batch.points[2] == Vector2(14,22), "quad bounds")
	shot.rot = PI * .5
	batch.append_sprite(canvas, shot)
	check(batch.points[4].is_equal_approx(Vector2(12,16)), "quarter turn around shot center")
	batch.flush(canvas)
	check(batch.points.is_empty(), "stale shot geometry after flush")
	canvas.free()
