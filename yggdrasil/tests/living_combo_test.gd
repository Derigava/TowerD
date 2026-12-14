extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const Book := preload("res://scripts/m2/combos.gd")
const Notes := preload("res://scripts/ui/combo_notes.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
const CELLS := [Vector2i(5,2),Vector2i(6,2),Vector2i(5,1),Vector2i(6,1),Vector2i(4,1)]
const DT := 1.0/60
var errors := 0
var checks := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func foe(s,p: float) -> Dictionary:
	s._spawn_enemy({"plan":["normal"],"wave":1},0,s.wave_cfg(1))
	var e: Dictionary = s.enemies.back()
	e.progress = p
	e.hp = 100000.0
	e.max_hp = e.hp
	return e

func cast(code: String,pack := true):
	var s := Sim.new()
	s.new_game("origin","campaign")
	s.material = 50000
	for i in code.length():
		check(s.build(CELLS[i],Book.TYPES[code[i]]) and s.learn_talent(CELLS[i]),"training "+code)
	var e := foe(s,5.1)
	if pack:
		for p in [4.55,4.1,3.6,3.0,2.5]:
			foe(s,p)
	check(s.try_combo(CELLS[0],e) and s.shots.back().code==code,"cast "+code)
	return s

# Isolate the combination from ordinary tower fire. Advance its own clock
# and the real persistent effects, including mines and status expirations.
func tick(s,n: int) -> void:
	for i in n:
		s.volley.tick(s,DT)
		s._fx.tick(s,DT)
		s._update_shots(DT)

func cover() -> void:
	var seen := {}
	var families := {}
	for code in Book.TABLE:
		var s = cast(code)
		var a: Dictionary = s.volley.running.front()
		var note: String = Notes.TEXT.get(code,"")
		check(note.length()>10 and not seen.has(note),"distinct journal entry "+code)
		seen[note] = true
		var hp := 0.0
		for e in s.enemies:
			hp += e.hp
		var style: String = a.get("style",a.mode)
		families[style] = families.get(style,0)+1
		tick(s,345)
		var after := 0.0
		for e in s.enemies:
			after += e.hp
			check(is_finite(e.hp) and e.progress>=0 and e.progress<s.route_of(e).size(),"valid enemy "+code)
		check(after<hp,"real damage after launch "+code)
		check(s.volley.running.is_empty(),"finished "+code)
		check(s._fx.zones.size()<=s._fx.MAX_ZONES and s._fx.mines.size()<=s._fx.MAX_MINES,"bounded "+code)
	print("Recipes by behaviour ",families)

func test_hosts() -> void:
	var s = cast("CT")
	var a: Dictionary = s.volley.running[0]
	tick(s,9)
	var first: Dictionary = s.enemies.front()
	s._damage(first,90.0)
	tick(s,1)
	check(is_equal_approx(a.charge,34.2),"seal remembers ally damage")
	var charge: float = a.charge
	first.hp = 0
	tick(s,1)
	check(a.target!=first.id and a.charge>=charge,"seal inherited on death")
	s = cast("TC")
	var e: Dictionary = s.enemies.front()
	var start: float = e.progress
	tick(s,56)
	check(e.progress<start and e.get("holds",{}).has("grasp"),"real drag")
	s = cast("PF")
	a = s.volley.running.front()
	tick(s,14)
	var survivor: Dictionary = s.enemies[1]
	Chaos._absorb(survivor,s.enemies[0])
	s.enemies.pop_front()
	tick(s,1)
	check(a.target==survivor.id and a.p==s._e_pos(survivor),"living spore follows a merger")
	tick(s,113)
	check(s._fx.zones.any(func(z):return z.get("effect","")=="fire"),"volatile spore ignites at maturity")

func test_traps() -> void:
	var s = cast("BB",false)
	tick(s,24)
	var wire: Dictionary = s.volley.running[0].nodes[0]
	check(wire.left==3,"time to arm")
	tick(s,28)
	check(wire.left==2,"same body cannot trigger repeatedly")
	var late := foe(s,5.0)
	tick(s,1)
	check(wire.left==1 and late.hp<late.max_hp,"late target trips crossfire")
	s = cast("SF",false)
	s.enemies.clear()
	tick(s,99)
	var seeds: Array = s._fx.mines.filter(func(m):return m.has("graft"))
	check(seeds.size()==4,"four persistent seeds")
	check(s.sell(CELLS[1]),"sell after launch")
	foe(s,5.1)
	tick(s,2)
	check(s._fx.zones.any(func(z):return z.get("effect","")=="fire"),"grafted seed survives original pair")
	s = cast("SDP",false)
	s.enemies.clear()
	var existing := {"cell":CELLS[0],"pos":s.volley.running[0].first,"ttl":10.0,"damage":10.0}
	s._fx.mines.append(existing)
	tick(s,24)
	check(existing.get("graft","")=="SDP","partner changes a real waiting seed")
	foe(s,5.1)
	tick(s,2)
	check(s._fx.mines.has(existing),"seed cannot fire during infusion")
	tick(s,19)
	check(not s._fx.mines.has(existing),"seed blooms on contact after infusion")
	var arrival := foe(s,5.1)
	tick(s,1)
	var dose: float = arrival.poison
	tick(s,2)
	check(dose>0 and arrival.poison<=dose,"late arrival only receives one dose per cloud")
	s = cast("IY")
	tick(s,28)
	check(s.volley.running[0].nodes[0].left==1,"cold leads with a crystal")
	tick(s,22)
	check(s.volley.running[0].nodes[0].left==0 and s.volley.flashes.any(func(f):return f.kind=="current"),"shatter conducts")
	s = cast("YI")
	tick(s,26)
	check(s.volley.running[0].style=="storm" and not s.volley.running[0].seen.is_empty(),"reverse order marks enemies first")

func test_projectiles() -> void:
	var s = cast("BRG")
	tick(s,24)
	var shell: Dictionary = s.volley.running.back()
	check(shell.mode=="shell" and not shell.armed,"launched unarmed")
	tick(s,12)
	check(shell.armed and s.volley.flashes.any(func(f):return f.has("carrier_end")),"gun and lens intercept")
	s.sell(CELLS[2])
	tick(s,1)
	check(s.volley.running.size()==1 and s.volley.running.front()==shell,"sold helper stops new launches")
	tick(s,20)
	check(s.volley.running.is_empty() and s.volley.flashes.any(func(f):return f.kind=="ray"),"armed payload finishes")
	s = cast("GF")
	tick(s,26)
	check(s.volley.mirrors.has(CELLS[0]),"prism changes live beam path")
	s._clear_wave_state()
	check(s.volley.mirrors.is_empty() and s.volley.running.is_empty(),"no leftover mirror")

func _initialize() -> void:
	cover()
	test_hosts()
	test_traps()
	test_projectiles()
	print("Living combinations: %d checks, %d failures" % [checks,errors])
	quit(int(errors>0))
