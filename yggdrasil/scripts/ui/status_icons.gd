extends RefCounted
## One silhouette per state. Sheet order and paint order are independent.
const Sheet := preload("res://assets/interface/states.svg")
const Board := preload("res://scripts/m2/board_rules.gd")
const Wardens := preload("res://scripts/m2/wardens.gd")
const KINDS := ["snare","grasp","ice","stasis","shock","void","echo","poison","burn","curse","slow","frost",
		"charge","res_mark","bounty","surge","haste","healed","loop","chains","thicket","gas","crown","warning"]
const NAMES := ["Силок","Захват","Заморозка","Стазис","Оглушение","Пустота","Отголосок",
		"Яд","Горение","Проклятие","Замедление","Иней","Заряд","Резонанс","Награда",
		"Натиск","Ускорение","Исцеление","Петля недоступна","Проклятие оков","Колючие заросли","Ядовитое облако",
		"Страж","Страж готовит приём"]
const HOLDS := ["snare","grasp","ice","stasis","shock","void","echo"]
const TIMED := ["slow","poison","burn","curse","frost","charge","res_mark","surge","healed"]
static var KIND_INDEX: Dictionary = {}
static var NAME_BY_KIND: Dictionary = {}

static func _init_maps() -> void:
	if not KIND_INDEX.is_empty():
		return
	for i in KINDS.size():
		KIND_INDEX[KINDS[i]] = i
		NAME_BY_KIND[KINDS[i]] = NAMES[i]
const PER_LINE := 4
var _tips := []

static func active(e: Dictionary,chains: bool,reentry: bool,harvest: bool,zones: Array,pos: Vector2) -> Array:
	var out: Array = []
	if e.has("warden"):
		out.append("warning" if e.windup < Wardens.WARNING else "crown")
	if chains:
		out.append("chains")
	var holds: Dictionary = e.get("holds", {})
	if not holds.is_empty():
		for key in HOLDS:
			if float(holds.get(key, 0.0)) > 0.0:
				out.append(key)
	elif float(e.get("frozen", 0.0)) > 0.0:
		out.append("ice")
	var slow := float(e.get("slow", 0.0))
	if slow > 0.0: out.append("slow")
	var poison := float(e.get("poison", 0.0))
	if poison > 0.0: out.append("poison")
	var burn := float(e.get("burn", 0.0))
	if burn > 0.0: out.append("burn")
	var curse := float(e.get("curse", 0.0))
	if curse > 0.0: out.append("curse")
	var frost := float(e.get("frost", 0.0))
	if frost > 0.0: out.append("frost")
	var charge := float(e.get("charge", 0.0))
	if charge > 0.0: out.append("charge")
	var res_mark := float(e.get("res_mark", 0.0))
	if res_mark > 0.0: out.append("res_mark")
	var surge := float(e.get("surge", 0.0))
	if surge > 0.0: out.append("surge")
	var healed := float(e.get("healed", 0.0))
	if healed > 0.0: out.append("healed")
	if e.get("_agit_boost", false) or float(e.get("speed_mult", 1.0)) > 1.0:
		out.append("haste")
	if float(e.get("bounty_time", 0.0)) > 0.0 or harvest:
		out.append("bounty")
	if e.get("portal_used", false) and (not reentry or int(e.get("td_count", 0)) >= Board.TD_MAX_TELEPORTS or
			(e.has("td_progress") and float(e.progress) - float(e.td_progress) < Board.TD_REENTRY_CELLS)):
		out.append("loop")
	# Area damage does not necessarily apply a status timer. Overlapping
	# patches and a matching burn still have just one visible sign.
	for area in zones:
		var dx: float = pos.x - area.world.x
		var dy: float = pos.y - area.world.y
		if dx * dx + dy * dy > area.radius * area.radius:
			continue
		var tag := "burn"
		if area.rooted or area.effect in ["sprout", "bind"]:
			if "snare" in out or chains:
				continue
			tag = "thicket"
		elif area.effect == "gas":
			tag = "gas"
		if tag not in out:
			out.append(tag)
	return out

static func source(key: String) -> Rect2:
	_init_maps()
	var tile: int = int(KIND_INDEX.get(key, 0))
	return Rect2(24*(tile%6),24*floori(tile/6.0),24,24)

func tooltip(pos: Vector2) -> String:
	for tip in _tips:
		if tip[0].has_point(pos):
			return tip[1]
	return ""

# Reserve the entire bar plus its glyphs. Always try the closest slot
# first so a new stack of icons never magnifies an old vertical offset.
func _draw_crowded_simple(c: CanvasItem, entries: Array, bounds: Rect2, px: float) -> void:
	var occupied := {}
	var gap := 4.0
	var bucket := px + 4.0
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var ipts := PackedVector2Array()
	var icols := PackedColorArray()
	var iuvs := PackedVector2Array()
	var iidx := PackedInt32Array()
	var sheet_size := Sheet.get_size()
	var col_bg := Color("201812e9")
	var col_border := Color("563427")
	var col_hi := Color("b4ca78")
	var col_lo := Color("e78058")
	for entry in entries:
		var bar: Rect2 = entry[0]
		var frac: float = entry[1]
		var all: Array = entry[2]
		var first := String(all[0]) if not all.is_empty() else ""
		if first == "" and frac >= 0.999:
			continue
		var count := 1 if first != "" else 0
		var space := px if count > 0 else 0.0
		var width := bar.size.x
		var center := bar.get_center().x
		if center < bounds.position.x or center > bounds.end.x or bar.end.y < bounds.position.y or bar.position.y > bounds.end.y:
			continue
		var col := floori(center / bucket)
		var slot := Rect2(Vector2(center - width * 0.5, bar.position.y - space),
			Vector2(width, bar.size.y + space))
		var zero := slot.position
		zero.x = clampf(zero.x, bounds.position.x, bounds.end.x - width)
		zero.y = maxf(zero.y, bounds.position.y)
		var step := bar.size.y + gap
		var placed := false
		for lane in range(2):
			slot.position = Vector2(zero.x, zero.y - lane * step)
			if not bounds.encloses(slot):
				continue
			var free := true
			for x in range(col - 2, col + 3):
				for other in occupied.get(x, []):
					if slot.grow(3).intersects(other):
						free = false
						break
				if not free:
					break
			if free:
				placed = true
				break
		if not placed:
			continue
		if not occupied.has(col):
			occupied[col] = []
		occupied[col].append(slot)
		bar.position = Vector2(slot.end.x - width, slot.end.y - bar.size.y)
		_quad(pts, cols, idx, bar.grow(1.4), col_bg)
		_quad(pts, cols, idx, bar, col_border)
		var hue := col_hi if frac > 0.4 else col_lo
		_quad(pts, cols, idx, Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), hue)
		var shield: float = entry[4] if entry.size() > 4 else 0.0
		if shield > 0.0 and frac > 1.0 - shield:
			_quad(pts, cols, idx, Rect2(bar.position + Vector2(bar.size.x * (1.0 - shield), 0.0),
				Vector2(bar.size.x * (frac + shield - 1.0), bar.size.y)), Color("ffca69"))
		if count > 0:
			var p := Vector2(bar.get_center().x - px * 0.5, bar.position.y - 1.0 - px)
			var box := Rect2(p.round(), Vector2.ONE * px)
			_quad_uv(ipts, icols, iuvs, iidx, box, source(first), sheet_size, Color.WHITE)
			var title := String(NAME_BY_KIND.get(first, ""))
			if all.size() > 1:
				for j in range(1, all.size()):
					title += " · " + String(NAME_BY_KIND.get(all[j], ""))
			_tips.append([box, title])
	var ci := c.get_canvas_item()
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, idx, pts, cols)
	if not iidx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, iidx, ipts, icols, iuvs,
			PackedInt32Array(), PackedFloat32Array(), Sheet.get_rid())

static func _quad(pts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		r: Rect2, col: Color) -> void:
	var b := pts.size()
	pts.append(r.position)
	pts.append(Vector2(r.end.x, r.position.y))
	pts.append(r.end)
	pts.append(Vector2(r.position.x, r.end.y))
	for _i in 4:
		cols.append(col)
	idx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))

static func _quad_uv(pts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array,
		idx: PackedInt32Array, r: Rect2, src: Rect2, sheet: Vector2, col: Color) -> void:
	var b := pts.size()
	pts.append(r.position)
	pts.append(Vector2(r.end.x, r.position.y))
	pts.append(r.end)
	pts.append(Vector2(r.position.x, r.end.y))
	for _i in 4:
		cols.append(col)
	uvs.append(src.position / sheet)
	uvs.append(Vector2(src.end.x, src.position.y) / sheet)
	uvs.append(src.end / sheet)
	uvs.append(Vector2(src.position.x, src.end.y) / sheet)
	idx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))

func draw(c: CanvasItem,entries: Array,bounds: Rect2,unit: float,target: CanvasItem = null) -> void:
	if target==null:
		target = c
	_init_maps()
	_tips.clear()
	var occupied := {}
	var crowded := entries.size()>=12 and unit<90
	var px := 12.0 if crowded else clampf(roundf(unit*0.21),13,16)
	if crowded:
		var simple := true
		for entry in entries:
			if entry.size() > 3 and int(entry[3]) > 1:
				simple = false
				break
			var all0: Array = entry[2]
			if not all0.is_empty() and (String(all0[0]) == "crown" or String(all0[0]) == "warning"):
				simple = false
				break
		if simple:
			_draw_crowded_simple(target, entries, bounds, px)
			return
	var gap := 4.0
	var bucket := px*PER_LINE+4
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var ipts := PackedVector2Array()
	var icols := PackedColorArray()
	var iuvs := PackedVector2Array()
	var iidx := PackedInt32Array()
	var sheet_size := Sheet.get_size()
	var badges: Array = []
	for entry in entries:
		var bar: Rect2 = entry[0]
		var frac: float = entry[1]
		var mass := int(entry[3]) if entry.size()>3 else 1
		var all: Array = entry[2]
		var boss: bool = not all.is_empty() and all[0] in ["crown","warning"]
		if crowded and mass==1 and all.is_empty() and frac>=0.999:
			continue
		# The bar nearest the mob keeps the priority mark. On hover the
		# complete list remains available even when adjoining packs overlap.
		var icons := all.slice(0,3 if boss else 1) if crowded else all
		var count := icons.size()
		var badge := 0.0 if mass==1 else 23.0 if mass<10 else 31.0
		var rows := maxi(1 if mass>1 else 0,ceili(count/float(PER_LINE)))
		var space := px*rows+(1.0 if rows else 0.0)
		var width := maxf(bar.size.x,px*mini(PER_LINE,count)+badge)
		var center := bar.get_center().x
		if center<bounds.position.x or center>bounds.end.x or bar.end.y<bounds.position.y or bar.position.y>bounds.end.y:
			continue
		var col := floori(center/bucket)
		var slot := Rect2(Vector2(center-width*0.5,bar.position.y-space),Vector2(width,bar.size.y+space))
		var zero := slot.position
		zero.x = clampf(zero.x,bounds.position.x,bounds.end.x-width)
		zero.y = maxf(zero.y,bounds.position.y)
		var placed := false
		var step := bar.size.y+gap
		var rises := ceili((slot.size.y+gap)/step)
		for lane in range(2 if crowded and not boss else rises*2+5):
			slot.position = zero
			if lane<=rises*2:
				slot.position.y -= lane*step
			else:
				slot.position.x += (width+gap)*(-1 if lane%2 else 1)
				if lane>rises*2+2:
					slot.position.y -= slot.size.y+gap
			if not bounds.encloses(slot):
				continue
			var free := true
			for x in range(col-2,col+3):
				for other in occupied.get(x,[]):
					if slot.grow(3).intersects(other):
						free = false
						break
				if not free:
					break
			if free:
				placed = true
				break
		if not placed:
			continue
		if not occupied.has(col):
			occupied[col] = []
		occupied[col].append(slot)
		bar.position = (slot.end-Vector2((bar.size.x+width)*0.5,bar.size.y)).round()
		_quad(pts, cols, idx, bar.grow(1.4), Color("201812e9"))
		_quad(pts, cols, idx, bar, Color("563427"))
		var hue := Color("b4ca78") if frac>0.4 else Color("e78058")
		_quad(pts, cols, idx, Rect2(bar.position,Vector2(bar.size.x*frac,bar.size.y)), hue)
		var shield: float = entry[4] if entry.size()>4 else 0.0
		if shield>0.0 and frac>1.0-shield:
			_quad(pts, cols, idx, Rect2(bar.position+Vector2(bar.size.x*(1.0-shield),0),Vector2(bar.size.x*(frac+shield-1.0),bar.size.y)), Color("ffca69"))
		if mass>1:
			var marker := Rect2(bar.get_center().x-(badge+px*mini(count,PER_LINE))*0.5,bar.position.y-1-px,badge,px)
			badges.append([marker, mass, shield, count])
			_tips.append([marker,"Панцирь · уничтожьте свиту" if shield>0 else "Слияние · %d тел"%mass])
		for i in count:
			var line := floori(i/float(PER_LINE))
			var n := mini(PER_LINE,count-PER_LINE*line)
			var p := Vector2(bar.get_center().x+badge*0.5+px*(i%PER_LINE-n*0.5),bar.position.y-1-px*(line+1))
			var box := Rect2(p.round(),Vector2.ONE*px)
			_quad_uv(ipts, icols, iuvs, iidx, box, source(icons[i]), sheet_size, Color.WHITE)
			var title: String = String(NAME_BY_KIND.get(icons[i], ""))
			if i==count-1 and count<all.size():
				for j in range(count,all.size()):
					title += " · " + String(NAME_BY_KIND.get(all[j], ""))
			_tips.append([box,title])
	var ci := target.get_canvas_item()
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, idx, pts, cols)
	if not iidx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci, iidx, ipts, icols, iuvs,
			PackedInt32Array(), PackedFloat32Array(), Sheet.get_rid())
	for bd in badges:
		var marker: Rect2 = bd[0]
		target.draw_style_box(c._sb_chip, marker.grow(1))
		preload("res://scripts/ui/hud_draw.gd")._text_c(target,c._font_head, marker.get_center(), "×%d" % int(bd[1]), 12, Color("ffdf90"))
