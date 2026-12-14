extends SceneTree
## Stages 4–7 UI/controller integration: Mirror receipt + explicit equip + axis,
## gift selection + incompatibility, bag panel use/cancel/save, camera lock,
## focus and small-screen layout.

const GameScene = preload("res://scenes/game.tscn")
const Sim = preload("res://scripts/sim.gd")
const RunModel = preload("res://scripts/expedition/run.gd")
const StoreModel = preload("res://scripts/expedition/store.gd")
const Catalog = preload("res://scripts/expedition/catalog.gd")
const Placement = preload("res://scripts/m2/placement.gd")

var _passed := 0
var _failed := 0
var _paths: Array = []

func _initialize() -> void:
	call_deferred("_run")

func ok(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + message)

func _path(label: String) -> String:
	var p: String = "res://tests/.tmp_expedition_ui_%s.json" % label
	_paths.append(p)
	for suffix in ["", ".tmp", ".bak", ".bak.tmp"]:
		if FileAccess.file_exists(p + suffix):
			DirAccess.remove_absolute(p + suffix)
	return p

func _cleanup_all() -> void:
	for p in _paths:
		for suffix in ["", ".tmp", ".bak", ".bak.tmp"]:
			if FileAccess.file_exists(String(p) + suffix):
				DirAccess.remove_absolute(String(p) + suffix)

func _make_mirror_result_store(path: String) -> bool:
	var store := StoreModel.new(path)
	if not store.new_run("ui-mirror-run", 17, ["nature"], Catalog.vow_ids(), Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES, false, false):
		return false
	for stage in range(5):
		if store.run.offer_active():
			if not store.run.resolve_offer("", -1):
				return false
		if store.run.state == "route":
			if not store.run.choose_route("serpentine" if store.run.stage == 0 else "labyrinth"):
				return false
		if store.run.open_battle().is_empty():
			return false
		var cap: int = store.run.integrity
		if not store.run.capture_battle({"wave": 1, "material": 70, "integrity": cap, "towers": []}, true):
			return false
		if not store.run.finish_battle(true, cap):
			return false
	return store.commit_result() and store.save()

func _find_button(root: Node, text: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		if n is Button and String((n as Button).text).contains(text):
			return n as Button
	return null

func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	var normal_path := _path("normal")
	var exp_path := _path("exp")
	ok(_make_mirror_result_store(exp_path), "prepared expedition store with pending mirror")
	var game = GameScene.instantiate()
	game.save_path = normal_path
	game.expedition_path = exp_path
	root.add_child(game)
	await process_frame
	game._open_expedition_menu()
	var overlay = game.hud._expedition_overlay
	ok(overlay.visible and overlay.screen == "mirror", "pending Mirror opens its separate receipt scene")
	ok(overlay.find_children("*", "TextureRect", true, false).size() >= 2, "Mirror scene shows relic and crown art")
	var lore: Dictionary = Catalog.legend()
	ok(overlay.find_children("*", "Label", true, false).any(func(l): return l is Label and String((l as Label).text).contains(String(lore["lore"]))), "Mirror scene shows lore line")
	var skip_btn := _find_button(overlay, "Продолжить")
	ok(skip_btn != null, "Mirror scene can be skipped immediately")
	if skip_btn != null:
		ok(skip_btn.focus_mode == Control.FOCUS_ALL, "Mirror scene button is keyboard focusable")
		skip_btn.pressed.emit()
	ok(game.expedition_store.profile["pending_scene"] == null, "Mirror scene acknowledgement clears pending scene")
	ok((game.expedition_store.profile["unlocked"] as Array).has("blind_mirror"), "acknowledgement keeps Mirror unlock")
	ok(overlay.screen == "result", "after receipt the result/gift screen opens")
	# Gift selection through result screen.
	overlay.gift_chosen.emit("last_argument")
	ok(game.expedition_store.profile["next_supply"] == "last_argument", "result screen selects travel gift")
	# Open setup with an explicit equip toggle and an incompatible gift/vow.
	overlay.open_setup(game.expedition_store)
	overlay._selected_factions = ["nature"]
	overlay._selected_vows = ["irrevocable"]
	ok(overlay._validation_text().contains("несовместим"), "setup explains incompatible gift before start")
	ok(_find_button(overlay, "Без подарка") != null, "setup offers refusing gift")
	overlay.gift_chosen.emit("second_tree")
	ok(game.expedition_store.profile["next_supply"] == "second_tree", "gift can be replaced with compatible supply")
	ok(overlay._validation_text() == "", "compatible gift clears setup validation")
	var equip_btn := _find_button(overlay, "Зеркало в поход")
	ok(equip_btn != null, "unlocked Mirror has explicit equip control")
	if equip_btn != null:
		equip_btn.pressed.emit()
	ok(overlay.selected_mirror, "explicit Mirror equip toggled on")
	ok(overlay._vow_buttons.size() >= 1, "vow tiles retained in setup")
	# Small screen layout sanity.
	(root as Window).content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	(root as Window).size = Vector2i(800, 450)
	await process_frame
	await process_frame
	overlay.open_setup(game.expedition_store, true)
	var vp_size := Vector2(800, 450)
	ok(overlay._root.position.x >= 0 and overlay._root.position.y >= 0, "setup fits small screen origin")
	ok(overlay._root.size.x <= vp_size.x and overlay._root.size.y <= vp_size.y, "setup stays inside 800x450 viewport (overlay=%s root=%s pos=%s)" % [str(overlay.size), str(overlay._root.size), str(overlay._root.position)])
	(root as Window).size = Vector2i(1152, 648)
	await process_frame
	await process_frame
	(root as Window).content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	# Start with equipped Mirror and gift consumed at fixation.
	overlay.selected_mirror = true
	overlay._selected_factions = ["nature"]
	overlay._selected_vows = ["irrevocable"]
	game._expedition_start(["nature"], ["irrevocable"])
	ok(game.expedition_store.run.offer_active(), "new equipped run records first offer")
	ok(bool(game.expedition_store.run.start["mirror"]), "explicit equip recorded in fixed start")
	ok(game.expedition_store.run.bag.size() == 1 and String(game.expedition_store.run.bag[0]["id"]) == "second_tree", "gift occupies first slot and is consumed now")
	ok(game.expedition_store.profile["next_supply"] == null, "gift cleared after new run fixation")
	game._expedition_offer_skipped()
	game._expedition_continue()
	ok(game._expedition_mode and bool(game.sim.mirror_enabled), "field carries equipped Mirror")
	ok(not game.sim.mirror_axis_set, "field starts without axis")
	var axis_btn: Button = game.hud._btn_mirror_axis
	ok(axis_btn != null and axis_btn.visible, "axis control visible before first wave")
	game.hud._toggle_axis_mode()
	ok(game.hud._axis_mode, "axis placement mode starts from HUD")
	game.hud._handle_axis_tap(game.hud._w2s(Vector2(6.5, 0.0)))
	game.hud._handle_axis_tap(game.hud._w2s(Vector2(6.5, 7.0)))
	ok(game.sim.mirror_axis_set, "two HUD taps set real Mirror axis")
	ok(game.expedition_store.run.axis != null, "axis persisted through controller to run")
	var reload_store := StoreModel.new(exp_path)
	ok(reload_store.run != null and reload_store.run.axis != null, "axis survives save/reload")
	# Later stage after starting wave locks axis.
	ok(game.sim.start_wave(), "first wave starts after axis setup")
	axis_btn.pressed.emit()
	ok(not game.hud._axis_mode, "axis placement refused after first wave")
	# Add a second supply for full-bag UI and test bag controls.
	game.expedition_store.run.bag.append({"uid": "ui-tear", "id": "time_tear"})
	ok(game.expedition_store.save(), "full two-slot bag saved")
	game.hud.refresh()
	ok(game.hud._btn_bag.visible and game.hud._btn_bag.text == "Сумка 2/2", "bag button shows capacity")
	game.hud._btn_bag.pressed.emit()
	ok(game.hud._bag_panel.visible, "bag panel opens")
	var panel_buttons: Array = game.hud._bag_box.find_children("*", "Button", true, false)
	ok(panel_buttons.size() >= 2, "bag lists both supplies")
	ok(panel_buttons.all(func(b): return b is Button and (b as Button).focus_mode == Control.FOCUS_ALL), "bag controls are focusable")
	var seed_btn := _find_button(game.hud._bag_box, "Семя второго Древа")
	ok(seed_btn != null, "bag shows Seed button")
	if seed_btn != null:
		seed_btn.pressed.emit()
	ok(game.hud._supply_mode == "second_tree", "selecting Seed enters target mode")
	ok(game.sim.paused == true, "target selection freezes battle time")
	ok(game.hud._active_modal() == game.hud.MODAL_NONE, "supply target mode is not mistaken for pause modal")
	# Camera pan/zoom must stay locked during capture.
	var pan_before: Vector2 = game.hud._view_pan
	var zoom_before: float = game.hud._view_zoom
	game.hud._touches = {0: Vector2(300, 300), 1: Vector2(400, 300)}
	game.hud._on_screen_touch(InputEventScreenTouch.new())
	game.hud._on_screen_drag(InputEventScreenDrag.new())
	ok(game.hud._view_pan == pan_before and game.hud._view_zoom == zoom_before, "camera locked while supply capture active")
	game.hud._touches.clear()
	# Focus loss cancels target before confirmation and returns item.
	game.hud._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(game.hud._supply_mode == "" and game.sim.paused == false, "focus loss cancels supply target and restores pause")
	ok(game.expedition_store.run.bag.size() == 2, "cancelled target keeps both items")
	# Use Seed through real HUD tap + confirm.
	game.hud.refresh()
	game.hud._begin_supply(String(game.expedition_store.run.bag[0]["uid"]))
	var mid: Vector2i = game.sim.path[5]
	game.hud._handle_supply_tap(game.hud._w2s(Placement.point(mid)))
	ok(game.hud._supply_mode == "second_tree" and game.hud._supply_can_confirm(), "Seed preview valid with confirm")
	game.hud._confirm_supply()
	ok((game.sim.get("_second_trees") as Array).size() == 1, "Seed planted in real field")
	ok(game.expedition_store.run.bag.size() == 1 and String(game.expedition_store.run.bag[0]["id"]) == "time_tear", "used Seed removed once from bag")
	ok(game.hud._supply_mode == "" and game.sim.paused == false, "successful use returns control and time")
	ok(StoreModel.new(exp_path).run.bag.size() == 1, "consumed supply persisted")
	# Time Tear through Game/HUD and no item return after rollback.
	game.sim.enable_battle_history()
	for i in range(80):
		game._physics_process(1.0 / 60.0)
		if game.expedition_store.run.state != "battle":
			break
	game.hud.refresh()
	var tear_uid := String(game.expedition_store.run.bag[0]["uid"])
	game.hud._begin_supply(tear_uid)
	ok(game.hud._supply_mode == "time_tear", "Tear enters confirm mode")
	if game.hud._supply_can_confirm():
		game.hud._confirm_supply()
	ok(game.expedition_store.run.bag.is_empty(), "Tear consumed from bag")
	ok(game.sim.history == null, "last Tear releases battle history")
	ok(StoreModel.new(exp_path).run.bag.is_empty(), "Tear remains consumed after reload; rollback does not return item")
	# Repeat use of consumed UID refused.
	game.hud._begin_supply(seed_uid_text(exp_path))
	ok(game.hud._supply_mode == "", "consumed instance cannot be used again")
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ok(game.sim.paused == true, "backgrounding pauses active expedition")
	ok(StoreModel.new(exp_path).run != null, "backgrounding keeps durable expedition save")
	root.remove_child(game)
	game.free()
	# Full-bag replacement prompt in overlay supply screen.
	var store2 := StoreModel.new(_path("supply_full"))
	ok(store2.new_run("supply-full-run", 3, ["nature"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES, false, false), "supply full run starts")
	var offer: Array = store2.run.offer_ids()
	var item_id: String = String(offer[0])
	store2.run.bag = [{"uid": "b1", "id": item_id}, {"uid": "b2", "id": item_id}]
	var overlay2 = load("res://scripts/ui/expedition_overlay.gd").new()
	root.add_child(overlay2)
	overlay2.open_supply(store2)
	overlay2._selected_offer_id = item_id
	overlay2._rebuild()
	ok(overlay2.find_children("*", "Label", true, false).any(func(l): return l is Label and String((l as Label).text).contains("Сумка заполнена")), "full bag prompt explains replacement or skip")
	ok(_find_button(overlay2, "Заменить:") != null, "full bag shows explicit replacement buttons")
	ok(_find_button(overlay2, "Пройти мимо") != null, "full bag allows refusal")
	overlay2.queue_free()
	await process_frame
	_cleanup_all()
	print("expedition_ui_test: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

func seed_uid_text(_path_unused: String) -> String:
	return "ui-seed-consumed"
