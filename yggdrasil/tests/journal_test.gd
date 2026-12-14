extends SceneTree
const Store := preload("res://scripts/discoveries.gd")
const Combos := preload("res://scripts/m2/combos.gd")
const Art := preload("res://scripts/ui/spell_art.gd")
var errors := 0

func check(value: bool,msg: String):
	if not value:
		push_error(msg)
		errors += 1

func _initialize():
	call_deferred("run")

func capture(name: String):
	for i in 4:
		await process_frame
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("user://"+name+".png")

func run():
	var path := "user://journal-test-%d.cfg"%Time.get_ticks_usec()
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	var hud = game.hud
	var s = game.sim
	var book := Store.new(path)
	hud.journal = book
	hud.bind(s)
	var menu = hud._menu_overlay
	check(book.enemies.is_empty() and book.combos.is_empty(),"clean profile")
	for id in ["enemies","combos"]:
		menu.open(id)
		await capture("empty-"+id)
		check(menu.find_children("*","TextureRect",true,false).filter(func(c):return c.is_visible_in_tree() and c.get_parent() is HBoxContainer).is_empty(),"no spoilers")
	menu.close()
	for key in Combos.TABLE:
		check(Art.texture("combo/"+key)!=null,"missing "+key)
	for effect in Combos.HELP:
		check(Art.texture("effect/"+effect)!=null,"missing "+effect)
	for id in s.TYPES:
		check(Art.texture("tower/"+id)!=null,"missing "+id)
	var fired := {}
	s.combined.connect(func(code): fired[code] = true)
	var slots := [Vector2i(4,2),Vector2i(4,1),Vector2i(5,2),Vector2i(5,1)]
	for code in ["BB","BRG","FIY","Ia","YI","TC"]:
		s.new_game("origin","campaign")
		s.material = 5000
		for i in code.length():
			var id: String = Combos.TYPES[code[i]]
			check(s.build(slots[i],id),"build "+id)
			var req := Combos.training(s,id)
			for stat in req:
				for n in range(1,req[stat]):
					check(s.upgrade_stat(slots[i],stat),"train "+id)
		check(not book.combos.has(code),"no discovery at purchase")
		# At this placement Cold covers the entrance first. Give the
		# opposite leader more reach to test both discoveries independently.
		if code in ["BRG","YI"]:
			for n in 10:
				s.upgrade_stat(slots[0],"range")
		s.start_wave()
		for tick in 700:
			s.step(1.0/60)
			if book.combos.has(code):
				break
		check(book.combos.has(code),"automatic combo "+code)
		if code=="FIY":
			hud.refresh()
			await capture("automatic")
	check(book.enemies.has("normal"),"first enemy")
	check(not book.enemies.has("healer"),"unseen enemy")
	for kind in ["parasite","split","healer"]:
		s._spawn_enemy({"plan":[kind],"wave":4},0,s.wave_cfg(4))
	s._spawn_enemy({"plan":["normal","normal"],"wave":10},1,s.wave_cfg(10))
	var reload := Store.new(path)
	check(reload.combos==book.combos and reload.enemies==book.enemies,"saved discoveries")
	check(reload.enemies.size()==5 and reload.combos==fired,"only discovered entries")
	s.new_game("origin","campaign")
	hud._open_menu()
	for key in ["combos","enemies"]:
		menu.open(key)
		await capture(key)
		var labels := PackedStringArray()
		for child in menu.find_children("*","Label",true,false):
			labels.append(child.text)
		check(not labels.has("Проводник") and not labels.has(Combos.TABLE["BR"][0]),"no locked names")
		check(labels.has("Паразит" if key=="enemies" else "Великое · "+Combos.TABLE["FIY"][0]),"visible entries")
		menu.back()
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	print("Journal errors: ",errors)
	quit(int(errors>0))
