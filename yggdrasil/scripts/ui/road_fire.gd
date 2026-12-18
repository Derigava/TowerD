extends RefCounted

# A pool of fire illuminates the parts of the walk inside its damage disk.
# No per-frame particle scatter, including when two fires cover the same bend.
const Magic := preload("res://scripts/ui/invocation.gd")
const Land := preload("res://scripts/ui/living_world.gd")
var _source := []
var _contacts := preload("res://scripts/ui/road_contacts.gd").new()
var beds := []
var burning := {}
var shade_at := {}

func prepare(strokes: Array) -> void:
	burning.clear()
	shade_at.clear()
	if is_same(_source,strokes):
		return
	_source = strokes
	beds.clear()
	_contacts.clear()
	var used := {}
	for line: PackedVector2Array in strokes:
		for i in range(1,line.size()):
			var a := line[i-1]
			var b := line[i]
			var length := a.distance_to(b)
			var n := maxi(1,ceili(length/0.255))
			for j in n:
				var p := a.lerp(b,(j+0.5)/n)
				var key := Vector2i((p*6.0).round())
				if used.has(key):
					continue
				used[key] = true
				var dv := a.direction_to(b)
				var sn := sin(p.dot(Vector2(13.8, 29.7)))
				_contacts.register(p, sqrt(0.18), beds.size())
				beds.append({"point":p,"dir":dv,"seed":p.dot(Vector2(13.8,29.7)),
					"dir_angle":dv.angle(),"normal_off":dv.orthogonal()*sn*0.043,
					"cos33":cos(p.dot(Vector2(13.8,29.7))*3.3)})

func burn(center: Vector2,radius: float,alpha: float) -> void:
	if radius<=0 or alpha<=0:
		return
	for i in beds.size():
		var d := center.distance_to(beds[i].point)
		if d>=radius:
			continue
		var heat := alpha*smoothstep(0,0.18,radius-d)
		burning[i] = maxf(heat,burning.get(i,0.0))

# Keep one continuous shadow even where several creatures overlap.
func shade(foot: Vector2) -> void:
	for i in _contacts.near(foot):
		if not burning.has(i):
			continue
		var d := foot.distance_squared_to(beds[i].point)
		if d<0.18:
			shade_at[i] = maxf(shade_at.get(i,0.0),1-smoothstep(0.008,0.18,d))

func draw(c: CanvasItem,origin: Vector2,unit: float,t: float,reduced: bool) -> void:
	for i in burning:
		var bed: Dictionary = beds[i]
		var seed: float = bed.seed
		var heat: float = burning[i]*(1.0-0.55*shade_at.get(i,0.0))
		var base: Vector2 = origin+(bed.point+bed.normal_off)*unit
		var flicker := 0.0 if reduced else sin(7.1*t+seed)*0.042+sin(4.3*t+seed*0.65)*0.032
		var size := unit*(0.29+0.054*float(bed.cos33)+flicker)*(0.66+heat*0.34)
		Land.stamp(c,i%3,base,unit*0.53,float(bed.dir_angle),heat*0.80)
		# Feet stay on the paving, even when flames rise on a vertical road.
		var height := size*(0.70 if reduced else 1.0)
		Magic.paint(c,Magic.FLAME,base-Vector2(0,height*0.31),height,heat*0.92,flicker*1.6,i%2==1)
		if not reduced and i%3==0:
			var rise := fposmod(t*1.7+seed,1.0)
			var spark := base+unit*Vector2(0.048*cos(seed+rise*5),-0.09-rise*0.27)
			c.draw_circle(spark,unit*0.015,Color("ffc579",heat*sin(rise*PI)))
