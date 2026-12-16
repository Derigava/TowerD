extends RefCounted

# A circular arc has a bounded bend and equally spaced sections, including
# during recovery. The limb feeds through the socket, tip first on emergence.
const STEPS := 32
const STOPS := [-1.05,-0.84,-0.59,-0.13,0.31,0.67,0.92,1.05]
const PIGMENT := [Color("291337"),Color("623478"),Color("b66cbd"),Color("733892"),
		Color("422052"),Color("9a516a"),Color("d58463"),Color("2a1734")]
static var _indices := PackedInt32Array()
const SUCKER_SEG := 8
static var _suck_cos := PackedFloat32Array()
static var _suck_sin := PackedFloat32Array()

static func _add_disc(pts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		center: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.05:
		return
	if _suck_cos.is_empty():
		_suck_cos.resize(SUCKER_SEG)
		_suck_sin.resize(SUCKER_SEG)
		for k in SUCKER_SEG:
			var a := TAU * float(k) / float(SUCKER_SEG)
			_suck_cos[k] = cos(a)
			_suck_sin[k] = sin(a)
	var base := pts.size()
	pts.append(center)
	cols.append(color)
	for k in SUCKER_SEG:
		pts.append(center + Vector2(_suck_cos[k] * radius, _suck_sin[k] * radius))
		cols.append(color)
	for k in SUCKER_SEG:
		idx.append(base)
		idx.append(base + 1 + k)
		idx.append(base + 1 + ((k + 1) % SUCKER_SEG))

static func reach(t: float) -> float:
	return (0.22*smoothstep(0.0,0.18,t)+0.78*smoothstep(0.12,0.45,t))*(1.0-smoothstep(0.55,1.0,t))

static func spine(base: Vector2,goal: Vector2,unit: float,t: float,flat := false,hand := 0.0) -> PackedVector2Array:
	var aim := base.direction_to(goal)
	if hand==0:
		hand = 1.0 if aim.x>=0 else -1.0
	var distance := base.distance_to(goal)
	var extend := reach(t)
	var chord := distance*extend
	var wind := 1.0-smoothstep(0.12,0.45,t)
	var recover := smoothstep(0.55,0.96,t)
	var bend := minf(0.63+1.41*wind+1.08*recover,chord/maxf(unit*0.22,0.001))
	# Keep the tip on the target during contact, then lift a little as it leaves.
	var swept := aim.rotated(-hand*(0.52*wind+0.26*recover))
	var side := swept.orthogonal()*hand
	var radius := chord/maxf(0.0001,2*sin(0.5*bend))
	var sag := radius*cos(0.5*bend)
	var points := PackedVector2Array()
	points.resize(STEPS+1)
	for i in STEPS+1:
		var u := float(i)/STEPS
		var theta := (u-0.5)*bend
		var pt := base+swept*(chord*0.5+radius*sin(theta))+side*(radius*cos(theta)-sag)
		if flat:
			pt.y += unit*lerpf(0.34,0.23,u*extend)
		points[i] = pt
	return points

static func draw(c: CanvasItem,d: Dictionary,unit: float,reduced: bool) -> void:
	var t: float = d.phase
	var distance: float = d.start.distance_to(d.goal)
	var visible := distance*reach(t)
	if visible<maxf(1.5,unit*0.035):
		return
	var hand: float = d.get("hand",1.0 if d.goal.x>=d.start.x else -1.0)
	var pts := spine(d.start,d.goal,unit,t,false,hand)
	var contact := smoothstep(0.31,0.45,t)*(1.0-smoothstep(0.56,0.74,t))
	if not reduced and contact>0:
		var floor_path := spine(d.start,d.goal,unit,t,true,hand)
		c.draw_polyline(floor_path,Color(0.10,0.03,0.05,0.16*contact),unit*0.14,true)
	var radii := PackedFloat32Array()
	var normals := PackedVector2Array()
	var arc := pts[0].distance_to(pts[1])*STEPS
	for i in STEPS+1:
		var delta := pts[mini(STEPS,i+1)]-pts[maxi(0,i-1)]
		normals.append(delta.normalized().orthogonal()*hand)
		var from_tip := arc*(1.0-float(i)/STEPS)
		var f := minf(1.0,from_tip/minf(distance,unit*2.65))
		radii.append(unit*(0.012+0.083*pow(f,0.76)))
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var stride := STOPS.size()
	if _indices.is_empty():
		for i in STEPS:
			for j in stride-1:
				var a := i*stride+j
				var b := a+stride
				_indices.append_array(PackedInt32Array([a,b,b+1,a,b+1,a+1]))
	for i in STEPS+1:
		var delta := normals[i]*radii[i]
		var value := 0.95+0.05*cos(arc*(1.0-float(i)/STEPS)*36.0/unit)
		for j in stride:
			vertices.append(pts[i]+delta*STOPS[j])
			colors.append(PIGMENT[j]*Color(value,value,value))
	RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(),_indices,vertices,colors)
	# Measure along the skin from the tip. New suckers emerge at the socket,
	# without changing the separation of those already visible.
	var spts := PackedVector2Array()
	var scols := PackedColorArray()
	var sidx := PackedInt32Array()
	var offset := unit*0.115
	while offset<arc:
		var f := STEPS*(1.0-offset/arc)
		var i := mini(STEPS-1,floori(f))
		var radius := lerpf(radii[i],radii[i+1],f-i)
		var center := pts[i].lerp(pts[i+1],f-i)+normals[i].lerp(normals[i+1],f-i)*radius*0.54
		var r := radius*0.32*smoothstep(0,unit*0.06,arc-offset)
		_add_disc(spts, scols, sidx, center, r, Color("efb285"))
		_add_disc(spts, scols, sidx, center, r*0.61, Color("743047"))
		offset += unit*0.083+radius*0.79
	if not sidx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), sidx, spts, scols)
	if not reduced and t>0.41 and t<0.81:
		var age := (t-0.41)/0.4
		for i in 6:
			var dx := (i-2.5)*0.16*age
			var dy := -sin(age*PI)*(0.09+0.08*sin(i*2.3))
			var root: Vector2 = d.goal+unit*Vector2(dx,dy+0.14)
			c.draw_line(root,root+Vector2(dx,dy)*unit*0.2,Color(Color("d2a583"),1-age),2.0,true)
