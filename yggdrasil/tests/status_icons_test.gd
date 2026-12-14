extends SceneTree
const Marks := preload("res://scripts/ui/status_icons.gd")
const Talents := preload("res://scripts/m2/talents.gd")
const Board := preload("res://scripts/m2/board_rules.gd")
var errors := 0

func check(ok: bool,what: String) -> void:
	if not ok:
		push_error(what)
		errors += 1

func _initialize():
	var target := {"progress":1.0}
	var empty := Marks.active(target,false,false,false,[],Vector2.ZERO)
	check(empty.is_empty(),"unaffected enemy")
	for key in Marks.HOLDS:
		Talents.hold(target,key,1.1 if key=="ice" else 0.4)
	check(Marks.active(target,false,false,false,[],Vector2.ZERO)==Marks.HOLDS,"ordered cause-specific holds")
	Talents.advance_holds(target,0.51)
	check(Marks.active(target,false,false,false,[],Vector2.ZERO)==["ice"],"old holds dropped")
	target = {"bounty_time":2.0,"speed_mult":1.2,"portal_used":true,"td_count":1,"td_progress":1.0,"progress":1.1}
	for key in Marks.TIMED:
		target[key] = 0.9
	var tags := Marks.active(target,true,true,true,[],Vector2.ZERO)
	for tag in Marks.TIMED+["haste","bounty","loop","chains"]:
		check(tags.count(tag)==1,"unique tag "+tag)
	target.progress = target.td_progress+Board.TD_REENTRY_CELLS
	check("loop" not in Marks.active(target,false,true,false,[],Vector2.ZERO),"loop reopens")
	check("loop" in Marks.active(target,false,false,false,[],Vector2.ZERO),"one return per lifetime")
	var areas := []
	for effect in ["fire","bind","gas","fire","sprout"]:
		areas.append({"world":Vector2.ZERO,"radius":1,"rooted":false,"effect":effect})
	check(Marks.active({},false,false,false,areas,Vector2.ZERO)==["burn","thicket","gas"],"overlapping patches")
	check(Marks.active({},false,false,false,areas,Vector2(2,1)).is_empty(),"outside the patch")
	check(Marks.active({"holds":{"snare":0.75}},false,false,false,areas,Vector2.ZERO)==["snare","burn","gas"],"snare replaces thicket")
	check(Marks.active({"warden":"A","windup":1.0},false,false,false,[],Vector2.ZERO)==["warning"],"warden warning")
	check(Marks.active({"warden":"A","windup":4.0},false,false,false,[],Vector2.ZERO)==["crown"],"warden crown")
	var atlas := Rect2(Vector2.ZERO,Marks.Sheet.get_size())
	check(Marks.KINDS.size()==24 and Marks.NAMES.size()==24,"all icons named")
	for key in Marks.KINDS:
		check(atlas.encloses(Marks.source(key)),"atlas bounds "+key)
	print("Status icon errors ",errors)
	quit(int(errors>0))
