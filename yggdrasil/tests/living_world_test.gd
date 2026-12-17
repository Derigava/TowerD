extends SceneTree
const Land := preload("res://scripts/ui/living_world.gd")
const Sim := preload("res://scripts/sim.gd")
const Chorus := preload("res://scripts/ui/chorus.gd")
const Groups := preload("res://scripts/m2/combos.gd")
var errors := 0

func verify(value: bool,msg: String) -> void:
	if not value:
		push_error(msg)
		errors += 1

func _initialize() -> void:
	var world := Land.new()
	world.prepare()
	verify(world.tiles.size()==9,"missing ground art")
	for tile in world.tiles:
		var img := tile.get_image()
		if img and not img.is_empty() and img.get_width()==200:
			verify(img.get_pixel(0,0).a==0 and img.get_pixel(100,43).a>0.11,"cutout is blank or opaque")
	var sim := Sim.new()
	sim.new_game("origin","campaign")
	var impact := Vector2(2.5,3.5)
	sim._emit_shot(Vector2(2.5,1.5),impact,"fire")
	world.tick(sim,0.02,true,true)
	verify(world.patches.size()==1 and world.patches[0].start>world.age,"scorch timed to projectile")
	world.tick(sim,0.12,true,true)
	var expiry: float = world.patches[0].until
	world.tick(sim,0.3,true,true)
	verify(world.patches[0].until==expiry,"old shots do not renew scorch")
	verify(world.gusts.size()==1,"one wake per observed hit")
	sim._emit_shot(Vector2(2.5,1.5),impact,"fire")
	world.tick(sim,.02,true,true)
	verify(world.patches.size()==1 and world.gusts.size()==2,"repeat hit sends a new pulse without duplicating the decal")
	sim._emit_shot(Vector2(3.5,1.5),impact,"cold")
	world.tick(sim,0.1,true,true)
	verify(world.patches.size()==2 and world.patches[1].ice,"ice and embers coexist")
	var age := world.age
	world.tick(sim,0,true,true)
	verify(age==world.age,"paused ground")
	sim.shots.clear()
	world.tick(sim,12,true,true)
	verify(world.patches.is_empty(),"stale patches")
	verify(world.gusts.is_empty(),"expired wakes")
	world._mark(impact,false,0,true)
	world.tick(sim,5,true,true)
	world._mark(impact,false,0,false)
	verify(world.gusts[-1].w<.3,"ordinary blast too strong")
	world.tick(sim,6.2,true,true)
	verify(world.patches.size()==1 and not world.patches[0].big,"ordinary fire extended combo")
	sim.integrity = 5
	world.tick(sim,0.03,true,true)
	verify(world.wound==1 and world.health==0.25,"tree pain")
	for wave in [1,9,10,19,20,30,40,50,61]:
		sim.wave = wave+1
		world.tick(sim,1.2,true,true)
		verify(world.stage==mini(5,floori(wave/10.0)),"stage at %d"%wave)
	for i in 55:
		world._mark(Vector2(i,1),i%2==0,0,false)
	verify(world.patches.size()==Land.MAX_PATCHES,"bounded decals")
	sim.new_game("fork","campaign")
	world.tick(sim,0.02,true,true)
	verify(world.health==1 and world.wound==0 and world.patches.is_empty() and world.pressure==0,"clean restart")
	sim.start_wave()
	sim._update_spawns(0.02)
	world.tick(sim,0.04,true,true)
	verify(not world.feet.is_empty(),"footprints")
	world.tick(sim,0.04,false,false)
	verify(world.feet.is_empty(),"reduced grass")
	verify(Chorus.SCORE.size()==Groups.TABLE.size(),"unmatched choreography")
	for code in Groups.TABLE:
		var score: Array = Chorus.SCORE.get(code,[])
		verify(score.size()==3 and score[0].length()==code.length()-1,"missing member "+code)
		for i in range(1,code.length()):
			verify(Chorus.entry(score,i)<Chorus.IMPACT and Chorus.power(score,i,0.15)>Chorus.power(score,0,0.15),"entry "+code)
	verify(Chorus.entry(Chorus.SCORE.FIY,1)<Chorus.entry(Chorus.SCORE.FIY,2),"frost before coil")
	print("Ground, tree, 30 choreography scores. Errors ",errors)
	quit(int(errors>0))
