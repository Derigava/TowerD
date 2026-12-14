extends SceneTree
## Headless harness for the M2 HUD (scripts/hud.gd).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m2_hud_test.gd
##
## Two paths are covered:
##   * graceful fallback against the real M1 sim (no M2 methods, but the roster
##     still comes from the tower_catalog module);
##   * full M2 API against an in-file MockSim (build_error, portal_preview,
##     recipe_cells / recipe_active / toggle_recipe, sim.FACTIONS).

const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")

var _pass: int = 0
var _fail: int = 0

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

func _mk_hud(s) -> Control:
	var hud: Control = Hud.new()
	root.add_child(hud)
	hud.bind(s)
	return hud

func _run() -> void:
	test_constants()
	test_m1_fallback()
	test_input_and_legend()
	test_m2_harness()
	test_recipe_member_no_dead_end()
	print("m2_hud_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- tests
func test_constants() -> void:
	eq(Hud.CHAOS_TYPES.size(), 8, "eight Chaos functions§8.2")
	var ids := []
	for row in Hud.CHAOS_TYPES:
		ids.append(String(row[0]))
		ok(String(row[2]).length() > 0, "chaos %s has description" % row[0])
	for want in ["normal", "healer", "merge", "split", "parasite", "incubator", "conductor", "agitator"]:
		ok(ids.has(want), "chaos id " + want)

func test_m1_fallback() -> void:
	var s = Sim.new()
	var hud = _mk_hud(s)
	# roster read from the catalog module even without an M2 sim
	eq(hud._factions.size(), 6, "six faction tabs from catalog fallback")
	eq(hud._faction_tabs.size(), 6, "six tab buttons built")
	var names := []
	for f in hud._factions:
		names.append(f["name"])
	ok(names.has("Легион") and names.has("Хроно") and names.has("Алхимики"), "Russian faction captions")
	# switching factions rebuilds the tower row
	hud._select_faction(0)
	eq(hud._active_faction, 0, "faction 0 active")
	eq(hud._palette.size(), 3, "Легион shows 3 towers")
	hud._select_faction(2)
	var ids := []
	for d in hud._palette:
		ids.append(d["id"])
	ok(ids.has("fire") and ids.has("cold") and ids.has("electric"), "Элементалисты tower ids")
	ok(hud._selected.x<0,"links wait for a selection")
	# refresh must not crash with a plain M1 sim
	hud.refresh()
	ok(true, "refresh survives M1 sim")
	# recipe UI on a non-eligible tower: M2 sim reports the recipe as unavailable
	s.material = 1000
	ok(s.build(Vector2i(0, 0), "turret"), "turret built")
	hud._select(Vector2i(0, 0))
	hud._update_recipe_section("turret")
	eq(hud._lbl_recipe.visible, false, "recipe label hidden for non-seeds")
	eq(hud._btn_recipe.visible, false, "recipe button hidden for non-seeds")
	hud._do_toggle_recipe()
	eq(hud._notice, "Рецепт недоступен", "recipe action explains unavailability")

func test_input_and_legend() -> void:
	var s = Sim.new()
	s.material = 1000
	var hud = _mk_hud(s)
	hud._select_faction(0)
	hud._on_palette("turret")
	eq(hud._build_type, "turret", "palette selection sets build type")
	var cell := Vector2i(0, 0)  # off the path row (row 3)
	hud._handle_tap(hud._cell_center(cell))
	ok(s.towers.has(cell), "tap on buildable cell builds the tower (touch path)")
	hud._open_menu()
	hud._menu_overlay.open("enemies")
	ok(hud._menu_overlay.visible,"enemy journal in menu")
	hud._menu_continue()
	# portal index -> cell mapping helper (§7)
	eq(hud._portal_cell(4), s.path[4], "portal path index maps to cell")
	eq(hud._portal_cell(Vector2i(2, 1)), Vector2i(2, 1), "portal cell passthrough")

func test_m2_harness() -> void:
	var s = MockSim.new()
	var hud = _mk_hud(s)
	eq(hud._factions.size(), 6, "six faction tabs from sim.FACTIONS")
	# build_error surfaced instead of generic last_error
	s.material = 1000
	hud._on_palette("turret")
	hud._handle_tap(hud._cell_center(Vector2i(3, 3)))  # on the path -> rejected
	eq(hud._notice, s.build_error(Vector2i(3, 3), "turret"), "build_error text surfaced")
	# portal preview shape
	var pv: Dictionary = s.portal_preview(Vector2i(4, 2))
	ok(pv.has("entry") and pv.has("exit") and pv.has("error"), "portal_preview shape entry/exit/error")
	eq(pv["error"], "", "portal preview valid -> empty error")
	# recipe UX: eligible leader shows activation, toggling flips state
	ok(s.build(Vector2i(0, 0), "seeds"), "seeds built")
	hud._select(Vector2i(0, 0))
	ok(hud._btn_recipe.visible, "recipe button visible for valid recipe")
	eq(hud._btn_recipe.text, "Активировать рецепт", "activation label")
	hud._do_toggle_recipe()
	ok(bool(s.recipe_active(Vector2i(0, 0))), "toggle_recipe activated recipe")
	eq(hud._btn_recipe.text, "Отключить рецепт", "deactivation label after activation")
	eq(hud._notice, "Рецепт «Корни-сборщики» активирован", "activation notice")
	hud._do_toggle_recipe()
	eq(bool(s.recipe_active(Vector2i(0, 0))), false, "toggle_recipe deactivated recipe")

# F3 regression: an active recipe's non-leader members must keep the "part of a
# recipe" indication but must NOT offer the toggle button — that control lives
# at the seeds leader (§6.2), so a member button would be a dead end. Driven by
# the real Sim recipe state machine, not a mock.
func test_recipe_member_no_dead_end() -> void:
	var s = Sim.new()
	s.material = 100000
	ok(s.build(Vector2i(0, 0), "seeds"), "seeds built")
	ok(s.build(Vector2i(0, 1), "roots"), "roots built")
	ok(s.build(Vector2i(1, 1), "collector"), "collector built")
	for c in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		ok(s.upgrade(c) and s.upgrade(c), "member %s upgraded to level III" % str(c))
	eq(s.recipe_cells(Vector2i(0, 0)).size(), 3, "recipe valid with three members")
	ok(s.toggle_recipe(Vector2i(0, 0)), "recipe activated at the seeds leader")
	var hud = _mk_hud(s)
	# leader: indication plus the working deactivation control
	hud._select(Vector2i(0, 0))
	eq(hud._lbl_recipe.visible, true, "leader shows recipe indication")
	eq(hud._btn_recipe.visible, true, "leader owns the toggle button")
	eq(hud._btn_recipe.text, "Отключить рецепт", "leader offers deactivation")
	# non-leader member: indication kept, dead-end button removed
	hud._select(Vector2i(0, 1))
	eq(bool(s.recipe_active(Vector2i(0, 1))), true, "member is part of the active recipe")
	eq(hud._lbl_recipe.visible, true, "member keeps the recipe indication")
	eq(hud._btn_recipe.visible, false, "member has no dead-end recipe button")
	ok(hud._lbl_recipe.text.find("Семена") != -1, "member text points controls to Seeds")
	# the sim itself refuses a toggle from a non-leader cell
	ok(not s.toggle_recipe(Vector2i(0, 1)), "sim rejects a toggle from a non-leader cell")

# ---------------------------------------------------------------- mock sim
## Minimal M2 sim: implements the API the HUD touches, nothing more.
class MockSim:
	extends RefCounted

	const WIDTH: int = 15
	const HEIGHT: int = 7
	const MAX_WAVES: int = 5
	const MAX_INTEGRITY: int = 20

	const TYPES: Dictionary = {
		"turret": {"name": "Турель", "cost": 20, "range": 2.5, "description": "d"},
		"laser": {"name": "Лазер", "cost": 30, "range": 3.0, "description": "d"},
		"rocket": {"name": "Ракетница", "cost": 35, "range": 3.2, "description": "d"},
		"tentacles": {"name": "Щупальца", "cost": 25, "range": 1.6, "description": "d"},
		"link": {"name": "Связь", "cost": 30, "range": 0.0, "description": "d"},
		"curse": {"name": "Проклятие", "cost": 28, "range": 2.2, "description": "d"},
		"fire": {"name": "Огонь", "cost": 32, "range": 3.0, "description": "d"},
		"cold": {"name": "Холод", "cost": 30, "range": 2.6, "description": "d"},
		"electric": {"name": "Электричество", "cost": 33, "range": 2.8, "description": "d"},
		"slow": {"name": "Замедление", "cost": 25, "range": 2.5, "description": "d"},
		"portal": {"name": "Временная петля", "cost": 40, "range": 0.0, "description": "d"},
		"haste": {"name": "Ускоритель", "cost": 30, "range": 2.0, "description": "d"},
		"roots": {"name": "Корни", "cost": 26, "range": 1.8, "description": "d"},
		"seeds": {"name": "Семена", "cost": 24, "range": 0.0, "description": "d"},
		"collector": {"name": "Сборщик", "cost": 34, "range": 2.4, "description": "d"},
		"poison": {"name": "Яд", "cost": 25, "range": 2.0, "description": "d"},
		"expander": {"name": "Расширитель", "cost": 30, "range": 0.0, "description": "d"},
		"transmute": {"name": "Трансмутация", "cost": 36, "range": 0.0, "description": "d"},
	}
	const FACTIONS: Dictionary = {
		"Легион": ["turret", "laser", "rocket"],
		"Культ": ["tentacles", "link", "curse"],
		"Элементалисты": ["fire", "cold", "electric"],
		"Хроно": ["slow", "portal", "haste"],
		"Природа": ["roots", "seeds", "collector"],
		"Алхимики": ["poison", "expander", "transmute"],
	}
	const ATTACKERS: Array = ["turret", "laser", "tentacles", "poison", "rocket", "curse", "fire", "cold", "electric", "roots", "seeds"]
	const MODIFIERS: Array = ["poison", "expander", "link", "curse", "cold"]

	var path: Array[Vector2i] = []
	var material: int = 1000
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
	var _recipe: Dictionary = {}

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
			return "Клетка недоступна для строительства"
		if material < int(TYPES[id]["cost"]):
			return "Недостаточно материала"
		return ""

	func build(c: Vector2i, id: String) -> bool:
		last_error = build_error(c, id)
		if last_error != "":
			return false
		material -= int(TYPES[id]["cost"])
		towers[c] = {"id": id, "level": 1, "host": Vector2i(-1, -1), "mods": []}
		return true

	func portal_preview(_c: Vector2i) -> Dictionary:
		return {"entry": 9, "exit": 3, "error": ""}

	func recipe_cells(leader: Vector2i) -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		if towers.has(leader) and String(towers[leader]["id"]) == "seeds":
			out = [leader, Vector2i(0, 1), Vector2i(1, 1)]
		return out

	func recipe_active(leader: Vector2i) -> bool:
		return bool(_recipe.get(leader, false))

	func toggle_recipe(leader: Vector2i) -> bool:
		var on: bool = not bool(_recipe.get(leader, false))
		_recipe[leader] = on
		return on

	func upgrade_cost(_c: Vector2i) -> int:
		return -1
	func sell_value(_c: Vector2i) -> int:
		return 0
	func upgrade(_c: Vector2i) -> bool:
		return false
	func sell(_c: Vector2i) -> bool:
		return false
	func attach_error(_a: Vector2i, _b: Vector2i) -> String:
		return "Башня не найдена"
	func attach(_a: Vector2i, _b: Vector2i) -> bool:
		return false
	func detach(_a: Vector2i) -> bool:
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
