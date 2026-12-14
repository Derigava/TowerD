extends RefCounted
## Four hand-painted cels per reaction. Roots and lingering zones have their
## own ground layer. This pass owns only contact with the target.
const SHEET := preload("res://assets/animation/impacts.png")
const EDGE := 256.0
const ROW := {"turret":0, "fire":1, "cold":2, "poison":3, "curse":4, "rocket":5}
const WIDTH := [0.49, 0.79, 0.77, 0.72, 0.78, 1.06]
# Place the base of each burst on the actual hit point. Fragments continue
# beyond it, so the last two cels need different anchors from the first.
const ANCHORS := [
	[Vector2(76,209), Vector2(30,208), Vector2(20,211), Vector2(19,212)],
	[Vector2(107,210), Vector2(91,212), Vector2(79,215), Vector2(72,231)],
	[Vector2(113,202), Vector2(66,201), Vector2(66,201), Vector2(60,205)],
	[Vector2(117,195), Vector2(114,198), Vector2(121,197), Vector2(123,193)],
	[Vector2(107,175), Vector2(85,152), Vector2(80,162), Vector2(75,175)],
	[Vector2(113,189), Vector2(113,192), Vector2(108,202), Vector2(107,220)]
]

static func draw(c: CanvasItem, d: Dictionary, unit: float, reduced: bool) -> bool:
	if d.tag == "laser_hit":
		_glint(c,d,unit,reduced)
		return true
	if d.tag != "impact" and d.tag != "boom":
		return false
	var row: int = ROW.get(d.kind,-1)
	if row < 0:
		return false
	var elapsed := clampf((1.0-d.alpha)/(0.85 if row==5 else 0.90),0.0,1.0)
	var phase := elapsed*4.0
	var frame := clampi(floori(phase),0,3)
	var angle := 0.0
	var scale := Vector2.ONE
	match d.kind:
		"turret":
			# The spark fan is angled upwards in the source cell.
			angle = d.rot+0.46
		"cold":
			angle = d.rot+0.84
		"curse":
			angle = d.rot+0.71
		"fire":
			scale.x = -1.0 if cos(d.rot)<0.0 else 1.0
	var opacity := (0.61 if reduced else 0.85)*(1.0-smoothstep(0.48,1.0,elapsed))
	var span := unit*float(WIDTH[row])*(0.75 if reduced else 1.0)
	c.draw_set_transform(d.center,angle,scale)
	var blend := smoothstep(0.47,1.0,phase-frame) if frame<3 else 0.0
	_cel(c,row,frame,span,opacity*(1.0-blend))
	if blend>0.0:
		_cel(c,row,frame+1,span,opacity*blend)
	c.draw_set_transform(Vector2.ZERO)
	return true

static func _cel(c: CanvasItem,row: int,frame: int,span: float,opacity: float) -> void:
	var anchor: Vector2 = ANCHORS[row][frame]
	var box := Rect2(-anchor*(span/EDGE),Vector2.ONE*span)
	var region := Rect2(Vector2(frame,row)*EDGE,Vector2.ONE*EDGE)
	c.draw_texture_rect_region(SHEET,box,region,Color(Color.WHITE,opacity))

static func _glint(c: CanvasItem,d: Dictionary,unit: float,reduced: bool) -> void:
	# A steady contact point and two tiny rays refracted away from the beam.
	var along := Vector2.from_angle(d.rot)
	var across := along.orthogonal()
	var p: Vector2 = d.center
	var light := Color(Color("fff7c8"),d.alpha*0.83)
	c.draw_line(p-along*unit*0.06,p+along*unit*0.09,light,maxf(1.5,unit*0.036),true)
	if reduced:
		return
	var flicker := 0.028*sin(d.col*PI*0.5)
	for side in [-1.0,1.0]:
		var tip: Vector2 = p+unit*(along*0.10+across*side*(0.085+flicker*side))
		c.draw_line(p,tip,light,1.1,true)
