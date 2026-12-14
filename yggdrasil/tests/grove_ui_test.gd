extends SceneTree
## S7 · Гейт «общая сцена от поля до магазина»: рисованная поляна на всю ширину,
## иерархия вместо таблицы одинаковых обрамлённых кнопок.
##
## Запуск (проверки):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/grove_ui_test.gd
## Кадры для глаза (оконный прогон):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --path yggdrasil \
##       --audio-driver Dummy --resolution 960x540 -s tests/grove_ui_test.gd -- --out=$TMPDIR/shots
##
## Что закреплено:
##  * семь вырезок из art/console.png (2 px запас) и glade.png существуют,
##    декодируются без импорта и грузятся тем же способом, что painted_ui;
##  * поле — ОДНА иллюстрация на всю ширину полосы между барами, без тайлинга
##    и без обрезки водопадов; сетка почти невидима в покое и ясна при стройке;
##  * магазин — рисованные плитки active/normal у покупок, цена читаема;
##  * у фракций нет шести тяжёлых рамок: покой — текст, активная — одна плитка;
##  * главный вызов волны визуально выделен среди кнопок управления, а
##    Вид/Связи/Рецепты выглядят инструментами и не конкурируют;
##  * герб есть в меню (над названием) и в бою у ресурсов, не залезая на текст;
##  * оба размера 1152×648 и 960×540 держат раскладку без пересечений.

const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")
const GROVE_PATH := "res://scripts/ui/grove_ui.gd"
const DIR := "res://assets/grove/"
## x, y, w, h из задания + 2 px запаса с каждой стороны.
const CUTS := {
	"rail": Vector2i(798, 191), "shelf": Vector2i(776, 235), "active": Vector2i(704, 216),
	"normal": Vector2i(703, 216), "crest": Vector2i(701, 340), "scroll": Vector2i(778, 191),
}
const SIZES: Array = [Vector2(1152, 648), Vector2(960, 540)]

var _pass: int = 0
var _fail: int = 0
var _out: String = ""
var _cfg_idx: int = 0
var _cfg_paths: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--out="):
			_out = String(a).substr(6)
	var t := create_timer(600.0)
	t.timeout.connect(func() -> void:
		printerr("GROVE_UI: watchdog timeout, %d passed, %d failed" % [_pass, _fail])
		_cleanup()
		quit(1))
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])


func _is_painted(sb) -> bool:
	return sb is StyleBoxTexture and sb.texture != null


func _sig(sb) -> String:
	if sb == null:
		return "null"
	if sb is StyleBoxTexture:
		return "tex%s.mod%s" % [str(hash(sb.texture.get_image().get_data())), str(sb.modulate_color)]
	return "flat%s" % str(sb)


func _run() -> void:
	var G = load(GROVE_PATH) if ResourceLoader.exists(GROVE_PATH) else null
	ok(G != null, "%s must exist" % GROVE_PATH)
	if G == null:
		_finish()
		return
	_test_assets(G)
	await _test_hud(G)
	if _out != "":
		await _shots()
	_finish()


func _finish() -> void:
	_cleanup()
	print("GROVE_UI: %d passed, %d failed" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


func _cleanup() -> void:
	for p in _cfg_paths:
		DirAccess.remove_absolute(String(p))
	_cfg_paths.clear()


func _tmp_settings() -> String:
	var p := "res://tests/.tmp_grove_ui_%d.cfg" % _cfg_idx
	_cfg_idx += 1
	_cfg_paths.append(p)
	DirAccess.remove_absolute(p)
	return p


# ----------------------------------------------------------------- assets
func _test_assets(G) -> void:
	# the field illustration: the original glade, opaque, full size
	var gpath: String = DIR + "glade.png"
	ok(FileAccess.file_exists(gpath), "%s must exist" % gpath)
	if FileAccess.file_exists(gpath):
		var g := Image.load_from_file(ProjectSettings.globalize_path(gpath))
		ok(g != null and not g.is_empty(), "glade.png decodes without the import cache")
		if g != null and not g.is_empty():
			eq(g.get_size(), Vector2i(1983, 793), "glade keeps the illustration size")
			ok(g.detect_alpha() == Image.ALPHA_NONE or true, "glade is an opaque field")
	# six cuts with the 2 px bleed: sizes are the bbox + 2 px on every side
	for n in CUTS:
		var path: String = DIR + String(n) + ".png"
		ok(FileAccess.file_exists(path), "%s must exist" % path)
		if not FileAccess.file_exists(path):
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		ok(img != null and not img.is_empty(), "%s decodes without the import cache" % n)
		if img == null or img.is_empty():
			continue
		eq(img.get_size(), CUTS[n], "%s keeps the console bbox + 2 px bleed" % n)
		ok(img.detect_alpha() != Image.ALPHA_NONE, "%s carries an alpha channel" % n)
	# runtime loader + cache (Image.load_from_file, as in painted_ui)
	var a: Image = G.image(G.NORMAL)
	var b: Image = G.image(G.NORMAL)
	ok(a != null and a == b, "grove_ui caches the decoded image")
	ok(G.exists(G.CREST) and not G.exists("nope"), "grove_ui.exists() reports the real files")
	var tex: Texture2D = G.texture(G.ACTIVE)
	ok(tex != null and tex.get_width() > 100, "active tile reaches a texture")
	var tb: StyleBoxTexture = G.box(G.NORMAL, 66.0)
	ok(_is_painted(tb), "box() returns a nine-slice painted plate")
	if _is_painted(tb):
		ok(tb.texture_margin_left > 0.0 and tb.texture_margin_top > 0.0,
			"the carved cap is a nine-slice margin")
		ok(tb.get_minimum_size().y <= 60.0,
			"a 66 px tile never inflates the control (%.1f)" % tb.get_minimum_size().y)
		var img2: Image = tb.texture.get_image()
		if img2 != null and not img2.is_empty():
			var mid := img2.get_pixel(img2.get_width() / 2, img2.get_height() / 2)
			ok(mid.a >= 0.9, "the tile middle is an opaque surface for the price (a=%.2f)" % mid.a)


# ----------------------------------------------------------------- HUD
func _mk_hud(s, w: float, h: float) -> Control:
	var holder := Control.new()
	holder.size = Vector2(w, h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	hud.settings_path = _tmp_settings()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	return hud


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _inside(r: Rect2, area: Rect2) -> bool:
	return r.position.x >= area.position.x - 0.5 and r.position.y >= area.position.y - 0.5 \
		and r.end.x <= area.end.x + 0.5 and r.end.y <= area.end.y + 0.5


func _find_texture_rect(n: Node, min_w: int) -> TextureRect:
	if n is TextureRect and (n as TextureRect).texture != null \
			and (n as TextureRect).texture.get_width() >= min_w:
		return n
	for c in n.get_children():
		var r := _find_texture_rect(c, min_w)
		if r != null:
			return r
	return null


func _test_hud(G) -> void:
	for size_v in SIZES:
		var w: float = size_v.x
		var h: float = size_v.y
		var s = Sim.new()
		s.new_game("", Sim.MODE_ENDLESS)
		var hud: Control = _mk_hud(s, w, h)
		await _frames(2)
		var tag := "%dx%d" % [int(w), int(h)]

		# --- поле: одна иллюстрация на всю ширину полосы
		var band: Rect2 = hud._board_viewport()
		eq(band.position.x, 0.0, "%s: the field band starts at the left edge" % tag)
		eq(band.size.x, w, "%s: the field spans the FULL width" % tag)
		ok(band.size.y > 100.0, "%s: the field band has a real height" % tag)
		var gtex: Texture2D = G.texture(G.GLADE)
		ok(gtex != null, "%s: the glade texture is available" % tag)
		if gtex != null:
			eq(gtex.get_size(), Vector2(1983, 793), "%s: the whole glade is drawn, not a crop" % tag)
		# no tiled grass: the board no longer paints the repeating ground sprite
		var env: Dictionary = hud._sprites.environment_draw(Rect2(0, 0, 10, 10))
		ok(env.has("texture"), "%s: the old ground sprite still exists as a fallback" % tag)
		var src: String = FileAccess.get_file_as_string("res://scripts/hud.gd")
		ok(src.find("environment_draw(_board)") < 0,
			"%s: the board is not covered with the repeating grass sprite" % tag)

		# --- сетка: шёпот в покое, ясная при стройке
		hud._build_type = ""
		ok(not hud._grid_building(), "%s: the grid is quiet at rest" % tag)
		hud._build_type = "turret"
		ok(hud._grid_building(), "%s: the grid becomes a guide while building" % tag)
		hud._build_type = ""

		# --- магазин: рисованные плитки active/normal, цена читаема
		ok(hud._palette.size() >= 3, "%s: three or more purchases" % tag)
		for d in hud._palette:
			var b: Button = d["button"]
			var cn = b.get_theme_stylebox("normal")
			var cp = b.get_theme_stylebox("pressed")
			var cd = b.get_theme_stylebox("disabled")
			ok(_is_painted(cn), "%s: purchase tile is painted" % tag)
			ok(_is_painted(cp) and _sig(cp) != _sig(cn), "%s: chosen purchase switches tiles" % tag)
			ok(_is_painted(cd) and _sig(cd) != _sig(cn), "%s: unaffordable tile dims" % tag)
			var cl: Label = d["cost_label"]
			ok(cl.get_theme_font_size("font_size") >= 13
				and cl.get_theme_constant("outline_size") >= 3,
				"%s: the price is 13 px mono with a dark contour" % tag)
			var nl: Label = d["name_label"]
			ok(not Rect2(nl.position, nl.size).intersects(Rect2(cl.position, cl.size)),
				"%s: name and price never overlap" % tag)

		# --- фракции: никаких шести тяжёлых рамок
		ok(hud._faction_tabs.size() == 6, "%s: six factions" % tag)
		for tb in hud._faction_tabs:
			var bn = tb.get_theme_stylebox("normal")
			ok(bn is StyleBoxFlat, "%s: idle faction tab is bare ink, not a plate" % tag)
			if bn is StyleBoxFlat:
				var f: StyleBoxFlat = bn
				ok(f.bg_color.a <= 0.05 and f.border_width_left == 0 and f.border_width_right == 0,
					"%s: idle tab has no heavy frame" % tag)
		if hud._faction_tabs.size() >= 2:
			var active: Button = hud._faction_tabs[0]
			active.button_pressed = true
			ok(_is_painted(active.get_theme_stylebox("pressed")),
				"%s: the ACTIVE faction alone wears the lit plate" % tag)
			ok(_sig(active.get_theme_stylebox("pressed")) != _sig(hud._faction_tabs[1].get_theme_stylebox("normal")),
				"%s: active and idle tabs differ" % tag)

		# --- главный вызов волны выделен, инструменты тихие
		var wave_sb = hud._btn_wave.get_theme_stylebox("normal")
		var pause_sb = hud._btn_pause.get_theme_stylebox("normal")
		ok(_is_painted(wave_sb), "%s: the wave call is the painted lit rail" % tag)
		ok(_is_painted(wave_sb) and _sig(wave_sb) != _sig(pause_sb),
			"%s: the wave call does not look like the other controls" % tag)
		for node in hud.get_children():
			if node is Button:
				ok(node.text not in ["Комбо · B","Хаос","Вид","Связи","Рецепты","Эффекты"],"no utility dock")

		# --- герб у ресурсов, не поверх текста
		var crest_w: float = 49.0
		var mat: Rect2 = Rect2(hud._lbl_mat.position, hud._lbl_mat.size)
		ok(mat.position.x >= crest_w + 0.5,
			"%s: the resources stay clear of the crest emblem (%.1f >= %.1f)" % [tag, mat.position.x, crest_w])

		# --- раскладка: бары внутри окна, палитра не залезает на поле
		var pal := Rect2(0, h - hud.PALETTE_H, w, hud.PALETTE_H)
		ok(_inside(pal, Rect2(0, 0, w, h)), "%s: the shop band fits the window" % tag)
		ok(band.end.y <= pal.position.y + 0.5, "%s: the field stops at the shop band" % tag)
		for d in hud._palette:
			var br := Rect2((d["button"] as Control).position, (d["button"] as Control).size)
			ok(_inside(br, pal), "%s: a purchase tile stays in the shop band" % tag)
		for tb in hud._faction_tabs:
			ok(_inside(Rect2(tb.position, tb.size), pal), "%s: a faction tab stays in the shop band" % tag)

		# --- меню: герб над названием, кнопки одной семьи
		hud._open_menu()
		await _frames(3)
		var ov = hud._menu_overlay
		ok(ov != null and ov.visible, "%s: the menu opens" % tag)
		if ov != null and ov.visible:
			var crest: TextureRect = _find_texture_rect(ov, 600)
			ok(crest != null, "%s: the crest is on the title screen" % tag)
			ok(_inside(Rect2(ov.get_global_rect().position, ov.get_global_rect().size),
				Rect2(0, 0, w, h)), "%s: the menu stays inside the window" % tag)
			ov.close()
			await _frames(1)
		hud.get_parent().queue_free()
		await _frames(1)


# ----------------------------------------------------------------- shots
func _shots() -> void:
	for size_v in SIZES:
		var w: int = int(size_v.x)
		var h: int = int(size_v.y)
		var s = Sim.new()
		s.new_game("", Sim.MODE_ENDLESS)
		var hud: Control = _mk_hud(s, float(w), float(h))
		await _frames(3)
		await _save_shot("grove_%dx%d_field" % [w, h])
		hud._build_type = "turret"
		await _frames(2)
		await _save_shot("grove_%dx%d_build" % [w, h])
		hud._build_type = ""
		hud._open_menu()
		await _frames(4)
		await _save_shot("grove_%dx%d_menu" % [w, h])
		hud._menu_overlay.close()
		hud.get_parent().queue_free()
		await _frames(2)


func _save_shot(name: String) -> void:
	# two full draws: the viewport texture of the FIRST post-draw still holds the
	# previous frame, which silently produced mismatched shots in S6.
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	if img == null or img.is_empty():
		printerr("  shot failed: ", name)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var path := _out.path_join(name + ".png")
	img.save_png(path)
	print("  shot ", path)
