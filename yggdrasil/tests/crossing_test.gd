extends SceneTree
const Sim := preload("res://scripts/sim.gd")
const Book := preload("res://scripts/m2/combos.gd")
const Crossing := preload("res://scripts/m2/crossing.gd")
const Journal := preload("res://scripts/discoveries.gd")
const A := Vector2i(5,2)
const B := Vector2i(5,4)
var errors := 0

func check(ok: bool,label: String) -> void:
	if not ok:
		errors += 1
		push_error(label)

func foe(s,at: float) -> Dictionary:
	s._spawn_enemy({"plan":["normal"],"wave":1},0,s.wave_cfg(1))
	var e: Dictionary = s.enemies.back()
	e.progress = at
	e.hp = 10000.0
	e.max_hp = e.hp
	return e

func exercise(code: String) -> void:
	var s := Sim.new()
	s.material = 20000
	check(s.build(A,Book.TYPES[code[0]]) and s.learn_talent(A),"leader "+code)
	var hint := Crossing.preview(s,B,Book.TYPES[code[1]])
	check(hint.get("code")==code and hint.point==Vector2(5.5,3.5),"ghost "+code)
	check(s.build(B,Book.TYPES[code[1]]),"partner")
	check(Book.formation(s,A,true).is_empty(),"talents needed")
	check(s.learn_talent(B),"partner training")
	var near := foe(s,5.0)
	var far := foe(s,9.0)
	var flank := foe(s,4.3)
	check(Book.fire(s,A,far),"cast "+code)
	check(s.volley.running[0].p==hint.point,"same crossing")
	s.volley.tick(s,0.05)
	check(near.hp<10000 and far.hp==10000,"local contact "+code)
	var hp: float = near.hp
	s.volley.tick(s,0.05)
	if code=="TT":
		check(flank.progress>4.3 and near.hp<hp,"both jaws pull")
	else:
		check(near.hp==hp and flank.hp==10000,"one hit per crossing")
	if code=="GF": check(near.get("burn",0)>0,"flame")
	if code=="BB":
		for i in 7: foe(s,5.1)
		s.volley.tick(s,0.05)
		check(s.enemies.filter(func(e):return e.hp<10000).size()==6,"six charges")
	check(s.sell(B),"sale")
	s.volley.tick(s,0.05)
	check(s.volley.running.is_empty(),"break on sale")

func _initialize() -> void:
	var signatures := {}
	var letters := {}
	for code in Book.TABLE:
		var key := Book.signature(code)
		check(not signatures.has(key),"duplicate "+code)
		signatures[key] = true
		for letter in code: letters[letter] = true
	check(letters.size()==18 and signatures.size()==30 and Book.GREAT.size()==6,"roster")
	var cfg := ConfigFile.new()
	var path := "user://migration-test.cfg"
	cfg.set_value("journal","combos",["IY","YI","CT","YFI","FD"])
	cfg.save(path)
	var store := Journal.new(path)
	check(store.combos.size()==3 and store.combos.has("TC") and store.combos.has("FIY") and store.combos.has("YI"),"migrate and deduplicate")
	store.unlock("BB")
	var saved := ConfigFile.new()
	check(saved.load(path)==OK and "FD" in saved.get_value("journal","combos",[]),"retired entries preserved on disk")
	check(Journal.new(path).combos.size()==4,"legacy codes stay hidden after save")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var road := [Vector2i(0,1),Vector2i(1,1),Vector2i(2,1)]
	var a := Vector2(1.2,0.5)
	var b := Vector2(1.2,2.5)
	var cut := Crossing.cut([road,road],a,b)
	check(cut.arms.size()==2 and is_equal_approx(cut.arms[0],0.7),"shared branch and free placement")
	check(Crossing.cut([road],a,a+Vector2.RIGHT).is_empty(),"same side")
	check(Crossing.cut([road],a,b+Vector2.DOWN).is_empty(),"span")
	var turn := [Vector2i(0,1),Vector2i(1,1),Vector2i(1,2)]
	check(Crossing.cut([turn],Vector2(1,1),Vector2(2,2)).is_empty(),"tangent")
	check(not Crossing.cut([turn],Vector2(1,2),Vector2(2,1)).is_empty(),"through corner")
	var second := [Vector2i(0,2),Vector2i(1,2),Vector2i(2,2)]
	check(Crossing.cut([road,second],a,b+Vector2.DOWN*0.3).is_empty(),"two distinct crossings")
	for code in Crossing.PAIRS: exercise(code)
	print("Crossings and journal errors ",errors)
	quit(int(errors>0))
