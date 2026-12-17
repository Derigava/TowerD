extends "res://tests/campaign_run_test.gd"
## -- campaign|endless SEED random|damage|combo|solo [common opening waves]
var picker = preload("res://tests/upgrade_picker.gd").new()
var triggers := {}

func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.size() not in [3,4] or args[0] not in ["campaign","endless"] or args[2] not in ["random","damage","combo","solo"]:
		printerr("Usage: -- campaign|endless SEED random|damage|combo|solo [opening waves]")
		quit(1)
		return
	var opening=int(args[3]) if args.size()>3 else 0
	var s=preload("res://tests/solo_sim.gd").new() if args[2]=="solo" else Sim.new()
	s.new_game("origin",args[0])
	s.wave_seed=int(args[1])
	s.combined.connect(func(code): triggers[code]=triggers.get(code,0)+1)
	picker.rng.seed=s.wave_seed
	picker.use_corridor_plan()
	var buildings=MIXED_PLAN
	var idx=0
	var spent=0
	for n in range(1,51):
		var start=s.material
		if n<=opening:
			idx=_purchase_phase(s,buildings,idx,true,[])[0]
		else:
			while idx<buildings.size():
				if buildings[idx][0]=="up":
					if not picker.invest(s,args[2]): break
				elif not _do_action(s,buildings[idx],[]): break
				idx+=1
		for l in MIXED_LINKS:
			var c=Vector2i(l[0],l[1])
			var host=Vector2i(l[2],l[3])
			if s.towers.has(c) and s.towers.has(host) and s.towers[c].host!=host: s.attach(c,host)
		if n>opening and idx>=buildings.size():
			while picker.invest(s,args[2]): pass
		spent+=start-s.material
		if not s.start_wave(): quit(1); return
		var ticks=0
		while s.waves_in_flight() and s.phase=="active":
			s.step(DT)
			ticks+=1
			if ticks>12000: quit(2); return
		if n==opening or n%10==0 or s.phase=="loss":
			print(args," wave=",n," hp=",s.integrity," towers=",s.towers.size()," spent=",spent," stats=",picker.purchases," combos=",triggers," weather=",s.memory.known," events=",s.memory.responses)
		if s.phase in ["loss","win"]: break
	quit()
