extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const Attack := preload("res://scripts/m2/effects_attack.gd")

func _initialize() -> void:
	var s = Sim.new()
	s.new_game("serpentine", "campaign")
	for i in 96:
		s.enemies.append({"hp":100000.0,"id":i,"progress":float((i*13)%96)/32.0,"kind":"normal"})
	for mode in ["link","conductor"]:
		var started := Time.get_ticks_usec()
		var checksum := 0.0
		for j in 10:
			for e in s.enemies:
				if mode == "link":
					Attack._link_transfer(s._fx,s,Vector2i.ZERO,e,1.0)
				else:
					var pair = s.Chaos._conductor_links(e,s.enemies,s.enemy_position)
					for target in pair:
						checksum += target.id
		var elapsed := Time.get_ticks_usec()-started
		for e in s.enemies:
			checksum += e.hp * (e.id+1)
		print(mode," us=",elapsed," checksum=",checksum)
	probe_ticks()
	quit()

## Synthetic load matching the phone log counts. The original log did not
## contain tower identities or positions. Keep balance identical in A/B runs.
func probe_ticks() -> void:
	seed(80371)
	var s = Sim.new()
	s.new_game("serpentine", "campaign")
	s.material = 10000
	var ids := ["fire","cold","curse","poison","haste","roots","tentacles"]
	for y in 7:
		for x in 15:
			var cell := Vector2i(x,y)
			if s.towers.size() < ids.size() and x < 7 and s.buildable(cell):
				if s.build(cell,ids[s.towers.size()]):
					for level in 10:
						s.upgrade_stat(cell,"range")
	for n in range(38,44):
		s._start_rev = -1
		if not s.start_specific(n):
			push_error(s.last_error)
			return
		var wave: Dictionary = s.active_waves.back()
		for i in 16:
			s._spawn_enemy(wave,i,wave.cfg)
			s.enemies.back().progress = 1.0 + i * 0.21
		wave.spawned = 16
		wave.timer = 5.0
	var cells: Array = s.towers.keys()
	for i in 11:
		s._fx._add_zone(s.enemy_position(s.enemies[i]),1.3,3.0,5.0,cells[i%7])
	var ticks := PackedInt64Array()
	var trace := []
	for i in 90:
		var start := Time.get_ticks_usec()
		s.step(1.0/60)
		ticks.append(Time.get_ticks_usec()-start)
		if i%15==14:
			var health := 0.0
			for e in s.enemies:
				health += e.hp
			trace.append([s.enemies.size(),s.shots.size(),health])
	ticks.sort()
	print("tick_us median=",ticks[45]," p95=",ticks[85]," trace=",trace)
