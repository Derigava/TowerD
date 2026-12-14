extends Control

# The canopy sheds sparks. Each mote follows its own breeze and fades at both edges.
var elapsed := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	if is_visible_in_tree():
		elapsed += delta
		queue_redraw()

func _draw() -> void:
	for i in 66:
		var seed := float(i) * 2.399963
		var age := fposmod(seed + elapsed * (0.045 + 0.019 * cos(seed)), 1.0)
		var p := size * Vector2(0.36 + 0.62 * fposmod(seed * 0.47, 1.0), age)
		p.x += 24 * sin(age * 6 + seed) - 50 * age
		var light := sin(PI * age) * (0.65 + 0.35 * cos(seed + elapsed * 2))
		var radius := 1.25 + 0.65 * sin(seed)
		draw_circle(p, radius * 4, Color(1, 0.67, 0.18, 0.09 * light))
		draw_circle(p, radius * 2, Color(1, 0.77, 0.26, 0.22 * light))
		draw_circle(p, radius, Color(1, 0.93, 0.63, light))
