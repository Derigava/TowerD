extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const Placement := preload("res://scripts/m2/placement.gd")
const Maps := preload("res://scripts/m2/maps.gd")
const Board := preload("res://scripts/m2/board_rules.gd")
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	test_sliding()
	test_corners()
	test_two_arms()
	test_shared()
	test_pins()
	print("Sliding portals: %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func _enemy(s: Sim, arm: int, progress: float) -> Dictionary:
	s._spawn_enemy({"plan":["healer" if arm==0 else "parasite"],"wave":1},0,{"hp":100,"speed":1.0})
	var e: Dictionary = s.enemies.back()
	e.progress = progress
	check(e.get("arm",0)==arm,"spawn on requested arm")
	return e


func _roundtrip(s: Sim) -> Sim:
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.checkpoint()))
	data.towers.reverse()
	var restored := Sim.new()
	check(restored.restore(data),"restore after reversing tower order")
	for cell in s.towers:
		check(s.portal_endpoints(cell)==restored.portal_endpoints(cell),"exact trace after reload at %s"%cell)
	return restored


func test_sliding() -> void:
	var s := Sim.new()
	var left := Vector2i(0,2)
	var right := Vector2i(14,4)
	var a := s.portal_preview(left)
	check(a.exit==0 and a.entry==6,"window slides away from spawn")
	check(s.build(left,"portal"),"build by spawn")
	check(s.portal_preview(Vector2i(9,2)).error==Board.ERR_OVERLAP,"touching the other exit is a conflict")
	var b := s.portal_preview(right)
	check(b.exit==8 and b.entry==14,"window slides away from goal")
	check(s.build(right,"portal"),"build by goal")
	s = _roundtrip(s)
	var e := _enemy(s,0,13.99)
	s._update_enemies(0.1)
	check(e.progress==8 and s.integrity==s.MAX_INTEGRITY,"entry fires before the leak at the last cell")
	check(s.sell(left),"sell near spawn")
	check(s.portal_preview(Vector2i(9,2)).error==Board.ERR_OVERLAP,"remaining window still blocks overlap")


func test_corners() -> void:
	var s := Sim.new()
	s.new_game("serpentine")
	for c in [Vector2i(4,0),Placement.key(Vector2(4.24,0.77)),Placement.key(Vector2(2.15,0.57))]:
		check(s.build_error(c,"portal")=="","free or diagonal placement %s"%c)
	var cell := Placement.key(Vector2(4.24,0.77))
	var gate := s.portal_preview(cell)
	check(gate.entry==5 and gate.exit==1,"two steps either side of the corner")
	var expected := PackedVector2Array([Vector2(3.5,3.5),Vector2(3.5,2.5),Vector2(3.5,1.5),Vector2(2.5,1.5),Vector2(1.5,1.5)])
	check(gate.points==expected,"preview follows every bend in reverse")
	gate.traces[0][0] = Vector2(-10,-10)
	check(s.portal_preview(cell).points==expected,"preview cache stays immutable")
	check(s.build(cell,"portal"),"place at a fractional corner")
	s = _roundtrip(s)
	var e := _enemy(s,0,4.91)
	s._update_enemies(0.16)
	check(e.progress==1,"rollback remains four cells on serpentine")
	check(s.shots.back().points==expected,"flight follows road rather than chord")
	check(s.shots.back().from==expected[0] and s.shots.back().to==expected[-1],"transfer directions")


func test_two_arms() -> void:
	var s := Sim.new()
	s.new_game("fork")
	s.material = 500
	var upper := Vector2i(4,0)
	var lower := Vector2i(4,4)
	check(s.build(upper,"portal") and s.build(lower,"portal"),"separate arms accept overlapping progress ranges")
	check(s.build(Vector2i(11,2),"portal"),"third window sits beyond both gates")
	s = _roundtrip(s)
	check(s.portal_endpoints(upper).arm==1 and s.portal_endpoints(lower).arm==0,"pins retain the correct arms")
	var a := _enemy(s,0,6.95)
	var b := _enemy(s,1,6.95)
	s._update_enemies(0.1)
	check(a.progress==1 and b.progress>7 and not b.portal_used,"equal numeric progress cannot fire the opposite gate")
	b.progress=8.95
	s._update_enemies(0.1)
	check(b.progress==3 and s.enemy_position(b)==Vector2(1.5,1.5),"secondary transfer lands on its own branch")
	check(s.shots.back().arm==1 and s.shots.back().cell==upper,"secondary transfer has the correct caster")
	check(s.shots.back().points==s.portal_endpoints(upper).points,"secondary gate uses its own path")
	b.progress=17.95
	s._update_enemies(0.1)
	check(b.progress>18 and not s.enemies.has(b),"lifetime limit holds across a merge")


func test_shared() -> void:
	var s := Sim.new()
	s.new_game("fork")
	s.material = 500
	var shared := Vector2i(8,2)
	var pv := s.portal_preview(shared)
	check(pv.traces.size()==2,"common entrance can lead back along two different arms")
	check(s.build(shared,"portal"),"build at merge")
	check(s.portal_endpoints(shared)==pv,"both traces survive placement")
	check(s.portal_preview(Vector2i(6,0)).error==Board.ERR_OVERLAP,"shared window protects the returning arm")
	for arm in 2:
		var route := Maps.route_for(Maps.resolve("fork"),arm)
		var entry := route.find(Vector2i(11,3))
		var e := _enemy(s,arm,entry-0.03)
		s._update_enemies(0.12)
		check(e.progress==entry-6,"shared gate uses branch-relative progress")
		var event: Dictionary = s.shots.back()
		check(event.arm==arm and event.points==pv.traces[arm],"branch-specific event at merge")
		check(event.to==s.enemy_position(e),"event lands on actual exit")
	var tail := Sim.new()
	tail.new_game("fork")
	check(tail.portal_preview(Vector2i(13,4)).traces.size()==1,"identical shared paths are drawn once")


func test_pins() -> void:
	var s := Sim.new()
	s.new_game("fork")
	check(s.build(Vector2i(7,0),"portal"),"place over secondary bend")
	s = _roundtrip(s)
	s.portal_reentry=true
	var main := _enemy(s,0,11.96)
	var upper := _enemy(s,1,11.96)
	s._update_enemies(0.1)
	check(main.progress>12 and upper.progress==6,"reentry mode respects route ownership")
	check(s.shots.back().points[1]==Vector2(7.5,3.5) and s.shots.back().points[2]==Vector2(7.5,2.5),"event follows fork bend")
	var old := Sim.new()
	check(old.build(Vector2i(3,2),"portal") and old.build(Vector2i(11,2),"portal"),"two legacy windows")
	var save := old.checkpoint()
	for t in save.towers:
		t.erase("anchor")
	check(s.restore(save),"legacy saves work without pins")
	check(s.portal_endpoints(Vector2i(3,2)).entry==6 and s.portal_endpoints(Vector2i(11,2)).entry==14,"legacy windows unchanged")
	var bad := s.checkpoint()
	bad.towers[0].anchor.arm=8
	check(not s.restore(bad) and s.towers.size()==2,"invalid pinned arm fails atomically")
