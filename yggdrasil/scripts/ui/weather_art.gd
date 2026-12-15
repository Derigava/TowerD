extends RefCounted
const Magic := preload("res://scripts/ui/invocation.gd")
const MOTIF := {"roots":Magic.LEAF,"fire":Magic.EMBER,"venom":Magic.ACID,
	"frost":Magic.ICE,"charge":Magic.BOLT,"loop":Magic.FEATHER,
	"gold":Magic.GOLD,"beam":Magic.SHARD}
const Ground := preload("res://scripts/ui/epoch_ground.gd")

static func field(h) -> void:
	if count(h)>0: Ground.field(h)

static func currents(h) -> void:
	if count(h)>0: Ground.currents(h)

const SLOT := 34.0
const DURATION := 3.2

static func count(h) -> int:
	if not h._ok() or not h.sim.has_method("adaptive") or not h.sim.adaptive(): return 0
	return h.sim.memory.known.size()

static func slot(h,i: int) -> Rect2:
	return Rect2(h.PAD+SLOT*i,h.TOPBAR_H,SLOT,h.WAVE_STRIP_H)

static func strip(h) -> void:
	if not h._lbl_wave_preview.visible: return
	for i in count(h):
		var p := slot(h,i).get_center()
		h.draw_circle(p,13,Color("261a10"))
		h.draw_arc(p,13.0,0,TAU,32,Color("997343"),1.2,true)
		Magic.paint(h,MOTIF[h.sim.memory.known[i]],p,22,1.0)

static func inspect_epoch(h,p: Vector2) -> bool:
	if not h._lbl_wave_preview.visible: return false
	for i in count(h):
		if slot(h,i).has_point(p):
			h._epoch_t = 0.0
			h.set_notice(h.sim.memory.description(h.sim.memory.known[i]))
			h._notice_t = 5.0
			return true
	return false

static func title(h) -> void:
	if count(h)==0 or not h._settings_store.get_bool("interface","notices"): return
	var text: String = h.sim.memory.EVENTS[h.sim.memory.active].title
	var font: Font = h._font_head
	var size := 29
	var band: Rect2 = h._board_viewport()
	while size>16 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>band.size.x-40:
		size -= 1
	var alpha := smoothstep(0.0,0.65,h._epoch_t)*smoothstep(0.0,0.22,DURATION-h._epoch_t)
	var p := Vector2(band.get_center().x,band.position.y+clampf(band.size.y*0.16,32,62))
	p.x -= font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*0.5
	p.y += size*0.33
	p = p.round()
	h.draw_string_outline(font,p+Vector2(0,2),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,6,Color("130b06",alpha*0.46))
	h.draw_string_outline(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,4,Color("321908",alpha))
	h.draw_string(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,Color("ffda79",alpha))
