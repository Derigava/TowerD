extends SceneTree
## S2 — карточка улучшения: цена и результат ДО покупки (docs/planning/merge.md §2).
##
## Проверяет HUD-часть контракта Sim.upgrade_tracks(cell):
##   * строка параметра показывает текущую и будущую величину, единицу и цену
##     («Сила · ур. 1/3 · 4 → 5,6 урона · 12»);
##   * HUD печатает РОВНО то, что дала симуляция, и не считает формулы сам;
##   * у максимума стрелки нет, остаётся текущая величина и «порог достигнут»;
##   * строка без current/next/unit сохраняет старый вид (совместимость с mock);
##   * у луча нет выдуманного интервала (нет «0 с» и стрелки в строке «Темп»);
##   * смена выделения и покупка сразу обновляют карточку;
##   * подпись связи яда говорит о повторных ударах по отравленной цели с
##     ограничением частоты, а не о «каждом тике»;
##   * панель с тремя строками укладывается в 960×540 и 1152×648 без обрезки.
##
## Run from the repo root:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/upgrade_preview_hud_test.gd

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
	var p := "res://tests/.tmp_upg_preview_hud_%d.cfg" % _tmp_idx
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

func _btn(hud, st: String) -> Button:
	var btns: Dictionary = hud._stat_buttons
	if not btns.has(st):
		return null
	return btns[st] as Button

func _text(hud, st: String) -> String:
	var b := _btn(hud, st)
	return "" if b == null else b.tooltip_text

## Independent Russian number formatting the HUD must produce: integers without a
## fraction, otherwise up to 2 decimals with a comma and no trailing zeros.
func _num(v: float) -> String:
	var r := roundf(v)
	if absf(v - r) < 0.0005:
		return str(int(r))
	var s := "%.2f" % v
	while s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	if s.ends_with("."):
		s = s.substr(0, s.length() - 1)
	return s.replace(".", ",")

func _unit_caption(unit: String) -> String:
	match unit:
		"урон":
			return " урона"
		"с", "кл.", "урон/с":
			return " " + unit
	return "" if unit == "" else " " + unit

## The whole row caption built independently from the sim's row dictionary.
func _expected(hud, st: String, row: Dictionary) -> String:
	var lvl: int = int(row.get("level", 1))
	var target: int = int(row.get("target", 0))
	var cost: int = int(row.get("cost", -1))
	var head := "%s · ур. %d/%d" % [hud._stat_label(st), lvl, target] if target > 0 \
		else "%s · ур. %d" % [hud._stat_label(st), lvl]
	if row.has("current"):
		head += " · " + _num(float(row["current"]))
		if row.has("next"):
			head += " → " + _num(float(row["next"]))
		head += _unit_caption(String(row.get("unit", "")))
	if cost < 0:
		return head + " · порог достигнут"
	return head + " · %d" % cost

## Fresh sim with one built tower on the first free cell that accepts it.
func _fresh_with(id: String) -> Dictionary:
	var s = Sim.new()
	s.material = 100000
	for c in [Vector2i(4, 2), Vector2i(2, 1), Vector2i(9, 1), Vector2i(9, 5), Vector2i(2, 5)]:
		if s.buildable(c) and s.build(c, id):
			return {"sim": s, "cell": c}
	ok(false, "could not build " + id)
	return {"sim": s, "cell": Vector2i(-1, -1)}

func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	# --- данные симуляции доходят до строки без пересчёта в HUD ---
	test_rows_show_current_next_unit_and_price()
	test_hud_prints_given_numbers_without_formulas()
	test_rows_without_preview_keep_old_hint()
	# --- максимум, покупка, смена выделения ---
	test_max_row_has_no_arrow()
	test_purchase_updates_current_price_and_next()
	test_selection_switch_updates_preview()
	# --- честность неподдерживаемой механики и подписи связи ---
	test_laser_has_no_fabricated_interval()
	test_poison_link_caption_is_rate_limited()
	test_old_hints_preserved()
	# --- раскладка ---
	await test_panel_fits_960_and_1152()
	for p in _tmp_paths:
		DirAccess.remove_absolute(p)
	print("upgrade_preview_hud_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- wiring
func test_rows_show_current_next_unit_and_price() -> void:
	var built := _fresh_with("turret")
	var s = built["sim"]
	var cell: Vector2i = built["cell"]
	var hud = _mk_hud(s)
	hud._select(cell)
	var rows: Dictionary = s.upgrade_tracks(cell)
	for st in ["rate", "damage", "range"]:
		ok(rows.has(st), "тураль: строка %s есть" % st)
		var row: Dictionary = rows[st]
		ok(row.has("current") and row.has("next") and row.has("unit"),
			"тураль %s: current/next/unit приходят из симуляции" % st)
		var b := _btn(hud, st)
		ok(b != null and b.visible, "тураль %s: кнопка строки видима" % st)
		if b == null:
			continue
		eq(b.text,hud._stat_label(st),"only stat on button")
		eq(b.get_node("Price").text,"%d мат." % row.cost,"right aligned price")
		eq(b.tooltip_text, _expected(hud, st, row), "тураль %s: подпись содержит величину, единицу и цену" % st)
		ok(b.tooltip_text.find("→") != -1, "тураль %s: есть стрелка к будущему значению" % st)
		ok(b.tooltip_text.find(" · %d" % int(row["cost"])) != -1, "тураль %s: цена видна в строке" % st)
		ok(b.tooltip_text.find("ур. %d/%d" % [int(row["level"]), int(row["target"])]) != -1,
			"тураль %s: уровень и порог сохранены" % st)
	# Единицы — те же, что отдаёт симуляция, без выдуманных обозначений.
	eq(String(rows["damage"]["unit"]), "урон", "урон измеряется в «урон»")
	ok(_text(hud, "damage").find("урона") != -1, "строка урона показывает «урона»")
	eq(String(rows["range"]["unit"]), "кл.", "дальность измеряется в клетках")
	ok(_text(hud, "range").find(" кл.") != -1, "строка дальности показывает «кл.»")
	eq(String(rows["rate"]["unit"]), "с", "темп измеряется в секундах")
	ok(_text(hud, "rate").find(" с") != -1, "строка темпа показывает «с»")
	var cur := float(rows["damage"]["current"])
	var nxt := float(rows["damage"]["next"])
	ok(nxt > cur, "будущий урон больше текущего (%.2f > %.2f)" % [nxt, cur])

func test_hud_prints_given_numbers_without_formulas() -> void:
	# Странные, но валидные числа: если HUD начнёт считать сам, они совпадут с
	# формулой боя случайно — поэтому значения заведомо не из неё.
	var built := _fresh_with("turret")
	var hud = _mk_hud(built["sim"])
	hud._select(built["cell"])
	var row := {"level": 2, "cost": 15, "target": 3,
		"current": 1234.5, "next": 6789.25, "unit": "урон/с"}
	var text: String = hud._stat_row_text("damage", row)
	ok(text.find("1234,5 → 6789,25 урон/с") != -1,
		"HUD печатает ровно переданные значения с запятой и единицей: " + text)
	ok(text.find(" · 15") != -1, "HUD печатает переданную цену")
	eq(text, _expected(hud, "damage", row), "подпись целиком собирается из полей строки")

func test_rows_without_preview_keep_old_hint() -> void:
	# Старый контракт (mock/чужая симуляция): полей current/next/unit нет.
	var built := _fresh_with("turret")
	var hud = _mk_hud(built["sim"])
	hud._select(built["cell"])
	var legacy := {"level": 2, "cost": 15, "target": 3}
	var text: String = hud._stat_row_text("damage", legacy)
	eq(text, "%s · ур. 2/3 · 15" % hud._stat_label("damage"),
		"строка без превью сохраняет старый вид (уровень/порог/цена)")
	ok(text.find("→") == -1, "без превью стрелки нет — ничего не выдумано")
	ok(text.find("ур.") != -1, "старая подсказка про уровень сохранена")
	# строка без target (тип без порога) тоже остаётся старой
	var no_target := {"level": 1, "cost": 8}
	eq(hud._stat_row_text("rate", no_target), "%s · ур. 1 · 8" % hud._stat_label("rate"),
		"строка без порога сохраняет вид «ур. N · цена»")

# ---------------------------------------------------------------- max / buy
func test_max_row_has_no_arrow() -> void:
	var built := _fresh_with("turret")
	var s = built["sim"]
	var cell: Vector2i = built["cell"]
	var hud = _mk_hud(s)
	hud._select(cell)
	# Чистая строка максимума: next отсутствует, current остаётся.
	var maxed := {"level": 3, "cost": -1, "target": 3, "current": 5.6, "unit": "урон"}
	var text: String = hud._stat_row_text("damage", maxed)
	ok(text.find("→") == -1, "на максимуме стрелки нет")
	ok(text.find("5,6 урона") != -1, "на максимуме видна текущая величина")
	ok(text.find("порог достигнут") != -1, "на максимуме видно, что порог достигнут")
	# Реальная покупка до максимума: next пропадает у самой строки.
	for i in range(40):
		var r: Dictionary = s.upgrade_tracks(cell)["damage"]
		if int(r.get("cost", -1)) < 0:
			break
		hud._do_upgrade_stat("damage")
	var row: Dictionary = s.upgrade_tracks(cell)["damage"]
	eq(int(row["level"]), int(row["target"]), "урон доведён до порога-максимума")
	eq(int(row["cost"]), -1, "у максимума цена -1")
	ok(not row.has("next"), "у максимума next отсутствует")
	ok(row.has("current"), "у максимума current остаётся")
	var btn := _btn(hud, "damage")
	ok(btn != null and btn.tooltip_text.find("→") == -1, "кнопка максимума без стрелки")
	ok(btn != null and btn.disabled, "кнопка максимума недоступна")
	ok(btn != null and btn.tooltip_text.find(_num(float(row["current"]))) != -1,
		"кнопка максимума показывает величину")

func test_purchase_updates_current_price_and_next() -> void:
	var built := _fresh_with("turret")
	var s = built["sim"]
	var cell: Vector2i = built["cell"]
	var hud = _mk_hud(s)
	hud._select(cell)
	var before: Dictionary = s.upgrade_tracks(cell)["damage"]
	var before_text := _text(hud, "damage")
	var material: int = int(s.material)
	hud._do_upgrade_stat("damage")
	var after: Dictionary = s.upgrade_tracks(cell)["damage"]
	eq(int(after["level"]), 2, "покупка подняла уровень строки урона")
	eq(int(s.material), material - int(before["cost"]), "покупка списала ровно цену строки")
	ok(absf(float(after["current"]) - float(before["next"])) < 0.001,
		"новое current равно прежнему next (прогноз совпал с покупкой)")
	ok(float(after["next"]) > float(after["current"]), "после покупки есть следующий шаг")
	var after_text := _text(hud, "damage")
	ok(after_text != before_text, "подпись строки обновилась после покупки")
	ok(after_text.find(_num(float(after["current"]))) != -1, "в подписи новое текущее значение")
	ok(after_text.find("→ " + _num(float(after["next"]))) != -1, "в подписи новая будущая величина")
	ok(after_text.find(" · %d" % int(after["cost"])) != -1, "в подписи новая цена")
	ok(after_text.find("ур. %d/" % int(after["level"])) != -1, "в подписи новый уровень")

func test_selection_switch_updates_preview() -> void:
	var s = Sim.new()
	s.material = 100000
	ok(s.build(Vector2i(4, 2), "turret"), "турель построена")
	ok(s.build(Vector2i(2, 1), "tentacles"), "щупальца построены")
	var hud = _mk_hud(s)
	hud._select(Vector2i(4, 2))
	var turret_text := _text(hud, "damage")
	var turret_row: Dictionary = s.upgrade_tracks(Vector2i(4, 2))["damage"]
	hud._select(Vector2i(2, 1))
	var tent_text := _text(hud, "damage")
	var tent_row: Dictionary = s.upgrade_tracks(Vector2i(2, 1))["damage"]
	ok(turret_text != tent_text, "смена выделения меняет строку урона")
	ok(turret_text.find(_num(float(turret_row["current"]))) != -1,
		"у турели показано её текущее значение")
	ok(tent_text.find(_num(float(tent_row["current"]))) != -1,
		"у щупалец показано их текущее значение")
	ok(tent_text.find(_num(float(tent_row["next"]))) != -1,
		"у щупалец показано их будущее значение")
	ok(float(tent_row["current"]) != float(turret_row["current"]),
		"величины разных башен различаются")
	hud._select(Vector2i(4, 2))
	eq(_text(hud, "damage"), turret_text, "возврат выделения возвращает прежнюю строку")

# ---------------------------------------------------------------- honesty
func test_laser_has_no_fabricated_interval() -> void:
	var built := _fresh_with("laser")
	var s = built["sim"]
	var cell: Vector2i = built["cell"]
	var hud = _mk_hud(s)
	hud._select(cell)
	var rows: Dictionary = s.upgrade_tracks(cell)
	ok(rows.has("rate"), "у лазера есть строка темпа")
	var rate: Dictionary = rows["rate"]
	ok(not rate.has("current") and not rate.has("next") and not rate.has("unit"),
		"у луча нет интервала: строка темпа без чисел")
	var text := _text(hud, "rate")
	ok(text.find("→") == -1, "строка темпа лазера без стрелки")
	ok(text.find("0 с") == -1, "нет выдуманного «0 с»")
	ok(text.find("ур.") != -1, "уровень строки темпа сохранён")
	var dmg: Dictionary = rows["damage"]
	eq(String(dmg.get("unit", "")), "урон/с", "урон лазера измеряется в урон/с")
	ok(_text(hud, "damage").find("урон/с") != -1, "строка урона лазера показывает урон/с")
	ok(_text(hud, "damage").find("→") != -1, "урон лазера прогнозируется стрелкой")

func test_poison_link_caption_is_rate_limited() -> void:
	var s = Sim.new()
	s.material = 100000
	ok(s.build(Vector2i(5, 2), "turret"), "носитель турель построен")
	ok(s.build(Vector2i(6, 2), "poison"), "яд построен рядом")
	if not (s.towers[Vector2i(5, 2)].get("mods", []) as Array).has(Vector2i(6, 2)):
		s.attach(Vector2i(6, 2), Vector2i(5, 2))
	var hud = _mk_hud(s)
	hud._select(Vector2i(5, 2))
	var caption := String(hud._mod_bonus_text("poison"))
	ok(caption.find("повторные удары") != -1, "подпись яда говорит о повторных ударах: " + caption)
	ok(caption.find("отравленной цели") != -1, "подпись яда уточняет «по отравленной цели»")
	ok(caption.find("доп. урон") != -1, "подпись яда обещает дополнительный урон")
	ok(caption.find("частот") != -1, "подпись яда упоминает ограничение частоты")
	ok(caption.find("каждое попадание") == -1, "старая формулировка «каждое попадание» убрана")
	var info := String(hud._lbl_action_info.tooltip_text)
	ok(info.find("повторные удары") != -1, "панель носителя показывает уточнённую подпись яда")
	ok(info.find("ограничением частоты") != -1, "подпись яда в панели не обрезана переносом")
	eq(info.count("Связь"), 1, "у связи ровно одна строка, перенос не создаёт дубль")

# ---------------------------------------------------------------- hints / layout
func test_old_hints_preserved() -> void:
	var built := _fresh_with("turret")
	var s = built["sim"]
	var cell: Vector2i = built["cell"]
	var hud = _mk_hud(s)
	hud._select(cell)
	var info := String(hud._lbl_action_info.tooltip_text)
	ok(info.contains("Беглый огонь") and info.contains("сила 4 + темп 4"), "панель объясняет пороги особой атаки")
	ok(info.find("Дальность:") != -1, "старая строка дальности сохранена")
	ok(String(hud._type_name("turret")) != "", "имя башни доступно")
	for i in range(40):
		if int(s.upgrade_tracks(cell)["damage"].get("cost", -1)) < 0:
			break
		hud._do_upgrade_stat("damage")
	var btn := _btn(hud, "damage")
	ok(btn != null and btn.tooltip_text.find("порог достигнут") != -1,
		"на максимуме строка сообщает о достигнутом пороге")
	ok(not hud._lbl_stat_hint.visible,"no obsolete hint")
	eq(btn.get_node("Price").text,"✓","maximum marked")

func _on_screen(r: Rect2, w: float, h: float) -> bool:
	return r.position.x >= -0.5 and r.position.y >= -0.5 \
		and r.position.x + r.size.x <= w + 0.5 and r.position.y + r.size.y <= h + 0.5

func test_panel_fits_960_and_1152() -> void:
	for sz in [Vector2(960, 540), Vector2(1152, 648)]:
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		var s = Sim.new()
		s.material = 100000
		ok(s.build(Vector2i(5, 2), "turret"), "%s: носитель построен" % tag)
		ok(s.build(Vector2i(6, 2), "poison"), "%s: яд построен" % tag)
		ok(s.build(Vector2i(4, 2), "cold"), "%s: холод построен" % tag)
		var host := Vector2i(5, 2)
		for m in [Vector2i(6, 2), Vector2i(4, 2)]:
			if not (s.towers[host].get("mods", []) as Array).has(m):
				s.attach(m, host)
		var hud = _mk_hud(s, sz.x, sz.y)
		hud._select(host)
		await process_frame
		hud.refresh()
		await process_frame
		var p: PanelContainer = hud._action_panel
		ok(p.visible, "%s: карточка открыта" % tag)
		ok(p.position.x >= Hud.PAD - 0.5, "%s: карточка не уходит за левый край" % tag)
		ok(p.position.x + p.size.x <= sz.x - Hud.PAD + 0.5,
			"%s: карточка целиком по ширине (%.1f px)" % [tag, p.size.x])
		ok(p.position.y + p.size.y <= sz.y - Hud.PALETTE_H + 0.5,
			"%s: карточка выше палитры" % tag)
		var arrows := 0
		for st in ["rate", "damage", "range"]:
			var b := _btn(hud, st)
			if b == null or not b.visible:
				continue
			var r: Rect2 = b.get_global_rect()
			ok(r.size.x > 0.0 and r.size.y > 0.0, "%s: строка %s имеет реальный размер" % [tag, st])
			ok(_on_screen(r, sz.x, sz.y), "%s: строка %s на экране" % [tag, st])
			ok(b.get_combined_minimum_size().x <= b.size.x + 0.5,
				"%s: текст строки %s не распирает кнопку" % [tag, st])
			if b.tooltip_text.find("→") != -1:
				arrows += 1
		eq(arrows, 3, "%s: все три строки показывают стрелку" % tag)
		ok(hud._btn_sell.is_visible_in_tree(), "%s: «Продать» доступна" % tag)
		ok(hud._btn_close.is_visible_in_tree(), "%s: «Закрыть» доступна" % tag)
