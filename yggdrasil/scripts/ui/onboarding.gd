extends Control
## Brief interactive onboarding (sprint Phase F «Онбординг»). A short sequence of
## single-sentence hint cards, not a long mandatory text wall: each step names one
## concept and highlights it, with «Далее»/«Пропустить». Shown once (a persisted
## "seen" flag), repeatable from the menu.
##
## The overlay only guides — it never mutates the sim. The HUD decides when to show
## it and what each step should point at via the step list below.

signal finished

const Kit := preload("res://scripts/ui/ui_kit.gd")

const STEPS: Array = [
	{"title": "Размещение", "text": "Выберите башню и укажите место рядом с дорогой. Зелёный круг означает, что основание помещается."},
	{"title": "Экономика", "text": "За убийства вы получаете материю (верхняя панель). Стройте, улучшайте и продавайте за неё."},
	{"title": "Улучшения", "text": "Откройте способность башни. Например, турель получает «Беглый огонь» на 4-м уровне силы и темпа."},
	{"title": "Соседство", "text": "Поставьте модификатор рядом с атакующей башней. По нити видно, кому он передаёт свой эффект."},
	{"title": "Рецепты", "text": "Откройте способности соседей. Нити потянутся к ведущей башне, и комбо сработает само. Его рецепт останется в меню."},
	{"title": "Приоритеты", "text": "Нажмите «Цель» на панели башни, чтобы выбрать первого, слабейшего, сильнейшего или ближайшего к корню врага."},
	{"title": "Волны", "text": "W вызывает волну. За досрочный вызов дают материю. «Авто» запускает следующую волну после передышки. Пробел — пауза, F — скорость."},
	{"title": "Оковы", "text": "Нажмите R или «Оковы», чтобы остановить врагов на 2,5 секунды. Башни продолжат атаку. Заряд вернётся, когда дорога полностью опустеет."},
]

var _index := 0
var _panel: PanelContainer
var _lbl_title: Label
var _lbl_text: Label
var _btn_next: Button
var _btn_skip: Button

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 45
	_build()


func start() -> void:
	_index = 0
	visible = true
	_show_step()


func next() -> void:
	_index += 1
	if _index >= STEPS.size():
		finish()
		return
	_show_step()


func finish() -> void:
	visible = false
	finished.emit()


func is_open() -> bool:
	return visible


func current_index() -> int:
	return _index


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Kit.panel_style())
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(460, 0)
	add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_panel.add_child(vb)
	_lbl_title = Kit.label("", Kit.font_head(), 18, Kit.C_ACCENT, false)
	_lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_lbl_title)
	_lbl_text = Kit.label("", Kit.font_body(), 15, Kit.C_PAPER, true)
	_lbl_text.custom_minimum_size = Vector2(420, 0)
	vb.add_child(_lbl_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	_btn_skip = Kit.button("Пропустить", Vector2(130, 40))
	_btn_skip.pressed.connect(finish)
	row.add_child(_btn_skip)
	_btn_next = Kit.button("Далее", Vector2(130, 40), true)
	_btn_next.pressed.connect(next)
	row.add_child(_btn_next)


func _show_step() -> void:
	var step: Dictionary = STEPS[_index]
	_lbl_title.text = "Обучение %d/%d — %s" % [_index + 1, STEPS.size(), String(step["title"])]
	_lbl_text.text = String(step["text"])
	if OS.has_feature("mobile"):
		match step.title:
			"Размещение":
				_lbl_text.text = "Перетащите башню к тропе или коснитесь её карточки и укажите место. Разведите два пальца, чтобы приблизить поле."
			"Волны":
				_lbl_text.text = "Коснитесь «Волна». За досрочный вызов дают материю. «Авто» вызовет следующую волну после передышки. Кнопка ×1 меняет скорость."
			"Оковы":
				_lbl_text.text = "Коснитесь «Оковы». Враги застынут на 2,5 секунды, а башни продолжат атаку. Заряд вернётся после зачистки дороги."
	_btn_next.text = "Готово" if _index == STEPS.size() - 1 else "Далее"
	_panel.reset_size()
