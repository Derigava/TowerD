extends RefCounted
const Crossing := preload("res://scripts/m2/crossing.gd")

static func draw(h) -> void:
	var ghost: bool = h._drag_on or h._build_type!=""
	var cell: Vector2i = h._drag_cell if h._drag_on else (h._hover if ghost else h._selected)
	var id: String = h._drag_type if h._drag_on else (h._build_type if ghost else h.sim.towers.get(cell,{}).get("id",""))
	if not Crossing.PARTNER.has(id): return
	if ghost and (not h._in_board(cell) or not h.sim.buildable(cell)): return
	var gate := Crossing.preview(h.sim,cell,id,true)
	if gate.is_empty(): gate = Crossing.preview(h.sim,cell,id)
	if gate.is_empty(): return
	var a: Vector2 = h._w2s(gate.from)
	var b: Vector2 = h._w2s(gate.to)
	var p: Vector2 = h._w2s(gate.point)
	var color := Color("ffe4a2")
	h.draw_dashed_line(a,b,color,1.6,6.0)
	h.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*5,p+Vector2.RIGHT*5,p+Vector2.DOWN*5,p+Vector2.LEFT*5]),color)
	var title: String = Crossing.PAIRS[gate.code]
	if ghost or not h.sim.special_ready(cell) or not h.sim.special_ready(gate.partner):
		title += " · нужны таланты"
	var w: float = h._font_head.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+14
	var bounds: Rect2 = h._board_viewport().grow(-6)
	var pos := Vector2(clampf(p.x,bounds.position.x+w/2,bounds.end.x-w/2),minf(a.y,b.y)-h._cell*0.86)
	if pos.y<bounds.position.y+12: pos.y = minf(bounds.end.y-12,maxf(a.y,b.y)+h._cell*0.62)
	h.draw_style_box(h._sb_chip,Rect2(pos-Vector2(w/2,11),Vector2(w,22)))
	h._text_c(h._font_head,pos,title,13,color)
