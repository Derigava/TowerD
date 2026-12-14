extends RefCounted
## One leading ordinary body per wave. Only physically close vanguards
## on the same road can fuse. Natural merge enemies retain their own rules.
const Chaos := preload("res://scripts/m2/chaos.gd")
const MASS := [0.0,1.0,2.5,7.0,25.0,100.0,125.0]

static func eligible(e: Dictionary) -> bool:
	return e.get("vanguard",false) and e.hp>0 and not e.has("warden") and e.kind=="normal" and not e.has("fn2")

static func join(s, incoming: Dictionary) -> bool:
	if not eligible(incoming):
		return false
	for core in s.enemies:
		if not eligible(core) or core.get("arm",0)!=incoming.get("arm",0):
			continue
		if core.wave==incoming.wave or incoming.wave in core.get("merge_waves",[]):
			continue
		if absf(core.progress-incoming.progress)>Chaos.MERGE_DIST:
			continue
		# Strip the old shell before adding the two real health pools.
		var shell: float = core.get("shell",0.0)
		var lost: float = core.max_hp-core.hp
		core.max_hp -= shell
		Chaos._absorb(core,incoming)
		var n: int = core.merge_count
		core.shell = core.max_hp*(MASS[mini(n,MASS.size()-1)]/n-1.0)
		core.max_hp += core.shell
		core.hp = maxf(0,core.max_hp-lost)
		core.support = n
		core.kind = "normal"
		s._release_route(incoming)
		return true
	return false

## Every contributing wave that runs out of escorts breaks one layer.
## Damage already dealt to the shell is never dealt again to the body.
static func shed(core: Dictionary, supported: Dictionary) -> void:
	var n := 0
	for w in core.merge_waves:
		if supported.has(w):
			n += 1
	if n>=core.support:
		return
	var base: float = core.max_hp-core.shell
	var remaining: float = base*(MASS[n]/n-1.0) if n>1 else 0.0
	core.support = n
	core.shell = remaining
	core.max_hp = base+remaining
	core.hp = minf(core.hp,core.max_hp)
	Chaos.act(core,"merge")
