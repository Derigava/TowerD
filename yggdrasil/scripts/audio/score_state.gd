extends RefCounted

# Base, marching harp, guardian drums and forest bed in linear gain.
const MIX := {
	"menu": Vector4(.52,0,0,.24),
	"prepare": Vector4(.41,.08,0,.53),
	"battle": Vector4(.49,.60,.04,.31),
	"critical": Vector4(.32,.36,.78,.18),
	"boss": Vector4(.45,.48,.61,.22),
	"finale": Vector4(.54,.59,.72,.18),
	"result": Vector4(.23,0,0,.25)
}
const WIND := {"fire":.74,"frost":1.24,"roots":.92,"beam":1.13,"loop":.84,"venom":.68,"gold":1.05,"charge":1.31}

static func select(sim, menu: bool, boss: bool) -> String:
	if menu:
		return "menu"
	if sim.phase in ["win","loss"]:
		return "result"
	if sim.paused or not sim.waves_in_flight():
		return "prepare"
	if sim.integrity*4 <= sim.integrity_cap():
		return "critical"
	if sim.mode == "campaign" and sim.wave > sim.CAMPAIGN_WAVES:
		return "finale"
	return "boss" if boss else "battle"
