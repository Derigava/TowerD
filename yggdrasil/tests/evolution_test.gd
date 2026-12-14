extends SceneTree
## Run headless to verify real upgrade state and pivots, or on a display to
## additionally compare each isolated track to the same unupgraded sprite.
const Sim := preload("res://scripts/sim.gd")
const Parts := preload("res://scripts/ui/tower_parts.gd")
const Growth := preload("res://scripts/ui/tower_growth.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const TRACKS := ["damage","rate","range"]
const CELL := Vector2i(2,2)
var sim := Sim.new()
var errors := PackedStringArray()
var canvas := Node2D.new()
var branch := ""
var full_rank := false
var calls := 0

func _initialize() -> void:
	call_deferred("run")

func verify(ok: bool,detail: String) -> void:
	if not ok:
		errors.append(detail)

func run() -> void:
	verify(Parts.PLINTH.size()==18,"missing tower")
	sim.material = 10000000
	var count := 0
	for id: String in Parts.PLINTH:
		var initial := sim._make_tower(id,1)
		verify(Growth.ranks(id,initial,true)==Vector3.ZERO,id+" grown before purchase")
		for stat: String in initial.track:
			sim.towers[CELL] = initial.duplicate(true)
			var previous := Vector3.ZERO
			count += 1
			for level in range(2,Sim.UPGRADE_THRESHOLDS[id][stat]+1):
				verify(sim.upgrade_stat(CELL,stat),"%s/%s failed at %d"%[id,stat,level])
				var g := Growth.ranks(id,sim.towers[CELL],false)
				for i in TRACKS.size():
					if TRACKS[i]==stat:
						verify(g[i]>previous[i] and g[i]<=1.0,"%s/%s stalled at %d"%[id,stat,level])
					else:
						verify(g[i]==0,id+" changed "+TRACKS[i]+" with "+stat)
				previous = g
		if id=="portal":
			sim.towers[CELL] = initial.duplicate(true)
			for level in [2,3]:
				verify(sim.upgrade(CELL),"portal level %d"%level)
				verify(Growth.ranks(id,sim.towers[CELL],true).x==0.5*(level-1),"wrong portal tier")
	root.add_child(canvas)
	canvas.draw.connect(render)
	var visible := DisplayServer.get_name()!="headless"
	var previous := {}
	for key: String in ["","damage","rate","range","damage","rate","range","all"]:
		branch = key
		full_rank = previous.has(key)
		canvas.queue_redraw()
		if visible:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if key!="":
				compare(previous.get(key,previous[""]),image)
			previous[key] = image
		else:
			await process_frame
			await process_frame
			previous[key] = true
	verify(calls>=144,"missing draw passes")
	for issue in errors:
		printerr(issue)
	print("evolution: 18 towers, %d tracks + portal, %d draws, pixel check %s, %d errors"%[count,calls,visible,errors.size()])
	quit(0 if errors.is_empty() else 1)

func record(id: String) -> Dictionary:
	var tower := sim._make_tower(id,1)
	if branch=="all":
		tower.level = 3
		tower.track = (Sim.UPGRADE_THRESHOLDS.get(id,{}) as Dictionary).duplicate()
	elif branch in tower.track:
		tower.track[branch] = Sim.UPGRADE_THRESHOLDS[id][branch] if full_rank else 2
	elif branch=="damage" and id=="portal":
		tower.level = 3 if full_rank else 2
	return tower

func render() -> void:
	var slot := root.get_visible_rect().size/Vector2(6,3)
	var unit := slot.y*0.61
	var n := 0
	for id: String in Parts.PLINTH:
		var p := Vector2(n%6+0.5,floori(n/6.0)+0.66)*slot
		var hub := p+Fx.pivot(id)*unit/Fx.SCALE
		var tower := record(id)
		var before := tower.duplicate(true)
		var active := branch=="all"
		var joint := Parts.draw(canvas,id,p,unit,hub,0.3,1.71 if active else 0,0.44,0.58,Color.WHITE,0,active,tower)
		verify(tower==before,id+" mutated during draw")
		verify(joint.is_finite() and joint.distance_to(hub)<unit*0.24,id+" detached from hub")
		n += 1
		calls += 1

func compare(base: Image,now: Image) -> void:
	var slot := now.get_size()/Vector2i(6,3)
	var n := 0
	for id: String in Parts.PLINTH:
		var bounds := Rect2i(Vector2i(n%6,floori(n/6.0))*slot,slot)
		var same := base.get_region(bounds).get_data()==now.get_region(bounds).get_data()
		var changed: bool = branch=="all" or branch in record(id).track or (id=="portal" and branch=="damage")
		verify(same!=changed,id+" wrong silhouette for "+branch+(" at max rank" if full_rank else ""))
		n += 1
