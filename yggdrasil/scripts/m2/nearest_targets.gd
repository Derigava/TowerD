extends RefCounted

## Keep only the best candidates. Links compare route progress with approximate
## ties. Conductors compare exact world distances within their aura.
static func select(source: Dictionary, enemies: Array, limit: int, position := Callable(), radius := INF) -> Array:
	var world := position.is_valid()
	var origin: Vector2 = position.call(source) if world else Vector2.ZERO
	var progress := 0.0 if world else float(source.progress)
	var source_id := int(source.get("id",-1))
	var best: Array = []
	var distances := PackedFloat64Array()
	for other in enemies:
		var id := int(other.get("id",-2))
		if id == source_id or float(other.get("hp",0.0)) <= 0.0:
			continue
		var d := origin.distance_to(position.call(other)) if world else absf(float(other.progress)-progress)
		if d > radius:
			continue
		var slot := best.size()
		while slot > 0:
			var prev := distances[slot-1]
			var tied := d == prev if world else is_equal_approx(d,prev)
			var behind := id >= int(best[slot-1].id) if tied else d >= prev
			if behind:
				break
			slot -= 1
		if slot < limit:
			if best.size() == limit:
				best.pop_back()
				distances.resize(limit-1)
			best.insert(slot,other)
			distances.insert(slot,d)
	return best
