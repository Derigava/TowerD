extends SceneTree
## S2 · Вложения и перепродажа на реальной Sim через публичный API.
##
## Для КАЖДОГО типа постройки из Sim.TYPES (18 id) проверяется:
##   * фактическая покупка: списана ровно цена типа, башня появилась, уровень 1;
##   * ветки улучшений: независимые строки upgrade_tracks/upgrade_stat (для типа без
##     строк — legacy upgrade(), как у портала), списание ровно показанной цены,
##     рост уровня строки, рост учтённого вложения в цене продажи;
##   * цена продажи: sell_value == 70% ФАКТИЧЕСКИ списанного материала (сумма
##     наблюдаемых дельт, а не константы), и sell() начисляет ровно эту сумму;
##   * JSON roundtrip checkpoint: stringify/parse/restore сохраняет материал, башню,
##     уровни строк, цены строк и цену продажи;
##   * продажа после восстановления: возврат равен показанной цене, повторная продажа
##     отклоняется без начисления, повторная загрузка того же сейва не дублирует доход;
##   * отсутствие прибыли от повторения: три цикла «купил/продал» строго уменьшают
##     материал, возврат всегда меньше цены покупки;
##   * отказ при недостатке средств: build/upgrade/upgrade_stat возвращают false,
##     last_error объясняет причину, состояние (checkpoint JSON) не меняется.
##
## Плюс отдельный блок: продажа носителя со подключённым модификатором и продажа
## самого модификатора не теряют и не удваивают материал.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil -s tests/resale_test.gd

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

## Возврат, посчитанный ровно той же формулой, что в Sim.sell_value, но от
## фактически списанной суммы: тест не подменяет экономику своими числами.
func _refund(spent: int) -> int:
	return int(round(float(spent) * Sim.SELL_RATIO))

func _run() -> void:
	var types: Array = Sim.TYPES.keys()
	eq(types.size(), 18, "каталог содержит 18 типов построек")
	for id in types:
		_check_type(String(id))
	_check_attached_pair_resale()
	print("resale_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- helpers
## Первая клетка, где публичный API разрешает постройку этого типа (метки 100
## материала хватает на любой тип: максимум 40).
func _find_cell(s, id: String) -> Vector2i:
	for y in range(Sim.HEIGHT):
		for x in range(Sim.WIDTH):
			var cell := Vector2i(x, y)
			if not s.buildable(cell):
				continue
			if s.build_error(cell, id) != "":
				continue
			return cell
	return Vector2i(-1, -1)

# ---------------------------------------------------------------- per type
func _check_type(id: String) -> void:
	var cost: int = int(Sim.TYPES[id]["cost"])
	var s = Sim.new()
	var cell := _find_cell(s, id)
	ok(cell.x >= 0, "%s: найдена клетка, где постройка возможна" % id)
	if cell.x < 0:
		return

	# ---- фактическая покупка
	var before: int = int(s.material)
	ok(s.build(cell, id), "%s: постройка принята" % id)
	eq(s.material, before - cost, "%s: списана ровно цена постройки" % id)
	ok(s.towers.has(cell), "%s: башня стоит на клетке" % id)
	if not s.towers.has(cell):
		return
	eq(String(s.towers[cell]["id"]), id, "%s: тип башни совпадает с покупкой" % id)
	eq(int(s.towers[cell]["level"]), 1, "%s: новая башня уровня 1" % id)
	var spent: int = before - int(s.material)
	eq(s.sell_value(cell), _refund(spent), "%s: цена продажи = 70%% вложенного" % id)

	# Бюджет для проверки веток: покупка уже сверена выше, дальше важен факт списания.
	s.material = 1000
	var rows: Dictionary = s.upgrade_tracks(cell)
	if rows.is_empty():
		# Тип без независимых строк (портал): единственная ветка — legacy upgrade().
		var ucost: int = s.upgrade_cost(cell)
		ok(ucost > 0, "%s: цена группового улучшения доступна" % id)
		var m0: int = int(s.material)
		ok(s.upgrade(cell), "%s: групповое улучшение принято" % id)
		eq(s.material, m0 - ucost, "%s: списана цена группового улучшения" % id)
		eq(int(s.towers[cell]["level"]), 2, "%s: уровень вырос на 1" % id)
		spent += m0 - int(s.material)
		eq(s.sell_value(cell), _refund(spent), "%s: цена продажи учитывает вложение" % id)
		ok(s.upgrade_tracks(cell).is_empty(), "%s: у типа нет строк улучшений" % id)
	else:
		for stat in rows:
			var st := String(stat)
			var row_cost: int = int(rows[stat]["cost"])
			var lvl: int = int(rows[stat]["level"])
			ok(row_cost > 0, "%s/%s: у строки улучшения есть цена" % [id, st])
			var m1: int = int(s.material)
			ok(s.upgrade_stat(cell, st), "%s/%s: ветка улучшения принята" % [id, st])
			eq(s.material, m1 - row_cost, "%s/%s: списана ровно цена строки" % [id, st])
			var after_rows: Dictionary = s.upgrade_tracks(cell)
			eq(int(after_rows[st]["level"]), lvl + 1, "%s/%s: уровень строки вырос на 1" % [id, st])
			spent += m1 - int(s.material)
			eq(s.sell_value(cell), _refund(spent), "%s/%s: цена продажи учитывает вложение" % [id, st])
		var bank: int = int(s.material)
		ok(not s.upgrade_stat(cell, "bogus"), "%s: несуществующая ветка отклонена" % id)
		ok(String(s.last_error) != "", "%s: причина отказа ветки записана" % id)
		eq(s.material, bank, "%s: отказ ветки не списал материал" % id)

	# ---- JSON roundtrip checkpoint
	var data: Dictionary = s.checkpoint()
	var rt: Variant = JSON.parse_string(JSON.stringify(data))
	ok(rt is Dictionary, "%s: checkpoint сериализуется в JSON и читается обратно" % id)
	if not (rt is Dictionary):
		return
	var s2 = Sim.new()
	ok(s2.restore(rt), "%s: сохранение восстанавливается" % id)
	eq(s2.material, s.material, "%s: материал переживает roundtrip" % id)
	ok(s2.towers.has(cell), "%s: башня на месте после roundtrip" % id)
	if not s2.towers.has(cell):
		return
	var refund: int = s2.sell_value(cell)
	eq(refund, s.sell_value(cell), "%s: цена продажи переживает roundtrip" % id)
	eq(int(s2.towers[cell]["level"]), int(s.towers[cell]["level"]), "%s: уровень переживает roundtrip" % id)
	if not rows.is_empty():
		var r_src: Dictionary = s.upgrade_tracks(cell)
		var r_dst: Dictionary = s2.upgrade_tracks(cell)
		for stat in rows:
			var st2 := String(stat)
			eq(int(r_dst[st2]["level"]), int(r_src[st2]["level"]), "%s/%s: уровень строки переживает roundtrip" % [id, st2])
			eq(int(r_dst[st2]["cost"]), int(r_src[st2]["cost"]), "%s/%s: цена строки переживает roundtrip" % [id, st2])

	# ---- продажа после восстановления
	var bank2: int = int(s2.material)
	ok(s2.sell(cell), "%s: продажа после восстановления принята" % id)
	eq(s2.material, bank2 + refund, "%s: возврат после загрузки равен показанной цене" % id)
	ok(not s2.towers.has(cell), "%s: башня снята продажей" % id)
	eq(s2.sell_value(cell), 0, "%s: цена продажи пустой клетки 0" % id)
	ok(not s2.sell(cell), "%s: повторная продажа той же клетки отклонена" % id)
	eq(s2.material, bank2 + refund, "%s: повторная продажа не начислила материал" % id)
	ok(s2.restore(rt), "%s: повторная загрузка того же сейва" % id)
	eq(s2.material, bank2, "%s: повторная загрузка не дублирует доход" % id)
	ok(s2.sell(cell), "%s: продажа после повторной загрузки принята" % id)
	eq(s2.material, bank2 + refund, "%s: после второй загрузки возврат тот же" % id)

	# ---- отсутствие прибыли от повторения
	var s3 = Sim.new()
	var bank3: int = int(s3.material)
	var start3: int = bank3
	for n in range(3):
		ok(s3.build(cell, id), "%s: покупка в цикле %d" % [id, n + 1])
		eq(int(s3.material), bank3 - cost, "%s: покупка в цикле %d списала цену" % [id, n + 1])
		var r: int = s3.sell_value(cell)
		ok(r < cost, "%s: возврат меньше цены покупки (цикл %d)" % [id, n + 1])
		ok(s3.sell(cell), "%s: продажа в цикле %d" % [id, n + 1])
		eq(int(s3.material), bank3 - cost + r, "%s: в цикле %d начислен ровно возврат" % [id, n + 1])
		ok(int(s3.material) < bank3, "%s: цикл %d не приносит прибыли" % [id, n + 1])
		bank3 = int(s3.material)
	ok(bank3 < start3, "%s: три цикла перепродажи уменьшили материал" % id)

	# ---- отказ при недостатке средств без изменения состояния
	var s4 = Sim.new()
	s4.material = 0
	var snap: String = JSON.stringify(s4.checkpoint())
	ok(not s4.build(cell, id), "%s: постройка без средств отклонена" % id)
	eq(String(s4.last_error), "Недостаточно материала", "%s: причина отказа покупки" % id)
	ok(not s4.towers.has(cell), "%s: отказ покупки не создал башню" % id)
	eq(JSON.stringify(s4.checkpoint()), snap, "%s: отказ покупки не изменил состояние" % id)
	s4.material = cost
	ok(s4.build(cell, id), "%s: постройка за точную цену" % id)
	eq(int(s4.material), 0, "%s: покупка обнулила материал" % id)
	var snap2: String = JSON.stringify(s4.checkpoint())
	if rows.is_empty():
		ok(not s4.upgrade(cell), "%s: улучшение без средств отклонено" % id)
		eq(String(s4.last_error), "Недостаточно материала", "%s: причина отказа улучшения" % id)
		eq(JSON.stringify(s4.checkpoint()), snap2, "%s: отказ улучшения не изменил состояние" % id)
	else:
		for stat in rows:
			var st3 := String(stat)
			ok(not s4.upgrade_stat(cell, st3), "%s/%s: улучшение без средств отклонено" % [id, st3])
			eq(String(s4.last_error), "Недостаточно материала", "%s/%s: причина отказа улучшения" % [id, st3])
		eq(JSON.stringify(s4.checkpoint()), snap2, "%s: отказы улучшений не изменили состояние" % id)

# ---------------------------------------------------------------- attached resale
## Продажа носителя не должна терять или удваивать материал; проданный модификатор
## освобождается, а его возврат считается по его собственному вложению.
func _check_attached_pair_resale() -> void:
	var s = Sim.new()
	var host := Vector2i(4, 2)
	var mod := Vector2i(4, 1)
	s.material = 1000
	ok(s.build(host, "turret"), "пара: носитель построен")
	ok(s.build(mod, "link"), "пара: модификатор построен")
	var host_cost: int = int(Sim.TYPES["turret"]["cost"])
	var mod_cost: int = int(Sim.TYPES["link"]["cost"])
	eq(int(s.material), 1000 - host_cost - mod_cost, "пара: обе покупки списаны ровно")
	ok(s.attach(mod, host), "пара: модификатор подключён к носителю")
	var mod_refund: int = s.sell_value(mod)
	var m0: int = int(s.material)
	ok(s.sell(mod), "пара: модификатор продан при подключении")
	eq(s.material, m0 + mod_refund, "пара: возврат модификатора равен цене продажи")
	eq(int(s.towers[host]["mods"].size()), 0, "пара: носитель больше не держит проданный модификатор")
	ok(not s.towers.has(mod), "пара: модификатор снят с поля")
	# Носитель с подключённым модификатором: продажа освобождает модификатор.
	var s2 = Sim.new()
	s2.material = 1000
	ok(s2.build(host, "turret") and s2.build(mod, "link"), "пара2: обе башни построены")
	ok(s2.attach(mod, host), "пара2: связь установлена")
	var host_refund: int = s2.sell_value(host)
	var mod_refund2: int = s2.sell_value(mod)
	var b0: int = int(s2.material)
	ok(s2.sell(host), "пара2: носитель продан")
	eq(s2.material, b0 + host_refund, "пара2: возврат носителя равен цене продажи")
	ok(s2.towers.has(mod), "пара2: модификатор остался на поле")
	if s2.towers.has(mod):
		eq(s2.towers[mod]["host"], Sim.SENTINEL, "пара2: модификатор освобождён (host = SENTINEL)")
		eq(s2.sell_value(mod), mod_refund2, "пара2: цена продажи модификатора не изменилась")
		var b1: int = int(s2.material)
		ok(s2.sell(mod), "пара2: освобождённый модификатор продан")
		eq(s2.material, b1 + mod_refund2, "пара2: возврат модификатора начислен ровно")
	eq(int(s2.material), 1000 - host_cost - mod_cost + host_refund + mod_refund2, "пара2: итог перепродажи пары без прибыли")

	# Пара через сохранение: связь и вложения переживают roundtrip, продажа после
	# восстановления возвращает ровно те же суммы.
	var s3 = Sim.new()
	s3.material = 1000
	ok(s3.build(host, "turret") and s3.build(mod, "link"), "пара3: обе башни построены")
	ok(s3.attach(mod, host), "пара3: связь установлена")
	var rt3: Variant = JSON.parse_string(JSON.stringify(s3.checkpoint()))
	ok(rt3 is Dictionary, "пара3: checkpoint пары сериализуется в JSON")
	if not (rt3 is Dictionary):
		return
	var s4 = Sim.new()
	ok(s4.restore(rt3), "пара3: сохранение с парой восстанавливается")
	if not (s4.towers.has(host) and s4.towers.has(mod)):
		ok(false, "пара3: обе башни на месте после загрузки")
		return
	eq(int(s4.towers[host]["mods"].size()), 1, "пара3: связь переживает roundtrip")
	eq(s4.sell_value(host), s3.sell_value(host), "пара3: цена продажи носителя после загрузки")
	eq(s4.sell_value(mod), s3.sell_value(mod), "пара3: цена продажи модификатора после загрузки")
	var r_host: int = s4.sell_value(host)
	var r_mod: int = s4.sell_value(mod)
	var bank4: int = int(s4.material)
	ok(s4.sell(host), "пара3: носитель продан после загрузки")
	ok(s4.sell(mod), "пара3: модификатор продан после загрузки")
	eq(s4.material, bank4 + r_host + r_mod, "пара3: возврат пары после загрузки равен цене продажи")
