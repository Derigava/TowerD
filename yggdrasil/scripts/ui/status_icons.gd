extends RefCounted
## One silhouette per state. Sheet order and paint order are independent.
const Sheet := preload("res://assets/interface/states.svg")
const Board := preload("res://scripts/m2/board_rules.gd")
const Wardens := preload("res://scripts/m2/wardens.gd")
const KINDS := ["snare","grasp","ice","stasis","shock","void","echo","poison","burn","curse","slow","frost",
		"charge","res_mark","bounty","surge","haste","healed","loop","chains","thicket","gas","crown","warning"]
const NAMES := ["Силок","Захват","Заморозка","Стазис","Оглушение","Пустота","Отголосок",
		"Яд","Горение","Проклятие","Замедление","Иней","Заряд","Резонанс","Награда",
		"Натиск","Ускорение","Исцеление","Петля недоступна","Оковы","Колючие заросли","Ядовитое облако",
		"Страж","Страж готовит приём"]
const HOLDS := ["snare","grasp","ice","stasis","shock","void","echo"]
const TIMED := ["slow","poison","burn","curse","frost","charge","res_mark","surge","healed"]
const PER_LINE := 4
var _tips := []

static func active(e: Dictionary,chains: bool,reentry: bool,harvest: bool,zones: Array,pos: Vector2) -> Array:
	var out := []
	if e.has("warden"):
		out.append("warning" if e.windup<Wardens.WARNING else "crown")
	if chains:
		out.append("chains")
	var holds: Dictionary = e.get("holds",{})
	for key in HOLDS:
		if holds.get(key,0)>0:
			out.append(key)
	if holds.is_empty() and e.get("frozen",0)>0:
		out.append("ice")
	for key in TIMED:
		if e.get(key,0)>0:
			out.append(key)
	if e.get("_agit_boost",false) or e.get("speed_mult",1)>1:
		out.append("haste")
	if e.get("bounty_time",0)>0 or harvest:
		out.append("bounty")
	if e.get("portal_used",false) and (not reentry or e.get("td_count",0)>=Board.TD_MAX_TELEPORTS or
			(e.has("td_progress") and e.progress-e.td_progress<Board.TD_REENTRY_CELLS)):
		out.append("loop")
	# Area damage does not necessarily apply a status timer. Overlapping
	# patches and a matching burn still have just one visible sign.
	for area in zones:
		if pos.distance_squared_to(area.world)>area.radius*area.radius:
			continue
		var tag := "burn"
		if area.rooted or area.effect in ["sprout","bind"]:
			if "snare" in out or chains:
				continue
			tag = "thicket"
		elif area.effect=="gas":
			tag = "gas"
		if tag not in out:
			out.append(tag)
	return out

static func source(key: String) -> Rect2:
	var tile := KINDS.find(key)
	return Rect2(24*(tile%6),24*floori(tile/6.0),24,24)

func tooltip(pos: Vector2) -> String:
	for tip in _tips:
		if tip[0].has_point(pos):
			return tip[1]
	return ""

# Reserve the entire bar plus its glyphs. Always try the closest slot
# first so a new stack of icons never magnifies an old vertical offset.
func draw(c: CanvasItem,entries: Array,bounds: Rect2,unit: float) -> void:
	_tips.clear()
	var occupied := {}
	var crowded := entries.size()>=12 and unit<90
	var px := 12.0 if crowded else clampf(roundf(unit*0.21),13,16)
	var gap := 4.0
	var bucket := px*PER_LINE+4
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
		c.draw_rect(bar.grow(1.4),Color("201812e9"))
		c.draw_rect(bar,Color("563427"))
		var hue := Color("b4ca78") if frac>0.4 else Color("e78058")
		c.draw_rect(Rect2(bar.position,Vector2(bar.size.x*frac,bar.size.y)),hue)
		var shield: float = entry[4] if entry.size()>4 else 0.0
		if shield>0.0 and frac>1.0-shield:
			c.draw_rect(Rect2(bar.position+Vector2(bar.size.x*(1.0-shield),0),Vector2(bar.size.x*(frac+shield-1.0),bar.size.y)),Color("ffca69"))
		if mass>1:
			var marker := Rect2(bar.get_center().x-(badge+px*mini(count,PER_LINE))*0.5,bar.position.y-1-px,badge,px)
			c.draw_style_box(c._sb_chip,marker.grow(1))
			c._text_c(c._font_head,marker.get_center(),"×%d"%mass,12,Color("ffdf90"))
			_tips.append([marker,"Панцирь · уничтожьте свиту" if shield>0 else "Слияние · %d тел"%mass])
		for i in count:
			var line := floori(i/float(PER_LINE))
			var n := mini(PER_LINE,count-PER_LINE*line)
			var p := Vector2(bar.get_center().x+badge*0.5+px*(i%PER_LINE-n*0.5),bar.position.y-1-px*(line+1))
			var box := Rect2(p.round(),Vector2.ONE*px)
			c.draw_texture_rect_region(Sheet,box,source(icons[i]))
			var title: String = NAMES[KINDS.find(icons[i])]
			if i==count-1 and count<all.size():
				for j in range(count,all.size()):
					title += " · "+NAMES[KINDS.find(all[j])]
			_tips.append([box,title])
