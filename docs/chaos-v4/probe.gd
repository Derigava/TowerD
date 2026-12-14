extends SceneTree
class Bench extends "res://scripts/sim.gd":
	var towers_us := 0
	var targets := 0
	var scans := 0
	func _update_towers(dt:float) -> void:
		var t:=Time.get_ticks_usec()
		super._update_towers(dt)
		towers_us += Time.get_ticks_usec()-t
	func _targets_in_range(origin:Vector2,radius:float,kind:String,priority:int=TARGET_PRIORITY_NEAREST) -> Array:
		targets+=1
		scans+=enemies.size()
		return super._targets_in_range(origin,radius,kind,priority)
func test(ids:Array,n:int,trained:bool):
	var s=Bench.new()
	s.material=1000000
	for i in 10:
		var c=Vector2i(3+i/2,2 if i%2==0 else 4)
		if not s.build(c,ids[i%ids.size()]): printerr(s.last_error); quit(1); return
		if trained:
			for stat in s._track_ids(s.towers[c].id):
				while s.upgrade_stat(c,stat): pass
	var pack=[]
	for j in n:
		var e={"id":j+1,"progress":float(j)*8/n,"speed_base":0.18,"hp":1e8,"max_hp":1e8,"wave":1,"kind":"normal","slow":0.0,"poison":0.0}
		s.Chaos.configure(e)
		pack.append(e)
	s.phase="active"
	s.active_waves=[{"wave":1,"spawned":n,"total":n,"timer":0.0,"cfg":s.wave_cfg(1),"plan":[]}]
	s.wave=2
	s._last_started=1
	s.enemies=pack
	for i in 60: s.step(1.0/60)
	s.towers_us=0
	s.targets=0
	s.scans=0
	var ts=[]
	for i in 360:
		var t=Time.get_ticks_usec()
		s.step(1.0/60)
		ts.append(Time.get_ticks_usec()-t)
	ts.sort()
	print("BENCH;",ids[0],";",trained,";",n,";",ts[179],";",ts[341],";",ts.back(),";",snappedf(s.towers_us/360.0,0.1),";",snappedf(s.scans/360.0,0.1),";",s.enemies.size())
func _initialize():
	var s=Bench.new()
	for n in [1,6,10,15,20,30,40,50,60,80,100]:
		var hp=0.0
		var total=0.0
		var natural=0
		for j in range(n,n+5):
			var cfg=s.wave_config(j)
			hp+=cfg.hp
			total+=cfg.hp*cfg.count
			natural+=cfg.specials.get("merge",0)
		print("WAVES;",n,";",hp/5,";",total,";",natural)
	for j in 6:
		var before=s.material
		var ok=s.start_wave()
		s.step(1.0/60)
		print("START;",j+1,";",ok,";",s.material-before,";",s.enemies.size())
	for n in [20,80]:
		for ids in [["turret","rocket","laser","roots","fire","poison","electric","seeds","tentacles","cold"],["laser"],["roots"],["rocket"]]:
			for tr in [false,true]: test(ids,n,tr)
	quit()
