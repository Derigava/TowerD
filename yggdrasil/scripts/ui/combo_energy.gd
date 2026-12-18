extends RefCounted
## One animated material per active recipe. IDs are stable across table reordering.
const TILE := 224
const COLS := 4
const ROWS := 3
const FX := preload("res://scripts/ui/painted_fx.gd")
# Shader index, reach in cells, light reflected by the ground.
const DESIGNS := {
	"BRRGB":[0,3.55,"90ffd4"], "YYYG":[1,3.65,"8664ff"], "FIY":[2,3.25,"ffc482"],
	"DSm":[3,2.88,"c8df60"], "Pte":[4,2.55,"ffce48"], "Ia":[5,2.84,"6de4ff"],
	"BRG":[6,2.68,"65ffd2"], "SDP":[7,2.32,"94ef38"], "TCx":[8,2.46,"ec73bc"],
	"RG":[9,2.45,"58ffbf"], "RY":[10,2.58,"789bff"], "BR":[11,2.25,"ff8734"],
	"BB":[12,2.08,"ffb657"], "GF":[13,2.14,"ff6021"], "Gp":[14,2.51,"5bfbe1"],
	"GC":[15,2.23,"ce61ff"], "YI":[16,2.49,"69caff"], "Yh":[17,2.28,"79afff"],
	"TT":[18,2.35,"9964ff"], "TC":[19,2.14,"fe5399"], "TP":[20,2.04,"9dd943"],
	"Cx":[21,2.2,"ff3267"], "Cp":[22,2.2,"c658cd"], "FI":[23,2.68,"ffac73"],
	"Fh":[24,2.25,"ff812b"], "SD":[25,2.27,"8ecd45"], "SF":[26,2.31,"ff7d29"],
	"Sp":[27,2.3,"7effa2"], "PF":[28,2.26,"ffc334"], "Pe":[29,2.72,"7cd34c"]
}
var atlas: SubViewport
var surface: Node2D
var count := 0
var indices := PackedInt32Array([0,1,2,0,2,3])

func setup(h: Node) -> void:
	if DisplayServer.get_name()=="headless":
		return
	atlas = SubViewport.new()
	atlas.transparent_bg = true
	atlas.disable_3d = true
	atlas.size = Vector2i(COLS,ROWS)*TILE
	atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	h.add_child(atlas)
	surface = Node2D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/ui/combo_energy.gdshader")
	surface.material = mat
	atlas.add_child(surface)

const Living = preload("res://scripts/m2/living_combo.gd")
const Tendril = preload("res://scripts/ui/tendril.gd")
var tiles := {}

func begin() -> void:
	count = 0
	tiles.clear()
	if atlas:
		RenderingServer.canvas_item_clear(surface.get_canvas_item())

func _material(code: String,age: float) -> void:
	if tiles.has(code) or count>=COLS*ROWS:
		return
	if count==0:
		atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	var a := Vector2(count%COLS,floori(float(count)/COLS))*TILE
	var r := Rect2(a,Vector2.ONE*TILE)
	var quad := PackedVector2Array([a,a+Vector2.RIGHT*TILE,r.end,a+Vector2.DOWN*TILE])
	var key := Vector2(DESIGNS[code][0],age)
	var data := PackedVector2Array([key,key,key,key])
	RenderingServer.canvas_item_add_triangle_array(surface.get_canvas_item(),indices,quad,PackedColorArray([Color.WHITE]),data)
	tiles[code] = r.grow(-1)
	count += 1

func _flow(h,code: String,p: Vector2,q: Vector2,width: float,alpha: float) -> void:
	if alpha<.02 or p.distance_squared_to(q)<4. or not tiles.has(code):
		return
	var size := Vector2(p.distance_to(q),width*h._cell)
	h.draw_set_transform(p,p.angle_to_point(q))
	h.draw_texture_rect_region(atlas.get_texture(),Rect2(Vector2(0,-size.y*.5),size),tiles[code],Color(Color.WHITE,alpha))
	h.draw_set_transform(Vector2.ZERO)

func _growth(h,code: String,p: Vector2,t: float,alpha: float) -> void:
	var u: float = h._cell
	var wind := sin(t*4.+p.x/u)
	for i in 5:
		var age := t-.055*i
		var k := smoothstep(0.,.38,age)
		var side := sin(i*2.36)
		var tip := p+Vector2(side*.53+.07*wind,-.42-.46*cos(i*2.36)*cos(i*2.36))*u*k
		match code:
			"SF":
				# A flame travels up each stalk and peels off in the wind.
				tip.y -= .34*u*k
				_flow(h,code,p,tip,.39,alpha*.85)
				var lift := fposmod(age*1.6,1.)
				var ember := tip+Vector2(side*lift*.4,-lift*.67)*u
				_flow(h,code,ember,ember+Vector2.UP*u*.21,.11,alpha*k*(1.-lift))
			"Sp":
				var dst := tip+Vector2(.38*side,.52)*u*k
				_flow(h,code,p,tip,.22,alpha)
				_flow(h,code,tip,dst,.18,alpha)
			"SDP","Pe","Pte","PF":
				tip.x += side*u*.47*k
				_flow(h,code,p,tip,.76,alpha*.65)
			_:
				_flow(h,code,p,tip,.35 if code=="Ia" else .21,alpha)
				if code in ["SD","DSm"]:
					var fork := p.lerp(tip,.49)
					_flow(h,code,fork,fork+Vector2(.32*side,-.22)*u*k,.16,alpha)

func _action(h,a: Dictionary,code: String) -> void:
	var t: float = a.age
	var u: float = h._cell
	var p: Vector2 = h._w2s(a.p)
	var alpha := smoothstep(0.,.15,t)*smoothstep(0.,.23,a.life-t)*(.52 if h._bonds.quiet else .86)
	var reach: float = DESIGNS[code][1]*u*.5
	h._light.point(p,reach,Color(DESIGNS[code][2]),alpha*.24)
	if a.mode in ["orbit","shell"]:
		var back := -Vector2.from_angle(a.angle)
		_flow(h,code,p+back*u*.11,p+back*reach,.53,alpha)
		if a.mode=="orbit" and a.tail.size()>3:
			_flow(h,code,p,h._w2s(a.tail[-4]),.31,alpha)
		return
	var q: Vector2 = h._victim_points.get(a.target,h._w2s(a.p+FX.HIT_OFFSET))
	match a.style:
		"gate":
			_flow(h,code,h._w2s(a.gate.from),h._w2s(a.gate.to),.52,alpha)
		"wire":
			for i in a.nodes.size():
				var n: Dictionary = a.nodes[i]
				if n.left<=0: continue
				var start: Vector2 = h._w2s(n.p)
				var end: Vector2 = h._w2s(n.end)
				_flow(h,code,start,start.lerp(end,smoothstep(0.,.24,n.age)),.46,alpha)
				if code=="BRRGB":
					var member: Dictionary = a.helpers[i]
					var src: Vector2 = h._w2s(member.pos+FX.pivot(member.ref.id))
					var pulse := pow(maxf(0.,cos(7.*t-i*1.57)),4.)
					_flow(h,code,src,start,.23,alpha*pulse)
		"bud","ice":
			for n in a.nodes:
				if n.left<=0: continue
				_growth(h,code,h._w2s(n.p),n.age,alpha*(1.-smoothstep(.66,1.55,n.age)))
		"hedge","front":
			for j in mini(4,a.beat):
				var delay := j*.16
				var node: Vector2 = h._w2s(Living.march_position(h.sim,a,t-delay))
				var power := alpha*(1.-j*.19)
				if code=="DSm":
					_growth(h,code,node,t-delay,power)
				else:
					var top := node+Vector2(.2*sin(t*7.-j),-.72-.21*cos(t*8.+j))*u
					_flow(h,code,node,top,.79,power)
					if code=="FIY":
						_flow(h,code,top,p,.45,power)
		"storm":
			if code=="YYYG":
				for i in 9:
					var k := fposmod(t*1.23+i*.37,1.)
					var dir := Vector2.from_angle(i*2.4+k*1.7)*Vector2(1.,.58)
					var from := p+dir*reach*(1.-k)
					_flow(h,code,from,from.lerp(p,.63)+dir.orthogonal()*reach*.21*(1.-k),.31,alpha*sin(k*PI))
				h.draw_circle(p,u*.24*alpha,Color("150c28",alpha))
			else:
				var leader: Vector2 = h._w2s(a.origin+FX.pivot("electric"))
				var cloud := p+Vector2.UP*u*.59
				_flow(h,code,leader,cloud,.39,alpha*.72)
				_flow(h,code,cloud,p,.64,alpha)
		"mirror":
			if a.beat>0:
				var src: Vector2 = h._w2s(a.origin+FX.LASER_OFFSET)
				_flow(h,code,src,p+FX.HIT_OFFSET*u,.52,alpha)
		"grasp":
			if a.victim.is_empty(): return
			var phase := .45*smoothstep(0.,.41,t)+.10*smoothstep(.41,1.56,t)+.45*smoothstep(1.56,1.88,t)
			for i in (2 if code=="TT" else 1):
				var base: Vector2 = h._w2s((a.origin if i==0 else a.helpers[0].pos)+FX.pivot("tentacles"))
				var spine := Tendril.spine(base,q,u,phase,false,0. if i==0 else -1.)
				var pulse := fposmod(t*1.83,1.)
				if code=="TC": pulse = 1.-pulse
				for j in range(0,32,4):
					_flow(h,code,spine[j],spine[j+4],.28,alpha*(1.-smoothstep(.06,.31,absf(pulse-j/32.))))
		"seal","spore":
			if a.victim.is_empty(): return
			var helper: Dictionary = a.helpers.back()
			var src: Vector2 = h._w2s(helper.pos+FX.pivot(helper.ref.id))
			if code in ["Cx","Pte"]: _flow(h,code,q,src,.27,alpha*.77)
			else: _flow(h,code,src,q,.24,alpha*.71)
			if a.style=="spore":
				_growth(h,code,q,t,alpha*.82)
			elif code=="Cp":
				_flow(h,code,q,h._w2s(a.first+FX.HIT_OFFSET),.51,alpha)

func draw(h,v) -> void:
	begin()
	if not atlas or h._quality < 2 or h._reduced_effects: return
	for a in v.running:
		var code: String = a.get("code",a.get("recipe",""))
		if not DESIGNS.has(code) or a.get("style","")=="salvo": continue
		_material(code,a.age)
		_action(h,a,code)
	for f in v.flashes:
		var code: String = f.get("combo_art","")
		if not DESIGNS.has(code): continue
		var t: float = 1.-f.ttl/f.life
		_material(code,f.life-f.ttl)
		var p: Vector2 = h._w2s(f.from+FX.HIT_OFFSET)
		var q: Vector2 = h._victim_points.get(f.get("hit_id",-1),h._w2s(f.to+FX.HIT_OFFSET))
		if f.has("carrier"): p = h._w2s(f.carrier.p)
		if f.has("carrier_end"): q = h._w2s(f.carrier_end.p)
		var alpha := (1.-smoothstep(.41,1.,t))*(.5 if h._bonds.quiet else .88)
		match f.kind:
			"current","ray","facet","debt","siphon","return","breach","venom","gold":
				_flow(h,code,p,p.lerp(q,smoothstep(0.,.27,t)),.51,alpha)
				if code=="YI":
					for j in 5:
						var base := p.lerp(q,j*.2)
						var k := smoothstep(j*.06,j*.06+.32,t)
						_flow(h,code,base,base+Vector2(.17*sin(j*4.),-.38)*h._cell*k,.19,alpha)
			"nova","flare","steam","shard":
				if code=="SF":
					_growth(h,code,h._w2s(f.to),t,alpha)
					continue
				for j in 12:
					var dir := Vector2.from_angle(j*2.4)*Vector2(1.,.63)
					var d: Vector2 = dir*h._cell*(.65+.56*sin(j*4.1)+.36)*sqrt(t)
					_flow(h,code,q+d*t,q+d,.34,alpha)
