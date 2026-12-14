extends SceneTree
const Sim := preload("res://scripts/sim.gd")
const Geo := preload("res://scripts/m2/placement.gd")
const Maps := preload("res://scripts/m2/maps.gd")
const Combos := preload("res://scripts/m2/combos.gd")
var failed := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		push_error(label)

# Only search for legal placements. Wrong identities, training or recovery
# after loading must fail even if a different arrangement would work.
func compact(sim, code: String) -> Vector2i:
	for tile in sim.path:
		for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			var p: Vector2 = Geo.point(tile)+d*0.59
			var lead := Geo.key(p)
			if not sim.buildable(lead):
				continue
			var spots := [p,p+d.orthogonal()*0.66,p-d.orthogonal()*0.66,p+d*0.66,p+d*0.66+d.orthogonal()*0.66]
			var built := []
			for i in code.length():
				var key := Geo.key(spots[i])
				if not sim.build(key,Combos.TYPES[code[i]]):
					break
				built.append(key)
			if built.size()==code.length():
				for key in built:
					var req := Combos.training(sim,sim.towers[key].id)
					for stat in req:
						for level in range(1,req[stat]):
							check(sim.upgrade_stat(key,stat) if stat!="" else sim.upgrade(key),"training "+code)
				return lead
			for key in built:
				sim.sell(key)
	return Vector2i(-1,-1)

func _initialize() -> void:
	var s := Sim.new()
	var count := 0
	for id in Maps.ids():
		for code in Combos.TABLE:
			s.new_game(id,"campaign")
			s.material = 30000
			var lead := compact(s,code)
			var tag: String = id+" "+code
			check(lead.x>=0,"no space "+tag)
			if lead.x<0:
				continue
			check(s.restore(s.checkpoint()),"restore "+tag)
			check(Combos.formation(s,lead,true).get("code","")==code,"formation "+tag)
			s.start_wave()
			s._update_spawns(0.01)
			var enemy: Dictionary = s.enemies[0]
			enemy.hp = 10000
			check(s.try_combo(lead,enemy) and s.shots.back().code==code,"activate "+tag)
			count += 1
	s.new_game("origin")
	check(s.buildable(Geo.key(Vector2(4,2.98))),"clear outside curb")
	check(not s.buildable(Geo.key(Vector2(4,3.0))),"base crosses curb")
	check(s.build(Geo.key(Vector2(4,2.98)),"turret"),"build on margin")
	check(s.buildable(Geo.key(Vector2(4.63,2.98))),"compact neighbor")
	check(not s.buildable(Geo.key(Vector2(4.61,2.98))),"overlap")
	s.new_game("fork")
	check(not s.buildable(Geo.key(Vector2(5.1,1.99))),"upper arm")
	check(s.buildable(Geo.key(Vector2(5.1,2.02))),"upper curb")
	check(not s.buildable(Geo.key(Vector2(1.5,3.1))),"fork stub")
	check(s.buildable(Geo.key(Vector2(0.99,1.15))),"outside rounded corner")
	check(not s.buildable(Geo.key(Vector2(1.22,1.34))),"inside rounded corner")
	print("Compact combinations: ",count," errors: ",failed)
	quit(int(failed>0))
