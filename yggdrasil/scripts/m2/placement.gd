extends RefCounted

# Keys at old grid centres stay unchanged. Other anchors use fixed point,
# tagged outside the grid so links, saves and recipe IDs remain lossless.
const TAG := 4096
const SCALE := 256.0
const Road := preload("res://scripts/ui/road_layout.gd")
const RADIUS := 0.31
const SPACING := RADIUS*2
const ART_SCALE := SPACING/0.82
const CLEARANCE := RADIUS + Road.BAND*0.5
const REACH := 1.48

static func key(p: Vector2) -> Vector2i:
	var q := Vector2i((p*SCALE).round())
	if q.x%256 == 128 and q.y%256 == 128:
		return Vector2i(p.floor())
	return q + Vector2i.ONE*TAG

static func point(c: Vector2i) -> Vector2:
	if c.x >= TAG:
		return Vector2(c-Vector2i.ONE*TAG)/SCALE
	return Vector2(c)+Vector2.ONE*0.5

static func near(a: Vector2i,b: Vector2i) -> bool:
	return a != b and point(a).distance_squared_to(point(b)) <= REACH*REACH

static func clear_at(c: Vector2i, board: Vector2i, road: Array, occupied: Dictionary) -> bool:
	var p := point(c)
	if p.x < RADIUS or p.y < RADIUS or p.x > board.x-RADIUS or p.y > board.y-RADIUS:
		return false
	if key(p) != c:
		return false
	if nearest_road(p,road,CLEARANCE).is_finite():
		return false
	for other in occupied:
		if p.distance_squared_to(point(other)) < SPACING*SPACING:
			return false
	return true


static func nearest_road(p: Vector2,road: Array,limit: float) -> Vector2:
	var best := limit*limit
	var nearest := Vector2.INF
	for line: PackedVector2Array in road:
		if p.distance_squared_to(line[0]) > (1.0+limit)*(1.0+limit):
			continue
		for i in range(1,line.size()):
			var q := Geometry2D.get_closest_point_to_segment(p,line[i-1],line[i])
			var distance := q.distance_squared_to(p)
			if distance < best:
				best = distance
				nearest = q
	return nearest
