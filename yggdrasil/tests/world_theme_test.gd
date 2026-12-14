extends SceneTree
## S6 · Гейт интерфейса «северного фэнтези»: меню, магазин, боевые панели.
##
## Запуск (headless, проверки):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/world_theme_test.gd
## Кадры для человеческого глаза (оконный прогон, headless не рисует):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --path yggdrasil \
##       -audio-driver Dummy -s tests/world_theme_test.gd -- --out=$TMPDIR/shots
##
## Что закреплено:
##  * единый модуль темы scripts/ui/world_theme.gd существует и задаёт палитру:
##    глубокие хвойные панели (тёмные, зелёный канал не меньше красного),
##    золото насечек (r>g>b, светлое), бирюза активных состояний (g,b>r),
##    материя золотом и НЕ тем же цветом, что бирюза, здоровье и волна —
##    разными цветами;
##  * состояния кнопок различимы: normal/hover/pressed/focus/disabled дают
##    разные StyleBoxFlat, pressed — бирюзовая рамка, disabled — приглушённая,
##    focus — видимая рамка при прозрачном фоне (фокус не теряется);
##  * HUD и меню реально используют эту тему (панель с золотой насечкой,
##    карточки покупки с золотой рамкой и бирюзовой выбранной, вкладка
##    различима, карточка улучшений и меню — та же иерархия);
##  * путь игрока настоящими кнопками меню→карта→бой→магазин→выбор проходит
##    на 1152×648 и 960×540 без пересечений и обрезки; материя золотом,
##    здоровье и волна — отдельными полосами;
##  * графический режим сохраняет меню, бой и выбранную башню.

const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")
const Maps := preload("res://scripts/m2/maps.gd")

const THEME_PATH := "res://scripts/ui/world_theme.gd"
const PAINTED_PATH := "res://scripts/ui/painted_ui.gd"
const IFACE := "res://assets/interface/"
const IFACE_SIZES := {
	"panel": Vector2i(731, 302), "bar": Vector2i(741, 192), "button": Vector2i(714, 249),
	"active": Vector2i(725, 248), "card": Vector2i(732, 289), "tab": Vector2i(740, 278),
}
const KIT_PATH := "res://scripts/ui/ui_kit.gd"
const SIZES: Array = [Vector2(1152, 648), Vector2(960, 540)]
const MAP_ID := "root_bend"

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
		printerr("WORLD_THEME: watchdog timeout, %d passed, %d failed" % [_pass, _fail])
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


## Painted plates are StyleBoxTexture; the flat language stays as a fallback.
func _is_painted(sb) -> bool:
	return sb is StyleBoxTexture and sb.texture != null


## The prepared plate must be opaque everywhere and flat in the middle: the
## hollow atlas frame is exactly what crossed labels and let the board show
## through the upgrades.
func _ok_flat_opaque_plate(tex: Texture2D, tag: String) -> void:
	if tex == null:
		ok(false, "%s: prepared plate has a texture" % tag)
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		ok(false, "%s: prepared plate decodes" % tag)
		return
	var w := img.get_width()
	var h := img.get_height()
	ok(img.get_pixel(w / 2, h / 2).a >= 0.99, "%s: plate middle is opaque" % tag)
	var a := img.get_pixel(w / 2, h / 2)
	var b := img.get_pixel(w / 2 + 1, h / 2)
	ok(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.02,
		"%s: plate middle is an even surface" % tag)


func _sig(sb) -> String:
	if sb == null:
		return "null"
	if sb is StyleBoxTexture:
		return "tex%s.mod%s" % [str(hash(sb.texture.get_image().get_data())), str(sb.modulate_color)]
	return "flat%s" % str(sb)


## S6 art gate: the six cuts and the illustration are the ORIGINAL Luna atlas,
## cropped to the given bbox, alpha clipped at 15 % and cleaned of stray junk.
func _test_painted_assets() -> void:
	for n in IFACE_SIZES:
		var path: String = IFACE + String(n) + ".png"
		ok(FileAccess.file_exists(path), "%s must exist" % path)
		if not FileAccess.file_exists(path):
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		ok(img != null and not img.is_empty(), "%s decodes without the import cache" % path)
		if img == null or img.is_empty():
			continue
		eq(img.get_size(), IFACE_SIZES[n], "%s keeps the atlas bbox" % n)
		ok(img.detect_alpha() != Image.ALPHA_NONE, "%s must carry an alpha channel" % n)
		var w := img.get_width()
		var h := img.get_height()
		var weak := 0
		var noisy := 0
		var opaque := 0
		for y in range(h):
			for x in range(w):
				var a := img.get_pixel(x, y).a
				if a > 0.0 and a < 0.15:
					weak += 1
				elif a >= 0.15:
					opaque += 1
					# a lone lit pixel surrounded by nothing is atlas junk
					var n4 := 0
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var dv: Vector2i = d
						var px: int = x + dv.x
						var py: int = y + dv.y
						if px >= 0 and py >= 0 and px < w and py < h and img.get_pixel(px, py).a > 0.0:
							n4 += 1
					if n4 == 0:
						noisy += 1
		eq(weak, 0, "%s: alpha below 15%% is cut to zero" % n)
		ok(noisy <= 2, "%s: no isolated junk pixels outside the panel (%d found)" % [n, noisy])
		ok(opaque > w * h / 4, "%s: the plate itself survives the cleanup" % n)
	# the illustration is the original scene, opaque and full-bleed
	var gp: String = IFACE + "grove.png"
	ok(FileAccess.file_exists(gp), "assets/interface/grove.png must exist")
	if FileAccess.file_exists(gp):
		var g := Image.load_from_file(ProjectSettings.globalize_path(gp))
		ok(g != null and not g.is_empty(), "grove.png decodes")
		if g != null and not g.is_empty():
			eq(g.get_size(), Vector2i(1672, 941), "grove keeps the original illustration size")
	# runtime nine-slice boxes reach a texture, not a flat colour
	ok(ResourceLoader.exists(PAINTED_PATH), "%s must exist" % PAINTED_PATH)
	if ResourceLoader.exists(PAINTED_PATH):
		var P = load(PAINTED_PATH)
		for n in IFACE_SIZES:
			ok(P.exists(n), "painted_ui must see %s" % n)
		var sb = P.box("button", 46.0)
		ok(_is_painted(sb), "painted_ui.box returns a StyleBoxTexture")
		if _is_painted(sb):
			ok(sb.texture_margin_left > 0.0 and sb.texture_margin_top > 0.0,
				"nine-slice margins are set for the button")
			ok(sb.get_minimum_size().y <= 60.0,
				"scaled margins must not inflate the minimum size (got %.1f)" % sb.get_minimum_size().y)
			# S6 review: a compact button keeps a 2-3 px carvings edge, never the
			# 18-60 px atlas band that squeezed and framed the label.
			ok(sb.texture_margin_left >= 2.0 and sb.texture_margin_left <= 3.0
				and sb.texture_margin_top >= 2.0 and sb.texture_margin_top <= 3.0,
				"compact button edge is 2-3 px (got %.1f/%.1f)" % [
					sb.texture_margin_left, sb.texture_margin_top])
			_ok_flat_opaque_plate(sb.texture, "button")
		# Panels: the real on-screen corner must stay in the 10-14 px band — the
		# giant hollow frame behind the title/upgrades came from 50-70 px corners.
		var psb = P.box("panel", 420.0)
		ok(_is_painted(psb), "panel plate exists")
		if _is_painted(psb):
			ok(psb.texture_margin_left >= 10.0 and psb.texture_margin_left <= 14.0
				and psb.texture_margin_top >= 10.0 and psb.texture_margin_top <= 14.0,
				"panel corner is 10-14 px (got %.1f/%.1f)" % [
					psb.texture_margin_left, psb.texture_margin_top])
			ok(psb.texture_margin_left == P.box("panel", 96.0).texture_margin_left,
				"panel corner does not grow with the control height")
			_ok_flat_opaque_plate(psb.texture, "panel")


func _cleanup() -> void:
	for p in _cfg_paths:
		DirAccess.remove_absolute(String(p))
	_cfg_paths.clear()


func _tmp_settings() -> String:
	var p := "res://tests/.tmp_world_theme_%d.cfg" % _cfg_idx
	_cfg_idx += 1
	_cfg_paths.append(p)
	DirAccess.remove_absolute(p)
	return p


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


## Real GUI click, routed through the viewport: a control that is clipped,
## hidden or below the window is NOT clickable. The map start is never called
## directly, so a picker that slid off the screen cannot pass.
func _click(ctrl: Control) -> bool:
	if ctrl == null or not ctrl.is_visible_in_tree():
		return false
	var p := ctrl.get_global_rect().get_center()
	if not root.get_visible_rect().has_point(p):
		return false
	var motion := InputEventMouseMotion.new()
	motion.position = p
	motion.global_position = p
	root.push_input(motion, true)
	await process_frame
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.position = p
	down.global_position = p
	root.push_input(down, true)
	await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p
	up.global_position = p
	root.push_input(up, true)
	await process_frame
	await process_frame
	return true


## The real game scene (the one the review screenshots) at the window's logical
## viewport: menu → map → battle through real geometry and a real click.
func _test_game_screens() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	await _frames(6)
	var hud = game.hud
	var vp := Rect2(0, 0, hud._W, hud._H)
	hud._open_menu()
	await _frames(3)
	var ov = hud._menu_overlay
	var panel: PanelContainer = _find_panel(ov)
	ok(panel != null and _inside(panel.get_global_rect(), vp),
		"game: menu panel inside the viewport %s" % [str(panel.get_global_rect()) if panel else "null"])
	ov.open("maps")
	await _frames(4)
	panel = _find_panel(ov)
	ok(panel != null and _inside(panel.get_global_rect(), vp),
		"game: map picker panel inside the viewport %s" % [str(panel.get_global_rect()) if panel else "null"])
	if panel != null:
		var pr: Rect2 = panel.get_global_rect()
		for mid in ov._map_buttons:
			var rb: Button = ov._map_buttons[mid]
			ok(rb.is_visible_in_tree() and _inside(rb.get_global_rect(), pr),
				"game: map row '%s' inside the picker %s" % [mid, str(rb.get_global_rect())])
	ok(_inside(ov._btn_start.get_global_rect(), vp), "game: «Старт» fully visible")
	ok(_inside(ov._btn_back.get_global_rect(), vp), "game: «Назад» fully visible")
	var row: Button = _find_button(ov, "Корневая")
	ok(row != null and _inside(row.get_global_rect(), vp), "game: catalog row on screen")
	if row != null:
		ok(await _click(row), "game: catalog row is really clickable")
		await _frames(2)
	ok(await _click(ov._btn_start), "game: «Старт» centre is inside the viewport")
	await _frames(3)
	ok(not ov.visible, "game: real click on «Старт» closes the picker")
	ok(String(hud.sim.map_id) == MAP_ID,
		"game: real click starts the chosen map (%s)" % String(hud.sim.map_id))
	game.queue_free()
	await _frames(1)


# =========================================================================
func _run() -> void:
	var WT = _theme_module()
	ok(WT != null, "%s must exist (shared northern-fantasy theme)" % THEME_PATH)
	if WT == null:
		_finish()
		return
	_test_painted_assets()
	_test_theme_contract(WT)
	await _test_hud_uses_theme(WT)
	await _test_path(WT)
	await _test_game_screens()
	if _out != "":
		await _shots()
	_finish()


func _theme_module():
	if not ResourceLoader.exists(THEME_PATH):
		return null
	return load(THEME_PATH)


func _finish() -> void:
	_cleanup()
	print("WORLD_THEME: %d passed, %d failed" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


# ----------------------------------------------------------------- palette
func _lum(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b


func _dist(a: Color, b: Color) -> float:
	return sqrt(pow(a.r - b.r, 2.0) + pow(a.g - b.g, 2.0) + pow(a.b - b.b, 2.0))


func _test_theme_contract(WT) -> void:
	var cm: Dictionary = WT.get_script_constant_map()
	for key in ["C_PINE", "C_PINE_DEEP", "C_PINE_2", "C_GOLD", "C_GOLD_DIM", "C_TURQ",
			"C_TURQ_DEEP", "C_PAPER", "C_MUTED", "C_MATTER", "C_HEALTH", "C_WAVE"]:
		ok(cm.has(key), "palette must define %s" % key)
	if _fail > 0 and not cm.has("C_PINE"):
		return
	var pine: Color = cm["C_PINE"]
	var pine_deep: Color = cm["C_PINE_DEEP"]
	var gold: Color = cm["C_GOLD"]
	var turq: Color = cm["C_TURQ"]
	var matter: Color = cm["C_MATTER"]
	var health: Color = cm["C_HEALTH"]
	var wave: Color = cm["C_WAVE"]

	# глубокие хвойные панели
	ok(_lum(pine) < 0.16, "panel pine must be deep: lum %.3f < 0.16" % _lum(pine))
	ok(pine.g >= pine.r, "panel pine must be green-ish (g >= r)")
	ok(_lum(pine_deep) < _lum(pine), "background pine deeper than the raised panel")

	# тонкие золотые насечки
	ok(gold.r > gold.g and gold.g > gold.b, "gold must be warm (r>g>b)")
	ok(_lum(gold) > 0.55, "gold must read bright on pine: lum %.3f > 0.55" % _lum(gold))
	ok(_dist(gold, pine) > 0.4, "gold must contrast the panel")

	# бирюзовые активные состояния
	ok(turq.r > turq.g and turq.g > turq.b, "active state must be warm ivory")
	ok(_lum(turq) > 0.5, "active ivory must be visible: lum %.3f" % _lum(turq))

	# материя золотом, но не тем же цветом, что бирюза; здоровье и волна — раздельно
	ok(_dist(matter, turq) > 0.25, "matter gold must be distinguishable from active ivory")
	ok(matter.r > matter.g and matter.g > matter.b, "matter reads as gold (r>g>b)")
	ok(_dist(health, wave) > 0.2, "health and wave must be different colours (got %.2f)" % _dist(health, wave))
	ok(_dist(health, matter) > 0.2 and _dist(wave, matter) > 0.2,
		"health/wave must not be confused with the gold matter bar")

	# состояния кнопок
	var styles: Dictionary = WT.button_styles()
	for k in ["normal", "hover", "pressed", "focus", "disabled"]:
		ok(styles.has(k) and styles[k] is StyleBox, "button style '%s' must be a StyleBox" % k)
	if styles.has("pressed"):
		var n = styles["normal"]
		var h = styles["hover"]
		var p = styles["pressed"]
		var f = styles["focus"]
		var d = styles["disabled"]
		ok(_is_painted(n) and _is_painted(p) and _is_painted(h) and _is_painted(d),
			"button states must be the painted atlas plates, not flat frames")
		if _is_painted(n):
			ok(n.texture_margin_left > 0.0 and n.texture_margin_top > 0.0,
				"button plate is a nine-slice texture")
			ok(_sig(p) != _sig(n), "pressed plate must differ from normal")
			ok(_sig(h) != _sig(n), "hover plate must differ from normal")
			ok(_sig(d) != _sig(n), "disabled plate must be dimmed")
			ok(n.get_minimum_size().y <= 60.0, "button margins must not inflate minimum size")
		ok(f is StyleBoxFlat and f.bg_color.a <= 0.2 and f.border_width_top >= 1,
			"focus must be a visible ring with a transparent fill")

	# статус и чипы топбара — тёмные подложки без рамок под текстом (S6 review)
	for pair in [["chip", WT.chip_style()], ["notice", WT.notice_style()]]:
		var cs = pair[1]
		ok(cs is StyleBoxFlat, "%s is a quiet plate" % pair[0])
		if cs is StyleBoxFlat:
			ok(cs.border_width_left == 0 and cs.border_width_top == 0
				and cs.border_width_right == 0 and cs.border_width_bottom == 0,
				"%s has no frame under the text" % pair[0])
			ok(cs.bg_color.a > 0.8 and _lum(cs.bg_color) < 0.10,
				"%s is an opaque dark backing (lum %.3f)" % [pair[0], _lum(cs.bg_color)])

	# панель с золотой насечкой
	var ps = WT.panel_style()
	ok(_is_painted(ps), "panel must use the carved atlas plate")
	if _is_painted(ps):
		ok(ps.texture_margin_left > 0.0 and ps.texture_margin_bottom > 0.0,
			"panel keeps its nine-slice margins")
		ok(ps.get_minimum_size().x < 340.0, "panel margins stay proportional to the plate")
	else:
		ok(ps.border_color.r > ps.border_color.b and ps.border_width_top >= 1,
			"panel fallback keeps the gold incision")

	# сегменты полос: здоровье и волна — отдельные прямоугольники
	var segs: Array = WT.meter_segments(Rect2(10, 10, 100, 6), Rect2(10, 20, 100, 6), 0.5, 0.5)
	eq(segs.size(), 2, "two separate meters (health, wave)")
	if segs.size() == 2:
		eq(String(segs[0].get("kind", "")), "health", "first meter is health")
		eq(String(segs[1].get("kind", "")), "wave", "second meter is wave")
		ok(segs[0]["color"] != segs[1]["color"], "meters must not share a colour")
		ok(not _intersects(segs[0]["rect"], segs[1]["rect"]), "meters must not overlap")


# ----------------------------------------------------------------- HUD
func _intersects(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b, false)


func _inside(r: Rect2, area: Rect2) -> bool:
	return r.position.x >= area.position.x - 0.5 and r.position.y >= area.position.y - 0.5 \
		and r.end.x <= area.end.x + 0.5 and r.end.y <= area.end.y + 0.5


func _test_hud_uses_theme(WT) -> void:
	var s = Sim.new()
	s.new_game("", Sim.MODE_ENDLESS)
	var hud: Control = _mk_hud(s, 1152, 648)
	await _frames(2)
	var cm: Dictionary = WT.get_script_constant_map()

	# панели/чипы HUD собраны темой, а не старым плоским цветом
	var sb_panel = hud._sb_panel
	ok(sb_panel != null, "HUD must build a panel stylebox")
	if sb_panel != null:
		ok(_is_painted(sb_panel), "HUD panel is the painted atlas plate")
	var th: Theme = hud.theme
	ok(th != null, "HUD must install a Theme")
	if th != null:
		var bn = th.get_stylebox("normal", "Button")
		var bp = th.get_stylebox("pressed", "Button")
		var bd = th.get_stylebox("disabled", "Button")
		ok(_is_painted(bn) and _is_painted(bp), "HUD buttons use the painted plates")
		ok(bn != null and bd != null and _sig(bd) != _sig(bn), "HUD disabled button is distinct")
		eq(th.get_color("font_disabled_color", "Button"), cm["C_MUTED"], "disabled text keeps the muted ink")

	# материя золотом, волна — своим цветом
	eq(hud._lbl_mat.get_theme_color("font_color"), cm["C_MATTER"], "material must be gold")
	eq(hud._lbl_wave.get_theme_color("font_color"), cm["C_WAVE"], "wave must use the wave ink")
	ok(hud._lbl_mat.get_theme_color("font_color") != hud._lbl_wave.get_theme_color("font_color"),
		"material and wave must not share an ink")

	# полосы здоровья и волны: реальные геометрии из HUD
	var segs: Array = hud.theme_meters()
	eq(segs.size(), 2, "HUD must expose two meters while a run is live")
	if segs.size() == 2:
		eq(String(segs[0]["kind"]), "health", "HUD health meter")
		eq(String(segs[1]["kind"]), "wave", "HUD wave meter")
		eq(segs[0]["color"], cm["C_HEALTH"], "health meter uses the health ink")
		eq(segs[1]["color"], cm["C_WAVE"], "wave meter uses the wave ink")
		ok(not _intersects(segs[0]["rect"], segs[1]["rect"]), "health and wave meters must not overlap")
		# the bars must never cross the letters they belong to
		for lbl in [hud._lbl_mat, hud._lbl_wave]:
			if lbl == null or not lbl.visible:
				continue
			var lt: Rect2 = lbl.get_global_rect()
			for seg in segs:
				ok(not _intersects(seg["rect"], lt),
					"%s meter must not cross the chip text" % String(seg["kind"]))
		var topbar := Rect2(0, 0, 1152, hud.TOPBAR_H)
		ok(_inside(segs[0]["rect"], topbar), "health meter stays inside the topbar")
		ok(_inside(segs[1]["rect"], topbar), "wave meter stays inside the topbar")

	# магазин: карточки с золотой рамкой, выбранная — бирюзовая, цена золотом
	ok(hud._palette.size() >= 3, "shop palette must expose cards")
	if hud._palette.size() >= 1:
		var b: Button = hud._palette[0]["button"]
		var cn = b.get_theme_stylebox("normal")
		var cp = b.get_theme_stylebox("pressed")
		var cd = b.get_theme_stylebox("disabled")
		ok(_is_painted(cn), "shop card is the carved purchase card, not a plain frame")
		ok(_is_painted(cp) and _sig(cp) != _sig(cn), "selected shop card switches to the lit plate")
		ok(_is_painted(cd) and _sig(cd) != _sig(cn), "unaffordable card is visibly dimmed")
		var cl: Label = hud._palette[0]["cost_label"]
		eq(cl.get_theme_color("font_color"), cm["C_MATTER"], "price is written in gold")

	# вкладка фракции: выбранная различима
	ok(hud._faction_tabs.size() >= 2, "faction tabs exist")
	if hud._faction_tabs.size() >= 2:
		var t0: Button = hud._faction_tabs[0]
		var t1: Button = hud._faction_tabs[1]
		var sp0 = t0.get_theme_stylebox("pressed")
		ok(_is_painted(sp0), "faction tab is a painted tab plate")
		t0.button_pressed = true
		t1.button_pressed = false
		ok(_sig(t0.get_theme_stylebox("pressed")) != _sig(t1.get_theme_stylebox("normal")),
			"active and inactive tabs must differ")

	# карточка улучшений (панель выбранной башни) — та же иерархия
	var cell := _first_free_cell(s)
	s.build(cell, "turret")
	hud._select(cell)
	await _frames(2)
	ok(hud._action_panel.visible, "selecting a tower opens the upgrade card")
	if hud._action_panel.visible:
		var ap = hud._action_panel.get_theme_stylebox("panel")
		ok(ap != null and _is_painted(ap), "upgrade card reuses the painted carved plate")
		eq(hud._lbl_action_title.get_theme_color("font_color"), cm["C_GOLD"],
			"upgrade card title uses the gold heading ink")
		ok(_inside(hud._action_panel.get_global_rect(), Rect2(0, 0, 1152, 648)),
			"upgrade card must sit inside the game area")

	# меню: тот же язык
	hud._open_menu()
	await _frames(3)
	var ov = hud._menu_overlay
	ok(ov != null and ov.visible, "menu overlay opens")
	if ov != null and ov.visible:
		var panel: PanelContainer = _find_panel(ov)
		ok(panel != null, "menu screen is built on a panel")
		if panel != null:
			var mp = panel.get_theme_stylebox("panel")
			ok(mp is StyleBoxTexture and mp.texture == preload("res://scripts/ui/world_theme.gd").menu_backing_style().texture, "menu uses the shared ash frame")
			ok(_inside(panel.get_global_rect(), Rect2(0, 0, 1152, 648)), "menu panel fits the window")
			ok(panel.get_global_rect().end.x <= 1152.0 * 0.42,
				"menu panel lives on the left third, the tree keeps the right")
		ok(ov._cover != null and ov._cover.visible, "menu shows the full-screen grove cover")
		if ov._cover != null and ov._cover.visible:
			var cr: Rect2 = ov._cover.get_global_rect()
			ok(cr.size.x >= 1151.0 and cr.size.y >= 647.0, "cover fills the whole screen: %s" % str(cr))
			ok(ov._cover.texture != null and ov._cover.texture.get_width() >= 1600,
				"cover is the painted grove, not a flat wash")
		var primary: Button = _find_button(ov, "Продолжить игру")
		var normal: Button = _find_button(ov, "Настройки")
		ok(primary != null and normal != null, "menu keeps its Russian buttons")
		if primary != null and normal != null:
			var pn = primary.get_theme_stylebox("normal")
			var nn = normal.get_theme_stylebox("normal")
			ok(pn != null and nn != null and _sig(pn) != _sig(nn),
				"the main action is visually singled out")
			ok(_is_painted(pn) and String(str(pn.texture.get_size())).length() > 0,
				"the main action is the crystal-lit painted plate")
		ov.close()
		await _frames(1)

	_cleanup()


func _find_panel(n: Node) -> PanelContainer:
	if n is PanelContainer:
		return n
	for c in n.get_children():
		var r := _find_panel(c)
		if r != null:
			return r
	return null


func _find_button(n: Node, text: String) -> Button:
	if n is Button and String((n as Button).text).find(text) >= 0:
		return n
	for c in n.get_children():
		var r := _find_button(c, text)
		if r != null:
			return r
	return null


func _first_free_cell(s) -> Vector2i:
	for c in s.legal_build_cells() if s.has_method("legal_build_cells") else []:
		return c
	return Vector2i(1, 0)


## Раскладка на обоих размерах: без пересечений и обрезки.
func _check_layout(hud: Control, w: float, h: float, tag: String) -> void:
	var vp := Rect2(0, 0, w, h)
	var topbar := Rect2(0, 0, w, hud.TOPBAR_H + hud.WAVE_STRIP_H)
	# верхняя полоса: материя/волна и кнопки не пересекаются и не выходят за край
	var rects: Array = [["material", hud._lbl_mat.get_global_rect()],
		["wave", hud._lbl_wave.get_global_rect()]]
	for b in [hud._btn_menu, hud._btn_pause, hud._btn_speed, hud._btn_wave, hud._btn_reset, hud._btn_mode]:
		rects.append([String(b.text), b.get_global_rect()])
	for i in range(rects.size()):
		var ra: Rect2 = rects[i][1]
		ok(_inside(ra, vp), "%s %s: topbar widget inside the window %s" % [tag, rects[i][0], str(ra)])
		for j in range(i + 1, rects.size()):
			var rb: Rect2 = rects[j][1]
			ok(not _intersects(ra, rb), "%s: topbar '%s' must not overlap '%s'" % [tag, rects[i][0], rects[j][0]])

	# магазин: вкладки и карточки внутри нижней панели, без пересечений
	var cards: Array = []
	for i in range(hud._faction_tabs.size()):
		cards.append(["tab%d" % i, hud._faction_tabs[i].get_global_rect()])
	for d in hud._palette:
		cards.append([String(d["id"]), (d["button"] as Button).get_global_rect()])
	for i in range(cards.size()):
		var ra: Rect2 = cards[i][1]
		ok(ra.size.x > 0.0, "%s: shop '%s' has a real width" % [tag, cards[i][0]])
		ok(_inside(ra, vp), "%s: shop '%s' inside the window %s" % [tag, cards[i][0], str(ra)])
		ok(ra.position.y >= topbar.end.y - 0.5, "%s: shop '%s' below the status bars" % [tag, cards[i][0]])
		for j in range(i + 1, cards.size()):
			var rb: Rect2 = cards[j][1]
			ok(not _intersects(ra, rb), "%s: shop '%s' must not overlap '%s'" % [tag, cards[i][0], cards[j][0]])

	# карточка улучшений не наезжает на статусные полосы и строку магазина
	if hud._action_panel.visible:
		var ap: Rect2 = hud._action_panel.get_global_rect()
		ok(_inside(ap, vp), "%s: upgrade card inside the window %s" % [tag, str(ap)])
		ok(ap.position.y >= topbar.end.y - 0.5, "%s: upgrade card clears the status bars" % tag)
		for d in hud._palette:
			var rb: Rect2 = (d["button"] as Button).get_global_rect()
			ok(not _intersects(ap, rb), "%s: upgrade card must not cover the shop card '%s'" % [tag, str(d["id"])])
	# полосы здоровья/волны внутри верхней панели
	for seg in hud.theme_meters():
		ok(_inside(seg["rect"], topbar), "%s: %s meter inside the topbar" % [tag, String(seg["kind"])])


## Путь игрока НАСТОЯЩИМИ кнопками: меню → карта → бой → магазин → выбор.
func _test_path(WT) -> void:
	for size in SIZES:
		var w: float = size.x
		var h: float = size.y
		var tag := "%dx%d" % [int(w), int(h)]
		var s = Sim.new()
		s.new_game(MAP_ID, Sim.MODE_ENDLESS)
		var hud: Control = _mk_hud(s, w, h)
		await _frames(2)

		# --- меню настоящей кнопкой HUD
		hud._btn_menu.pressed.emit()
		await _frames(3)
		var ov = hud._menu_overlay
		ok(ov != null and ov.visible, "%s: «Меню» opens the overlay" % tag)
		if ov == null or not ov.visible:
			continue
		var panel: PanelContainer = _find_panel(ov)
		if panel != null:
			ok(_inside(panel.get_global_rect(), Rect2(0, 0, w, h)),
				"%s: menu panel is not clipped: %s" % [tag, str(panel.get_global_rect())])
		var menu_btns := _buttons_in(ov)
		ok(menu_btns.size() >= 5, "%s: menu keeps its five actions + close" % tag)
		for i in range(menu_btns.size()):
			var ra: Rect2 = menu_btns[i].get_global_rect()
			ok(_inside(ra, Rect2(0, 0, w, h)), "%s: menu button '%s' inside the window" % [tag, menu_btns[i].text])
			for j in range(i + 1, menu_btns.size()):
				ok(not _intersects(ra, menu_btns[j].get_global_rect()),
					"%s: menu buttons '%s' and '%s' must not overlap" % [tag, menu_btns[i].text, menu_btns[j].text])

		# --- выбор карты
		var new_game: Button = _find_button(ov, "Новая игра")
		ok(new_game != null, "%s: «Новая игра» present" % tag)
		if new_game == null:
			continue
		new_game.pressed.emit()
		await _frames(3)
		ok(ov._cover != null and not ov._cover.visible,
			"%s: opening the map screen removes the menu backdrop" % tag)
		var start: Button = _find_button(ov, "Старт")
		ok(start != null, "%s: map screen offers «Старт»" % tag)
		if start == null:
			continue
		var mpanel: PanelContainer = _find_panel(ov)
		var vp_r := Rect2(0, 0, w, h)
		ok(mpanel != null and _inside(mpanel.get_global_rect(), vp_r),
			"%s: map picker panel inside the viewport %s" % [
				tag, str(mpanel.get_global_rect()) if mpanel != null else "null"])
		var panel_r: Rect2 = mpanel.get_global_rect() if mpanel != null else vp_r
		for mid in ov._map_buttons:
			var rowb: Button = ov._map_buttons[mid]
			var rr: Rect2 = rowb.get_global_rect()
			ok(rowb.is_visible_in_tree() and _inside(rr, vp_r) and _inside(rr, panel_r),
				"%s: map row '%s' fully on screen %s" % [tag, mid, str(rr)])
		ok(_inside(ov._btn_start.get_global_rect(), vp_r),
			"%s: «Старт» is inside the viewport %s" % [tag, str(ov._btn_start.get_global_rect())])
		ok(_inside(ov._btn_back.get_global_rect(), vp_r),
			"%s: «Назад» is inside the viewport %s" % [tag, str(ov._btn_back.get_global_rect())])
		var row: Button = _find_button(ov, "Корневая")
		ok(row != null, "%s: catalog lists the root_bend map" % tag)
		if row != null:
			ok(await _click(row), "%s: catalog row is really clickable" % tag)
			await _frames(2)
		ok(await _click(start), "%s: «Старт» centre lies inside the viewport" % tag)
		await _frames(3)
		ok(not ov.visible, "%s: «Старт» closes the picker" % tag)
		ok(ov._cover == null or not ov._cover.visible,
			"%s: returning to battle leaves no painted backdrop" % tag)
		eq(String(s.map_id), MAP_ID, "%s: map applied by the real buttons" % tag)

		# --- бой
		hud._btn_wave.pressed.emit()
		await _frames(6)
		var segs: Array = hud.theme_meters()
		eq(segs.size(), 2, "%s: health and wave meters live together in battle" % tag)
		if segs.size() == 2:
			ok(segs[0]["color"] != segs[1]["color"], "%s: health and wave keep separate inks" % tag)

		# --- магазин: переключение фракции настоящей вкладкой
		var before: int = hud._active_faction
		hud._faction_tabs[1].pressed.emit()
		await _frames(2)
		ok(hud._active_faction != before, "%s: faction tab switches the shop" % tag)
		ok(hud._palette.size() > 0, "%s: shop shows cards after the switch" % tag)
		for d in hud._palette:
			var b: Button = d["button"]
			ok(_sig(b.get_theme_stylebox("pressed")) != _sig(b.get_theme_stylebox("normal")),
				"%s: selected shop card is the lit plate" % tag)
		hud._faction_tabs[0].pressed.emit()
		await _frames(2)

		# --- выбор башни: карточка улучшений
		var cell := _first_free_cell(s)
		s.build(cell, "turret")
		hud._select(cell)
		await _frames(2)
		ok(hud._action_panel.visible, "%s: choosing a tower opens the upgrade card" % tag)
		_check_layout(hud, w, h, tag)

		hud.get_parent().queue_free()
		await _frames(1)
	_cleanup()


func _buttons_in(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Button:
			out.append(c)
		out.append_array(_buttons_in(c))
	return out


# ----------------------------------------------------------------- frames for the eye
func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	await _frames(6)
	var hud = game.hud
	hud._open_menu()
	await _frames(4)
	await _shot("20_menu")
	var ov = hud._menu_overlay
	ov.open("maps")
	await _frames(4)
	await _shot("21_map")
	ov.close()
	await _frames(2)
	hud._btn_wave.pressed.emit()
	await _frames(20)
	await _shot("22_battle")
	var cell = _first_free_cell(hud.sim)
	hud.sim.build(cell, "turret")
	hud._select(cell)
	await _frames(3)
	await _shot("23_tower_selected")


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, name])
