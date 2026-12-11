extends Node2D
## Контроллер матча: связывает GameState, GameWorld, HUD и GameClock.

@onready var world = $World
@onready var hud = $UI/HUD
@onready var pause_menu = $PauseLayer/PauseMenu

var _params: Dictionary = {}
var _selected_turret := ""
var _initialized := false


func _ready() -> void:
	# Позволяет открыть сцену напрямую (headless/отладка) без Main.
	call_deferred("_fallback_setup")
	_connect_pause_menu()


func _fallback_setup() -> void:
	if _initialized:
		return
	setup({"mode": "normal", "difficulty": "easy", "map_id": "map1"})


func setup(params: Dictionary) -> void:
	if _initialized:
		return
	_initialized = true
	_params = params.duplicate(true)

	GameClock.reset()
	GameState.start_match(params)
	world.setup(params)

	hud.setup(self)
	_connect_hud()

	if not GameClock.tick.is_connected(_on_tick):
		GameClock.tick.connect(_on_tick)
	if not GameState.match_finished.is_connected(_on_match_finished):
		GameState.match_finished.connect(_on_match_finished)
	if GameState.has_signal("turrets_changed") and not GameState.turrets_changed.is_connected(_on_turrets_changed):
		GameState.turrets_changed.connect(_on_turrets_changed)
	if not GameClock.paused_changed.is_connected(_on_clock_paused_changed):
		GameClock.paused_changed.connect(_on_clock_paused_changed)

	_select_default_turret()
	hud.refresh()


func _exit_tree() -> void:
	if GameClock.tick.is_connected(_on_tick):
		GameClock.tick.disconnect(_on_tick)
	if GameState.match_finished.is_connected(_on_match_finished):
		GameState.match_finished.disconnect(_on_match_finished)
	if GameState.has_signal("turrets_changed") and GameState.turrets_changed.is_connected(_on_turrets_changed):
		GameState.turrets_changed.disconnect(_on_turrets_changed)
	if GameClock.paused_changed.is_connected(_on_clock_paused_changed):
		GameClock.paused_changed.disconnect(_on_clock_paused_changed)
	GameState.running = false
	GameClock.reset()


func _connect_hud() -> void:
	if not hud.turret_selected.is_connected(_on_turret_selected):
		hud.turret_selected.connect(_on_turret_selected)
	if not hud.turret_info_closed.is_connected(_on_turret_info_closed):
		hud.turret_info_closed.connect(_on_turret_info_closed)
	if not hud.pause_toggled.is_connected(_on_pause_toggled):
		hud.pause_toggled.connect(_on_pause_toggled)
	if not hud.speed_toggled.is_connected(_on_speed_toggled):
		hud.speed_toggled.connect(_on_speed_toggled)
	if not hud.restart_requested.is_connected(_on_restart_requested):
		hud.restart_requested.connect(_on_restart_requested)
	if not hud.menu_requested.is_connected(_on_menu_requested):
		hud.menu_requested.connect(_on_menu_requested)


func _connect_pause_menu() -> void:
	if pause_menu == null:
		return
	if not pause_menu.resume_requested.is_connected(_on_pause_resume_requested):
		pause_menu.resume_requested.connect(_on_pause_resume_requested)
	if not pause_menu.restart_requested.is_connected(_on_pause_restart_requested):
		pause_menu.restart_requested.connect(_on_pause_restart_requested)
	if not pause_menu.menu_requested.is_connected(_on_pause_menu_requested):
		pause_menu.menu_requested.connect(_on_pause_menu_requested)


func _on_tick(dt: float) -> void:
	world.simulate(dt)


func _select_default_turret() -> void:
	var buildable := GameState.available_turrets() if GameState.has_method("available_turrets") else DataRegistry.buildable_turrets()
	_selected_turret = buildable[0] if not buildable.is_empty() else ""
	hud.set_selected_turret(_selected_turret)


func _on_turrets_changed() -> void:
	if _selected_turret == "" or not GameState.is_turret_available(_selected_turret):
		var buildable := GameState.available_turrets()
		_selected_turret = buildable[0] if not buildable.is_empty() else ""
		hud.set_selected_turret(_selected_turret)


func _on_turret_selected(id: String) -> void:
	_selected_turret = id
	hud.set_selected_turret(id)


## Панель закрылась сама (крестик/продажа) — снимаем подсветку радиуса.
func _on_turret_info_closed() -> void:
	if world != null and world.has_method("clear_selection"):
		world.clear_selection()


## Выбор/снятие выбранной (уже построенной) турели и панели инфо.
func _select_placed_turret(turret) -> void:
	if world == null or not world.has_method("select_turret"):
		return
	world.select_turret(turret)
	hud.show_turret_info(turret)


func _clear_placed_turret() -> void:
	hud.hide_turret_info()
	if world != null and world.has_method("clear_selection"):
		world.clear_selection()


## Ближайшая турель в радиусе клика (18 px, как радиус хитбокса башни).
func _find_turret_at(position: Vector2):
	if world == null or not ("turrets" in world):
		return null
	var best = null
	var best_distance := 18.0 * 18.0
	for turret in world.turrets:
		if not is_instance_valid(turret):
			continue
		var distance: float = turret.global_position.distance_squared_to(position)
		if distance <= best_distance:
			best_distance = distance
			best = turret
	return best


## ------------------------------------------------------------- pause menu ---

func is_pause_open() -> bool:
	return pause_menu != null and pause_menu.is_open()


## Открыть меню паузы: скрыть панель турели, снять фокус, остановить симуляцию.
func open_pause() -> void:
	if GameState.game_over or not GameState.running:
		return
	# Панель турели несовместима с модальным меню — закрываем её (и подсветку).
	_clear_placed_turret()
	get_viewport().gui_release_focus()
	GameClock.set_paused(true)
	pause_menu.open()
	hud.refresh()


## Закрыть меню и снять логическую паузу.
func close_pause() -> void:
	if pause_menu != null:
		pause_menu.close()
	GameClock.set_paused(false)
	hud.refresh()


func _on_pause_resume_requested() -> void:
	close_pause()


func _on_pause_restart_requested() -> void:
	if pause_menu != null:
		pause_menu.close()
	GameClock.set_paused(false)
	Events.screen_requested.emit("game", _params.duplicate(true))


func _on_pause_menu_requested() -> void:
	if pause_menu != null:
		pause_menu.close()
	GameClock.set_paused(false)
	Events.screen_requested.emit("menu", {})


## Внешняя пауза (HUD/GameClock) должна закрывать меню, чтобы состояние не
## разъезжалось: меню открыто ⇔ симуляция на паузе.
func _on_clock_paused_changed(paused: bool) -> void:
	if not paused and pause_menu != null and pause_menu.is_open():
		pause_menu.close()


func _on_pause_toggled() -> void:
	GameClock.toggle_pause()
	hud.refresh()


func _on_speed_toggled() -> void:
	GameClock.cycle_speed()
	hud.refresh()


func _on_restart_requested() -> void:
	Events.screen_requested.emit("game", _params)


func _on_menu_requested() -> void:
	Events.screen_requested.emit("menu", {})


func _on_match_finished(victory: bool) -> void:
	if pause_menu != null:
		pause_menu.close()
	GameClock.set_paused(true)
	hud.show_result(victory)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			_handle_escape()
			get_viewport().set_input_as_handled()
			return
		if is_pause_open():
			# Меню модально: пока оно открыто, игровые клавиши не работают.
			# Space возвращает в матч только с главной страницы (на странице
			# настроек он принадлежит сфокусированному контролу).
			if key == KEY_SPACE and not pause_menu.is_on_settings_page():
				close_pause()
				get_viewport().set_input_as_handled()
			return
		if key == KEY_SPACE:
			_on_pause_toggled()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_F:
			_on_speed_toggled()
			get_viewport().set_input_as_handled()
			return
		if key >= KEY_1 and key <= KEY_9:
			var index := key - KEY_1
			var buildable := GameState.available_turrets()
			if index < buildable.size():
				_on_turret_selected(buildable[index])
				get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton and event.pressed:
		# Пока пауза открыта, затемнение (STOP) съедает клики раньше нас;
		# страховка на случай нестандартного mouse_filter.
		if is_pause_open():
			return
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_RIGHT:
			_clear_placed_turret()
			_selected_turret = ""
			hud.set_selected_turret("")
			get_viewport().set_input_as_handled()
			return
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			var world_position := get_global_mouse_position()
			# Приоритет: клик по существующей турели -> панель инфо/апгрейды.
			var clicked = _find_turret_at(world_position)
			if clicked != null:
				_select_placed_turret(clicked)
				get_viewport().set_input_as_handled()
				return

			# Клик по пустому полю снимает выбор с построенной турели.
			_clear_placed_turret()
			if _selected_turret == "":
				return
			if world.build_turret(_selected_turret, world_position):
				hud.refresh()
			get_viewport().set_input_as_handled()


## Esc: страница настроек -> назад; панель турели -> закрыть; пауза -> Resume;
## иначе открыть меню паузы.
func _handle_escape() -> void:
	if is_pause_open():
		if pause_menu.is_on_settings_page():
			pause_menu.back_to_pause()
		else:
			close_pause()
		return
	if hud.has_turret_info():
		_clear_placed_turret()
		return
	if GameClock.paused:
		close_pause()
		return
	open_pause()
