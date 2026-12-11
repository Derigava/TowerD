extends Node
## Автотесты панели выбранной турели (headless).
## Запуск: godot --headless --path game res://tests/TestTurretInfo.tscn
##
## Проверяется только UI-слой: панель читает Turret.get_stats_snapshot(),
## апгрейд/продажа идут через Turret.upgrade()/GameWorld.sell_turret().
## Числа (20/30/50, 15 -> 30, sell 7) взяты из turrets.json/AS2 и обязаны
## совпадать с TestTurretUpgrades — здесь они не пересчитываются вручную.

const WorldScript := preload("res://scripts/world/game_world.gd")
const HUD_SCENE := preload("res://scenes/ui/HUD.tscn")

const BUILD_POINT := Vector2(250.0, 300.0)

var _passed := 0
var _failed := 0

var _world = null
var _hud = null
var _panel: Control = null


func _ready() -> void:
	print("=== TestTurretInfo ===")
	await _run_all()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	if Audio.has_method("stop_all"):
		Audio.stop_all()
	await get_tree().process_frame
	get_tree().quit(0 if _failed == 0 else 1)


func _run_all() -> void:
	GameState.start_match({
		"mode": "normal", "difficulty": "easy", "map_id": "map1", "cash": 30, "lives": 10,
	})
	GameState.game_over = false

	_world = WorldScript.new()
	add_child(_world)
	_world.setup({"map_id": "map1", "mode": "normal", "difficulty": "easy"})
	GameState.game_over = false

	# --- постройка Blue за 10 ------------------------------------------------
	_check("build: Blue for 10", _world.build_turret("Blue", BUILD_POINT))
	_check("build: cash 30 - 10 = 20", GameState.cash == 20, "cash=%d" % GameState.cash)
	_check("build: one turret", _world.turrets.size() == 1, "count=%d" % _world.turrets.size())
	var turret = _world.turrets[0] if not _world.turrets.is_empty() else null
	if turret == null:
		return

	# --- HUD + панель --------------------------------------------------------
	_hud = HUD_SCENE.instantiate()
	add_child(_hud)
	_hud.setup(_world)
	_panel = _hud.find_child("TurretInfo", true, false)
	_check("hud: turret info panel instantiated", _panel != null)
	if _panel == null:
		return
	_check("panel: hidden by default", not _panel.visible)
	_check("panel: root ignores mouse", _panel.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	_check("panel: root exists in HUD tree", _panel.is_inside_tree())

	_hud.show_turret_info(turret)
	await get_tree().process_frame
	_check("panel: visible after show_turret_info", _panel.visible)
	_check("panel: HUD knows active turret", _hud.has_turret_info())

	var panel_box: Control = _panel.find_child("Panel", true, false)
	_check("panel: PanelContainer stops mouse",
		panel_box != null and panel_box.mouse_filter == Control.MOUSE_FILTER_STOP)
	_check("panel: title is display_name",
		(_panel.find_child("Title", true, false) as Label).text == "Cannon",
		(_panel.find_child("Title", true, false) as Label).text)
	_check("panel: subtitle is weapon_type",
		(_panel.find_child("WeaponType", true, false) as Label).text == "Bullet")

	var damage_button: Button = _panel.find_child("UpgradeDamage", true, false)
	var range_button: Button = _panel.find_child("UpgradeRange", true, false)
	var rate_button: Button = _panel.find_child("UpgradeRate", true, false)
	var sell_button: Button = _panel.find_child("SellButton", true, false)
	_check("panel: 3 upgrade buttons + sell",
		damage_button != null and range_button != null and rate_button != null
			and sell_button != null)
	if damage_button == null or range_button == null or rate_button == null or sell_button == null:
		return

	_check("panel: damage cost 20 in label",
		damage_button.text.contains("$20"), damage_button.text)
	_check("panel: range cost 30 in label",
		range_button.text.contains("$30"), range_button.text)
	_check("panel: rate cost 50 in label",
		rate_button.text.contains("$50"), rate_button.text)
	_check("panel: sell value 7 in label", sell_button.text.contains("$7"), sell_button.text)
	_check("panel: damage tooltip 15 -> 30",
		damage_button.tooltip_text.contains("15") and damage_button.tooltip_text.contains("30"),
		damage_button.tooltip_text)
	_check("panel: only damage affordable at $20",
		not damage_button.disabled and range_button.disabled and rate_button.disabled,
		"damage=%s range=%s rate=%s" % [str(damage_button.disabled), str(range_button.disabled), str(rate_button.disabled)])

	# Панель не перекрывает нижний магазин и стоит у правого края поля.
	var panel_rect := panel_box.get_global_rect()
	_check("layout: width ~212", absf(panel_rect.size.x - 212.0) <= 2.0,
		"size=%s" % str(panel_rect.size))
	_check("layout: right edge inside field", panel_rect.end.x <= 720.0,
		"end=%s" % str(panel_rect.end))
	_check("layout: above bottom bar (535-52)", panel_rect.end.y <= 483.0,
		"end=%s" % str(panel_rect.end))

	# --- закрытие крестиком --------------------------------------------------
	var close_button: Button = _panel.find_child("CloseButton", true, false)
	_check("panel: close button exists", close_button != null)
	if close_button != null:
		close_button.pressed.emit()
		_check("panel: close hides panel", not _panel.visible)
		_check("panel: close clears HUD state", not _hud.has_turret_info())

	# --- апгрейд через панель ------------------------------------------------
	_hud.show_turret_info(turret)
	await get_tree().process_frame
	var cash_before: int = GameState.cash
	damage_button.pressed.emit()

	_check("upgrade: damage from panel spends 20", GameState.cash == cash_before - 20,
		"before=%d after=%d" % [cash_before, GameState.cash])
	_check("upgrade: damage 15 -> 30",
		is_equal_approx(turret.get_effective_damage(), 30.0),
		str(turret.get_effective_damage()))
	_check("upgrade: level 1", turret.damage_level == 1, str(turret.damage_level))
	await get_tree().process_frame
	_check("upgrade: value label refreshed",
		(_panel.find_child("DamageValue", true, false) as Label).text == "30",
		(_panel.find_child("DamageValue", true, false) as Label).text)
	_check("upgrade: level label refreshed",
		(_panel.find_child("DamageLevel", true, false) as Label).text == "Lv 1/9",
		(_panel.find_child("DamageLevel", true, false) as Label).text)
	_check("upgrade: percent bar refreshed",
		is_equal_approx((_panel.find_child("DamageBar", true, false) as ProgressBar).value, 11.0),
		str((_panel.find_child("DamageBar", true, false) as ProgressBar).value))
	_check("upgrade: panel still open", _panel.visible)
	_check("upgrade: next damage cost 50 in label",
		damage_button.text.contains("$50"), damage_button.text)
	_check("cash_changed: upgrade buttons disabled at $0",
		damage_button.disabled and range_button.disabled and rate_button.disabled)

	# --- продажа через панель (после апгрейда: ceil(30 * 0.7) = 21) ----------
	var expected_sell: int = turret.get_sell_value()
	_check("sell: upgraded value ceil(30*0.7) == 21", expected_sell == 21, str(expected_sell))
	_check("sell: label matches snapshot ($21)", sell_button.text.contains("$21"), sell_button.text)

	var cash_before_sell: int = GameState.cash
	sell_button.pressed.emit()
	_check("sell: panel hidden after sale", not _panel.visible)
	_check("sell: turret removed", _world.turrets.is_empty(),
		"count=%d" % _world.turrets.size())
	_check("sell: cash +21", GameState.cash == cash_before_sell + expected_sell,
		"before=%d after=%d" % [cash_before_sell, GameState.cash])
	_check("sell: selection cleared", GameState.turret_count == 0)

	# --- базовая цена продажи 7 у новой башни --------------------------------
	_check("build: second Blue", _world.build_turret("Blue", BUILD_POINT))
	var turret2 = _world.turrets[0] if not _world.turrets.is_empty() else null
	_check("build: second turret exists", turret2 != null)
	if turret2 == null:
		return
	_check("sell: base value ceil(10*0.7) == 7", turret2.get_sell_value() == 7,
		str(turret2.get_sell_value()))

	_hud.show_turret_info(turret2)
	await get_tree().process_frame
	_check("panel: reopens for another turret", _panel.visible)
	sell_button = _panel.find_child("SellButton", true, false)
	_check("panel: new sell label $7", sell_button.text.contains("$7"), sell_button.text)
	var cash_before_sell2: int = GameState.cash
	sell_button.pressed.emit()
	_check("sell: second sale returns 7", GameState.cash == cash_before_sell2 + 7,
		"before=%d after=%d" % [cash_before_sell2, GameState.cash])
	_check("sell: world empty again", _world.turrets.is_empty())

	# --- очистка -------------------------------------------------------------
	if is_instance_valid(_hud):
		_hud.queue_free()
	_hud = null
	_panel = null
	_world.queue_free()
	_world = null
	await get_tree().process_frame


func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else "  (" + detail + ")"
		print("FAIL: " + title + suffix)
