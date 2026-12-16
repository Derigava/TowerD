extends SceneTree
func _init():
	var s = preload("res://scripts/sim.gd").new()
	s.mode = "campaign"
	for i in 12:
		s.towers[Vector2i(i,0)] = s._make_tower("rocket",1)
	assert(s.start_wave())
	for frame in 250: s.step(1.0/60)
	for i in 2:
		assert(s.start_wave())
		s.step(0.02)
	var locks = 0
	for c in s.towers:
		if s.towers[c].has("bound"):
			assert(not s.sell(c))
			locks += 1
	assert(locks==8)
	s._update_spawns(6)
	var shaman = false
	for e in s.enemies:
		if e.has("shaman"):
			shaman = true
			s._settle_kill(e)
	assert(shaman)
	for t in s.towers.values(): assert(not t.has("bound"))
	# Pressure is tested in a separate fight because heavy reactions are staggered.
	s.new_game("origin","campaign")
	for i in 5:
		assert(s.start_wave())
		s.step(0.02)
	var giants=s.enemies.filter(func(e): return e.has("colossus"))
	assert(giants.size()==1 and giants[0].max_hp>=12*s.wave_config(5).hp)
	print("Counterplay OK")
	quit()
