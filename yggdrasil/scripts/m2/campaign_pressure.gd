extends RefCounted

## Late campaign enemies push through prolonged holds and dense area attacks.
static func strength(s, wave: int) -> float:
	if wave <= 10 or s.mode != "campaign" or s.expedition_active():
		return 0.0
	return smoothstep(10.0, 40.0, float(wave))

static func crowd_scale(count: int, pressure: float) -> float:
	# Total damage still grows with target count, but the marginal gain falls.
	return 1.0 / (1.0 + pressure * 0.055 * maxi(0, count - 5))
