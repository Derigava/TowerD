extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const Lore := preload("res://scripts/ui/chronicle.gd")
const Overlay := preload("res://scripts/ui/menu_overlay.gd")
const Store := preload("res://scripts/ui/settings_store.gd")
var failures := 0

func check(ok: bool,reason: String) -> void:
	if not ok:
		push_error(reason)
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	for i in 4:
		await process_frame

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var menu := Overlay.new()
	menu.bind(Sim.new(),Store.new("user://branches.cfg"))
	root.add_child(menu)
	for dim in [Vector2i(1152,648),Vector2i(960,540),Vector2i(800,450)]:
		root.size = dim
		await settle()
		menu.open()
		await settle()
		var buttons := menu.find_children("*","Button",true,false)
		var entries := buttons.filter(func(b):return b.text=="Шесть ветвей")
		check(entries.is_empty(),"branches only inside glossary")
		buttons.filter(func(b):return b.text=="Глоссарий")[0].pressed.emit()
		await settle()
		entries=menu.find_children("*","Button",true,false).filter(func(b):return b.text=="Башни и фракции")
		check(menu._root.get_global_rect().end.y<dim.y,"title layout "+str(dim))
		entries[0].pressed.emit()
		for i in 6:
			var family: String = Sim.FACTIONS.keys()[i]
			var tab: Button = menu.find_children("*","Button",true,false).filter(func(b):return b.text==family)[0]
			tab.pressed.emit()
			for j in 3:
				var id: String = Sim.FACTIONS[family][j]
				var item: Button = menu.find_children("*","Button",true,false).filter(func(b):return b.tooltip_text==Sim.TYPES[id].name)[0]
				item.pressed.emit()
				await settle()
				var labels := menu.find_children("*","Label",true,false).map(func(l):return l.text)
				check(labels.has(Lore.story(id)) and labels.has(Lore.faction(family)),"entry "+id)
				check(menu._root.get_global_rect().end.y<=dim.y and menu._root.get_global_rect().end.x<=dim.x,"layout "+id+str(dim))
				if DisplayServer.get_name()!="headless" and (i%3==j or (i==0 and j==2)):
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("user://branch-%d-%s.png"%[dim.x,id])
		menu.back()
		check(menu._screen=="glossary","return")
	menu.queue_free()
	await process_frame
	print("Chronicle, 54 pages. Errors ",failures)
	quit(int(failures>0))
