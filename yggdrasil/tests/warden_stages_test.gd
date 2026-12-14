extends SceneTree

const W := preload("res://scripts/m2/wardens.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
var errors := 0


func check(ok: bool,msg: String) -> void:
	if not ok:
		errors += 1
		push_error(msg)


func stage_two(wave: int) -> Dictionary:
	var e := {"hp":100.0,"wave":wave,"speed_base":1.0,"reward":3}
	W.mark(e)
	e.hp = e.max_hp*0.49
	W.tick([e],0.01,false)
	check(e.stage==2 and e.skill==W.MOVES[wave][1],"Damage should enrage %d"%wave)
	e.windup = 0.01
	return e


func _initialize() -> void:
	for wave in W.NAMES:
		var w := {"hp":100.0,"wave":wave,"speed_base":1.0,"reward":3}
		W.mark(w)
		var first: int = w.skill
		w.windup = 0.5
		w.hp = w.max_hp*0.46
		W.tick([w],0.1,false)
		check(w.skill==first and w.stage==1,"A telegraphed cast must not change")
		W.tick([w],0.41,true)
		check(w.interrupted and w.act=="break" and w.stage==2,"Interrupt and rearm")
		check(W.caption(w).begins_with("II") and W.describe(wave)!="","Codex and preview")
		w.hp = w.max_hp
		W.tick([w],0.1,false)
		check(w.stage==2,"Healing does not reset a phase")
		Chaos.tick([w],Chaos.ACT_DURATION,Callable(),Callable())
		check(not w.has("act") and not w.has("act_left"),"Combat gesture expires")

	var hound := stage_two(10)
	W.tick([hound],0.02,false)
	check(hound.surge>0 and hound.has("echo_in"),"Double pounce launched")
	var snared := hound.duplicate(true)
	W.tick([hound],0.98,false)
	W.tick([snared],0.98,true)
	check(hound.surge>0 and not hound.has("echo_in"),"Second pounce")
	check(snared.interrupted and snared.surge==0,"Roots can interrupt second pounce")

	var singer := stage_two(20)
	var weak := {"hp":8.0,"max_hp":80.0,"wave":20}
	var strong := {"hp":51.0,"max_hp":80.0,"wave":20}
	var stranger := {"hp":1.0,"max_hp":80.0,"wave":10}
	var band := [singer,weak,strong,stranger]
	W.tick(band,0.02,false)
	W.tick(band,0.71,false)
	check(is_equal_approx(weak.hp,20) and is_equal_approx(strong.hp,57.8),"Refrain on weakest")
	check(stranger.hp==1.0,"Never heal another wave")

	var alpha := stage_two(30)
	var scout := {"hp":20.0,"wave":30}
	var rear := scout.duplicate()
	var pack := [scout,alpha,rear,stranger]
	W.tick(pack,0.02,false)
	W.tick(pack,0.13,false)
	check(scout.surge>0 and not rear.has("surge") and not stranger.has("rally_in"),"Relay order")
	W.tick(pack,0.14,false)
	check(rear.surge>scout.surge,"Each runner gets a full burst")

	var eater := stage_two(40)
	eater.frost = 0.6
	eater.curse = 0.4
	eater.root = 0.3
	W.tick([eater],0.02,false)
	check(eater.frost==0 and eater.curse>0 and eater.root>0,"Consume only one removable effect")
	check(is_equal_approx(eater.hp/eater.max_hp,0.54),"Devour heals")
	eater.curse = 0.0
	eater.windup = 0.01
	W.tick([eater],0.02,false)
	check(eater.surge>0 and eater.root>0,"Cannot devour roots")

	var heart := stage_two(50)
	var troop := {"hp":10.0,"max_hp":100.0,"wave":50}
	var finale := [troop,heart]
	W.tick(finale,0.02,false)
	check(heart.act=="pulse" and is_equal_approx(troop.hp,16.4),"Phase II heals")
	W.tick(finale,0.65,false)
	check(heart.act=="leap" and heart.surge>0,"Phase II leap")
	heart.hp = heart.max_hp*0.25
	W.tick(finale,0.1,false)
	check(heart.stage==3 and heart.skill==W.RUPTURE and heart.windup<W.INTERVAL,"Phase III")
	heart.windup = 0.01
	W.tick(finale,0.02,false)
	var interrupted := finale.duplicate(true)
	W.tick(interrupted,0.48,true)
	W.tick(interrupted,0.52,false)
	check(interrupted[1].interrupted and not interrupted[1].has("echo_in"),"Break entire finale")
	check(interrupted[0].hp==troop.hp and not interrupted[0].has("surge"),"No abandoned pulse or rally")
	W.tick(finale,0.48,false)
	W.tick(finale,0.52,false)
	check(is_equal_approx(troop.hp,19.9) and troop.surge>0,"Phase III heal into rally")
	print("Warden stages: %d errors"%errors)
	quit(int(errors!=0))
