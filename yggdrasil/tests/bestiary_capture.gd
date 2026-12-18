extends SceneTree
## Inspect cuts at game scale, including directional views and gallop pivots.
const Bestiary := preload("res://scripts/ui/bestiary.gd")
const Kit := preload("res://scripts/ui/ui_kit.gd")
const ROWS := ["normal", "healer", "merge"]
var canvas := Control.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.add_child(canvas)
	canvas.draw.connect(paint)
	await RenderingServer.frame_post_draw
	var sheet := root.get_texture().get_image()
	var error := sheet.save_png("user://brood.png")
	quit(0 if error == OK else 1)

func paint() -> void:
	var size := root.get_visible_rect().size
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color("10282b"))
	canvas.draw_string(Kit.font_body(), Vector2(0, 48), "Бестиарий", HORIZONTAL_ALIGNMENT_CENTER,
		size.x, 32, Color("ffd389"))
	var slot := Vector2(size.x / 6, (size.y - 64) / 3)
	for row in ROWS.size():
		var key: String = ROWS[row]
		for col in 6:
			var foot := Vector2(slot.x * (col + .5), 64 + slot.y * (row + .83))
			var extent := slot * Vector2(.78, .73)
			var body := Rect2(foot - extent * Vector2(.5, 1), extent)
			var dir := "e" if col < 4 else ("s" if col == 4 else "n")
			var clock: float = ((col % 4) + .5) * .15 / Bestiary.Motion.GAIT[key].x
			canvas.draw_line(foot - Vector2(slot.x * .46, 0), foot + Vector2(slot.x * .46, 0),
				Color("48605a"), 1)
			Bestiary.draw(canvas, key, body, dir, clock, Color.WHITE)
