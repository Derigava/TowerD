extends RefCounted

static func _page_icon(menu, tex: Texture2D, width: int) -> TextureRect:
	var icon = TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = Vector2(width,width)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icon

static func _journal_page(menu, vb: VBoxContainer) -> void:
	var recipes = menu._screen == "combos"
	menu._title(vb,"Комбо" if recipes else "Противники")
	var sc = ScrollContainer.new()
	var stride = 146 if recipes else 118
	sc.custom_minimum_size.y = maxi(1,floori(minf(menu._viewport_size().y-180,480)/stride))*stride-8
	sc.get_v_scroll_bar().custom_minimum_size.x = 12
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	sc.add_child(list)
	var entries = []
	if recipes:
		for code in menu.Combos.TABLE:
			if menu.journal.combos.has(code):
				var data: Array = menu.Combos.TABLE[code]
				entries.append([code,("Великое · " if code in menu.Combos.GREAT else "")+data[0],preload("res://scripts/ui/combo_notes.gd").TEXT[code],data])
	else:
		for foe in menu.enemy_data:
			if menu.journal.enemies.has(foe[0]):
				entries.append(foe)
		for wave in menu.Wardens.NAMES:
			var title: String = menu.Wardens.NAMES[wave]
			if menu.journal.enemies.has(title):
				entries.append([title,title,menu.Wardens.describe(wave)])
	if entries.is_empty():
		var note = menu.Kit.label("Здесь появятся сочетания, которые сработали в бою.\nОткройте особые способности соседних башен." if recipes else "Здесь появятся противники, которых вы встретите на пути к Древу.",menu.Kit.font_body(),17,menu.Kit.C_PAPER)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.custom_minimum_size.y = sc.custom_minimum_size.y
		list.add_child(note)
	for entry in entries:
		var panel = PanelContainer.new()
		panel.custom_minimum_size.y = stride-8
		panel.add_theme_stylebox_override("panel",menu.Kit.WorldTheme.surface(Color("33281f"),Color("745631"),Vector2(15,10)))
		list.add_child(panel)
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation",15)
		panel.add_child(row)
		var key: String = entry[0]
		if recipes:
			row.add_child(menu._page_icon(menu.CodexArt.texture("combo/"+key),62))
		elif menu.Bestiary.portrait(key)!=null:
			row.add_child(menu._page_icon(menu.Bestiary.portrait(key),84))
		else:
			var form = "large" if key in menu.Wardens.NAMES.values() else ("small" if key in ["normal","split","parasite"] else "medium")
			var frame = menu.sprites.enemy_walk_frame(form,0.2,"s")
			if frame.has("texture"):
				var atlas = AtlasTexture.new()
				atlas.atlas = frame.texture
				var crop = preload("res://scripts/ui/actor_art.gd").enemy_content(form).grow(9).intersection(Rect2(0,0,256,256))
				atlas.region = Rect2(frame.src.position+crop.position,crop.size)
				var portrait = menu._page_icon(atlas,76)
				portrait.modulate = Color(1.4,1.32,1.18)
				if form=="large":
					portrait.modulate = Color(1.8,1.28,0.48)
				row.add_child(portrait)
				if form!="large":
					portrait.draw.connect(menu._portrait_mark.bind(portrait,key))
		var body = VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(body)
		body.add_child(menu.Kit.label(entry[1],menu.Kit.font_head(),18,menu.Kit.C_GOLD))
		body.add_child(menu.Kit.label(entry[2],menu.Kit.font_body(),15,menu.Kit.C_PAPER))
		var tale = menu.Lore.combo(key) if recipes else menu.Lore.foe(key)
		body.add_child(menu.Kit.label(tale,menu.Kit.font_body(),14,menu.Kit.C_MUTED.lightened(0.14)))
		if recipes:
			var items = HBoxContainer.new()
			body.add_child(items)
			for i in key.length():
				var id: String = menu.Combos.TYPES[key[i]]
				var icon = menu._page_icon(menu.Towers.part(id),34)
				icon.tooltip_text = menu._sim.TYPES[id].name
				icon.mouse_filter = Control.MOUSE_FILTER_STOP
				items.add_child(icon)
				if i==0:
					var lead = menu.Kit.label("ведущая",menu.Kit.font_body(),13,menu.Kit.C_GOLD,false)
					lead.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
					items.add_child(lead)
				if i+1<key.length():
					items.add_child(menu.Kit.label(" + ",menu.Kit.font_body(),16,menu.Kit.C_GOLD,false))
			var stats = VBoxContainer.new()
			stats.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_child(stats)
			stats.add_child(menu.Kit.label("Сила %d"%entry[3][3],menu.Kit.font_mono(),13,menu.Kit.C_GOLD,false))
			stats.add_child(menu.Kit.label("%.1f с"%entry[3][1],menu.Kit.font_mono(),13,menu.Kit.C_MUTED,false))
	var back_button = menu.Kit.button("Назад",Vector2(0,40))
	back_button.pressed.connect(menu.back)
	vb.add_child(back_button)

static func _portrait_mark(menu, icon: TextureRect, kind: String) -> void:
	var center = icon.size-Vector2(13,13)
	icon.draw_circle(center,12,Color("23170e"))
	icon.draw_circle(center,12,menu.Kit.C_GOLD,false,1,true)
	preload("res://scripts/ui/actor_art.gd").chaos_marker(icon,center,6,kind,menu.Kit.C_PAPER)

static func _turn_page(menu, branch: int, relic: int) -> void:
	menu._branch = branch
	menu._relic = relic
	menu._rebuild()

static func _branches(menu, vb: VBoxContainer) -> void:
	menu._title(vb,"Шесть ветвей")
	var tabs = HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(tabs)
	var names = menu.Catalog.FACTIONS.keys()
	for i in names.size():
		var page = menu.Kit.button(names[i],Vector2(0,34),i==menu._branch)
		page.add_theme_font_size_override("font_size",14 if menu._viewport_size().x<860 else 16)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.pressed.connect(menu._turn_page.bind(i,0))
		tabs.add_child(page)

	var family: String = names[menu._branch]
	var group: Array = menu.Catalog.FACTIONS[family]
	var id: String = group[menu._relic]
	var small = menu._viewport_size().y < 595 or menu._viewport_size().x<875
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = clampf(menu._viewport_size().y-205,162,432)
	scroll.get_v_scroll_bar().custom_minimum_size.x = 10
	vb.add_child(scroll)
	var spread = HBoxContainer.new()
	spread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation",20)
	scroll.add_child(spread)
	var illustration = VBoxContainer.new()
	illustration.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	illustration.size_flags_stretch_ratio = 0.92
	illustration.add_theme_constant_override("separation",10)
	spread.add_child(illustration)
	var art = AtlasTexture.new()
	art.atlas = menu.Scenes
	var region = menu.Scenes.get_size()/Vector2(2,3)
	art.region = Rect2(Vector2(menu._branch%2,floori(menu._branch/2.0))*region,region).grow(-3)
	art.filter_clip = true
	var image = TextureRect.new()
	image.texture = art
	image.custom_minimum_size.y = 153 if small else 202
	image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	illustration.add_child(image)
	illustration.add_child(menu.Kit.label(family,menu.Kit.font_head(),20,menu.Kit.C_GOLD))
	illustration.add_child(menu.Kit.label(menu.Lore.faction(family),menu.Kit.font_body(),15 if small else 17,menu.Kit.C_PAPER))

	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation",6 if small else 9)
	spread.add_child(page)
	var row = HBoxContainer.new()
	page.add_child(row)
	for i in group.size():
		var item = menu.Kit.button("",Vector2(0,42),menu._relic==i)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.icon = menu.Towers.part(group[i])
		item.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.expand_icon = true
		item.tooltip_text = menu.Catalog.TYPES[group[i]].name
		item.pressed.connect(menu._turn_page.bind(menu._branch,i))
		row.add_child(item)
	var model = menu.Model.new(id,menu._settings==null or menu._settings.get_int("graphics","effects_level")>0)
	model.custom_minimum_size.y = 64 if small else 112
	model.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(model)
	var nameplate = menu.Kit.label(menu.Catalog.TYPES[id].name,menu.Kit.font_head(),21,menu.Kit.C_GOLD)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(nameplate)
	var entry: Array = menu.Talents.DATA[id]
	page.add_child(menu.Kit.label(String(entry[0]),menu.Kit.font_body(),15 if small else 16,menu.Kit.C_GOLD))
	page.add_child(menu.Kit.label(entry[3],menu.Kit.font_body(),15 if small else 16,menu.Kit.C_PAPER))
	page.add_child(menu.Kit.hrule(0))
	page.add_child(menu.Kit.label(menu.Lore.story(id),menu.Kit.font_body(),15 if small else 17,menu.Kit.C_PAPER))
	var leave = menu.Kit.button("Назад",Vector2(0,40))
	leave.pressed.connect(menu.back)
	vb.add_child(leave)

const Events = preload("res://scripts/ui/world_events.gd")
const Vows = preload("res://scripts/expedition/catalog.gd")

static func book(menu,vb: VBoxContainer) -> void:
	var contents: bool = menu._screen=="glossary"
	var events: bool = menu._screen=="events"
	menu._title(vb,"Глоссарий" if contents else ("События" if events else "Вериги"))
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation",22)
	spread.custom_minimum_size.y=clampf(menu._viewport_size().y-175,210,348)
	vb.add_child(spread)
	var left := VBoxContainer.new()
	left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	left.alignment=BoxContainer.ALIGNMENT_CENTER
	spread.add_child(left)
	spread.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	right.alignment=BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation",10)
	spread.add_child(right)
	if contents:
		var art = preload("res://assets/sprites/yggdrasil/yggdrasil_base.png")
		var cover = _page_icon(menu,art,140)
		cover.size_flags_vertical=Control.SIZE_EXPAND_FILL
		left.add_child(cover)
		var chapters = {"branches":"Башни и фракции","events":"События","vows":"Вериги","enemies":"Противники","combos":"Комбо"}
		for key in chapters:
			var chapter = menu.Kit.button(chapters[key],Vector2(0,36))
			chapter.pressed.connect(func(k=key):
				menu.book_page=0
				menu._return_to_glossary=true
				menu.open(k))
			right.add_child(chapter)
	else:
		var rows := []
		if events:
			for id in Events.RECORDS.keys()+Events.Epochs.EVENTS.keys():
				var data := Events.entry(id)
				var description: String=data[3]
				if Events.ANSWER.has(id): description+="\n\n"+Events.ANSWER[id]
				rows.append([data[0],Events.icon(id),description,menu.journal.events.has(id)])
		else:
			for vow in Vows.vows():
				rows.append([vow.title,load("res://assets/expedition/vows/%s.svg"%vow.id),vow.desc,true])
		var i: int = clampi(menu.book_page,0,rows.size()-1)
		var row: Array = rows[i]
		var icon = _page_icon(menu,row[1],104)
		icon.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		left.add_child(icon)
		var nameplate = menu.Kit.label(row[0],menu.Kit.font_head(),20,menu.Kit.C_GOLD)
		nameplate.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		left.add_child(nameplate)
		if events:
			var status = menu.Kit.label("Встречено" if row[3] else "Ещё не встречено",menu.Kit.font_body(),15,menu.Kit.C_MUTED)
			status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			left.add_child(status)
		var reading := ScrollContainer.new()
		reading.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		reading.size_flags_vertical=Control.SIZE_EXPAND_FILL
		right.add_child(reading)
		var prose = menu.Kit.label(row[2],menu.Kit.font_body(),17,menu.Kit.C_PAPER)
		prose.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		reading.add_child(prose)
		var nav := HBoxContainer.new()
		nav.alignment=BoxContainer.ALIGNMENT_CENTER
		right.add_child(nav)
		for step in [-1,0,1]:
			if step==0:
				var page = menu.Kit.label("  %d / %d  "%[i+1,rows.size()],menu.Kit.font_mono(),15,menu.Kit.C_GOLD,false)
				page.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
				nav.add_child(page)
			else:
				var flip = menu.Kit.button("Пред." if step<0 else "След.",Vector2(76,36))
				flip.disabled=i+step<0 or i+step>=rows.size()
				flip.pressed.connect(func(index=i+step): menu.book_page=index; menu._rebuild())
				nav.add_child(flip)
	var back = menu.Kit.button("Назад" if contents else "К оглавлению",Vector2(0,40))
	back.pressed.connect(menu.back)
	vb.add_child(back)
