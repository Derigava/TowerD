extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const Optics := preload("res://scripts/m2/laser_chain.gd")
const Art := preload("res://scripts/ui/laser_art.gd")
const Geo := preload("res://scripts/m2/placement.gd")
const START := Vector2i(3,2)
const BACK := Vector2i(9,2)
var errors := 0
var checks := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func board(count: int,stride := 1):
	var s := Sim.new()
	s.new_game("origin","campaign")
	s.material = 10000
	for i in count:
		check(s.build(START+Vector2i.RIGHT*i*stride,"laser"),"build "+str(i))
	s._spawn_enemy({"plan":["normal"],"wave":1},0,s.wave_cfg(1))
	var e: Dictionary = s.enemies.front()
	e.hp = 100000.0
	e.max_hp = 100000.0
	e.progress = 2.0
	return s

func tick(s,steps: int) -> void:
	for i in steps:
		s._ep_cache.clear()
		s.volley.tick(s,1.0/60)
		s._update_towers(1.0/60)
		s._update_shots(1.0/60)

func geometry() -> void:
	var a := Geo.key(Vector2(2.5,2.5))
	var b := Geo.key(Vector2(4,2.5))
	var sharp := Geo.key(Vector2(4,1))
	var bend := Geo.key(Vector2(5,1))
	var d := {a:{"id":"laser"},b:{"id":"laser"}}
	check(Optics.layout(d,sharp).get(a,[]).size()==3,"right angle carries power")
	check(Optics.layout(d,bend)[a]==[a,b,bend],"gentle bend passes")
	check(Optics.layout(d,Geo.key(Vector2(6.64,2.5)))[a].size()==3,"in reach")
	check(Optics.layout(d,Geo.key(Vector2(6.66,2.5)))[a].size()==2,"outside reach")
	var ring := {}
	for i in 8:
		ring[Geo.key(Vector2(6,5)+Vector2.from_angle(i*TAU/8)*2.0)] = {"id":"laser"}
	var paths := Optics.layout(ring)
	var rev := {}
	var cells := ring.keys()
	cells.reverse()
	for c in cells:
		rev[c] = ring[c]
	check(paths==Optics.layout(rev),"purchase order does not choose the line")
	check(paths.size()==8 and paths[cells[0]].size()==8,"no feedback loop")

func screenshot_layout() -> void:
	# Lens positions from the winding-road placement, scaled to board space.
	var towers := {}
	var cells := []
	for p in [Vector2(484,161),Vector2(546,187),Vector2(650,206),Vector2(711,211),
			Vector2(774,221),Vector2(833,203),Vector2(875,253),Vector2(821,266),Vector2(867,322)]:
		var c := Geo.key((p-Vector2(115,82))/70.0)
		cells.append(c)
		towers[c] = {"id":"laser"}
	var links := {}
	var paths := Optics.layout(towers,Vector2i(-1,-1),links)
	check(paths.get(cells.back(),[]).size()==9,"entire screenshot forms one chain")
	check(links[cells.back()].has(cells[6]),"bottom crystal feeds nearest neighbour")
	var count := 0
	for c in cells:
		count += links[c].size()
	check(count==16,"exactly eight undirected links")
	var hub := Vector2i(4,3)
	var cross := {hub:{"id":"laser"}}
	for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		cross[hub+dir] = {"id":"laser"}
	Optics.layout(cross,Vector2i(-1,-1),links)
	check(links[hub].size()==4,"all four nearest neighbours connect to one hub")

func behaviour() -> void:
	var prev := 0.0
	for n in [1,2,3,6]:
		var s = board(n)
		tick(s,1)
		var cold: float = s.lasers.power[START]
		check(s.lasers.feeds.size()==n-1,"every crystal participates")
		tick(s,59)
		var hot: float = s.lasers.power[START]
		var hurt: float = 100000.0-s.enemies[0].hp
		check(hot>cold and hurt>prev,"more heat and more damage")
		check(Art.ink(hot)!=Art.ink(cold),"hue follows actual power")
		check(s.shots.all(func(x):return x.kind!="laser" or x.from==Geo.point(START)),"no duplicate end shots")
		print("%d lasers, damage over 1s %.2f, output %.2f → %.2f" % [n,hurt,cold,hot])
		prev = hurt
	var s = board(4,2)
	var e: Dictionary = s.enemies[0]
	check(s.build(Vector2i(9,1),"fire"),"modifier near back")
	tick(s,2)
	check(e.get("burn",0)>0,"relay passes fire to the firing end")
	e.progress = 9
	tick(s,1)
	check(s.lasers.active.has(BACK) and s.lasers.feeds.has(START),"reverse toward exit")
	e.progress = 6
	tick(s,1)
	check(s.lasers.active.size()==1 and s.lasers.feeds.size()==3,"middle fires the entire network")
	var head: Vector2i = s.lasers.active.keys()[0]
	check(head!=START and head!=BACK,"middle crystal is the emitter")
	check(s.lasers.feeds.values().count(head)==2,"both sides converge")
	var expected := 0.0
	for c in s.towers:
		if s.towers[c].id=="laser":
			expected += s._tower_damage(c)
	check(is_equal_approx(s.lasers.collect(s,head,0,true),expected),"no duplicated branch power")
	check(is_equal_approx(s.lasers.collect(s,head,0,true),expected),"repeated pulses do not stack")
	e.progress = 2
	tick(s,1)
	var cut := Vector2i(5,2)
	check(s.sell(cut),"remove junction")
	tick(s,1)
	check(s.lasers.feeds.is_empty() and s.lasers.power.size()==1,"broken line cannot contribute")
	var preview: Array = s.lasers.line(s,cut,true)
	check(preview.size()==4 and not s.towers.has(cut),"placement preview without building")
	check(s.build(cut,"laser") and s.lasers.line(s,cut)==preview,"preview equals actual route")
	var saved := s.checkpoint()
	var restored: bool = s.restore(saved)
	check(restored and s.lasers.line(s,cut)==preview,"save and reload topology")
	check(s.lasers.active.is_empty(),"no stale beam on load")
	s = board(3,2)
	tick(s,1)
	s.enemies[0].progress = 5
	tick(s,1)
	check(s.lasers.active.has(START),"no flip on overlapping coverage")
	check(s.learn_talent(Vector2i(5,2)),"train feeder")
	tick(s,2)
	check(s.shots.filter(func(x):return x.kind=="focus").size()==1,"one prism burst")
	check(s.shots.filter(func(x):return x.kind=="relay").size()==2,"two actual transfers")

func _initialize() -> void:
	geometry()
	screenshot_layout()
	behaviour()
	print("Laser chains: %d checks, %d failures" % [checks,errors])
	quit(int(errors>0))
