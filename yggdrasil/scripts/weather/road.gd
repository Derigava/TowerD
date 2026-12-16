extends RefCounted
## Coordinates are (branch, distance along branch), never screen positions.
## Only scalar values enter a checkpoint. No tower or enemy references.
var routes := []
var sites := {}
var growth := 0.0
const FIELDS := ["ash","root","gas","glass","flame","ice","rift","ion","prism","cool","visits","scorch","delay","spores","ember","seed","plasma","thaw","live_root","mirror","fissure"]

func bind(s) -> void:
	if routes.is_empty(): routes = s._portal_routes(s.path,s.Maps.resolve(s.map_id))

func at(arm: int,step: int,create := false) -> Dictionary:
	var key := Vector2i(arm,step)
	if create and not sites.has(key):
		sites[key] = {"arm":arm,"step":step}
	return sites.get(key,{})

func under(e: Dictionary,create := false) -> Dictionary:
	return at(e.get("arm",0),maxi(0,roundi(e.progress)),create)

func point(s,z: Dictionary) -> Vector2:
	return s._pos_on_route(routes[z.arm],z.step)

func seed(id: String) -> void:
	var marks := {"roots":"root","frost":"ice","charge":"ion","fire":"ember",
		"loop":"rift","beam":"prism","venom":"spores"}
	if not marks.has(id): return
	for arm in routes.size():
		var last: int = routes[arm].size()-1
		if last<2: continue
		var offset := 0.034*marks.keys().find(id)
		for fraction in [0.06+offset,0.37+offset,0.68+offset]:
			var step := clampi(roundi(last*fraction),1,last-1)
			at(arm,step,true)[marks[id]] = 1
			if id=="roots":
				at(arm,step).seed = 1
				at(arm,mini(step+3,last-1),true).root = 1

func grow(z: Dictionary) -> void:
	for direction in [1,-1]:
		var step: int = z.step+direction
		if step<1 or step>=routes[z.arm].size()-1: continue
		var neighbour := at(z.arm,step,true)
		if neighbour.has("root") or neighbour.has("scorch"): continue
		neighbour.root = 1
		return

func exit_site(z: Dictionary) -> Dictionary:
	for d in [5,4,3,2]:
		var other := at(z.arm,z.step+d)
		if other.has("root") and other.step<=routes[z.arm].size()-3: return other
	return {}

func ignite(z: Dictionary) -> void:
	z.erase("root")
	z.flame = 2.8
	z.scorch = 9.0
	z.delay = 0.42

func tick(dt: float,known: Array) -> void:
	growth += dt
	var spread := growth>=6
	if spread: growth = 0.0
	var fires := []
	var edges := []
	for key in sites.keys():
		var z: Dictionary = sites[key]
		for timer in ["cool","flame","scorch","gas","delay","plasma","thaw","live_root","mirror","fissure"]:
			if not z.has(timer): continue
			z[timer] -= dt
			if z[timer]>0: continue
			z.erase(timer)
			if timer=="delay" and "fire" in known: fires.append(z)
		if z.has("spores") and not z.has("cool") and not z.has("gas"):
			z.gas = 4.0
			z.cool = 9.0
		if z.has("ash") and "frost" in known:
			z.erase("ash")
			z.glass = 1
		if spread and z.has("seed") and not z.has("scorch"): z.root = 1
		if spread and z.has("root"): edges.append(z)
		if z.size()==2: sites.erase(key)
	for z in edges: grow(z)
	for z in fires:
		for d in [-1,1]:
			var other := at(z.arm,z.step+d)
			if other.has("root"): ignite(other)

func restore(rows: Variant) -> void:
	if not rows is Array: return
	for row in rows.slice(0,1024):
		if not row is Dictionary: continue
		if not (row.get("arm") is float or row.get("arm") is int): continue
		if not (row.get("step") is float or row.get("step") is int): continue
		var arm := int(row.arm)
		var step := int(row.step)
		if arm<0 or arm>=routes.size() or step<0 or step>=routes[arm].size(): continue
		var z := at(arm,step,true)
		for key in FIELDS:
			if row.get(key) is float or row.get(key) is int:
				z[key] = clampf(row[key],0,1000000)
