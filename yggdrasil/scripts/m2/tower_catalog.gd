extends RefCounted
## M2 tower catalog (GDD §5). Constants only — data for the 12 NEW tower ids.
## Access via preload (no class_name). The six M1 ids live in scripts/sim.gd.
## Numbers are working balance hypotheses, not final balance.

# 12 new towers: id -> {name (ru), cost, range, description (ru)}.
const TYPES: Dictionary = {
	"rocket": {"name": "Ракетница", "cost": 35, "range": 3.2,
		"description": "Бьёт по площади. После обучения накапливает ракеты на орбите"},
	"link": {"name": "Связь", "cost": 30, "range": 0.0,
		"description": "Переносит долю урона носителя на связанные цели"},
	"curse": {"name": "Проклятие", "cost": 28, "range": 2.2,
		"description": "Печать копит часть полученного урона и добивает ослабленных"},
	"fire": {"name": "Огонь", "cost": 32, "range": 3.0,
		"description": "Поджигает тропу. Враги продолжают гореть за пределами огня"},
	"cold": {"name": "Холод", "cost": 30, "range": 2.6,
		"description": "Второе попадание замораживает цель и ранит соседей осколками"},
	"electric": {"name": "Электричество", "cost": 33, "range": 2.8,
		"description": "Цепь из трёх скачков тянется к заряженным врагам"},
	"portal": {"name": "Временная петля", "cost": 40, "range": 0.0,
		"description": "Возвращает врага назад вдоль дороги, в том числе за поворот"},
	"haste": {"name": "Ускоритель", "cost": 30, "range": 2.0,
		"description": "Аура: повышает частоту атак соседних башен с ограничением"},
	"roots": {"name": "Корни", "cost": 16, "range": 1.8,
		"description": "Создаёт участок периодического урона вокруг клетки"},
	"seeds": {"name": "Семена", "cost": 14, "range": 0.0,
		"description": "Ставит мины на клетках пути; срабатывают при проходе врага"},
	"collector": {"name": "Сборщик", "cost": 18, "range": 2.4,
		"description": "Аура: усиливает добычу материала от поражённых в зоне врагов"},
	"transmute": {"name": "Трансмутация", "cost": 36, "range": 0.0,
		"description": "Производит материал с ограниченной фиксированной частотой"},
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
const RECIPE_ID: String = "roots_collectors"
const RECIPE_MEMBERS: Array = ["seeds", "roots", "collector"]
const RECIPE_LEVEL: int = 3

## Typed faction accessor (contract: faction name -> Array[String]).
static func faction_ids(faction: String) -> Array[String]:
	var out: Array[String] = []
	var src: Array = FACTIONS.get(faction, [])
	for id in src:
		out.append(String(id))
	return out
