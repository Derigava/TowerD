extends RefCounted
const Magic := preload("res://scripts/ui/invocation.gd")
# Motif on the carrier doubles as the direction of the weather on the board.
const MOTIF := {"roots":Magic.LEAF,"fire":Magic.EMBER,"venom":Magic.ACID,
	"frost":Magic.ICE,"charge":Magic.BOLT,"curse":Magic.CLAW,"loop":Magic.FEATHER,
	"mines":Magic.SPIKES,"chorus":Magic.SPARK,"overlap":Magic.FEATHER,
	"gold":Magic.GOLD,"beam":Magic.SHARD,"links":Magic.SMOKE,
	"reach":Magic.BRIAR,"focus":Magic.GRIP}

static func field(h) -> void:
	if not h.sim.has_method("adaptive") or not h.sim.adaptive(): return
	var id: String = h.sim.memory.active
	if id.is_empty() or h._reduced_effects or not h._settings_store.get_bool("effects","shot_effects"): return
	var band: Rect2 = h._board_viewport().grow(-14)
	var time: float = h._anim_t
	var wind := id in ["roots","overlap","loop","links"]
	var rising := id in ["fire","venom","chorus","curse"]
	for i in 19:
		var speed := 0.06+0.014*(i%5)
		var u := fposmod(time*speed+0.618*i,1.0)
		var drift := 0.023*sin(time+i*2.3)
		var v := fposmod(0.381*i+drift+time*0.013,1.0)
		var uv := Vector2(u,v) if wind else Vector2(v,1-u if rising else u)
		var alpha := 0.46*sin(PI*u)*sin(PI*v)
		var p := band.position+band.size*uv
		Magic.paint(h,MOTIF[id],p,9.0+(i%4)*2,alpha,drift*19,i%2==0)

static func carrier(h,e: Dictionary,p: Vector2,unit: float) -> void:
	var id: String = e.adaptation
	var pulse := 0.0 if h._reduced_effects else float(e.get("weather_flash",0))/0.42
	var size := clampf(0.27*unit,11,19)
	var center := p+Vector2(-0.32,-0.15)*unit
	var alpha := 0.58 if e.has("spent_weather") and pulse<=0 else 1.0
	h.draw_circle(center,size*0.58,Color("24170f",alpha*0.90))
	h.draw_arc(center,size*0.56,0,TAU,16,Color("dfb781",alpha),1.1,true)
	Magic.paint(h,MOTIF[id],center,size*(1.0+pulse*0.52),alpha)
