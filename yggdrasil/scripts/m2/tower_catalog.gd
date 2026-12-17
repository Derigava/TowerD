extends RefCounted
## Subset used by the second generation attack handlers.
const Roster = preload("res://scripts/content/towers.gd")
const TYPES: Dictionary = {
	"rocket": Roster.TYPES["rocket"],
	"link": Roster.TYPES["link"],
	"curse": Roster.TYPES["curse"],
	"fire": Roster.TYPES["fire"],
	"cold": Roster.TYPES["cold"],
	"electric": Roster.TYPES["electric"],
	"portal": Roster.TYPES["portal"],
	"haste": Roster.TYPES["haste"],
	"roots": Roster.TYPES["roots"],
	"seeds": Roster.TYPES["seeds"],
	"collector": Roster.TYPES["collector"],
	"transmute": Roster.TYPES["transmute"],
}

# Role lists for the 12 new ids (M1 ids remain in sim.gd).
const ATTACKERS: Array = ["rocket", "curse", "fire", "cold", "electric", "roots", "seeds"]
# 1.1: Fire and Electric are ATTACHABLE modifiers (they keep their own attacks too,
# as curse/cold do). Cold keeps its existing modifier role.
const MODIFIERS: Array = ["link", "curse", "cold", "fire", "electric"]

# Six factions, all 18 ids (3 each). Values are id arrays.
const FACTIONS: Dictionary = {
	"Легион": ["turret", "laser", "rocket"],
	"Культ": ["tentacles", "link", "curse"],
	"Элементалисты": ["fire", "cold", "electric"],
	"Хроно": ["slow", "portal", "haste"],
	"Природа": ["roots", "seeds", "collector"],
	"Алхимики": ["poison", "expander", "transmute"],
}

# Attack profile for the new attacker ids: kind, damage, cooldown.
const ATTACK: Dictionary = {
	"rocket": {"kind": "splash", "damage": 12.0, "cooldown": 1.4},
	"curse": {"kind": "cloud", "damage": 1.0, "cooldown": 1.8},
	"fire": {"kind": "zone", "damage": 3.0, "cooldown": 2.0},
	"cold": {"kind": "single", "damage": 3.5, "cooldown": 0.9},
	"electric": {"kind": "single", "damage": 5.0, "cooldown": 1.1},
	"roots": {"kind": "area", "damage": 4.0, "cooldown": 1.2},
	"seeds": {"kind": "mine", "damage": 12.0, "cooldown": 3.0},
}

# ---- baseline values (working hypotheses) ----------------------------------
const MAX_LEVEL: int = 3
const SPLASH_RADIUS: float = 0.9
# Special recipe «Корни-сборщики» (GDD §6.2): members must be level III & linked.

## Typed faction accessor (contract: faction name -> Array[String]).
static func faction_ids(faction: String) -> Array[String]:
	var out: Array[String] = []
	var src: Array = FACTIONS.get(faction, [])
	for id in src:
		out.append(String(id))
	return out
