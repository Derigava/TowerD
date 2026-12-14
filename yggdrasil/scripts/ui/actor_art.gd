extends RefCounted
## S6 · Actor art — чистая геометрия и цвет силуэтов врагов и башен.
##
## Зачем отдельный модуль: HUD рисует только примитивами в `_draw()`, а тесту
## нужны те же самые числа без запуска движка. Здесь нет ни состояния, ни
## чтения симуляции — только константы и статические функции, поэтому и
## `tests/actor_art_test.gd`, и `hud.gd` видят ОДИН источник правды.
##
## Ключевая правка дефекта `fork.png`: раньше спрайт моба масштабировался по
## КАДРУ 256×256 (в кадре есть прозрачные поля), поэтому видимое тело small
## выходило ~0.46 клетки — меньше половины дороги, читались только HP-полоски.
## Теперь масштаб считается от НЕПРОЗРАЧНОГО bbox арта (замер по альфе кадров
## ходьбы), а видимая ширина задана в клетках и растёт small < medium < large.
##
## Никакой обработки пикселей в кадре: контур силуэта — это те же спрайтовые
## четверти, нарисованные со смещением и тёплым модулятором >1 (тёмное тело
## уходит в коралловый свет, края читаются как контур). Всё остальное —
## примитивы движка.

# --- враги -------------------------------------------------------------------

## Кадр листа движения: 6×6 кадров по 256 px (как в animations.json).
const ENEMY_FRAME := 256.0
## Точка опоры (ноги) в каждом кадре: она же ставится в центр клетки.
const ENEMY_PIVOT := Vector2(128, 220)

## Непрозрачный bbox кадров ходьбы (row 0) — замер по альфе исходных PNG.
## `tests/actor_art_test.gd` перемеряет арт и падает, если он уедет от этих
## чисел: иначе масштаб снова начнёт считаться «по кадру с полями».
const ENEMY_CONTENT := {
	"small": Rect2(58, 129, 122, 92),
	"medium": Rect2(33, 116, 166, 108),
	"large": Rect2(8, 73, 211, 148),
}

## Видимая ширина тела на поле, в клетках. Явная градация: каждый шаг ≈0.22
## клетки, и все три формы заметно крупнее старой «кадровой» ширины (0.46 /
## 0.65 / 0.82). Дорога — одна клетка, поэтому large (1.18) намеренно чуть
## шире полотна: тяжёлый моб должен читаться как преграда.
const ENEMY_VISIBLE_CELLS := {
	"small": 0.74,
	"medium": 0.96,
	"large": 1.18,
}

## Тёплый коралловый свет контура. Компоненты >1 множатся на тёмный арт —
## тело высветляется в коралл, а не затемняется (обычный modulate <1 сделал бы
## контур темнее дороги).
const RIM_MODULATE := Color(3.4, 2.0, 1.7, 0.95)
const ENEMY_ACCENT := Color("ffd9c2")      ## яркий глаз/искра
const ENEMY_SHADE := Color(0.0, 0.0, 0.0, 0.24)   ## контактная тень под мобом

## Высота и зазор HP-полоски: полоска всегда НАД видимым телом.
const HP_H := 4.0
const HP_GAP := 4.0

# --- башни -------------------------------------------------------------------

## Фракция по id (18 башен, шесть фракций — контракт sim.FACTIONS / каталога).
const FACTION_OF := {
	"turret": "legion", "laser": "legion", "rocket": "legion",
	"tentacles": "cult", "link": "cult", "curse": "cult",
	"fire": "elemental", "cold": "elemental", "electric": "elemental",
	"slow": "chrono", "portal": "chrono", "haste": "chrono",
	"roots": "nature", "seeds": "nature", "collector": "nature",
	"poison": "alchemy", "expander": "alchemy", "transmute": "alchemy",
}

## Цвет света фракции на основании башни. Попарно разведены (Δrgb ≥ 0.2,
## проверяется тестом), поэтому фракцию видно без подписи.
const FACTION_LIGHT := {
	"legion": Color("f5b44a"),      ## тёплое золото
	"cult": Color("c792ea"),        ## фиолет
	"elemental": Color("ff7a3d"),   ## огонь
	"chrono": Color("8fd3ff"),      ## лёд
	"nature": Color("b8ff2c"),      ## зелень
	"alchemy": Color("7ee0c8"),     ## мятная алхимия
}


# --- геометрия врагов --------------------------------------------------------

static func enemy_visible_cells(form: String) -> float:
	return float(ENEMY_VISIBLE_CELLS.get(form, ENEMY_VISIBLE_CELLS["small"]))


static func enemy_content(form: String) -> Rect2:
	return ENEMY_CONTENT.get(form, ENEMY_CONTENT["small"])


## Масштаб кадра 256×256: видимое тело ровно `cells` клеток в ширину.
static func enemy_scale(form: String, cell: float) -> float:
	var content := enemy_content(form)
	if content.size.x <= 0.0 or cell <= 0.0:
		return 0.0
	return (cell * enemy_visible_cells(form)) / content.size.x


## Прямоугольник, куда рисуется кадр 256×256 (pivot садится в `center`).
static func enemy_rect(form: String, center: Vector2, cell: float) -> Rect2:
	var s := enemy_scale(form, cell)
	var pos := center - ENEMY_PIVOT * s
	return Rect2(pos, Vector2.ONE * ENEMY_FRAME * s)


## Прямоугольник видимого тела — по нему ставятся HP-полоска, тень и глаз.
static func enemy_body_rect(form: String, center: Vector2, cell: float) -> Rect2:
	var s := enemy_scale(form, cell)
	var content := enemy_content(form)
	var pos := center - ENEMY_PIVOT * s + content.position * s
	return Rect2(pos, content.size * s)


## HP-полоска над телом: не перекрывает силуэт (это и было видно на fork.png,
## где полоска ложилась на спину моба).
static func enemy_hp_rect(form: String, center: Vector2, cell: float) -> Rect2:
	var body := enemy_body_rect(form, center, cell)
	var w: float = maxf(cell * 0.5, body.size.x * 0.7)
	var y := body.position.y - HP_GAP - HP_H
	return Rect2(Vector2(center.x - w * 0.5, y), Vector2(w, HP_H))


## Мягкая контактная тень под мобом: сплюснутый эллипс, площадь заметно меньше
## клетки — дорога остаётся дорогой, а не ковром из кругов.
static func enemy_shadow(form: String, center: Vector2, cell: float) -> Dictionary:
	var body := enemy_body_rect(form, center, cell)
	var rx: float = maxf(4.0, body.size.x * 0.40)
	return {
		"center": Vector2(center.x, center.y + cell * 0.06),
		"rx": rx,
		"ry": rx * 0.32,
		"color": ENEMY_SHADE,
	}


## Смещения контура: 8 направлений вокруг силуэта, толщина ~4% клетки.
## Рисуются тем же спрайтом с `rim_modulate()` ДО основного кадра.
static func enemy_rim_offsets(cell: float) -> Array:
	var r: float = clampf(cell * 0.045, 1.6, cell * 0.09)
	var out: Array = []
	for i in range(8):
		var a := TAU * float(i) / 8.0
		out.append(Vector2(cos(a), sin(a)) * r)
	return out


static func rim_modulate() -> Color:
	return RIM_MODULATE


## Позиция яркого акцента (глаз) — на передней части тела по направлению хода.
## `dir` — "e"/"w"/"n"/"s", как у `_enemy_dir()` в HUD.
static func enemy_eye(form: String, center: Vector2, cell: float, dir: String) -> Vector2:
	var body := enemy_body_rect(form, center, cell)
	var ey := body.position.y + body.size.y * 0.42
	var ex := body.position.x + body.size.x * 0.5
	match dir:
		"w":
			ex = body.position.x + body.size.x * 0.18
		"s":
			ey = body.position.y + body.size.y * 0.60
		"n":
			ey = body.position.y + body.size.y * 0.30
		_:
			ex = body.position.x + body.size.x * 0.82
	return Vector2(ex, ey)


# --- геометрия башен --------------------------------------------------------

static func tower_faction(id: String) -> String:
	return String(FACTION_OF.get(id, "legion"))


static func tower_light(id: String) -> Color:
	return FACTION_LIGHT.get(tower_faction(id), FACTION_LIGHT["legion"])


## Контактная тень: два слоя (плотное ядро + широкое мягкое пятно), чтобы
## миниатюра 512→клетка не «висела» на траве и шум её краёв не читался.
static func tower_shadow(center: Vector2, cell: float) -> Array:
	var base := Vector2(center.x, center.y + cell * 0.04)
	return [
		{"center": base, "rx": cell * 0.44, "ry": cell * 0.13, "color": Color(0.0, 0.0, 0.0, 0.34)},
		{"center": Vector2(center.x, center.y + cell * 0.03), "rx": cell * 0.54, "ry": cell * 0.17,
			"color": Color(0.0, 0.0, 0.0, 0.14)},
	]


## Свет фракции на основании: мягкое пятно + яркая дуга по передней кромке
## (свет «из-под башни»). Круг не заливается — только низ.
static func tower_glow(id: String, center: Vector2, cell: float) -> Dictionary:
	# Пятно света МЕНЬШЕ тени: вокруг остаётся тёмная кромка, поэтому основание
	# читается как опора, а не как плоская цветная подложка. Яркость даёт дуга,
	# заливка почти прозрачная.
	var rx := cell * 0.30
	var ry := cell * 0.075
	var gc := Vector2(center.x, center.y + cell * 0.04)
	return {
		"center": gc,
		"color": tower_light(id),
		"rx": rx,
		"ry": ry,
		"alpha": 0.18,
		"arc": arc_points(gc, rx, ry, PI * 0.12, PI * 0.88, 10),
		"arc_back": arc_points(gc, rx * 0.92, ry * 0.92, PI * 1.06, PI * 1.94, 8),
	}


# --- примитивы --------------------------------------------------------------

## Точки эллипса (замкнутый контур) — чтобы не трогать состояние трансформа
## `draw_set_transform` посреди кадра HUD.
static func ellipse_points(center: Vector2, rx: float, ry: float, seg: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(seg):
		var a := TAU * float(i) / float(seg)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Точки дуги эллипса — яркая кромка света у основания башни.
static func arc_points(center: Vector2, rx: float, ry: float, a0: float, a1: float, seg: int = 10) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(seg + 1):
		var a: float = lerpf(a0, a1, float(i) / float(seg))
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func chaos_marker(canvas: CanvasItem, c: Vector2, r: float, kind: String, col: Color) -> void:
	# Distinct vector marker per Chaos function (§8.2), readable without labels.
	match kind:
		"healer":
			canvas.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), col, 2.0)
			canvas.draw_line(c + Vector2(0, -r), c + Vector2(0, r), col, 2.0)
		"merge":
			canvas.draw_circle(c + Vector2(-r * 0.4, 0), r * 0.55, col)
			canvas.draw_circle(c + Vector2(r * 0.4, 0), r * 0.55, col)
		"split":
			canvas.draw_circle(c + Vector2(-r * 0.7, 0), r * 0.35, col)
			canvas.draw_circle(c + Vector2(r * 0.7, 0), r * 0.35, col)
		"parasite":
			canvas.draw_arc(c, r, 0.0, TAU, 8, col, 2.0, true)
			canvas.draw_circle(c, r * 0.35, col)
		"incubator":
			canvas.draw_rect(Rect2(c - Vector2(r * 0.6, r * 0.6), Vector2(r * 1.2, r * 1.2)), col, false, 2.0)
			canvas.draw_circle(c, r * 0.3, col)
		"conductor":
			canvas.draw_circle(c + Vector2(-r, 0), r * 0.3, col)
			canvas.draw_circle(c + Vector2(r, 0), r * 0.3, col)
			canvas.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), col, 2.0)
		"agitator":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r, -r * 0.6), c + Vector2(0, 0), c + Vector2(-r, r * 0.6)]), col, 2.0, true)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 0.6), c + Vector2(r, 0), c + Vector2(0, r * 0.6)]), col, 2.0, true)
		_:
			canvas.draw_circle(c, r * 0.4, col)


