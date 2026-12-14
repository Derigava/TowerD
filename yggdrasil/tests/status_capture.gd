extends SceneTree
const Talents := preload("res://scripts/m2/talents.gd")
## Deterministic in-game samples. Spawn via the simulation so flags, health,
## sprite sizes, name plates and the camera use their actual gameplay paths.
const LINE := [
	{"holds":{"snare":1.2},"poison":2.0,"burn":1.3},
	{"holds":{"grasp":0.9},"curse":2.7},
	{"holds":{"ice":1.4},"frost":2.4,"slow":0.38},
	{"holds":{"stasis":1.0},"bounty_time":3.0,"res_mark":1.8},
	{"holds":{"shock":0.65},"charge":2.8},
	{"holds":{"void":1.8},"poison":1.75,"curse":2.4,"burn":1.6},
	{"holds":{"echo":0.7},"portal_used":true},
	{"surge":1.0,"healed":0.54,"_agit_boost":true}
]
const BEND := [
	{"slow":0.46,"frost":2.0},
	{"surge":0.7},
	{"holds":{"snare":1.25},"poison":1.65,"curse":3.2,"charge":2.1},
	{"_agit_boost":true,"healed":0.44},
	{"slow":0.34,"burn":1.0,"res_mark":1.75},
	{"holds":{"shock":0.74},"portal_used":true},
	{"surge":0.63,"bounty_time":2.0,"healed":0.38}
]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var sim = game.sim
	var hud = game.hud
	hud.set_process(false)
	var failed := false
	for scene in ["line","bend","800"]:
		var corner: bool = scene=="bend"
		var dimensions := Vector2i(800,450) if scene=="800" else Vector2i(1152,648)
		root.size = dimensions
		for frame in 3:
			await process_frame
		sim.new_game("serpentine" if corner else "origin","campaign")
		sim.wave = 7
		sim.start_wave()
		sim.enemies.clear()
		hud._prev_enemy_pos.clear()
		hud._dying.clear()
		hud._clear_selection()
		hud._reset_view()
		var statuses := BEND if corner else LINE
		for i in statuses.size():
			var kind := "healer" if i%3==1 else "normal"
			sim._spawn_enemy({"plan":[kind],"wave":7},0,sim.wave_cfg(7))
			var e: Dictionary = sim.enemies.back()
			e.progress = 18.35+i*0.73 if corner else 1.33+i*1.62
			e.hp = e.max_hp*(0.33+0.087*((i*3)%8))
			e.merge(statuses[i].duplicate(true),true)
			for source in e.get("holds",{}):
				Talents.hold(e,source,e.holds[source])
			if e.get("_agit_boost",false):
				e.speed_mult = 1.3
				e._agit_t = 1.3
		hud.set_notice("")
		hud.refresh()
		await process_frame
		var center: Vector2 = hud._board_viewport().get_center()
		hud._zoom_at(center,1.72 if corner else 1.43)
		var focus := Vector2(8.8,2.28) if corner else Vector2(7.5,3.12)
		hud._pan_by(center-hud._w2s(focus))
		hud.queue_redraw()
		for frame in 3:
			await process_frame
		if DisplayServer.get_name()=="headless":
			continue
		await RenderingServer.frame_post_draw
		var seen := []
		for tip in hud._statuses._tips:
			var box: Rect2 = tip[0]
			if hud._get_tooltip(box.get_center())!=tip[1] or seen.any(func(other):return other.intersects(box)):
				push_error("Duplicate or unreadable status on "+scene)
				failed = true
			seen.append(box)
		if seen.size()<statuses.size():
			push_error("Missing statuses on "+scene)
			failed = true
		var image := root.get_texture().get_image()
		var path := "user://status-%s.png"%scene
		if image.get_size()!=dimensions or image.save_png(path)!=OK:
			push_error("Cannot capture %s at %s"%[path,dimensions])
			failed = true
		else:
			print(path," ",image.get_size())
	game.queue_free()
	for frame in 4:
		await process_frame
	if DisplayServer.get_name()!="headless":
		root.size = Vector2i(1152,648)
		var board := Control.new()
		root.add_child(board)
		board.draw.connect(_key.bind(board))
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png("user://status-key.png")!=OK:
			failed = true
	quit(int(failed))

const Kit := preload("res://scripts/ui/ui_kit.gd")
const Marks := preload("res://scripts/ui/status_icons.gd")
const Field := preload("res://assets/grove/glade.png")
const ORDER := [0,1,2,3,4,5,6,19, 7,8,9,10,11,12,13,14, 20,21,15,16,17,18,22,23]
const INFO := [
	"Корни удерживают на месте","Щупальца стянули стаю","Лёд остановил врага","Время для врага замерло",
	"Враг временно обездвижен","Пустота задержала врага","Задержка у выхода из петли","Яд отнимает здоровье",
	"Огонь наносит урон","Метка Культа наносит урон","Враг движется медленнее","Следующий удар расколет лёд",
	"Следующий удар получит бонус","Лазер оставил метку","За гибель дают больше материи","Страж ускорил бег",
	"Стая подгоняет врага","Восстановлено здоровье","Повторный возврат закрыт","Иггдрасиль остановил врагов",
	"Колючки ранят на ходу","Газ наносит урон","Предводитель волны","Оковы могут сорвать приём"
]

func _key(c: Control) -> void:
	c.draw_texture_rect(Field,Rect2(0,0,1152,648),false,Color(0.46,0.51,0.44))
	c.draw_style_box(Kit.panel_style(false,604),Rect2(21,20,1110,608))
	var gold := Color("ecd092")
	c.draw_string(Kit.font_head(),Vector2(0,79),"ИГГДРАСИЛЬ  ·  ЗНАКИ НАД ВРАГАМИ",HORIZONTAL_ALIGNMENT_CENTER,1152,28,gold)
	c.draw_line(Vector2(65,100),Vector2(1087,100),Color("997947"),1.0)
	for x in [399,749]:
		c.draw_line(Vector2(x,131),Vector2(x,576),Color("6e5435"),1)
	for i in ORDER.size():
		var key: int = ORDER[i]
		var x := 58+floori(i/8.0)*351
		var y := 145+(i%8)*59
		c.draw_texture_rect_region(Marks.Sheet,Rect2(x,y-18,32,32),Marks.source(Marks.KINDS[key]))
		c.draw_string(Kit.font_head(),Vector2(x+42,y-5),Marks.NAMES[key],HORIZONTAL_ALIGNMENT_LEFT,-1,18,gold)
		c.draw_string(Kit.font_body(),Vector2(x+42,y+15),INFO[key],HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("e7decc"))
