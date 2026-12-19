extends RefCounted

const TYPES: Dictionary = {
	"turret": {"name": "Турель", "cost": 20, "range": 2.5, "description": "Каждый третий выстрел усилен. Избыток урона переходит на следующую цель"},
	"laser": {"name": "Лазер", "cost": 30, "range": 3.0, "description": "Лазеры складывают мощность в цепи. Разогретый луч пробивает строй"},
	"tentacles": {"name": "Щупальца", "cost": 25, "range": 1.6, "description": "Бьёт всех вокруг. В кампании после 10-й волны слабее по группам от 6 целей."},
	"poison": {"name": "Яд", "cost": 25, "range": 2.0, "description": "Облако накапливает до трёх доз. После гибели носителя яд переходит на соседей"},
	"expander": {"name": "Расширитель", "cost": 30, "range": 0.0, "description": "Увеличивает радиус атаки носителя"},
	"slow": {"name": "Замедление", "cost": 25, "range": 2.5, "description": "Замедляет всех в ауре и гасит рывки"},
	"rocket": {"name": "Ракетница", "cost": 35, "range": 3.2, "description": "Бьёт по площади. После обучения накапливает ракеты на орбите"},
	"link": {"name": "Связь", "cost": 30, "range": 0.0, "description": "Переносит долю урона носителя на связанные цели"},
	"curse": {"name": "Проклятие", "cost": 28, "range": 2.2, "description": "Печать копит часть полученного урона и добивает ослабленных"},
	"fire": {"name": "Огонь", "cost": 32, "range": 3.0, "description": "Поджигает тропу. Враги продолжают гореть за пределами огня"},
	"cold": {"name": "Холод", "cost": 30, "range": 2.6, "description": "Второе попадание замораживает цель и ранит соседей осколками"},
	"electric": {"name": "Электричество", "cost": 33, "range": 2.8, "description": "Цепь из трёх скачков тянется к заряженным врагам"},
	"portal": {"name": "Временная петля", "cost": 40, "range": 0.0, "description": "Возвращает врага назад вдоль дороги даже за поворот"},
	"haste": {"name": "Ускоритель", "cost": 30, "range": 2.0, "description": "Аура: повышает частоту атак соседних башен с ограничением"},
	# «Корни-сборщики» trio (Природа): reduced costs (§hotfix-1.0.1). Reproduced
	# reason: at their old costs (24/26/34) the recipe needs 3 towers at level III
	# (~260 material incl. upgrades), which meets/exceeds a whole 10-wave match's
	# income (~260) BEFORE any defence — so the combo was unreachable in normal
	# play (the player report «комбо не работает»). The trio is a long-term combo,
	# not a standalone unit; cheaper members + cheaper upgrades put it inside a
	# normal match budget (proven winnable in tests/hotfix_gameplay_test.gd).
	"roots": {"name": "Корни", "cost": 16, "range": 1.8, "description": "Урон по области со временем. В кампании после 10-й волны слабее по группам от 6 целей."},
	"seeds": {"name": "Семена", "cost": 14, "range": 0.0, "description": "Ставит мины на клетках пути; срабатывают при проходе врага"},
	"collector": {"name": "Сборщик", "cost": 18, "range": 2.4, "description": "Аура: усиливает добычу материала от поражённых в зоне врагов"},
	"transmute": {"name": "Трансмутация", "cost": 36, "range": 0.0, "description": "Производит материал с ограниченной фиксированной частотой"},
}
