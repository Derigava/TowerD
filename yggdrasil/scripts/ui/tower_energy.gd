extends RefCounted

const Growth := preload("res://scripts/ui/tower_growth.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Groups := preload("res://scripts/m2/combos.gd")
const Art := preload("res://scripts/ui/bond_art.gd")
const TILE := 144
const COLUMNS := 10
const LIMIT := 80
const SPAN := 1.52
const TRANSITION := .54
var atlas: SubViewport
var surface: Node2D
var mat := ShaderMaterial.new()
var states := {}
var board := {}
var enabled := false
var count := 0
var _viewport: Rect2
var _tiles: Array[Rect2] = []
var _quads: Array[PackedVector2Array] = []
var _materials := {}
var ranks := PackedVector4Array()
var flow := PackedVector4Array()
var accent := PackedVector4Array()
var axis := PackedVector4Array()
var indices := PackedInt32Array([0,1,2,0,2,3])

func setup(h) -> void:
	if DisplayServer.get_name()=="headless":
		return
	atlas = SubViewport.new()
	atlas.size = Vector2i(COLUMNS,LIMIT/COLUMNS)*TILE
	atlas.transparent_bg = true
	atlas.disable_3d = true
	atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	h.add_child(atlas)
	surface = Node2D.new()
	mat.shader = preload("res://scripts/ui/tower_energy.gdshader")
	surface.material = mat
	atlas.add_child(surface)
	for i in LIMIT:
		var pos := Vector2(i % COLUMNS, floori(float(i) / COLUMNS)) * TILE
		var tile := Rect2(pos, Vector2.ONE * TILE)
		_tiles.append(tile)
		_quads.append(PackedVector2Array([pos, pos + Vector2(TILE,0), tile.end, pos + Vector2(0,TILE)]))
	for array in [ranks,flow,accent,axis]:
		array.resize(LIMIT)

func begin(h) -> void:
	count = 0
	enabled = atlas!=null and h._quality == 2 and not h._reduced_effects and h._settings_store.get_bool("effects","shot_effects")
	if not enabled or not is_same(board,h.sim.towers):
		states.clear()
		board = h.sim.towers
	if not enabled:
		return
	_viewport = h._board_viewport()
	for cell in states.keys():
		if not is_same(board.get(cell),states[cell].tower):
			states.erase(cell)
	RenderingServer.canvas_item_clear(surface.get_canvas_item())
	mat.set_shader_parameter("clock",h._anim_t)

static func hue(id: String) -> Color:
	match id:
		"electric": return Color("83bcff")
		"fire": return Color("ff7424")
		"cold": return Color("64e6ff")
		"laser": return Color("50ffbb")
		"poison": return Color("a8ec38")
		"rocket": return Color("ff9b4a")
		"curse": return Color("ce83ff")
		_: return Art.ink(id)

func _partner(h,c: Vector2i,t: Dictionary) -> Color:
	var other: Color = hue(t.id)
	var n := 0
	# The cast takes precedence over a candidate formation.
	var code: String = h._bonds.tuning.get(c,{}).get("code","")
	if t.get("combo_cd",0.)>0.:
		code = t.get("last_combo","")
	if Groups.TABLE.has(code):
		for letter in code:
			var id: String = Groups.TYPES[letter]
			if id!=t.id:
				n += 1
				other = other.lerp(hue(id),1./n)
		var recovery := 1.-clampf(t.get("combo_cd",0.)/float(Groups.TABLE[code][1]),0.,1.)
		return Color(other,.45+.55*recovery)
	for mod in t.get("mods",[]):
		if board.has(mod):
			n += 1
			other = other.lerp(hue(board[mod].id),1./n)
	var host: Vector2i = t.get("host",Vector2i(-1,-1))
	if board.has(host):
		n += 1
		other = other.lerp(hue(board[host].id),1./n)
	return Color(other,.65 if n>0 else 0.)

func sample(h,c: Vector2i,t: Dictionary,kick: float,resonance: float) -> Dictionary:
	var now: float = h._anim_t
	var target := Growth.ranks(t.id,t,t.get("learned",false))
	var partner := _partner(h,c,t)
	var s: Dictionary = states.get(c,{})
	if s.is_empty():
		s = {"tower":t,"time":now,"from":target,"ranks":target,"target":target,
			"changed":now-TRANSITION,"partner":partner,"link":0.,"charge":0.,"cd":0.,"interval":0.,"phase":0.}
		states[c] = s
	var dt := maxf(0.,now-s.time)
	s.time = now
	if target!=s.target:
		s.from = s.ranks
		s.target = target
		s.changed = now-TRANSITION if h.sim.paused else now
	var u := clampf((now-s.changed)/TRANSITION,0.,1.)
	s.ranks = s.from.lerp(target,smoothstep(0.,1.,u))
	s.upgrade = sin(PI*u) if u<1. else 0.
	s.blending = u<1.
	s.phase = fposmod(s.phase+dt*(1.05+1.95*s.ranks.y),1.)
	s.partner = s.partner.lerp(partner,1.-exp(-dt*10.))
	s.link = lerpf(s.link,clampf(resonance,partner.a*.38,1.),1.-exp(-dt*14.))
	var cd := float(h.sim._cd.get(c,0.))
	if cd>s.cd:
		# Resolve haste only when a new reload starts, not for every frame.
		s.interval = maxf(cd,h.sim._tower_interval(c))
	s.cd = cd
	var goal := 0.
	if t.id=="laser":
		var ramp: Dictionary = h.sim._ramp.get(c,{})
		if not ramp.is_empty():
			goal = .38+.62*smoothstep(0.,1.35,ramp.time)
		elif h.sim.lasers.feeds.has(c) and h.sim.lasers.power.has(c):
			goal = .66
	elif cd>0.:
		goal = 1.-cd/maxf(.001,s.interval)
	elif h._tracking.has(c) or (t.id in ["roots","seeds"] and h.sim.phase=="active"):
		goal = 1.
	if t.has("bound") or t.has("discord"):
		goal = 0.
		s.link = 0.
	s.charge = goal if cd>0. else move_toward(s.charge,goal,dt*5.5)
	s.flash = clampf(kick if t.id!="laser" else 0.,0.,1.)
	return s

func draw(h,c: Vector2i,hub: Vector2,angle: float,s: Dictionary,baked) -> void:
	if count>=LIMIT:
		return
	var span: float = h._cell*SPAN
	var dst := Rect2(hub-Vector2.ONE*span*.5,Vector2.ONE*span)
	if not dst.intersects(_viewport):
		return
	var id: String = s.tower.id
	var tint := hue(id)
	var g: Vector3 = s.ranks
	var col: Color = s.partner
	var direction := Fx.barrel_vector(id,angle) if id in ["turret","rocket"] else Vector2.ZERO
	if not _materials.has(id):
		var uv := PackedVector2Array()
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			uv.append(Vector2(.5,.5)+(corner-Vector2(.5,.5))*SPAN/1.9+Fx.pivot(id)/1.9)
		_materials[id] = [PackedColorArray([tint,tint,tint,tint]), uv]
	var material: Array = _materials[id]
	ranks[count] = Vector4(g.x,g.y,g.z,s.upgrade)
	flow[count] = Vector4(s.charge,s.flash,s.phase,s.link)
	accent[count] = Vector4(col.r,col.g,col.b,1. if baked!=null else 0.)
	axis[count] = Vector4(direction.x,direction.y,-Fx.pivot(id).y,1. if s.tower.get("learned",false) else 0.)
	var texture: RID = baked.tex.get_rid() if baked!=null else RID()
	RenderingServer.canvas_item_add_triangle_array(surface.get_canvas_item(),indices,_quads[count],material[0],material[1],
		PackedInt32Array(),PackedFloat32Array(),texture)
	h.draw_texture_rect_region(atlas.get_texture(),dst,_tiles[count])
	var intensity: float = .16*s.charge*s.charge+.34*s.flash+.21*s.link+.29*s.upgrade
	if intensity>.055 and count<32:
		h._light.point(hub,h._cell*.92,tint.lerp(col,s.link*.64),intensity)
	count += 1

func finish() -> void:
	if count==0:
		return
	mat.set_shader_parameter("ranks",ranks)
	mat.set_shader_parameter("flow",flow)
	mat.set_shader_parameter("accent",accent)
	mat.set_shader_parameter("axis",axis)
	atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
