extends "res://tests/campaign_run_test.gd"

func _initialize():
	for style in ["rocket","minimal","late","mixed","economy","switch","trained"]:
		play(style)
	quit()

func play(style):
	var s = Sim.new()
	s.new_game("origin","campaign")
	var plan := []
	if style=="economy":
		plan.append_array(MIXED_PLAN.slice(0,14))
		for x in 4: plan.append(["build",x,0,"transmute"])
	for y in ([] if style=="economy" else [2,4,1,5,0,6]):
		for x in [6,10,3,12,8,1,5,9,13,2,7,11,4,0,14]:
			plan.append(["build",x,y,"rocket"])
			if style=="minimal": plan.append(["up",x,y,"range"])
	if style=="economy": plan.append_array(MIXED_PLAN.slice(14))
	if style=="mixed": plan=MIXED_PLAN
	if style=="trained":
		plan=MIXED_PLAN.slice(0,10)
		for x in [2,4,7,10,12,14,1,11]:
			plan.append(["build",x,4,"rocket"])
			for j in 3: plan.append(["up",x,4,"damage"])
	var idx := 0
	var spent := 0
	var ticks := 0
	var changed := false
	var start := Time.get_ticks_msec()
	for wave in range(1,51):
		var before: int = s.material
		if style=="late":
			assert(s.start_wave())
			s.step(DT)
			ticks+=1
		if style=="switch" and s.shaman_due!=0: changed=true
		idx=_purchase_phase(s,[] if changed else plan,idx,changed or style in ["mixed","economy","trained"],[])[0]
		spent+=before-s.material
		if style!="late": assert(s.start_wave())
		while s.waves_in_flight() and s.phase=="active":
			s.step(DT)
			ticks+=1
			assert(ticks<MAX_TOTAL_TICKS)
		if s.phase=="loss": break
	var types := {}
	var upgrades := 0
	for t in s.towers.values():
		types[t.id]=types.get(t.id,0)+1
		for v in t.track.values(): upgrades+=int(v)-1
	print(style," ",[s._last_started,s.best_wave,s.integrity,spent+s.material-s.START_MATERIAL,spent,types,upgrades,ticks/60.0,Time.get_ticks_msec()-start,s.memory.get("responses")])
