extends RefCounted
## Large golden world-event notification (achievement-style banner).
## Drawn above the board for epoch onsets, Chaos reactions and hunts; keeps the
## smaller notice chip for routine build/UI feedback.

const DURATION := 3.6
const GOLD := Color("ffda79")
const GOLD_SOFT := Color("f6d696")
const DETAIL := Color("ffe6b4")
const DARK := Color("130b06")
const OUTLINE := Color("321908")

static func _fit_size(font: Font, text: String, preferred: int, minimum: int, max_width: float) -> int:
	var size := preferred
	while size > minimum and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
		size -= 1
	return size

static func _parts(text: String) -> Array:
	var clean := text.strip_edges()
	var at := clean.find(" · ")
	if at >= 0:
		return [clean.substr(0, at), clean.substr(at + 3)]
	return [clean, ""]

static func _diamond(h, center: Vector2, radius: float, col: Color) -> void:
	h.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -radius), center + Vector2(radius, 0),
		center + Vector2(0, radius), center + Vector2(-radius, 0),
	]), col)

static func draw(h) -> void:
	if not h._ok():
		return
	if h._settings_store != null and not h._settings_store.get_bool("interface", "notices"):
		return
	var text := ""
	var remaining := 0.0
	var duration := 1.0
	if h._event_t > 0.0 and String(h._event_text) != "":
		text = String(h._event_text)
		remaining = float(h._event_t)
		duration = float(h._event_duration)
	elif h._epoch_t > 0.0 and h.sim.has_method("adaptive"):
		var active_id := String(h.sim.memory.active)
		if active_id != "" and h.sim.memory.EVENTS.has(active_id):
			text = String(h.sim.memory.EVENTS[active_id].title) + (
				" · Хаос запомнил ваш огонь" if active_id == "fire" else " · Хаос изменился")
			remaining = float(h._epoch_t)
			duration = float(h.WeatherArt.DURATION)
	if text == "" or remaining <= 0.0:
		return
	var elapsed := maxf(0.0, duration - remaining)
	var alpha: float = smoothstep(0.0, 0.34, elapsed) * smoothstep(0.0, 0.42, remaining)
	if alpha <= 0.01:
		return
	var slide := (1.0 - smoothstep(0.0, 0.42, elapsed)) * 16.0
	var parts := _parts(text)
	var title := String(parts[0]).to_upper()
	var detail := String(parts[1])
	var band: Rect2 = h._board_viewport()
	var max_w := maxf(160.0, band.size.x - 72.0)
	var title_font: Font = h._font_head
	var detail_font: Font = h._font_body
	var title_size := _fit_size(title_font, title, 38, 22, max_w)
	var detail_size := _fit_size(detail_font, detail, 18, 12, max_w) if detail != "" else 0
	var title_w := title_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var detail_w := detail_font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size).x if detail != "" else 0.0
	var content_w := maxf(title_w, detail_w)
	var cx: float = band.get_center().x
	var top: float = band.position.y + clampf(band.size.y * 0.16, 38.0, 74.0) - slide
	var title_base := top + title_size * 0.86
	var title_mid := title_base - title_size * 0.34
	# Soft shadow plate keeps the gold readable over any road/weather colour.
	var veil_w := minf(max_w + 16.0, content_w + 128.0)
	var veil_h := title_size + 22.0 + (detail_size + 16.0 if detail != "" else 0.0)
	h.draw_rect(Rect2(cx - veil_w * 0.5, top - 8.0, veil_w, veil_h),
		Color(DARK, 0.36 * alpha), true)
	# Side rules + diamonds around the title, like an award plate.
	var inner := title_w * 0.5 + 20.0
	var outer := minf(max_w * 0.5, inner + 118.0)
	if outer > inner + 6.0:
		for side in [-1.0, 1.0]:
			var a := Vector2(cx + side * inner, title_mid)
			var b := Vector2(cx + side * outer, title_mid)
			h.draw_line(a, b, Color(GOLD_SOFT, 0.68 * alpha), 1.4, true)
			h.draw_line(a + Vector2(side * 8.0, 4.0), b, Color(OUTLINE, 0.55 * alpha), 1.0, true)
			_diamond(h, a, 3.5, Color(GOLD, alpha))
	var shadow_pos := Vector2(cx - title_w * 0.5, title_base + 3.0)
	var pos := Vector2(cx - title_w * 0.5, title_base)
	h.draw_string_outline(title_font, shadow_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size,
		8, Color(DARK, alpha * 0.55))
	h.draw_string_outline(title_font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size,
		6, Color(GOLD, alpha * 0.20))
	h.draw_string_outline(title_font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size,
		4, Color(OUTLINE, alpha))
	h.draw_string(title_font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, Color(GOLD, alpha))
	if detail != "":
		var detail_base := title_base + detail_size + 15.0
		var detail_pos := Vector2(cx - detail_w * 0.5, detail_base)
		h.draw_string_outline(detail_font, detail_pos + Vector2(0, 2), detail,
			HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size, 4, Color(DARK, alpha * 0.55))
		h.draw_string_outline(detail_font, detail_pos, detail,
			HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size, 3, Color(OUTLINE, alpha * 0.9))
		h.draw_string(detail_font, detail_pos, detail,
			HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size, Color(DETAIL, alpha))
		# Short centred underline under the subtitle.
		var rule_y := detail_base + 9.0
		var rule_half := minf(max_w * 0.42, maxf(detail_w * 0.5, 84.0))
		h.draw_line(Vector2(cx - rule_half, rule_y), Vector2(cx - 7.0, rule_y),
			Color(GOLD_SOFT, 0.55 * alpha), 1.2, true)
		h.draw_line(Vector2(cx + 7.0, rule_y), Vector2(cx + rule_half, rule_y),
			Color(GOLD_SOFT, 0.55 * alpha), 1.2, true)
		_diamond(h, Vector2(cx, rule_y), 3.0, Color(GOLD, alpha))
