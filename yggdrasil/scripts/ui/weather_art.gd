extends RefCounted
const Magic := preload("res://scripts/ui/invocation.gd")
const Events = preload("res://scripts/ui/world_events.gd")
const MOTIF = Events.MOTIF
const Ground := preload("res://scripts/ui/epoch_ground.gd")

static func field(h) -> void:
	if count(h)>0: Ground.field(h)

static func currents(h) -> void:
	if count(h)>0: Ground.currents(h)

const SLOT := 34.0
const DURATION := 3.2

static func count(h) -> int:
	if not h._ok() or not h.sim.has_method("adaptive") or h.sim.expedition_active(): return 0
	return h.sim.memory.known.size()

static func slots(h) -> Array:
	if not h._ok() or not h.sim.has_method("adaptive") or h.expedition_session: return []
	var ids = Events.active(h.sim)
	var room: float = h._btn_menu.position.x - 308
	if room < SLOT or ids.is_empty(): return []
	var limit := maxi(1,floori(room/SLOT))
	if ids.size()>limit:
		ids.resize(limit)
		if h._event_focus not in ids and h._event_focus in Events.active(h.sim):
			ids[-1]=h._event_focus
	return ids

static func slot(h,i: int) -> Rect2:
	return Rect2(300+SLOT*i,0,SLOT,h.TOPBAR_H)

static func strip(h) -> void:
	var ids := slots(h)
	if ids.is_empty(): return
	var focus: String = h._event_focus if h._event_focus in ids else ids[0]
	for i in ids.size():
		var p := slot(h,i).get_center()
		h.draw_circle(p,14,Color("261a10"))
		h.draw_arc(p,14.0,0,TAU,32,Color("ffdb88" if ids[i]==focus else "997343"),1.2,true)
		h.draw_texture_rect(Events.icon(ids[i]),Rect2(p-Vector2(12,12),Vector2(24,24)),false)
	if h._event_caption_left<=0 or h._event_focus not in ids: return
	var start := slot(h,ids.size()).position.x+6
	var width: float = h._btn_menu.position.x-start-8
	if width<90: return
	var data := Events.entry(focus)
	var text: String = Events.HINT.get(focus,data[2]) if h._event_hint else data[2]
	if h._font_body.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>width: text=data[0]
	h.draw_string(h._font_body,Vector2(start,h.TOPBAR_H/2+5),text,HORIZONTAL_ALIGNMENT_LEFT,width,14,Color("f2d399",smoothstep(0,0.45,h._event_caption_left)))

static func inspect_epoch(h,p: Vector2) -> bool:
	var ids := slots(h)
	for i in ids.size():
		if slot(h,i).has_point(p):
			h._event_hint=true
			h._event_focus=ids[i]
			h._event_caption_left=7.0
			h.queue_redraw()
			return true
	return false

static func title(h) -> void:
	preload("res://scripts/ui/event_banner.gd").draw(h)
