extends RefCounted

# One signature for each source. The leader receives the colours of its helpers.
const FAMILY := {
	"turret":0,"laser":0,"rocket":0,
	"tentacles":1,"link":1,"curse":1,
	"fire":2,"cold":2,"electric":2,
	"slow":3,"portal":3,"haste":3,
	"roots":4,"seeds":4,"collector":4,
	"poison":5,"transmute":5,"expander":5
}
const INKS := [Color("e5b369"),Color("d99dbf"),Color("ffcd70"),Color("96c8d5"),Color("b9cf72"),Color("d9bd6c")]
const PALE := Color("fff1c0")
const DARK := Color("291911")

static func ink(id: String) -> Color:
	match id:
		"cold": return Color("aad3e3")
		"fire": return Color("ee9660")
		"poison": return Color("b3cc78")
		"laser": return Color("9edab6")
		"curse": return Color("c4a3e1")
		_: return INKS[FAMILY[id]]

static var _mist: GradientTexture2D

static func light(c: CanvasItem,p: Vector2,r: float,hue: Color,alpha: float) -> void:
	if r<0.4 or alpha<0.005:
		return
	if not _mist:
		_mist = GradientTexture2D.new()
		_mist.width = 96
		_mist.height = 96
		_mist.fill = GradientTexture2D.FILL_RADIAL
		_mist.fill_from = Vector2(0.5,0.5)
		_mist.fill_to = Vector2(1.0,0.5)
		_mist.gradient = Gradient.new()
		_mist.gradient.offsets = PackedFloat32Array([0,0.09,0.25,0.55,1])
		_mist.gradient.colors = PackedColorArray([Color.WHITE,Color("ffffffd0"),Color("ffffff68"),Color("ffffff22"),Color("ffffff00")])
	c.draw_texture_rect(_mist,Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(hue,alpha))

static func _point(a: Vector2,b: Vector2,side: Vector2,x: float,time: float) -> Vector2:
	var bend := sin(PI*x)*(0.45*sin(3.4*time-5.1*x)+0.55)
	return a.lerp(b,x)+side*bend

# A tapered stream with a moving crest, thin wake and soft translucent edges.
# Its endpoints stay pinned to the allied crystals throughout the transfer.
static func thread(c: CanvasItem,a: Vector2,b: Vector2,id: String,unit: float,alpha: float,
		u: float,time: float,strong: bool = false,reach := 1.0,to_ink := Color.WHITE) -> void:
	if alpha<0.01 or reach<=0.02 or a.distance_squared_to(b)<4.0:
		return
	var source := ink(id)
	var side := a.direction_to(b).orthogonal()*minf(unit*0.12,a.distance_to(b)*0.14)
	var phase := time+float(FAMILY[id])*0.49
	var width := clampf(unit*0.025,1.1,3.0)*(1.0 if strong else 0.62)
	var center := PackedVector2Array()
	var middle := PackedColorArray()
	var core := PackedColorArray()
	var steps := 24 if strong else 12
	if strong:
		var edge := PackedVector2Array()
		var other := PackedVector2Array()
		var haze := PackedColorArray()
		var wisps := PackedColorArray()
		for i in steps+1:
			var x := float(i)*reach/steps
			var crest := exp(-pow((x-u)*6.3,2))
			var tone := source.lerp(to_ink,x*0.83)
			var weight := alpha*(0.68+0.32*crest)
			var p := _point(a,b,side,x,phase)
			var v := side*sin(x*PI)*sin(phase*5.4-TAU*x*1.4)
			center.append(p)
			edge.append(p+v*0.65)
			other.append(p-v*0.74)
			haze.append(Color(tone,weight*0.13))
			middle.append(Color(tone,weight*0.44))
			core.append(Color(tone.lightened(0.42+0.45*crest),weight))
			wisps.append(Color(tone.lightened(0.27),weight*0.63*sin(PI*x)))
		c.draw_polyline_colors(center,haze,width*5.5,true)
		c.draw_polyline_colors(edge,wisps,width*0.45,true)
		c.draw_polyline_colors(other,wisps,width*0.40,true)
	else:
		center.resize(steps + 1)
		middle.resize(steps + 1)
		core.resize(steps + 1)
		for i in steps+1:
			var x := float(i)*reach/steps
			var crest := exp(-pow((x-u)*6.3,2))
			var tone := source.lerp(to_ink,x*0.83)
			var weight := alpha*(0.68+0.32*crest)
			center[i] = _point(a,b,side,x,phase)
			middle[i] = Color(tone,weight*0.44)
			core[i] = Color(tone.lightened(0.42+0.45*crest),weight)
	c.draw_polyline_colors(center,middle,width*2.4,true)
	c.draw_polyline_colors(center,core,width,true)
	if u<0 or u>1:
		return
	var head := _point(a,b,side,minf(reach,u),phase)
	var halo := source.lerp(to_ink,u*0.7)
	light(c,head,width*6.7,halo,alpha*0.94)
	light(c,head,width*2.55,Color.WHITE,alpha)
	if strong:
		for j in 9:
			var x := fposmod(u*0.92-j*0.142,1.0)
			if x>reach:
				continue
			var p := _point(a,b,side,x,phase)
			p += side*sin(x*PI)*sin(j*13.1+phase*4.8)*1.22
			light(c,p,width*(1.23+0.56*sin(j)),Color.WHITE,alpha*sin(PI*x))
