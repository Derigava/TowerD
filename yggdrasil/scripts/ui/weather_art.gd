extends RefCounted
const Magic := preload("res://scripts/ui/invocation.gd")
const MOTIF := {"roots":Magic.LEAF,"fire":Magic.EMBER,"venom":Magic.ACID,
	"frost":Magic.ICE,"charge":Magic.BOLT,"loop":Magic.FEATHER,
	"gold":Magic.GOLD,"beam":Magic.SHARD}
const SIGNS := {"flame":Magic.FLAME,"glass":Magic.SHARD,"ash":Magic.SMOKE,"gas":Magic.ACID,
	"root":Magic.BRIAR,"rift":Magic.FEATHER,"ice":Magic.ICE,"prism":Magic.SPARK,
	"ion":Magic.BOLT,"ember":Magic.EMBER,"spores":Magic.LEAF}

static func marks(h) -> void:
	var world = h.sim.memory.world
	var size: float = h._cell
	for z in world.road.sites.values():
		var p: Vector2 = h._w2s(world.road.point(h.sim,z))
		var used := 0
		for sign in SIGNS:
			if not z.has(sign): continue
			var offset := Vector2(0.0,-0.17 if used==0 else 0.17)*size
			var large: bool = sign in ["root","gas","flame"]
			Magic.paint(h,SIGNS[sign],p+offset,size*(0.88 if large else 0.53),0.8,0.12*sin(z.step),int(z.step)%2==0)
			used += 1
			if used==2: break
	for coin in world.currents.coins:
		Magic.paint(h,Magic.GOLD,h._w2s(world.road.point(h.sim,coin)),size*0.5,1.0)
	for cell in world.currents.relays:
		Magic.paint(h,Magic.BOLT,h._cell_center(cell)-Vector2(0,size*0.86),size*0.58,1.0)

static func field(h) -> void:
	if not h.sim.has_method("adaptive") or not h.sim.adaptive(): return
	var id: String = h.sim.memory.active
	if id.is_empty(): return
	marks(h)
	if h._reduced_effects or not h._settings_store.get_bool("effects","shot_effects"): return
	var band: Rect2 = h._board_viewport().grow(-14)
	var time: float = h._anim_t
	var wind := id in ["roots","loop"]
	var rising := id in ["fire","venom"]
	for i in 19:
		var speed := 0.06+0.014*(i%5)
		var u := fposmod(time*speed+0.618*i,1.0)
		var drift := 0.023*sin(time+i*2.3)
		var v := fposmod(0.381*i+drift+time*0.013,1.0)
		var uv := Vector2(u,v) if wind else Vector2(v,1-u if rising else u)
		var alpha := 0.46*sin(PI*u)*sin(PI*v)
		var p := band.position+band.size*uv
		Magic.paint(h,MOTIF[h.sim.memory.known[i%h.sim.memory.known.size()]],p,9.0+(i%4)*2,alpha,drift*19,i%2==0)

static func carrier(h,e: Dictionary,p: Vector2,unit: float) -> void:
	var id: String = "gold" if e.has("loot") else e.adaptation
	var size := clampf(0.27*unit,11,19)
	var center := p+Vector2(-0.32,-0.15)*unit
	var alpha := 1.0
	h.draw_circle(center,size*0.58,Color("24170f",alpha*0.90))
	h.draw_arc(center,size*0.56,0,TAU,16,Color("dfb781",alpha),1.1,true)
	Magic.paint(h,MOTIF[id],center,size,alpha)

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
