extends SceneTree
## HUD: what a CONNECTED modifier actually adds to its host (scripts/hud.gd).
## Run from the repo root:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/link_hud_test.gd
##
## The panel of a selected tower used to name its links only («Связи: Яд, Холод»),
## so a player could not tell what the link DOES. This gate pins the effect
## captions (poison / cold / expander / fire / electric, plus link and curse),
## checks they are not a copy of the catalogue blurb, that detaching a modifier
## drops its bonus from the host panel at once, and that the panel — with two
## links — still fits the play band with every control reachable at 1152×648 and
## 960×540. A minimal mock sim keeps the legacy/mock surface safe.

const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")

var _pass: int = 0
var _fail: int = 0
var _tmp_idx: int = 0
var _tmp_paths: Array = []

func _initialize() -> void:
	call_deferred("_run")

func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func _tmp_settings() -> String:
	var p := "res://tests/.tmp_link_hud_%d.cfg" % _tmp_idx
	_tmp_idx += 1
	_tmp_paths.append(p)
	DirAccess.remove_absolute(p)
	return p

func _mk_hud(s, w: float = 1152.0, h: float = 648.0) -> Control:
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

## Host tower with the given modifier ids placed next to it and explicitly
## linked (build() may auto-connect, so the link is asserted, not assumed).
func _host_with(ids: Array, host_cell: Vector2i = Vector2i(5, 2)):
	var s = Sim.new()
	s.material = 100000
	ok(s.build(host_cell, "turret"), "host turret built")
	var cells: Array = []
	var around := [Vector2i(5, 1), Vector2i(4, 1), Vector2i(6, 1), Vector2i(4, 2)]
	for i in range(ids.size()):
		var cell: Vector2i = around[i]
		ok(s.build(cell, String(ids[i])), "%s built next to the host" % ids[i])
		ok(bool(s.attach(cell, host_cell)), "%s connected to the host" % ids[i])
		cells.append(cell)
	eq((s.towers[host_cell]["mods"] as Array).size(), ids.size(), "the host carries %d link(s)" % ids.size())
	return {"sim": s, "host": host_cell, "mods": cells}

func _info_lines(hud: Control) -> Array:
	var out: Array = []
	for line in String(hud._lbl_action_info.tooltip_text).split("\n"):
		out.append(String(line))
	return out

func _link_lines(hud: Control) -> Array:
	var out: Array = []
	for line in _info_lines(hud):
		if String(line).begins_with("Связь"):
			out.append(line)
	return out

func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	# --- the effect of every documented modifier on the host panel ---
	test_poison_caption()
	test_cold_caption()
	test_expander_caption()
	test_fire_caption()
	test_electric_caption()
	test_link_and_curse_captions()
	# --- no duplicate / fabricated rows ---
	test_two_links_both_explained_once()
	test_no_modifiers_means_no_link_rows()
	test_captions_are_not_the_catalogue_blurb()
	# --- detach drops the bonus immediately ---
	test_detach_removes_bonus_from_host_panel()
	# --- layout at both reference sizes ---
	await test_panel_fits_1152_and_960()
	# --- legacy / mock surface ---
	await test_mock_sim_compat()
	for p in _tmp_paths:
		DirAccess.remove_absolute(p)
	print("link_hud_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- captions
## Each case: the selected HOST must say what the connected modifier adds, and
## must still name the modifier itself.
func _assert_caption(mod_id: String, keyword: String) -> void:
	var built = _host_with([mod_id])
	var hud = _mk_hud(built["sim"])
	hud._select(built["host"])
	var text := String(hud._lbl_action_info.tooltip_text)
	ok(text.find(keyword) != -1, "%s: the host panel explains the effect (missing «%s»)" % [mod_id, keyword])
	ok(text.find(built["sim"].TYPES[mod_id]["name"]) != -1, "%s: the link is still named" % mod_id)
	ok(_link_lines(hud).size() >= 1, "%s: the effect is a dedicated link row" % mod_id)
	# short captions only: a wrapped 4-line wall would push the buttons away
	for line in _link_lines(hud):
		ok(String(line).length() <= 58, "%s: the link row stays short (%d chars)" % [mod_id, String(line).length()])

func test_poison_caption() -> void:
	_assert_caption("poison", "отрав")

func test_cold_caption() -> void:
	_assert_caption("cold", "обмор")

func test_expander_caption() -> void:
	_assert_caption("expander", "радиус")

func test_fire_caption() -> void:
	_assert_caption("fire", "поджиг")

func test_electric_caption() -> void:
	_assert_caption("electric", "заряж")

func test_link_and_curse_captions() -> void:
	_assert_caption("link", "урон")
	_assert_caption("curse", "прокля")

# ---------------------------------------------------------------- duplication
func test_two_links_both_explained_once() -> void:
	var built = _host_with(["poison", "expander"])
	var hud = _mk_hud(built["sim"])
	hud._select(built["host"])
	var text := String(hud._lbl_action_info.tooltip_text)
	ok(text.find("отрав") != -1, "two links: poison effect shown")
	ok(text.find("радиус") != -1, "two links: expander effect shown")
	eq(_link_lines(hud).size(), 2, "two links: exactly one row per link")
	eq(text.count("отрав"), 1, "two links: the poison effect is not repeated")
	eq(text.count("радиус"), 1, "two links: the expander effect is not repeated")
	var seen := {}
	for line in _info_lines(hud):
		ok(not seen.has(line), "two links: no duplicated panel row («%s»)" % line)
		seen[line] = true

func test_no_modifiers_means_no_link_rows() -> void:
	var s = Sim.new()
	s.material = 1000
	ok(s.build(Vector2i(5, 2), "turret"), "plain turret built")
	var hud = _mk_hud(s)
	hud._select(Vector2i(5, 2))
	var text := String(hud._lbl_action_info.tooltip_text)
	eq(_link_lines(hud).size(), 0, "no modifiers: no link rows")
	ok(text.find("отрав") == -1 and text.find("поджиг") == -1, "no modifiers: no effect text")
	ok(hud._action_panel.visible, "no modifiers: the panel still opens")

func test_captions_are_not_the_catalogue_blurb() -> void:
	var built = _host_with(["poison"])
	var hud = _mk_hud(built["sim"])
	hud._select(built["host"])
	var desc := String(built["sim"].TYPES["poison"]["description"])
	ok(desc.length() > 0, "the catalogue has a poison description")
	ok(String(hud._lbl_action_info.tooltip_text).find(desc) == -1, "the link row is not a copy of the catalogue description")

# ---------------------------------------------------------------- detach
func test_detach_removes_bonus_from_host_panel() -> void:
	var built = _host_with(["poison", "expander"])
	var hud = _mk_hud(built["sim"])
	hud._select(built["host"])
	ok(String(hud._lbl_action_info.tooltip_text).find("отрав") != -1, "both effects shown before detaching")
	# the real player path: select the modifier, press Отсоединить
	hud._select(built["mods"][0])
	ok(hud._btn_detach.visible, "a connected modifier offers Отсоединить")
	hud._do_detach()
	hud._select(built["host"])
	var host_text := String(hud._lbl_action_info.tooltip_text)
	ok(host_text.find("отрав") == -1, "detached poison disappears from the host panel at once")
	ok(host_text.find("радиус") != -1, "the remaining expander bonus is still shown")
	eq(_link_lines(hud).size(), 1, "one link row left after the detach")
	# and the last detach leaves no link row at all
	hud._select(built["mods"][1])
	hud._do_detach()
	hud._select(built["host"])
	eq(_link_lines(hud).size(), 0, "no link rows once every modifier is detached")
	ok(String(hud._lbl_action_info.tooltip_text).find("отрав") == -1, "no stale bonus after the last detach")

# ---------------------------------------------------------------- layout
func _visible_buttons(root_node: Control) -> Array:
	var out: Array = []
	for n in root_node.find_children("*", "Button", true, false):
		var b := n as Button
		if b != null and b.visible and b.is_visible_in_tree():
			out.append(b)
	return out

func _on_screen(r: Rect2, w: float, h: float) -> bool:
	return r.position.x >= -0.5 and r.position.y >= -0.5 \
		and r.position.x + r.size.x <= w + 0.5 and r.position.y + r.size.y <= h + 0.5

func test_panel_fits_1152_and_960() -> void:
	for sz in [Vector2(1152, 648), Vector2(960, 540)]:
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		var built = _host_with(["poison", "cold"])
		var hud = _mk_hud(built["sim"], sz.x, sz.y)
		hud._select(built["host"])
		await process_frame            # let the containers sort at the new size
		hud.refresh()                  # a live frame, exactly as the game drives it
		await process_frame
		var p: PanelContainer = hud._action_panel
		ok(p.visible, "%s: the action panel is open" % tag)
		ok(p.position.y >= -0.5, "%s: the panel is not pushed off the top (y=%.1f)" % [tag, p.position.y])
		ok(p.position.y + p.size.y <= sz.y - Hud.PALETTE_H + 0.5,
			"%s: the panel stays above the palette (bottom=%.1f)" % [tag, p.position.y + p.size.y])
		ok(p.position.x >= -0.5 and p.position.x + p.size.x <= sz.x + 0.5,
			"%s: the panel stays within the screen width" % tag)
		ok(p.size.y <= sz.y - Hud.PALETTE_H - (Hud.TOPBAR_H + Hud.WAVE_STRIP_H) + 0.5,
			"%s: the panel fits the play band (h=%.1f)" % [tag, p.size.y])
		# long rows never clip: the info label is laid out, not truncated
		var lbl: Label = hud._lbl_action_info
		ok(lbl.size.y + 0.5 >= lbl.get_minimum_size().y, "%s: the info text is laid out without clipping" % tag)
		ok(lbl.get_line_count() >= 1 and lbl.get_line_count() <= 3, "%s: the wrapped info text is rendered" % tag)
		# wrapping: not a single word may overflow the info box (a narrow phone
		# width would clip it silently otherwise)
		var f: Font = lbl.get_theme_font("font")
		var fs: int = lbl.get_theme_font_size("font_size")
		for line in _link_lines(hud):
			for word in String(line).split(" ", false):
				ok(f.get_string_size(String(word), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= lbl.size.x + 0.5,
					"%s: the word «%s» fits the info box (%.1f px)" % [tag, word,
						f.get_string_size(String(word), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x])
		# both link effects are present and read before the secondary rows
		var text := String(lbl.tooltip_text)
		ok(text.find("отрав") != -1 and text.find("обмор") != -1, "%s: both link effects are in the panel" % tag)
		ok(text.find("Связь") < text.find("Дальность"), "%s: the link effect is read before the range row" % tag)
		# every visible control is on screen; the pinned footer is always there
		for b in _visible_buttons(p):
			var r: Rect2 = b.get_global_rect()
			ok(r.size.x > 0.0 and r.size.y > 0.0, "%s: a button has a real rect (%s)" % [tag, b.text])
			ok(_on_screen(r, sz.x, sz.y), "%s: «%s» is on screen" % [tag, b.text])
		ok(hud._btn_sell.is_visible_in_tree() and hud._btn_sell.size.y > 0.0, "%s: Продать is reachable" % tag)
		ok(hud._btn_close.is_visible_in_tree() and hud._btn_close.size.y > 0.0, "%s: Закрыть is reachable" % tag)
		ok(_on_screen(hud._btn_sell.get_global_rect(), sz.x, sz.y), "%s: Продать is fully visible" % tag)
		ok(_on_screen(hud._btn_close.get_global_rect(), sz.x, sz.y), "%s: Закрыть is fully visible" % tag)
		# an over-tall middle block scrolls instead of being clipped dead
		var scroll: ScrollContainer = hud._scroll_body
		ok(scroll != null, "%s: the panel exposes its scrolling middle" % tag)
		if scroll != null:
			var body: Control = scroll.get_child(0)
			if body.get_combined_minimum_size().y > scroll.size.y + 0.5:
				eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO,
					"%s: an over-tall middle block scrolls instead of clipping" % tag)
				ok(scroll.get_v_scroll_bar().max_value >= body.get_combined_minimum_size().y - 0.5,
					"%s: the scroll range covers the whole middle block" % tag)
	# a connected MODIFIER panel carries the pinned connection controls, so it must
	# fit too — at the smallest size those buttons decide whether the link can be
	# changed at all.
	var built2 = _host_with(["poison"])
	var hud2 = _mk_hud(built2["sim"], 960.0, 540.0)
	hud2._select(built2["mods"][0])
	await process_frame
	hud2.refresh()
	await process_frame
	ok(hud2._btn_connect.visible and _on_screen(hud2._btn_connect.get_global_rect(), 960.0, 540.0),
		"960x540: Соединить is fully visible on a modifier panel")
	ok(hud2._btn_detach.visible and _on_screen(hud2._btn_detach.get_global_rect(), 960.0, 540.0),
		"960x540: Отсоединить is fully visible on a modifier panel")
	ok(_on_screen(hud2._btn_close.get_global_rect(), 960.0, 540.0), "960x540: Закрыть is fully visible on a modifier panel")
	ok(hud2._action_panel.position.y >= -0.5, "960x540: the modifier panel stays on screen")

# ---------------------------------------------------------------- mock surface
func test_mock_sim_compat() -> void:
	var s = MockLinkSim.new()
	var host := Vector2i(5, 2)
	s.build(host, "turret")
	s.build(Vector2i(5, 1), "poison")
	ok(s.attach(Vector2i(5, 1), host), "mock: attach works")
	# an id the HUD knows nothing about must not crash or invent a caption
	s.towers[Vector2i(6, 1)] = {"id": "mystery", "level": 1, "host": host, "mods": []}
	(s.towers[host]["mods"] as Array).append(Vector2i(6, 1))
	var hud = _mk_hud(s)
	hud._select(host)
	var text := String(hud._lbl_action_info.tooltip_text)
	ok(text.find("отрав") != -1, "mock: a known modifier still explains its effect")
	ok(text.find("mystery") != -1, "mock: an unknown modifier is still named")
	ok(text.find("«»") == -1, "mock: no malformed link row")
	eq(_link_lines(hud).size(), 2, "mock: one row per link")
	# the panel still lays out on a small screen with the legacy API
	var hud2 = _mk_hud(s, 960.0, 540.0)
	hud2._select(host)
	await process_frame
	ok(hud2._action_panel.visible, "mock: the panel opens on a small screen")
	ok(hud2._action_panel.position.y >= -0.5, "mock: the panel stays on screen")

## Minimal sim surface: TYPES without descriptions, a live mods list, no
## upgrade_tracks / recipe / priority API — the legacy/mock shape.
class MockLinkSim:
	extends RefCounted

	const WIDTH: int = 15
	const HEIGHT: int = 7
	const MAX_INTEGRITY: int = 20
	const MAX_WAVES: int = 5
	const TYPES: Dictionary = {
		"turret": {"name": "Турель", "cost": 20, "range": 2.5, "description": ""},
		"poison": {"name": "Яд", "cost": 25, "range": 2.0, "description": ""},
	}
	const FACTIONS: Dictionary = {"Алхимики": ["turret", "poison"]}
	const ATTACKERS: Array = ["turret"]
	const MODIFIERS: Array = ["poison"]
	const SENTINEL: Vector2i = Vector2i(-1, -1)

	var path: Array[Vector2i] = []
	var material: int = 100000
	var integrity: int = 20
	var wave: int = 1
	var phase: String = "prep"
	var paused: bool = false
	var speed: int = 1
	var revision: int = 0
	var last_error: String = ""
	var towers: Dictionary = {}
	var enemies: Array = []
	var shots: Array = []

	func _init() -> void:
		for x in range(WIDTH):
			path.append(Vector2i(x, 3))

	func buildable(c: Vector2i) -> bool:
		if c.x < 0 or c.y < 0 or c.x >= WIDTH or c.y >= HEIGHT:
			return false
		if c.y == 3:
			return false
		return not towers.has(c)

	func build_error(c: Vector2i, id: String) -> String:
		if not TYPES.has(id):
			return "Неизвестный тип башни"
		if not buildable(c):
			return "Клетка недоступна"
		return ""

	func build(c: Vector2i, id: String) -> bool:
		last_error = build_error(c, id)
		if last_error != "":
			return false
		towers[c] = {"id": id, "level": 1, "host": SENTINEL, "mods": []}
		revision += 1
		return true

	func attach_error(mod_cell: Vector2i, host_cell: Vector2i) -> String:
		if not towers.has(mod_cell) or not towers.has(host_cell):
			return "Башня не найдена"
		return ""

	func attach(mod_cell: Vector2i, host_cell: Vector2i) -> bool:
		towers[mod_cell]["host"] = host_cell
		(towers[host_cell]["mods"] as Array).append(mod_cell)
		revision += 1
		return true

	func detach(mod_cell: Vector2i) -> bool:
		var host: Vector2i = towers[mod_cell]["host"]
		if towers.has(host):
			(towers[host]["mods"] as Array).erase(mod_cell)
		towers[mod_cell]["host"] = SENTINEL
		revision += 1
		return true

	func upgrade_cost(_c: Vector2i) -> int:
		return -1
	func sell_value(_c: Vector2i) -> int:
		return 0
	func upgrade(_c: Vector2i) -> bool:
		return false
	func sell(_c: Vector2i) -> bool:
		return false
	func tower_range(_c: Vector2i) -> float:
		return 2.5
	func enemy_pos(_p: float) -> Vector2:
		return Vector2.ZERO
	func wave_preview() -> String:
		return "Волна"
	func checkpoint() -> Dictionary:
		return {}
	func restore(_d: Dictionary) -> bool:
		return false
	func reset() -> void:
		pass
	func set_speed(v: int) -> void:
		speed = v
	func start_wave() -> bool:
		return false
