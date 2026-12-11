extends Node
## Корневая сцена приложения. Слушает Events.screen_requested и переключает экраны.

const UITheme = preload("res://scripts/ui/ui_theme.gd")

const SCREEN_SCENES := {
	"menu": "res://scenes/screens/Menu.tscn",
	"settings": "res://scenes/screens/Settings.tscn",
	"gamesselect": "res://scenes/screens/GameSelect.tscn",
	"challengeselect": "res://scenes/screens/ChallengeSelect.tscn",
	"modselect": "res://scenes/screens/ModSelect.tscn",
	"mapping": "res://scenes/screens/MappingEditor.tscn",
	"game": "res://scenes/Game.tscn",
}

var _current_screen: Node = null
var _current_name := ""


func _ready() -> void:
	if not Events.screen_requested.is_connected(_on_screen_requested):
		Events.screen_requested.connect(_on_screen_requested)
	show_screen("menu", {})


func _on_screen_requested(screen_name: String, params: Dictionary) -> void:
	show_screen(screen_name, params)


func show_screen(screen_name: String, params: Dictionary = {}) -> void:
	_dispose_current_screen()

	if not SCREEN_SCENES.has(screen_name):
		_show_error("Unknown screen: %s" % screen_name)
		return

	var path: String = SCREEN_SCENES[screen_name]
	if not ResourceLoader.exists(path):
		_show_error("Screen '%s' is not available yet.\nMissing scene: %s" % [screen_name, path])
		return

	var packed: PackedScene = load(path)
	if packed == null:
		_show_error("Could not load screen '%s'.\nPath: %s" % [screen_name, path])
		return

	var screen := packed.instantiate()
	if screen == null:
		_show_error("Could not instantiate screen '%s'.\nPath: %s" % [screen_name, path])
		return

	add_child(screen)
	_current_screen = screen
	_current_name = screen_name

	## Контроллер экрана может принять параметры запуска (сложность, карта и т.п.).
	if screen.has_method("setup"):
		screen.call("setup", params)


func get_current_screen_name() -> String:
	return _current_name


func _dispose_current_screen() -> void:
	if _current_screen == null or not is_instance_valid(_current_screen):
		_current_screen = null
		_current_name = ""
		return
	if _current_screen.get_parent() == self:
		remove_child(_current_screen)
	_current_screen.queue_free()
	_current_screen = null
	_current_name = ""


## Вместо падения при отсутствии Game.tscn показываем аккуратный экран ошибки.
func _show_error(message: String) -> void:
	var holder := Control.new()
	holder.name = "ScreenError"
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(holder)
	_current_screen = holder
	_current_name = "__error__"

	var background := ColorRect.new()
	background.color = UITheme.BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480.0, 0.0)
	panel.add_theme_stylebox_override("panel", UITheme.panel_box(UITheme.PANEL, UITheme.DANGER, 1, 10, 24))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var title := UITheme.make_label("Screen unavailable", 24, UITheme.DANGER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var detail := UITheme.make_label(message, 14, UITheme.TEXT)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(detail)

	var back := Button.new()
	back.text = "Back to Menu"
	back.custom_minimum_size = Vector2(0.0, 34.0)
	UITheme.style_button(back, "primary")
	back.pressed.connect(func() -> void: show_screen("menu", {}))
	box.add_child(back)
	back.call_deferred("grab_focus")
