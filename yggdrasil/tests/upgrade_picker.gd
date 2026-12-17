extends RefCounted
var rng := RandomNumberGenerator.new()
var purchases := {}
var order := []

func use_corridor_plan():
	# Ядовитая хватка first, then Воронка pairs along the route.
	order=[Vector2i(6,2),Vector2i(5,2),Vector2i(9,4),Vector2i(8,4),Vector2i(11,4),Vector2i(12,4),Vector2i(0,2),Vector2i(2,2),Vector2i(3,2),Vector2i(4,4),Vector2i(5,4),Vector2i(6,4),Vector2i(7,4),Vector2i(13,2),Vector2i(14,2)]

func invest(s,style):
	var picks=[]
	for c in s.towers:
		var tracks=s.upgrade_tracks(c)
		for stat in tracks:
			var price=tracks[stat].cost
			if price<0 or price>s.material: continue
			var rank=price if stat=="damage" else 9999
			if style in ["combo","solo"]:
				var idx=order.find(c)
				if idx>=0 and stat in s.talent_plan(c).get("steps",[]): rank=idx-100
			if style=="random": rank=rng.randf()
			if rank<9999: picks.append([rank,c,stat])
	if picks.is_empty(): return false
	picks.sort_custom(func(a,b):return a[0]<b[0])
	var p=picks.front()
	if not s.upgrade_stat(p[1],p[2]): return false
	purchases[p[2]]=purchases.get(p[2],0)+1
	return true

