extends RefCounted
# generated module: menu_journal.gd

static func _page_icon(_menur, tex: Texture2D, width: int) -> TextureRect:
	var icon = TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = Vector2(width,width)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icon

static func _journal_page(_menur, vb: VBoxContainer) -> void:
	var recipes = _menur._screen == "combos"
	_menur._title(vb,"Комбо" if recipes else "Противники")
	var sc = ScrollContainer.new()
	var stride = 146 if recipes else 118
	sc.custom_minimum_size.y = maxi(1,floori(minf(_menur._viewport_size().y-180,480)/stride))*stride-8
	sc.get_v_scroll_bar().custom_minimum_size.x = 12
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	sc.add_child(list)
	var entries = []
	if recipes:
		for code in _menur.Combos.TABLE:
			if _menur.journal.combos.has(code):
				var data: Array = _menur.Combos.TABLE[code]
				entries.append([code,("Великое · " if code in _menur.Combos.GREAT else "")+data[0],preload("res://scripts/ui/combo_notes.gd").TEXT[code],data])
	else:
		for foe in _menur.enemy_data:
			if _menur.journal.enemies.has(foe[0]):
				entries.append(foe)
		for wave in _menur.Wardens.NAMES:
			var title: String = _menur.Wardens.NAMES[wave]
			if _menur.journal.enemies.has(title):
				entries.append([title,title,_menur.Wardens.describe(wave)])
	if entries.is_empty():
		var note = _menur.Kit.label("Здесь появятся сочетания, которые сработали в бою.\nОткройте особые способности соседних башен." if recipes else "Здесь появятся противники, которых вы встретите на пути к Древу.",_menur.Kit.font_body(),17,_menur.Kit.C_PAPER)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.custom_minimum_size.y = sc.custom_minimum_size.y
		list.add_child(note)
	for entry in entries:
		var panel = PanelContainer.new()
		panel.custom_minimum_size.y = stride-8
		panel.add_theme_stylebox_override("panel",_menur.Kit.WorldTheme.surface(Color("33281f"),Color("745631"),Vector2(15,10)))
		list.add_child(panel)
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation",15)
		panel.add_child(row)
		var key: String = entry[0]
		if recipes:
			row.add_child(_menur._page_icon(_menur.CodexArt.texture("combo/"+key),62))
		elif _menur.Bestiary.portrait(key)!=null:
			row.add_child(_menur._page_icon(_menur.Bestiary.portrait(key),84))
		else:
			var form = "large" if key in _menur.Wardens.NAMES.values() else ("small" if key in ["normal","split","parasite"] else "medium")
			var frame = _menur.sprites.enemy_walk_frame(form,0.2,"s")
			if frame.has("texture"):
				var atlas = AtlasTexture.new()
				atlas.atlas = frame.texture
				var crop = preload("res://scripts/ui/actor_art.gd").enemy_content(form).grow(9).intersection(Rect2(0,0,256,256))
				atlas.region = Rect2(frame.src.position+crop.position,crop.size)
				var portrait = _menur._page_icon(atlas,76)
				portrait.modulate = Color(1.4,1.32,1.18)
				if form=="large":
					portrait.modulate = Color(1.8,1.28,0.48)
				row.add_child(portrait)
				if form!="large":
					portrait.draw.connect(_menur._portrait_mark.bind(portrait,key))
		var body = VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(body)
		body.add_child(_menur.Kit.label(entry[1],_menur.Kit.font_head(),18,_menur.Kit.C_GOLD))
		body.add_child(_menur.Kit.label(entry[2],_menur.Kit.font_body(),15,_menur.Kit.C_PAPER))
		var tale = _menur.Lore.combo(key) if recipes else _menur.Lore.foe(key)
		body.add_child(_menur.Kit.label(tale,_menur.Kit.font_body(),14,_menur.Kit.C_MUTED.lightened(0.14)))
		if recipes:
			var items = HBoxContainer.new()
			body.add_child(items)
			for i in key.length():
				var id: String = _menur.Combos.TYPES[key[i]]
				var icon = _menur._page_icon(_menur.Towers.part(id),34)
				icon.tooltip_text = _menur._sim.TYPES[id].name
				icon.mouse_filter = Control.MOUSE_FILTER_STOP
				items.add_child(icon)
				if i==0:
					var lead = _menur.Kit.label("ведущая",_menur.Kit.font_body(),13,_menur.Kit.C_GOLD,false)
					lead.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
					items.add_child(lead)
				if i+1<key.length():
					items.add_child(_menur.Kit.label(" + ",_menur.Kit.font_body(),16,_menur.Kit.C_GOLD,false))
			var stats = VBoxContainer.new()
			stats.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_child(stats)
			stats.add_child(_menur.Kit.label("Сила %d"%entry[3][3],_menur.Kit.font_mono(),13,_menur.Kit.C_GOLD,false))
			stats.add_child(_menur.Kit.label("%.1f с"%entry[3][1],_menur.Kit.font_mono(),13,_menur.Kit.C_MUTED,false))
	var back_button = _menur.Kit.button("Назад",Vector2(0,40))
	back_button.pressed.connect(_menur.back)
	vb.add_child(back_button)

static func _portrait_mark(_menur, icon: TextureRect, kind: String) -> void:
	var center = icon.size-Vector2(13,13)
	icon.draw_circle(center,12,Color("23170e"))
	icon.draw_circle(center,12,_menur.Kit.C_GOLD,false,1,true)
	preload("res://scripts/ui/actor_art.gd").chaos_marker(icon,center,6,kind,_menur.Kit.C_PAPER)

static func _turn_page(_menur, branch: int, relic: int) -> void:
	_menur._branch = branch
	_menur._relic = relic
	_menur._rebuild()

static func _branches(_menur, vb: VBoxContainer) -> void:
	_menur._title(vb,"Шесть ветвей")
	var tabs = HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(tabs)
	var names = _menur.Catalog.FACTIONS.keys()
	for i in names.size():
		var page = _menur.Kit.button(names[i],Vector2(0,34),i==_menur._branch)
		page.add_theme_font_size_override("font_size",14 if _menur._viewport_size().x<860 else 16)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.pressed.connect(_menur._turn_page.bind(i,0))
		tabs.add_child(page)

	var family: String = names[_menur._branch]
	var group: Array = _menur.Catalog.FACTIONS[family]
	var id: String = group[_menur._relic]
	var small = _menur._viewport_size().y < 595 or _menur._viewport_size().x<875
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = clampf(_menur._viewport_size().y-205,162,432)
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
	art.atlas = _menur.Scenes
	var region = _menur.Scenes.get_size()/Vector2(2,3)
	art.region = Rect2(Vector2(_menur._branch%2,floori(_menur._branch/2.0))*region,region).grow(-3)
	art.filter_clip = true
	var image = TextureRect.new()
	image.texture = art
	image.custom_minimum_size.y = 153 if small else 202
	image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	illustration.add_child(image)
	illustration.add_child(_menur.Kit.label(family,_menur.Kit.font_head(),20,_menur.Kit.C_GOLD))
	illustration.add_child(_menur.Kit.label(_menur.Lore.faction(family),_menur.Kit.font_body(),15 if small else 17,_menur.Kit.C_PAPER))

	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation",6 if small else 9)
	spread.add_child(page)
	var row = HBoxContainer.new()
	page.add_child(row)
	for i in group.size():
		var item = _menur.Kit.button("",Vector2(0,42),_menur._relic==i)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.icon = _menur.Towers.part(group[i])
		item.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.expand_icon = true
		item.tooltip_text = _menur.Catalog.TYPES[group[i]].name
		item.pressed.connect(_menur._turn_page.bind(_menur._branch,i))
		row.add_child(item)
	var model = _menur.Model.new(id,_menur._settings==null or _menur._settings.get_int("graphics","effects_level")>0)
	model.custom_minimum_size.y = 64 if small else 112
	model.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(model)
	var nameplate = _menur.Kit.label(_menur.Catalog.TYPES[id].name,_menur.Kit.font_head(),21,_menur.Kit.C_GOLD)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(nameplate)
	var entry: Array = _menur.Talents.DATA[id]
	page.add_child(_menur.Kit.label("%s   ·   %s" % [entry[0],_menur.Talents.hint(id)],_menur.Kit.font_body(),15 if small else 16,_menur.Kit.C_GOLD))
	page.add_child(_menur.Kit.label(entry[3],_menur.Kit.font_body(),15 if small else 16,_menur.Kit.C_PAPER))
	page.add_child(_menur.Kit.hrule(0))
	page.add_child(_menur.Kit.label(_menur.Lore.story(id),_menur.Kit.font_body(),15 if small else 17,_menur.Kit.C_PAPER))
	var leave = _menur.Kit.button("Назад",Vector2(0,40))
	leave.pressed.connect(_menur.back)
	vb.add_child(leave)
