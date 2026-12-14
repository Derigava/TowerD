extends RefCounted
const Supplies := preload("res://scripts/expedition/supply_actions.gd")
const SaveReader := preload("res://scripts/m2/save_reader.gd")
const Spawn := preload("res://scripts/m2/spawn.gd")
const March := preload("res://scripts/m2/enemy_movement.gd")
const Timeline := preload("res://scripts/expedition/battle_timeline.gd")
signal encountered(enemy: Dictionary)
signal combined(code: String)
signal formation_fired(shot: Dictionary)
signal wave_launched(number: int)
## Yggdrasil simulation (GDD §17.1 vertical slice + §17.2 M2 integration).
## Pure logic: no UI, no engine nodes. Fixed-step driven by the controller.
## State mutates only on accepted actions and inside step().
##
## Integrator-owned. Wires the three M2 modules:
##   scripts/m2/board_rules.gd   portal geometry + movement + recipe validation
##   scripts/m2/chaos.gd         stateless enemy-function helpers
##   scripts/m2/tower_catalog.gd + tower_effects.gd   the 12 new towers
## The M1 public API is preserved; new ids are merged into TYPES/ATTACKERS/
## MODIFIERS and FACTIONS is exposed for the HUD.

# ---------------------------------------------------------------- constants
const Talents = preload("res://scripts/m2/talents.gd")
const Placement = preload("res://scripts/m2/placement.gd")
const WIDTH: int = 15
const HEIGHT: int = 7
## Endless mode: there is NO upper wave limit. This constant is kept only for the
## old HUD/save contract, and equals the size of the hand-tuned opening; every
## guard that used to read it now uses the endless rules below.
const MAX_WAVES: int = 10
## Hard ceiling that only guards the integer arithmetic of the wave counter; it is
## not a design cap (a player reaching 1000 waves has long since won the run).
const WAVE_HARD_LIMIT: int = 1000000
const START_MATERIAL: int = 100
const MAX_INTEGRITY: int = 20
const PATH_ROW: int = 3

# --- game modes (sprint §2.2) -------------------------------------------------
## Campaign: a finite goal — clear `CAMPAIGN_WAVES` waves to WIN (phase becomes
## "win" after the 50th wave resolves). Endless: no artificial defeat, the run only
## ends through integrity loss; a local best-wave record is tracked.
const MODE_ENDLESS: String = "endless"
const MODE_CAMPAIGN: String = "campaign"
## Preliminary victory goal of the main mode (sprint §2.2). A working hypothesis,
## not a balance promise; kept a constant so it is trivial to retune.
const CAMPAIGN_WAVES: int = 50

# --- endless waves & the multi-wave queue (docs/qa-ux-iteration-1.md §5, §7) --
## After a wave has fully finished the next one is queued and this many seconds
## of preparation run before it auto-starts (scaled by the map's `timer`).
const PREP_TIME: float = 12.0
## The preparation countdown never runs while the sim is paused.
## Recovery income is paid once per resolved wave, not on the launch button.
const WAVE_STIPEND: int = 18
const OVERLAP_BONUS: int = 5
## How many waves may be in flight at once (UI hint + a queue safety bound).
const MAX_ACTIVE_WAVES: int = 6
## Late waves must get harder in more than raw HP: an agitator speed bonus stays
## bounded and the healer can never fully refill the pool.


const SENTINEL: Vector2i = Vector2i(-1, -1)
const MAX_LEVEL: int = 3

# Status bounds (bounded poison, max slow).
const POISON_DPS: float = 3.5
const POISON_TIME: float = 3.0
const POISON_MAX: float = 6.0
const SLOW_STRENGTH: float = 0.35
const SLOW_MAX: float = 0.6
const EXPANDER_BONUS: float = 1.5

const REWARD: int = 3
const LEAK_DAMAGE: int = 2
const HEAL_RADIUS: float = 3.0
const HEAL_AMOUNT: float = 4.0
const HEAL_INTERVAL: float = 1.5
const SHOT_TTL: float = 0.09
# 1.1 elemental modifier bounds (fire burn + electric charge are bounded pools).
const BURN_DPS: float = 1.5
const BURN_TIME: float = 3.0
const BURN_MAX: float = 6.0
# Independent upgrade tracks (1.1 contract). Per-type thresholds are data; `target`
# is the track level at which the "условие выполнено" readiness flag turns true.
# The FIRST test example (turret) pins rate=20, damage=10, range=15 — NOT final
# balance. A track absent from a type's spec is NOT exposed (no deceptive rows);
# `portal` keeps its fixed geometry (empty spec -> the legacy group API is used).
const UPGRADE_THRESHOLDS: Dictionary = {
	"turret": {"rate": 20, "damage": 10, "range": 15},
	"laser": {"rate": 20, "damage": 10, "range": 15},
	"tentacles": {"rate": 12, "damage": 10, "range": 12},
	"poison": {"damage": 10, "range": 12},
	"rocket": {"rate": 10, "damage": 12, "range": 15},
	"curse": {"rate": 10, "damage": 10, "range": 12},
	"fire": {"rate": 12, "damage": 10, "range": 12},
	"cold": {"rate": 10, "damage": 12, "range": 12},
	"electric": {"rate": 12, "damage": 12, "range": 12},
	"roots": {"rate": 8, "damage": 12, "range": 12},
	"seeds": {"rate": 8, "damage": 10},
	"slow": {"damage": 8, "range": 12},
	"haste": {"damage": 8, "range": 10},
	"collector": {"damage": 8, "range": 10},
	"transmute": {"rate": 8, "damage": 6},
	"expander": {"damage": 8},
	"link": {"damage": 8},
}
# A tower whose type has no threshold row for a present stat (target 0) still levels
# it, up to this hard cap. Track levels start at 1 (1 is allowed by the contract).
const TRACK_START: int = 1
const MAX_TRACK_LEVEL: int = 40
# Per-track growth curves. Levels 1..3 keep the EXACT legacy level multipliers, so a
# legacy group upgrade (which syncs all tracks to `level`) reproduces the old combat
# numbers bit-for-bit; beyond 3 the curve extends but is bounded (no runaway battery).
const DMG_STEP: float = 0.088
const RATE_STEP: float = 0.02
const RANGE_STEP: float = 0.02
const DMG_CAP: float = 3.0
const RANGE_CAP: float = 1.8
const CD_FLOOR: float = 0.45
# Isolated render-event capacity (GDD §4.4): the transient `shots` staging array is
# hard-bounded by FIFO eviction, so adding an event per M2 attack activation
# (rocket/curse/fire/cold/electric/roots/seeds), per portal transfer and per
# recipe sprout can never grow the array without limit — and the combat/effect
# bounds asserted by the stress suite still hold. Presentation only; never gates
# damage or balance.
const MAX_SHOTS: int = 200
const LASER_RAMP_CAP: float = 3.0

const UPGRADE_COST: Dictionary = {2: 0.8, 3: 1.3}
const SELL_RATIO: float = 0.7

# --- M2 modules (instance per sim / stateless static helpers) ---------------
const Cat := preload("res://scripts/m2/tower_catalog.gd")
const Board := preload("res://scripts/m2/board_rules.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
const Effects := preload("res://scripts/m2/tower_effects.gd")
## M6 modules: the map catalog (routes) and the endless wave generator.
const Maps := preload("res://scripts/m2/maps.gd")
const WaveGen := preload("res://scripts/m2/wave_gen.gd")
const ExpeditionRules := preload("res://scripts/expedition/rules.gd")
const ExpeditionHistory := preload("res://scripts/expedition/history.gd")
const Projections := preload("res://scripts/expedition/projections.gd")

# Portal anchor distance (GDD §7.1, working default).
const PORTAL_DISTANCE: int = 3

# Tower roster visible to UI (contract: id -> name/cost/range/description).
# Full 18-tower set: the six M1 ids plus the twelve M2 ids (merged from the
# catalog; kept a const so the HUD script-constant map sees all of them).
const TYPES: Dictionary = {
	"turret": {"name": "Турель", "cost": 20, "range": 2.5, "description": "Каждый третий выстрел усилен. Избыток урона переходит на следующую цель"},
	"laser": {"name": "Лазер", "cost": 30, "range": 3.0, "description": "Лазеры складывают мощность в цепи. Разогретый луч пробивает строй"},
	"tentacles": {"name": "Щупальца", "cost": 25, "range": 1.6, "description": "Удар по всем врагам вокруг башни"},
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
	"roots": {"name": "Корни", "cost": 16, "range": 1.8, "description": "Создаёт участок периодического урона вокруг клетки"},
	"seeds": {"name": "Семена", "cost": 14, "range": 0.0, "description": "Ставит мины на клетках пути; срабатывают при проходе врага"},
	"collector": {"name": "Сборщик", "cost": 18, "range": 2.4, "description": "Аура: усиливает добычу материала от поражённых в зоне врагов"},
	"transmute": {"name": "Трансмутация", "cost": 36, "range": 0.0, "description": "Производит материал с ограниченной фиксированной частотой"},
}

# How a tower id participates (contract scope: full 18-id roster).
# 1.1: Fire and Electric join the modifier roster (they keep their own attacks too,
# like curse/cold). Cold keeps its existing modifier role.
const MODIFIERS: Array = ["poison", "expander", "link", "curse", "cold", "fire", "electric"]
const ATTACKERS: Array = ["turret", "laser", "tentacles", "poison",
	"rocket", "curse", "fire", "cold", "electric", "roots", "seeds"]

# Internal routing: M1 attackers use BASE_ATTACK; M2 attackers run via the
# effects module. (curse/cold appear in both lists by design.)
const _M1_ATTACKERS: Array = ["turret", "laser", "tentacles", "poison"]
const _M2_ATTACKERS: Array = ["rocket", "curse", "fire", "cold", "electric", "roots", "seeds"]

# Target-priority modes (GDD §9.3, sprint §6.1). Each tower stores one `priority`
# index; the HUD renders these entries (id + Russian name) and calls
# set_target_priority(cell, id) to change them. Determinism: equal parameters fall
# back to the stable enemy `id` (smallest wins), so a target never jitters frame
# to frame.
#   0 nearest-to-root (largest path progress) — the historical default
#   1 first-entered      (smallest enemy id; on one line spawn order == entry order)
#   2 lowest health      (min current hp)
#   3 highest health     (max current hp)
const TARGET_PRIORITIES: Array = [
	{"id": 0, "name": "Ближайший к Иггдрасилю"},
	{"id": 1, "name": "Первый вошедший в радиус"},
	{"id": 2, "name": "Минимальное здоровье"},
	{"id": 3, "name": "Максимальное здоровье"},
]
const TARGET_PRIORITY_NEAREST := 0
const TARGET_PRIORITY_FIRST := 1
const TARGET_PRIORITY_MIN_HP := 2
const TARGET_PRIORITY_MAX_HP := 3

# Six factions, 3 ids each (HUD contract: Russian name -> Array[String]).
const FACTIONS: Dictionary = {
	"Легион": ["turret", "laser", "rocket"],
	"Культ": ["tentacles", "link", "curse"],
	"Элементалисты": ["fire", "cold", "electric"],
	"Хроно": ["slow", "portal", "haste"],
	"Природа": ["roots", "seeds", "collector"],
	"Алхимики": ["poison", "expander", "transmute"],
}

const BASE_ATTACK: Dictionary = {
	"turret": {"kind": "single", "damage": 4.0, "cooldown": 0.57},
	"laser": {"kind": "beam", "damage": 5.0, "ramp": 5.0, "cooldown": 0.0},
	"tentacles": {"kind": "area", "damage": 6.0, "cooldown": 1.0},
	"poison": {"kind": "cloud", "damage": 1.5, "cooldown": 1.5},
	"expander": {"kind": "none"},
	"slow": {"kind": "aura"},
}

# Ten playable waves: 1-5 keep the M1 reference balance (normal + healer);
# 6-10 progressively introduce the remaining Chaos functions (GDD §8.4).
# This is the hand-tuned OPENING; from wave 11 on `wave_config(n)` generates the
# endless progression (scripts/m2/wave_gen.gd). `sim.WAVES[n-1]` is the resolved
# configuration of wave n for ANY n >= 1 (see _resolve_wave / the WAVES_EVERY
# mirror below).
const WAVES_OPENING: Array = WaveGen.OPENING
## Backwards-compatible alias (the generator is the single source of truth).
const WAVES: Array = WAVES_OPENING

# ---------------------------------------------------------------- public state
var path: Array[Vector2i] = []
var material: int = 0
var integrity: int = 0
var wave: int = 1          ## the wave the queue is pointing at (next to start)
var phase: String = "prep"
var paused: bool = false
var speed: int = 1
# Session controls. A checkpoint restores the pre-battle board in manual mode.
const Roles := preload("res://scripts/m2/roles.gd")
const Memory := preload("res://scripts/m2/chaos_memory.gd")
const Confluence := preload("res://scripts/m2/confluence.gd")
var memory := Memory.new()

func fusion_risk() -> int:
	if not adaptive() or not can_start():
		return 0
	for e in enemies:
		if e.progress<=Chaos.MERGE_DIST and Confluence.eligible(e):
			return int(e.get("merge_count",1))+1
	return 0

func adaptive() -> bool:
	return mode==MODE_ENDLESS and battle_context.is_empty()

var lasers := preload("res://scripts/m2/laser_chain.gd").new()
var volley := preload("res://scripts/m2/volley.gd").new()
const Combos = preload("res://scripts/m2/combos.gd")
const Wardens = preload("res://scripts/m2/wardens.gd")
const ROOT_DURATION := 2.5
var roots_left := 0.0
var roots_spent := false
var auto_waves := false

var revision: int = 0
var last_error: String = ""

## Game mode (sprint §2.2): MODE_ENDLESS (default, no win phase) or MODE_CAMPAIGN
## (win after CAMPAIGN_WAVES). `best_wave` is the local record: the highest wave
## reached this session (endless) — used by the HUD and the record store.
var mode: String = MODE_ENDLESS
var best_wave: int = 0
## Empty for campaign/endless. Expeditions use an explicit battle contract rather
## than a third mode string, so legacy mode parsing and wave curves stay intact.
var battle_context: Dictionary = {}
var mirror_enabled: bool = false
var mirror_axis_a: Vector2 = Vector2.ZERO
var mirror_axis_b: Vector2 = Vector2.ZERO
var mirror_axis_set: bool = false
var _next_tower_uid: int = 1
var _paid_spawns: Dictionary = {}
var _second_trees: Array = []
var _second_tree_seq: int = 0
var _coin_sources: Dictionary = {}
var history = null

## M6: the active map (maps.gd id) and the wave state independent of the folder.
var map_id: String = Maps.DEFAULT_ID
var prep_timer: float = 0.0        ## seconds left before the next AUTO wave start
var prep_running: bool = false     ## a preparation countdown is armed
## M6: advanced temporal-loop re-admission (GDD §7.2.п6). Default false keeps the
## historical lifetime `portal_used` ban; when enabled the loop re-admits an enemy
## after TD_REENTRY_CELLS new cells, capped at TD_MAX_TELEPORTS transfers.
var portal_reentry: bool = false

var towers: Dictionary = {}   # Vector2i -> {id, level, host, mods}
var enemies: Array = []       # {id, progress, hp, max_hp, kind, poison, slow, ...}
var shots: Array = []         # {from, to, kind, ttl}
## Waves currently in flight (one dictionary per started wave):
##   {wave:int, spawned:int, total:int, timer:float, cfg:Dictionary, plan:Array}
var active_waves: Array = []

# ---------------------------------------------------------------- private state
var _fx = Effects.new()       # M2 tower effects instance
var _spawned: int = 0
var _spawn_total: int = 0
var _spawn_timer: float = 0.0
var _spawn_plan: Array = []   # kind per spawn index (built at wave start)
var _wave_cfg: Dictionary = {}
## The wave QUEUE consumed by exactly one start (so a double start can never
## launch the same wave twice); defaults to the open slot the UI shows.
var _queue: Array = []
## Revision at which the previous start happened: a second start in the SAME
## revision (two signals of one click) is refused, so one gesture = one wave.
var _start_rev: int = -1
var _last_started: int = -1
var _map_tuning: Dictionary = {"hp": 1.0, "speed": 1.0, "timer": 1.0, "income": 1.0}
## Fork routing: enemy id -> its own route (the arm it took).
var _routes: Dictionary = {}
## Cells that belong to a route but not to `path` (fork arms + merge tail).
var _extra_route_cells: Dictionary = {}
var road_strokes: Array[PackedVector2Array] = []
## Explicit route given through new_game_path() ([]) = use the map's own route.
var _explicit_path: Array = []
var _next_id: int = 1
var _cd: Dictionary = {}      # cell -> cooldown remaining
var _ramp: Dictionary = {}    # cell -> {id, time}
var _invest: Dictionary = {}  # cell -> total material invested
var _no_auto: Dictionary = {} # modifier cell -> true when the player opted out of auto-connect
var _baseline: Dictionary = {}
# Portal state (cached per layout revision).
var _portals: Array = []          # {entry:int, exit:int, cell:Vector2i}
var _portal_rev: int = -1
var _preview_cache: Dictionary = {}
# Recipe state ("Корни-сборщики"): locked valid members per activated leader.
var _recipe_active: Dictionary = {}   # leader -> true
var _recipe_locks: Dictionary = {}    # leader -> Array[Vector2i]
# Per-tick memo of enemy_pos(progress). enemy_pos is a PURE function of progress
# (the route `path` is fixed after reset), so caching by the progress value is
# behaviour-preserving — it only removes the repeated floor/lerp work when many
# towers/zones query the same enemy slot in one tick. Cleared once per step().
var _ep_cache: Dictionary = {}

func _init() -> void:
	reset()

# ---------------------------------------------------------------- lifecycle
func reset() -> void:
	_reset_to(Maps.DEFAULT_ID)

func _reset_to(id: String) -> void:
	map_id = id if Maps.has(id) else Maps.DEFAULT_ID
	_map_tuning = Maps.tuning(map_id)
	_explicit_path = []
	_extra_route_cells = {}
	_routes = {}
	material = START_MATERIAL
	integrity = MAX_INTEGRITY
	wave = 1
	phase = "prep"
	paused = false
	speed = 1
	revision = 0
	last_error = ""
	memory = Memory.new()
	mode = MODE_ENDLESS
	best_wave = 0
	battle_context = {}
	mirror_enabled = false
	mirror_axis_a = Vector2.ZERO
	mirror_axis_b = Vector2.ZERO
	mirror_axis_set = false
	_next_tower_uid = 1
	_paid_spawns = {}
	_second_trees = []
	_second_tree_seq = 0
	_coin_sources = {}
	if history != null:
		history.clear()
		history = null
	towers = {}
	enemies = []
	shots = []
	active_waves = []
	prep_timer = 0.0
	prep_running = false
	auto_waves = false
	_queue = []
	_last_started = -1
	_start_rev = -1
	_invest = {}
	_no_auto = {}
	_next_id = 1
	path.clear()
	if _explicit_path.is_empty():
		for c in _primary_route(map_id):
			path.append(c)
	else:
		for c in _explicit_path:
			path.append(c)
	_refresh_extra_routes()
	_clear_wave_state()
	_baseline = {}
	_reset_portals()
	_recipe_active = {}
	_recipe_locks = {}
	_ep_cache = {}
	_fx.reset()

## Start a run on `id` (the map screen calls this). Any current progress is
## discarded; an unknown id falls back to the default map. `game_mode` selects
## MODE_ENDLESS or MODE_CAMPAIGN (sprint §2.2); an unknown mode keeps endless.
func new_game(id: String = Maps.DEFAULT_ID, game_mode: String = MODE_ENDLESS) -> bool:
	_explicit_path = []
	_reset_to(id)
	mode = game_mode if (game_mode == MODE_ENDLESS or game_mode == MODE_CAMPAIGN) else MODE_ENDLESS
	revision += 1
	return true

## Start one expedition field. The context is produced and validated by the
## isolated run model; normal new_game() never accepts or invents this contract.
func new_expedition(id: String, context: Dictionary) -> bool:
	if not ExpeditionRules.validate_battle_context(context) or not Maps.has(id):
		last_error = "Некорректный контекст экспедиции"
		return false
	if String(context.get("map", "")) != id:
		last_error = "Карта не совпадает с маршрутом экспедиции"
		return false
	_explicit_path = []
	_reset_to(id)
	battle_context = context.duplicate(true)
	mirror_enabled = bool(battle_context.get("mirror", false))
	_apply_axis_dict(battle_context.get("axis"))
	mode = MODE_ENDLESS
	material = ExpeditionRules.start_material(battle_context)
	integrity = clampi(int(battle_context.get("integrity", ExpeditionRules.integrity_cap(battle_context))), 0, ExpeditionRules.integrity_cap(battle_context))
	auto_waves = false # The FIRST wave is always planned manually, including Haste.
	revision += 1
	return true

# ---------------------------------------------------------------- mirror axis
func _apply_axis_dict(value: Variant) -> void:
	if value is Dictionary:
		var d: Dictionary = value
		if d.has("ax") and d.has("ay") and d.has("bx") and d.has("by"):
			mirror_axis_a = Vector2(float(d["ax"]), float(d["ay"]))
			mirror_axis_b = Vector2(float(d["bx"]), float(d["by"]))
			mirror_axis_set = mirror_axis_a.distance_squared_to(mirror_axis_b) > 0.000001
			return
	mirror_axis_a = Vector2.ZERO
	mirror_axis_b = Vector2.ZERO
	mirror_axis_set = false

func mirror_axis_data() -> Variant:
	if not mirror_enabled or not mirror_axis_set:
		return null
	return {"ax": mirror_axis_a.x, "ay": mirror_axis_a.y, "bx": mirror_axis_b.x, "by": mirror_axis_b.y}

func mirror_axis_segment() -> Array:
	if not mirror_enabled or not mirror_axis_set:
		return []
	return [mirror_axis_a, mirror_axis_b]

func set_mirror_axis(a: Vector2, b: Vector2) -> bool:
	last_error = ""
	if not mirror_enabled:
		last_error = "Зеркало не взято в поход"
		return false
	if not (is_finite(a.x) and is_finite(a.y) and is_finite(b.x) and is_finite(b.y)):
		last_error = "Некорректные точки оси"
		return false
	if a.distance_squared_to(b) <= 0.000001:
		last_error = "Точки оси должны различаться"
		return false
	var candidates := [a, b]
	for p in candidates:
		if p.x < 0.0 or p.y < 0.0 or p.x > float(WIDTH) or p.y > float(HEIGHT):
			last_error = "Ось должна проходить в пределах поля"
			return false
	if expedition_active() and bool(battle_context.get("started", false)):
		last_error = "Ось фиксируется после старта первой волны"
		return false
	mirror_axis_a = a
	mirror_axis_b = b
	mirror_axis_set = true
	if expedition_active():
		battle_context["axis"] = mirror_axis_data()
	revision += 1
	return true

func clear_mirror_axis() -> bool:
	last_error = ""
	if not mirror_enabled:
		last_error = "Зеркало не взято в поход"
		return false
	if expedition_active() and bool(battle_context.get("started", false)):
		last_error = "Ось фиксируется после старта первой волны"
		return false
	mirror_axis_set = false
	mirror_axis_a = Vector2.ZERO
	mirror_axis_b = Vector2.ZERO
	if expedition_active():
		battle_context["axis"] = null
	revision += 1
	return true

func mirror_axis_reflect(point: Vector2) -> Vector2:
	if not mirror_axis_set:
		return point
	return Projections.reflect(mirror_axis_a, mirror_axis_b, point)

## Valid participation point of the mirror image for a real tower, or SENTINEL.
## Images never become towers; they only supply a point to links/combos.
func projection_for(cell: Vector2i) -> Vector2i:
	if not mirror_enabled or not mirror_axis_set or not towers.has(cell):
		return SENTINEL
	return Projections.project_cell(mirror_axis_a, mirror_axis_b, cell, Vector2i(WIDTH, HEIGHT), road_strokes, towers)

func mirror_projections() -> Dictionary:
	var out: Dictionary = {}
	if not mirror_enabled or not mirror_axis_set:
		return out
	for cell in _sorted_cells():
		var proj: Vector2i = projection_for(cell)
		if proj != SENTINEL:
			out[cell] = proj
	return out

func _link_adjacent(a: Vector2i, b: Vector2i) -> bool:
	if _adjacent(a, b):
		return true
	var pa: Vector2i = projection_for(a)
	if pa != SENTINEL and _adjacent(pa, b):
		return true
	var pb: Vector2i = projection_for(b)
	if pb != SENTINEL and _adjacent(a, pb):
		return true
	return false

func expedition_active() -> bool:
	return ExpeditionRules.is_expedition(battle_context)

func integrity_cap() -> int:
	return ExpeditionRules.integrity_cap(battle_context)

func tower_allowed(id: String) -> bool:
	return ExpeditionRules.allows_tower(battle_context, id)

func attach_allowed() -> bool:
	return ExpeditionRules.allows_attach(battle_context)

func sell_allowed() -> bool:
	return ExpeditionRules.allows_sell(battle_context)

func roots_allowed() -> bool:
	return ExpeditionRules.allows_roots(battle_context)

## Node-graph route (M6, for tests / scripted scenarios): a path of cells given
## explicitly. `id` only decides the wave tuning (a fork fork-splits by kind when
## its catalog entry is a fork). The route must be connected and in bounds.
func new_game_path(cells: Array, id: String = "") -> bool:
	var clean: Array = []
	for c in cells:
		if c is Vector2i and _in_bounds(c):
			clean.append(c)
	if clean.size() < 2:
		last_error = "Некорректный маршрут"
		return false
	for i in range(1, clean.size()):
		var a: Vector2i = clean[i - 1]
		var b: Vector2i = clean[i]
		if a == b or absi(a.x - b.x) + absi(a.y - b.y) != 1:
			last_error = "Маршрут разорван"
			return false
	_explicit_path = clean
	_reset_to(id if Maps.has(id) else map_id)
	revision += 1
	return true

## The first (primary) route of a map: the shared entrance plus, on a fork map,
## the first arm — so `path[0]` and `path[last]` stay one entrance/one exit.
func _primary_route(id: String) -> Array:
	return Maps.route_for(Maps.resolve(id), 0)

func map_name() -> String:
	return String(Maps.resolve(map_id).get("name", map_id))

func can_cast_roots() -> bool:
	return ExpeditionRules.allows_roots(battle_context) and phase == "active" and not paused and not roots_spent and not enemies.is_empty()

func cast_roots() -> bool:
	if not can_cast_roots():
		return false
	roots_left = ROOT_DURATION
	roots_spent = true
	return true

func _clear_wave_state() -> void:
	lasers.clear()
	volley.clear()
	for tower in towers.values():
		for key in ["skill_cd","flash","salvo","delay","satellites","spin","aim","skill_rev","learned","burst_count","rack_time","rack_cap"]:
			tower.erase(key)
		tower.erase("combo_cd")
		tower.erase("last_combo")
		tower.erase("stone")
		tower.erase("combo_lead")
	roots_left = 0.0
	roots_spent = false
	_spawned = 0
	_spawn_total = 0
	_spawn_timer = 0.0
	_spawn_plan = []
	_wave_cfg = {}
	_cd = {}
	_ramp = {}

func _reset_portals() -> void:
	_portals = []
	_portal_rev = -1
	_preview_cache = {}

# ---------------------------------------------------------------- wave control
## The configuration of wave `n` for the ACTIVE map (unbounded; n >= 1).
## The mode is routed through: a campaign run gets the finite campaign curve on
## waves 11..50, an endless run keeps the endless ramp. ONE entry point for both
## the battle and the forecast, so the HUD can never show a different wave.
func wave_config(n: int) -> Dictionary:
	return WaveGen.wave_config(n, Maps.resolve(map_id), mode)

## Backwards-compatible random access into the endless progression.
func wave_cfg(n: int = -1) -> Dictionary:
	return wave_config(n if n >= 1 else wave)

## The wave the player can launch RIGHT NOW (-1 when the board is not ready).
## `wave` always points at this wave: it is the head of the queue when a wave is
## waiting in the slot, otherwise the next wave after the newest active one.
func next_wave() -> int:
	if phase == "win" or phase == "loss":
		return -1
	if not _queue.is_empty():
		return int(_queue[0])
	if active_waves.is_empty():
		return wave
	return maxi(wave, _last_started + 1)

func queued_count() -> int:
	return _queue.size()

## True when the slot already holds a queued wave with a preparation countdown.
func has_prep() -> bool:
	return prep_running and not _queue.is_empty() and phase != "win" and phase != "loss"

func can_start() -> bool:
	return phase != "win" and phase != "loss" and active_count() < MAX_ACTIVE_WAVES \
		and _launchable(next_wave()) and (not expedition_active() or active_waves.is_empty())

func max_active_waves() -> int:
	return MAX_ACTIVE_WAVES

## True while at least one started wave still has enemies on the map.
func waves_in_flight() -> bool:
	return not active_waves.is_empty()

func active_count() -> int:
	return active_waves.size()

## The wave numbers currently in flight (for the HUD and for tests).
func active_wave_numbers() -> Array:
	var out: Array = []
	for w in active_waves:
		out.append(int(w["wave"]))
	return out

## The launch button's caption payload: wave number, material bonus, tier.
func start_label() -> Dictionary:
	return {
		"wave": next_wave(),
		"bonus": early_start_bonus(),
		"while_active": waves_in_flight(),
		"enabled": can_start(),
	}

## Start the wave waiting in the slot, paying the early-start bonus.
## * The unit of a launch is the WHOLE pending slot: 1 wave right after a wave
##   has fully finished (the preparation countdown runs for it), or N waves while
##   waves are still in flight (everything launched since the previous start).
## * A press while waves are in flight therefore cancels the countdown and starts
##   all of the pending waves at once — this is what makes the maximum bonus tier
##   reachable; the count never exceeds MAX_ACTIVE_WAVES.
## A wave is launched at most once: the slot is consumed by the launch, and a
## second press in the same instant (double click / double signal) is refused.
func start_wave() -> bool:
	last_error = ""
	if phase == "win" or phase == "loss":
		last_error = "Игра завершена"
		return false
	if _start_rev == revision:
		last_error = "Волна уже запущена"
		return false
	if expedition_active() and not active_waves.is_empty():
		last_error = "В экспедиции волны не перекрываются"
		return false
	var bonus: int = early_start_bonus()
	var pending: Array = _queue.duplicate()
	_queue.clear()
	if pending.is_empty():
		pending.append(wave)
	var launched: Array = []
	var i: int = 0
	for n in pending:
		if not _launch_wave(int(n), false):
			# Budget exhausted: keep the rest queued for the next press — but only
			# the waves this mode can still launch, so a refused start never leaves
			# an unlaunchable wave stuck in the slot.
			var rest: Array = []
			for m in pending.slice(i):
				if _launchable(int(m)):
					rest.append(int(m))
			_queue = rest
			break
		launched.append(int(n))
		i += 1
	if launched.is_empty():
		return false
	_start_rev = revision + 1
	material += maxi(0, bonus)
	_after_start()
	return true

## Material a start RIGHT NOW would pay (0 when no wave is available).
func early_start_bonus() -> int:
	if phase == "win" or phase == "loss" or expedition_active():
		return 0
	# A pending spawn alone is not a risk: enemies must already be on the board.
	if enemies.is_empty() or not waves_in_flight() or active_waves.size() >= MAX_ACTIVE_WAVES:
		return 0
	return OVERLAP_BONUS

## Add `n` waves to the queue (each start consumes exactly one).
## The queue is bounded by what the mode can actually launch: a campaign never
## queues a wave above `CAMPAIGN_WAVES`, so a wave the game would refuse forever
## can never get stuck in the slot (endless keeps its hard limit only).
func queue_waves(n: int) -> int:
	if expedition_active():
		return 0 # Overlapping waves are closed until Tear/Ashes are proven safe.
	var added: int = 0
	for i in range(maxi(0, n)):
		if not _launchable(wave):
			break
		_queue.append(wave)
		wave += 1
		added += 1
	if added > 0:
		revision += 1
	return added

## True when the current mode can ever launch wave `n` (the single wave ceiling
## shared by the queue, start_wave and start_specific: endless is unbounded up
## to WAVE_HARD_LIMIT, a campaign stops after CAMPAIGN_WAVES).
func _launchable(n: int) -> bool:
	return n >= 1 and n <= WAVE_HARD_LIMIT and (mode != MODE_CAMPAIGN or n <= CAMPAIGN_WAVES) \
		and (not expedition_active() or n <= ExpeditionRules.wave_limit(battle_context))

## Start the wave `n` directly (advanced UI / tests). Independent of the queue.
func start_specific(n: int) -> bool:
	if n < 1:
		last_error = "Нет доступной волны"
		return false
	last_error = ""
	if phase == "win" or phase == "loss":
		last_error = "Игра завершена"
		return false
	if _start_rev == revision:
		last_error = "Волна уже запущена"
		return false
	if expedition_active() and (not active_waves.is_empty() or n != next_wave()):
		last_error = "В экспедиции доступна только следующая волна"
		return false
	if not _launch_wave(n, false):
		return false
	_start_rev = revision + 1
	_after_start()
	return true

## Common tail of every start: queue re-arm, timers, revision.
func _after_start() -> void:
	_last_started = int(active_waves[-1]["wave"])
	phase = "active"
	if expedition_active():
		auto_waves = ExpeditionRules.forced_auto_waves(battle_context)
	# Re-arm the preparation countdown for whichever wave is next in the slot.
	prep_timer = _prep_time()
	prep_running = true
	revision += 1

func _prep_time() -> float:
	return maxf(2.0, PREP_TIME * float(_map_tuning.get("timer", 1.0)))

## Create the runtime state of one wave: own spawner, own budget, own plan.
func _launch_wave(n: int, _auto: bool) -> bool:
	if not _launchable(n):
		last_error = "Нет доступной волны"
		return false
	if active_waves.size() >= MAX_ACTIVE_WAVES or (expedition_active() and not active_waves.is_empty()):
		last_error = "Слишком много одновременных волн"
		return false
	var cfg: Dictionary = wave_config(n)
	if active_waves.is_empty():
		if expedition_active():
			battle_context["started"] = true
		_baseline = _snapshot()
		_baseline["wave"] = n
	var entry: Dictionary = {
		"wave": n,
		"spawned": 0,
		"total": int(cfg["count"]),
		"timer": 0.0,
		"cfg": cfg,
		"plan": _build_spawn_plan(cfg),
	}
	if adaptive():
		memory.prepare(entry)
		memory.launched(enemies,active_waves.size()+1)
	active_waves.append(entry)
	wave = maxi(wave, n + 1)
	phase = "active"
	wave_launched.emit(n)
	return true

## Launch the wave the preparation timer was counting down to.
func auto_start() -> bool:
	if not has_prep():
		return false
	return start_wave()

func _build_spawn_plan(cfg: Dictionary) -> Array:
	var count: int = int(cfg["count"])
	var healers: int = int(cfg.get("healers", 0))
	var specials: Dictionary = cfg.get("specials", {})
	var special_total: int = 0
	for k in specials:
		special_total += int(specials[k])
	var normal_count: int = maxi(0, count - healers - special_total)
	var plan: Array = []
	for i in range(normal_count):
		plan.append("normal")
	for k in specials:
		for i in range(int(specials[k])):
			plan.append(String(k))
	for i in range(healers):
		plan.append("healer")
	return plan

# ---------------------------------------------------------------- build/edit
func _road_geometry(primary: Array, layout: Dictionary) -> Array[PackedVector2Array]:
	var routes := [primary]
	for arm in range(1,layout.get("branches",[]).size()):
		routes.append(Maps.route_for(layout,arm))
	return Placement.Road.strokes(Placement.Road.build(routes))

func buildable(cell: Vector2i) -> bool:
	return Placement.clear_at(cell,Vector2i(WIDTH,HEIGHT),road_strokes,towers)

## Empty string when a build of `id` at `cell` would be accepted (no side effects).
func build_error(cell: Vector2i, id: String) -> String:
	if not TYPES.has(id):
		return "Неизвестный тип башни"
	if phase == "win" or phase == "loss":
		return "Игра завершена"
	if not tower_allowed(id):
		return "Башня не входит в выбранные фракции"
	if ExpeditionRules.has_vow(battle_context, "solitude"):
		for tower in towers.values():
			if String(tower.get("id", "")) == id:
				return "Одиночество: уже есть башня этого вида"
	if not buildable(cell):
		return "Место занято, на дороге или за краем поля"
	if id == "portal":
		var pv: Dictionary = _portal_candidate_for(cell)
		if pv.has("error"):
			return String(pv["error"])
	if material < int(TYPES[id]["cost"]):
		return "Недостаточно материала"
	return ""

func build(cell: Vector2i, id: String) -> bool:
	last_error = ""
	var err: String = build_error(cell, id)
	if err != "":
		last_error = err
		return false
	var cost: int = int(TYPES[id]["cost"])
	material -= cost
	towers[cell] = _make_tower(id, 1)
	if id=="portal":
		towers[cell].anchor = _portal_candidate_for(cell).pin
	_invest[cell] = cost
	_cd[cell] = 0.0
	revision += 1
	# 1.1: auto-connect this new tower (as modifier, host, or both) to the nearest
	# legal free slot, if any — without ever changing an existing link.
	_auto_connect(cell)
	return true

## Canonical tower record. `level` is the legacy 1..3 group level (kept for old
## recipes/scenarios and for the HUD); `track` holds the independent 1.1 rows; a
## fresh tower starts every applicable row at TRACK_START with `level` = 1.
func _fresh_tower_uid() -> int:
	var value: int = _next_tower_uid
	_next_tower_uid += 1
	return value

func _make_tower(id: String, level: int) -> Dictionary:
	var track: Dictionary = {}
	for stat in UPGRADE_THRESHOLDS.get(id, {}):
		track[String(stat)] = clampi(level, TRACK_START, MAX_TRACK_LEVEL)
	return {"id": id, "level": clampi(level, 1, MAX_LEVEL), "host": SENTINEL, "mods": [], "track": track, "priority": TARGET_PRIORITY_NEAREST, "uid": _fresh_tower_uid()}

## The applicable upgrade rows of a type, in a stable order.
func _track_ids(id: String) -> Array:
	var out: Array = []
	for stat in ["rate", "damage", "range"]:
		if (UPGRADE_THRESHOLDS.get(id, {}) as Dictionary).has(stat):
			out.append(stat)
	return out

func upgrade_cost(cell: Vector2i) -> int:
	if not towers.has(cell):
		return -1
	var lvl: int = int(towers[cell]["level"])
	if lvl >= MAX_LEVEL:
		return -1
	var base: int = int(TYPES[towers[cell]["id"]]["cost"])
	return int(round(float(base) * float(UPGRADE_COST[lvl + 1])))

func upgrade(cell: Vector2i) -> bool:
	# Legacy GROUP upgrade (kept for old scenarios/recipes and the HUD where
	# upgrade_tracks is empty, e.g. the portal). It raises the group level by one and
	# SYNCS every applicable track to the new level, so combat matches the old
	# level-based numbers exactly (F-compat: recipe III still needs two upgrades).
	last_error = ""
	if towers.has(cell) and _track_ids(String(towers[cell]["id"])).has("range") and not ExpeditionRules.allows_upgrade(battle_context, "range"):
		last_error = "Забвение: нельзя улучшать дальность, в том числе пакетом"
		return false
	var cost: int = upgrade_cost(cell)
	if cost < 0:
		last_error = "Улучшение недоступно"
		return false
	if material < cost:
		last_error = "Недостаточно материала"
		return false
	material -= cost
	var new_level: int = mini(MAX_LEVEL, int(towers[cell]["level"]) + 1)
	towers[cell]["level"] = new_level
	_recompute_tracks(cell)
	_invest[cell] = int(_invest.get(cell, int(TYPES[towers[cell]["id"]]["cost"]))) + cost
	revision += 1
	return true

# ---------------------------------------------------------------- 1.1 upgrade tracks
## The independent rows of `cell` as {stat: {level, cost, target}} plus, wherever the
## simulation really produces the number, the optional preview fields
## {current, next, unit}. Only the type's genuinely-applicable stats appear. `cost` is
## -1 when the row is at its maximum; `target` is the threshold level (0 when the type
## defines no threshold for it). The preview is READ-ONLY: it reuses the very formulas
## combat consumes (_damage_at / _interval_for / _range_at), so it can never drift
## from the fight, and it never mutates, clones or trial-upgrades the sim.
func upgrade_tracks(cell: Vector2i) -> Dictionary:
	var out: Dictionary = {}
	if not towers.has(cell):
		return out
	var id: String = String(towers[cell]["id"])
	var spec: Dictionary = UPGRADE_THRESHOLDS.get(id, {})
	for stat in _track_ids(id):
		var lvl: int = _track_level(cell, stat)
		var target: int = int(spec.get(stat, 0))
		var max_level: int = target if target > 0 else MAX_TRACK_LEVEL
		var cost: int = -1 if lvl >= max_level else _stat_cost(id, stat, lvl)
		var row: Dictionary = {"level": lvl, "cost": cost, "target": target}
		if not ExpeditionRules.allows_upgrade(battle_context, stat):
			row["locked"] = true
			row["reason"] = "Забвение: дальность закрыта"
			row["cost"] = -1
		_preview_row(row, cell, id, stat, lvl, max_level)
		out[stat] = row
	return out

## Fill `row` with current/next/unit. `next` is omitted at the row maximum (there is
## nothing left to compare against) while `current` stays. A stat whose real mechanic
## the preview cannot reproduce gets NO values at all: an empty arrow is honest, an
## invented number is not.
func _preview_row(row: Dictionary, cell: Vector2i, id: String, stat: String, lvl: int, max_level: int) -> void:
	var cur: Dictionary = _stat_value(cell, id, stat, lvl)
	if cur.is_empty():
		return
	row["current"] = cur["value"]
	row["unit"] = cur["unit"]
	if lvl >= max_level:
		return
	var nxt: Dictionary = _stat_value(cell, id, stat, lvl + 1)
	if not nxt.is_empty():
		row["next"] = nxt["value"]

## The real magnitude one row produces at `level`, as {value, unit} — or {} when the
## stat is not a plain number this module can be asked for. Rows whose formula lives
## in the effects module (transmute's production interval, the AURA strength and
## radius curves of slow/haste/collector) are left WITHOUT a number on purpose:
## reproducing them here would duplicate a formula, and a copy drifts.
func _stat_value(cell: Vector2i, id: String, stat: String, level: int) -> Dictionary:
	match stat:
		"damage":
			return _damage_row_value(id, level)
		"rate":
			# A continuous attack (the laser beam) has no interval: it is reported as
			# absent rather than as a misleading 0 s.
			var interval: float = _interval_for(cell, id, level)
			if interval <= 0.0:
				return {}
			return {"value": interval, "unit": "с"}
		"range":
			if float(TYPES.get(id, {}).get("range", 0.0)) <= 0.0:
				return {}
			return {"value": _range_at(id, level) + _expander_bonus(cell), "unit": "кл."}
	return {}

## DAMAGE row magnitude. The row's growth curve is always _dmg_mult, but what it
## scales differs per type — direct damage, a zone's DPS, a mine blast, the
## expander's radius grant — so the base comes from the same constant combat
## multiplies. A damage row that scales neither damage nor radius (aura strength,
## production) returns {} and stays without a number.
func _damage_row_value(id: String, level: int) -> Dictionary:
	match id:
		"fire":
			return {"value": Effects.DPS_FIRE * _dmg_mult(level), "unit": "урон/с"}
		"roots":
			return {"value": Effects.DPS_ROOTS * _dmg_mult(level), "unit": "урон/с"}
		"seeds":
			return {"value": Effects.MINE_BLAST * _dmg_mult(level), "unit": "урон"}
		"expander":
			# Its DAMAGE row only widens the host: EXPANDER_BONUS cells per level.
			return {"value": EXPANDER_BONUS * float(level), "unit": "кл."}
	if not _attack_profile(id).has("damage"):
		return {}
	# The laser is a continuous beam, so its damage figure is already per second.
	return {"value": _damage_at(id, level), "unit": "урон/с" if id == "laser" else "урон"}

## Advance one independent row. Returns false (and sets last_error) when the row does
## not apply to this type, the row is maxed, or material is short.
func upgrade_stat(cell: Vector2i, stat: String) -> bool:
	last_error = ""
	if not ExpeditionRules.allows_upgrade(battle_context, stat):
		last_error = "Забвение: нельзя улучшать дальность"
		return false
	if not towers.has(cell):
		last_error = "Башня не найдена"
		return false
	var id: String = String(towers[cell]["id"])
	if not _track_ids(id).has(stat):
		last_error = "Параметр недоступен для этой башни"
		return false
	var target: int = int((UPGRADE_THRESHOLDS.get(id, {}) as Dictionary).get(stat, 0))
	var max_level: int = target if target > 0 else MAX_TRACK_LEVEL
	var lvl: int = _track_level(cell, stat)
	if lvl >= max_level:
		last_error = "Максимальный уровень параметра"
		return false
	var cost: int = _stat_cost(id, stat, lvl)
	if material < cost:
		last_error = "Недостаточно материала"
		return false
	material -= cost
	_set_track(cell, stat, lvl + 1)
	# Keep the legacy group level = the HIGHEST row across all tracks (so recipe III
	# stays reachable with an equivalent investment through the new rows, and raising
	# a lower row never lowers the group level).
	var top: int = TRACK_START
	for st in _track_ids(id):
		top = maxi(top, _track_level(cell, st))
	towers[cell]["level"] = clampi(mini(MAX_LEVEL, top), 1, MAX_LEVEL)
	_invest[cell] = int(_invest.get(cell, int(TYPES[id]["cost"]))) + cost
	revision += 1
	return true

# Build a complete list of purchases before charging anything. A support
# tower can reach III via any single row, so compare remaining prices.
func talent_plan(c: Vector2i) -> Dictionary:
	if not towers.has(c) or special_ready(c):
		return {}
	var id: String = towers[c].id
	var requirements: Dictionary = Talents.DATA[id][1]
	var choices := [requirements]
	if requirements.is_empty():
		choices.clear()
		for stat in _track_ids(id):
			choices.append({stat:3})
		if choices.is_empty():
			choices.append({"":3})
	var best := {}
	for req in choices:
		if req.has("range") and not ExpeditionRules.allows_upgrade(battle_context, "range"):
			continue # A package requiring a forbidden stat is never a fallback purchase.
		var steps := []
		var cost := 0
		for stat in req:
			var current: int = towers[c].level if stat=="" else _track_level(c,stat)
			for level in range(current,req[stat]):
				steps.append(stat)
				if stat=="":
					cost += roundi(TYPES[id].cost*UPGRADE_COST[level+1])
				else:
					cost += _stat_cost(id,stat,level)
		if best.is_empty() or cost < best.cost:
			best = {"cost":cost,"steps":steps}
	return best

func learn_talent(c: Vector2i) -> bool:
	var plan := talent_plan(c)
	if plan.is_empty() or phase in ["win","loss"]:
		return false
	if material < plan.cost:
		last_error = "Недостаточно материала"
		return false
	for stat in plan.steps:
		if not (upgrade(c) if stat=="" else upgrade_stat(c,stat)):
			return false
	return special_ready(c)

func special_ready(cell: Vector2i) -> bool:
	return towers.has(cell) and Talents.unlocked(self,cell)


## Real combat damage for a tower (used by the attack loops and the track tests).
func _tower_damage(cell: Vector2i) -> float:
	if not towers.has(cell):
		return 0.0
	return _damage_at(String(towers[cell]["id"]), _track_level(cell, "damage"))

## Real cooldown (seconds) for a tower, honouring the rate row.
func _tower_cooldown(cell: Vector2i) -> float:
	if not towers.has(cell):
		return 0.0
	return _interval_at(String(towers[cell]["id"]), _track_level(cell, "rate"))

## The attack profile (damage/cooldown) a type really fires with: M1 towers live in
## BASE_ATTACK, the twelve M2 towers in the catalog. Empty for a pure support id.
func _attack_profile(id: String) -> Dictionary:
	if BASE_ATTACK.has(id):
		return BASE_ATTACK[id]
	if Cat.ATTACK.has(id):
		return Cat.ATTACK[id]
	return {}

## Damage (or DPS, for a continuous attack) one attack of `id` carries at a given
## DAMAGE row level. Single source for combat, the effects module and the preview.
func _damage_at(id: String, level: int) -> float:
	return float(_attack_profile(id).get("damage", 0.0)) * _dmg_mult(level)

## Interval between attacks at a given RATE row level, before the haste aura. A
## continuous attack (the laser beam) has no interval and reports 0.0.
func _interval_at(id: String, level: int) -> float:
	return float(_attack_profile(id).get("cooldown", 0.0)) * _cd_mult(level)

## Interval at a given RATE row level with the haste aura applied. The aura depends
## on the haste towers around the cell, not on this row's level, so a forecast can
## reuse it for the next level unchanged.
func _interval_for(cell: Vector2i, id: String, level: int) -> float:
	return _interval_at(id, level) / _fx.rate(self, cell)

## The interval this tower uses right now — exactly what the attack loops consume.
func _tower_interval(cell: Vector2i) -> float:
	if not towers.has(cell):
		return 0.0
	return _interval_for(cell, String(towers[cell]["id"]), _track_level(cell, "rate"))

func _track_level(cell: Vector2i, stat: String) -> int:
	var t: Dictionary = towers.get(cell, {})
	var track: Dictionary = t.get("track", {})
	return clampi(int(track.get(stat, TRACK_START)), TRACK_START, MAX_TRACK_LEVEL)

func _set_track(cell: Vector2i, stat: String, value: int) -> void:
	if not towers.has(cell):
		return
	var t: Dictionary = towers[cell]
	if not t.has("track"):
		t["track"] = {}
	t["track"][stat] = clampi(value, TRACK_START, MAX_TRACK_LEVEL)

## Sync every applicable row to the tower's (legacy) group level.
func _recompute_tracks(cell: Vector2i) -> void:
	if not towers.has(cell):
		return
	var id: String = String(towers[cell]["id"])
	var lvl: int = clampi(int(towers[cell]["level"]), 1, MAX_LEVEL)
	var track: Dictionary = {}
	for stat in _track_ids(id):
		track[stat] = lvl
	towers[cell]["track"] = track

## Per-step cost of raising `stat` from `lvl`. Deterministic, monotonic, positive.
func _stat_cost(id: String, stat: String, lvl: int) -> int:
	var base: int = int(TYPES[id]["cost"])
	var weight: float = {"rate": 0.7, "damage": 0.8, "range": 0.6}.get(stat, 0.7)
	# Keep the opening prices, then flatten the cost of completing a group.
	var cost_level := float(lvl)
	if stat == "damage" and ATTACKERS.has(id) and lvl > 3:
		cost_level = 3.0 + (lvl - 3) * 0.28
	return maxi(1, int(round(float(base) * weight * pow(cost_level, 0.6))))

## Fallback invested-material reconstruction for a record without a stored `invest`
## field: the build cost plus every paid row step up to each row's level.
func _invest_for(rec: Dictionary) -> int:
	var id: String = String(rec.get("id", ""))
	if not TYPES.has(id):
		return 0
	var total: int = int(TYPES[id]["cost"])
	var track: Dictionary = rec.get("track", {})
	for stat in track:
		var lvl: int = clampi(int(track[stat]), TRACK_START, MAX_TRACK_LEVEL)
		for l in range(TRACK_START, lvl):
			total += _stat_cost(id, String(stat), l)
	return total

func sell_value(cell: Vector2i) -> int:
	if not towers.has(cell):
		return 0
	var invested: int = int(_invest.get(cell, int(TYPES[towers[cell]["id"]]["cost"])))
	return int(round(float(invested) * SELL_RATIO))

func sell_error(cell: Vector2i) -> String:
	if not towers.has(cell):
		return "Башня не найдена"
	if not ExpeditionRules.allows_sell(battle_context):
		return "Неотвратимость: продажа запрещена"
	return ""

func sell(cell: Vector2i) -> bool:
	last_error = sell_error(cell)
	if last_error != "":
		return false
	var t: Dictionary = towers[cell]
	var host: Vector2i = t["host"]
	if host != SENTINEL and towers.has(host):
		(towers[host]["mods"] as Array).erase(cell)
	for m in t["mods"]:
		if towers.has(m):
			# Deterministic host-sale outcome: any hosted modifier is FREED (host
			# sentinel) and becomes auto-eligible again (opt-out cleared).
			towers[m]["host"] = SENTINEL
			_no_auto.erase(m)
	material += sell_value(cell)
	towers.erase(cell)
	_invest.erase(cell)
	_cd.erase(cell)
	_ramp.erase(cell)
	_no_auto.erase(cell)
	revision += 1
	return true

# ---------------------------------------------------------------- attach/detach
func attach_error(mod_cell: Vector2i, host_cell: Vector2i) -> String:
	if not ExpeditionRules.allows_attach(battle_context):
		return "Разобщение: подключение модификаторов запрещено"
	if not towers.has(mod_cell) or not towers.has(host_cell):
		return "Башня не найдена"
	var mid: String = towers[mod_cell]["id"]
	var hid: String = towers[host_cell]["id"]
	if not MODIFIERS.has(mid):
		return "Этот тип атаки не поддерживает эффект"
	if mod_cell == host_cell:
		return "Нельзя подключить к себе"
	if not ATTACKERS.has(hid):
		return "Носитель не поддерживает модификаторы"
	if not _link_adjacent(mod_cell, host_cell):
		return "Носитель слишком далеко"
	if towers[mod_cell]["host"] == host_cell:
		return ""
	return ""

func attach(mod_cell: Vector2i, host_cell: Vector2i) -> bool:
	last_error = ""
	var err: String = attach_error(mod_cell, host_cell)
	if err != "":
		last_error = err
		return false
	var old_host: Vector2i = towers[mod_cell]["host"]
	if old_host != host_cell:
		if towers.has(old_host):
			(towers[old_host]["mods"] as Array).erase(mod_cell)
		towers[mod_cell]["host"] = host_cell
		(towers[host_cell]["mods"] as Array).append(mod_cell)
		revision += 1
	# A successful MANUAL link clears a previous auto-opt-out: the player chose this
	# host explicitly, so auto-connect may serve the modifier again if it is freed.
	_no_auto.erase(mod_cell)
	return true

func detach(mod_cell: Vector2i) -> bool:
	last_error = ""
	if not towers.has(mod_cell):
		last_error = "Башня не найдена"
		return false
	var host: Vector2i = towers[mod_cell]["host"]
	if host == SENTINEL:
		last_error = "Нет подключения"
		return false
	if towers.has(host):
		(towers[host]["mods"] as Array).erase(mod_cell)
	towers[mod_cell]["host"] = SENTINEL
	# An explicit detach is a manual opt-out: auto-connect must never silently
	# re-link this modifier (persisted in the save).
	_no_auto[mod_cell] = true
	revision += 1
	return true

# ---------------------------------------------------------------- auto-connect (1.1)
## One host per modifier, no limit on the host's neighbours.
## Building a host last gathers all eligible neighbours without stealing
## existing assignments or reversing explicit detach decisions.
func _auto_connect(cell: Vector2i) -> int:
	if not ExpeditionRules.allows_attach(battle_context):
		return 0 # Own attacks, laser chains and automatic combos remain untouched.
	if not towers.has(cell):
		return 0
	var id: String = String(towers[cell]["id"])
	var made: int = 0
	# Direction 1: this tower is a free modifier.
	if MODIFIERS.has(id) and (towers[cell]["host"] as Vector2i) == SENTINEL and not _no_auto.has(cell):
		var host: Vector2i = _nearest_auto_host(cell)
		if host != SENTINEL and attach(cell, host):
			made += 1
	# Direction 2: this tower is a PURE host; adopt every eligible free neighbour.
	# A dual-role tower (fire/electric) is a modifier first: adopting a neighbour
	# would create a mutual host<->modifier cycle between two such towers, and the
	# restore path only ever runs direction 1. Keep build and restore symmetric.
	if ATTACKERS.has(id) and not MODIFIERS.has(id):
		for m in _sorted_cells():
			if _link_adjacent(m,cell) and MODIFIERS.has(towers[m].id) and towers[m].host==SENTINEL and not _no_auto.has(m) and attach(m,cell):
				made += 1
	return made

## Nearest compatible adjacent host by squared distance, ties by (y,x).
func _nearest_auto_host(mod_cell: Vector2i) -> Vector2i:
	if not towers.has(mod_cell):
		return SENTINEL
	var mid: String = String(towers[mod_cell]["id"])
	var best := SENTINEL
	for c in towers:
		if not _link_adjacent(mod_cell,c):
			continue
		if not ATTACKERS.has(String(towers[c]["id"])):
			continue
		# Never create a cycle: a dual-role tower that is ALREADY a modifier of
		# someone else must not also become this modifier's host (A->B and B->A).
		if MODIFIERS.has(String(towers[c]["id"])) and (towers[c]["host"] as Vector2i) != SENTINEL:
			continue
		if _is_better_candidate(SENTINEL, best, c, mod_cell):
			best = c
	return best

## Deterministic candidate ordering: smallest squared distance, then (y, then x).
## `origin` is the anchor cell the candidate is measured from. A sentinel `best`
## (unset) loses to any real candidate.
func _is_better_candidate(_unused: Vector2i, best: Vector2i, cand: Vector2i, origin: Vector2i) -> bool:
	if best == SENTINEL and not (cand.x == SENTINEL.x and cand.y == SENTINEL.y):
		return true
	var db := _center(best).distance_squared_to(_center(origin))
	var dc := _center(cand).distance_squared_to(_center(origin))
	if dc != db:
		return dc < db
	if cand.y != best.y:
		return cand.y < best.y
	return cand.x < best.x

# ---------------------------------------------------------------- queries
func tower_range(cell: Vector2i) -> float:
	if not towers.has(cell):
		return 0.0
	return _range_at(String(towers[cell]["id"]), _track_level(cell, "range")) + _expander_bonus(cell)

## Radius a type's RANGE row reaches at `level`, before any modifier bonus.
func _range_at(id: String, level: int) -> float:
	return float(TYPES[id]["range"]) * _range_mult(level)

## Total radius every expander attached to `cell` grants (its own DAMAGE row).
func _expander_bonus(cell: Vector2i) -> float:
	if not towers.has(cell):
		return 0.0
	var bonus: float = 0.0
	for m in towers[cell]["mods"]:
		if towers.has(m) and String(towers[m]["id"]) == "expander":
			bonus += EXPANDER_BONUS * float(_track_level(m, "damage"))
	return bonus

func enemy_pos(progress: float) -> Vector2:
	var hit: Variant = _ep_cache.get(progress)
	if hit != null:
		return hit
	var n: int = path.size()
	if n == 0:
		return Vector2.ZERO
	if progress <= 0.0:
		var p0: Vector2 = _center(path[0])
		_ep_cache[progress] = p0
		return p0
	if progress >= float(n - 1):
		var pn: Vector2 = _center(path[n - 1])
		_ep_cache[progress] = pn
		return pn
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	var pos: Vector2 = _center(path[i]).lerp(_center(path[i + 1]), f)
	_ep_cache[progress] = pos
	return pos

## Position of a specific enemy: fork enemies walk their own arm (see _routes),
## so the route lookup is per enemy while the maths stays exactly the same.
func enemy_position(e: Dictionary) -> Vector2:
	var r = _routes.get(int(e.get("route_id", -1)), null)
	if r is Array and (r as Array).size() >= 2:
		return _pos_on_route(r, float(e.get("progress", 0.0)))
	return enemy_pos(float(e.get("progress", 0.0)))

## Callable-free helper the M2 modules use: prefers the per-enemy position.
func _e_pos(e: Dictionary) -> Vector2:
	return enemy_position(e)

func _pos_on_route(route: Array, progress: float) -> Vector2:
	var n: int = route.size()
	if n == 0:
		return Vector2.ZERO
	if progress <= 0.0:
		return _center(route[0])
	if progress >= float(n - 1):
		return _center(route[n - 1])
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	return _center(route[i]).lerp(_center(route[i + 1]), f)

## The route an enemy actually follows (its arm, or the map route).
func route_of(e: Dictionary) -> Array:
	var r = _routes.get(int(e.get("route_id", -1)), null)
	if r is Array and not (r as Array).is_empty():
		return r
	return path

## Every cell of the map's route(s): path cells plus, on a fork map, both arms
## and the merge tail. Building is forbidden on all of them.
func route_cells() -> Dictionary:
	var out: Dictionary = {}
	for c in path:
		out[c] = true
	for c in _extra_route_cells:
		out[c] = true
	return out

## Recompute the non-primary route cells of the active map (fork arms + tail).
func _refresh_extra_routes() -> void:
	road_strokes = _road_geometry(path,Maps.resolve(map_id))
	_extra_route_cells = {}
	if not Maps.is_fork(map_id):
		return
	var m: Dictionary = Maps.resolve(map_id)
	var primary: Dictionary = {}
	for c in path:
		primary[c] = true
	for arm in m.get("branches", []):
		for c in arm:
			if not primary.has(c):
				_extra_route_cells[c] = true
	for c in m.get("merge", []):
		if not primary.has(c):
			_extra_route_cells[c] = true

## The preview of the wave waiting in the slot (endless: no "of N").
## In the campaign the internal pointer CAMPAIGN_WAVES+1 means the LAST wave is
## still in flight — there is no next wave to forecast, so the strip reports the
## finale instead of promising a 51st wave the game would refuse forever.
func wave_preview() -> String:
	if phase == "loss":
		return "Поражение. Игдрасиль пал."
	if phase == "win":
		return "Победа!"
	var n: int = next_wave()
	if n < 1:
		return "Волна —"
	if mode == MODE_CAMPAIGN and n > CAMPAIGN_WAVES:
		return "Финал: идёт последняя волна %d — после зачистки победа." % CAMPAIGN_WAVES
	if expedition_active() and n > ExpeditionRules.wave_limit(battle_context):
		return "Финал поля: идёт волна %d — после зачистки победа." % ExpeditionRules.wave_limit(battle_context)
	return WaveGen.preview(n, Maps.resolve(map_id), Chaos.NAMES, mode)
func set_speed(value: int) -> void:
	if (value == 1 or value == 2) and speed != value:
		speed = value
		revision += 1

# ---------------------------------------------------------------- portal API
func portal_distance() -> int:
	return Maps.resolve(map_id).get("portal_distance",PORTAL_DISTANCE)

## World-space flight path ordered from entrance back to exit. Return a copy
## to keep HUD animation changes out of the simulation cache.
func _gate_view(gate: Dictionary, gates: Array) -> Dictionary:
	var traces: Array[PackedVector2Array] = []
	for arm in gates:
		if arm.cell==gate.cell and not traces.has(arm.points):
			traces.append(arm.points.duplicate())
	return {"entry":gate.entry,"exit":gate.exit,"error":"","arm":gate.arm,
		"points":gate.points.duplicate(),"traces":traces}


func portal_preview(cell: Vector2i) -> Dictionary:
	_ensure_portals()
	var plan: Dictionary
	if _preview_cache.has(cell):
		plan = _preview_cache[cell]
	else:
		plan = _portal_candidate_for(cell)
		if cell.x < Placement.TAG:
			_preview_cache[cell] = plan
	if plan.has("error"):
		return {"entry":-1,"exit":-1,"error":plan.error}
	return _gate_view(plan.gates[0],plan.gates)


func portal_endpoints(cell: Vector2i) -> Dictionary:
	_ensure_portals()
	for gate in _portals:
		if gate.cell==cell:
			return _gate_view(gate,_portals)
	return {"entry":-1,"exit":-1,"error":"Портал не построен"}

# ---------------------------------------------------------------- recipe API
## The 3 valid members of «Корни-сборщики» led by `leader` (empty when invalid).
func recipe_cells(leader: Vector2i) -> Array[Vector2i]:
	if towers.has(leader) and String(towers[leader]["id"]) == Board.RESONANCE_LEADER:
		return Board.recipe_resonance_laser_cells(towers, leader)
	return Board.recipe_cells(towers, leader)

## True when `cell` belongs to an activated recipe whose members are still valid.
func recipe_active(cell: Vector2i) -> bool:
	for leader in _recipe_active:
		if _locked_members(leader).has(cell):
			return true
	return false

## Toggle the recipe led by `leader`. Returns the new active state; on failure the
## state is unchanged, returns false and sets last_error. Dispatches by leader type.
func toggle_recipe(leader: Vector2i) -> bool:
	last_error = ""
	if _recipe_active.has(leader):
		_recipe_active.erase(leader)
		_recipe_locks.erase(leader)
		revision += 1
		return false
	var cells: Array[Vector2i] = recipe_cells(leader)
	if cells.size() < 3:
		last_error = "Рецепт недоступен"
		return false
	_recipe_active[leader] = true
	_recipe_locks[leader] = cells.duplicate()
	revision += 1
	return true

func _locked_members(leader: Vector2i) -> Array:
	if not _recipe_locks.has(leader):
		return []
	var locked: Array = _recipe_locks[leader]
	# Validate the PINNED members on their own merits (type/level/adjacency), not
	# against the deterministic canonical pick — a later level-III member must not
	# falsely invalidate an already-activated recipe (F2). Dispatch by leader type.
	var valid: bool
	if towers.has(leader) and String(towers[leader]["id"]) == Board.RESONANCE_LEADER:
		valid = Board.recipe_resonance_laser_valid(towers, leader, locked)
	else:
		valid = Board.recipe_valid(towers, leader, locked)
	return locked if valid else []

# ---------------------------------------------------------------- target priority
## The current targeting mode of a tower (default TARGET_PRIORITY_NEAREST).
func target_priority(cell: Vector2i) -> int:
	if not towers.has(cell):
		return TARGET_PRIORITY_NEAREST
	return clampi(int(towers[cell].get("priority", TARGET_PRIORITY_NEAREST)), 0, 3)

## Change a tower's targeting mode. Returns false (and sets last_error) when the
## cell is empty or the mode is out of the four-mode range.
func set_target_priority(cell: Vector2i, mode: int) -> bool:
	last_error = ""
	if not towers.has(cell):
		last_error = "Башня не найдена"
		return false
	if not (mode is int) or mode < 0 or mode >= TARGET_PRIORITIES.size():
		last_error = "Неизвестный приоритет"
		return false
	if target_priority(cell) == mode:
		return true
	towers[cell]["priority"] = mode
	revision += 1
	return true

# ---------------------------------------------------------------- supplies
## Nearest point on a real route arm for a world-space tap. The returned
## dictionary is a stable preview/target payload (arm + progress).
func supply_route_point(world: Vector2, tolerance: float = 0.9) -> Dictionary:
	return Supplies.supply_route_point(self, world, tolerance)

func second_tree_preview(point: Dictionary) -> Dictionary:
	return Supplies.second_tree_preview(self, point)

func second_tree_error(point: Dictionary) -> String:
	return Supplies.second_tree_error(self, point)

func plant_second_tree(point: Dictionary) -> bool:
	return Supplies.plant_second_tree(self, point)

func giant_ashes_sources() -> Array:
	return Supplies.giant_ashes_sources(self)

func giant_ashes_error(wave_no: int) -> String:
	return Supplies.giant_ashes_error(self, wave_no)

func use_giant_ashes(wave_no: int) -> bool:
	return Supplies.use_giant_ashes(self, wave_no)

# --- last argument ----------------------------------------------------------
func last_argument_error(cell: Vector2i, target: Dictionary) -> String:
	return Supplies.last_argument_error(self, cell, target)

func last_argument_preview(cell: Vector2i, target: Dictionary) -> Dictionary:
	return Supplies.last_argument_preview(self, cell, target)

func use_last_argument(cell: Vector2i, target: Dictionary) -> bool:
	return Supplies.use_last_argument(self, cell, target)

# --- twin coin --------------------------------------------------------------
func twin_coin_candidates() -> Array:
	return Supplies.twin_coin_candidates(self)

func twin_coin_source(item_uid: String) -> Vector2i:
	return Supplies.twin_coin_source(self, item_uid)

func twin_coin_error(source: Vector2i, positions: Array) -> String:
	return Supplies.twin_coin_error(self, source, positions)

func use_twin_coin(item_uid: String, source: Vector2i, positions: Array) -> bool:
	return Supplies.use_twin_coin(self, item_uid, source, positions)

# ---------------------------------------------------------------- save/restore
func checkpoint() -> Dictionary:
	if phase == "win" or phase == "loss":
		return {}
	if phase == "active" and waves_in_flight():
		return _baseline.duplicate(true)
	return _snapshot()

func restore(data: Dictionary) -> bool:
	return SaveReader.restore(self, data)

## Dispatch recipe validation by leader type (roots-collectors vs resonance laser).
func _recipe_valid_for(leader: Vector2i, members: Array) -> bool:
	if towers.has(leader) and String(towers[leader]["id"]) == Board.RESONANCE_LEADER:
		return Board.recipe_resonance_laser_valid(towers, leader, members)
	return Board.recipe_valid(towers, leader, members)

# ---------------------------------------------------------------- time tear
const TOWER_RUNTIME_KEYS: Array = [
	"skill_cd", "flash", "salvo", "delay", "satellites", "spin", "aim",
	"skill_rev", "learned", "burst_count", "rack_time", "rack_cap",
	"combo_cd", "last_combo", "combo_lead",
]

func enable_battle_history() -> void:
	Timeline.enable_battle_history(self)

func disable_battle_history() -> void:
	Timeline.disable_battle_history(self)

func time_tear_info() -> Dictionary:
	return Timeline.time_tear_info(self)

func use_time_tear() -> bool:
	return Timeline.use_time_tear(self)

func battle_snapshot() -> Dictionary:
	return Timeline.battle_snapshot(self)

func restore_battle_snapshot(snapshot: Dictionary) -> bool:
	return Timeline.restore_battle_snapshot(self, snapshot)

func _clone_data(value: Variant) -> Variant:
	return Timeline.clone_data(self, value)

# ---------------------------------------------------------------- simulation step
func step(dt: float) -> void:
	if phase != "active" or dt <= 0.0:
		return
	# Debounce only within one simulation tick, not until the next purchase.
	_start_rev = -1
	_ep_cache.clear()
	_tick_prep(dt)
	_update_spawns(dt)
	Chaos.tick(enemies, dt, enemy_position, _fresh_id, _register_child_route, _release_route)
	_update_slow()
	if mode == MODE_CAMPAIGN or expedition_active() or memory.hunting:
		Wardens.tick(enemies, dt, roots_left > 0.0)
	_update_enemies(dt)
	roots_left = maxf(0.0, roots_left - dt)
	if phase != "active":
		return
	volley.tick(self,dt)
	_fx.tick(self, dt)
	_update_towers(dt)
	_update_shots(dt)
	_check_wave_end()
	if history != null:
		history.observe(self, dt)

## The preparation countdown: when it reaches zero the wave waiting in the slot
## starts AUTOMATICALLY (its bonus tier is gone, but the run keeps going). The
## timer never advances on an empty queue, and a manual start re-arms it.
func _tick_prep(dt: float) -> void:
	if auto_waves and prep_running and _queue.is_empty() and active_waves.is_empty() and can_start():
		prep_timer = maxf(0.0, prep_timer - dt)
		if prep_timer <= 0.0:
			start_wave()
		return
	if not prep_running or _queue.is_empty():
		return
	prep_timer = maxf(0.0, prep_timer - dt)
	if prep_timer > 0.0:
		return
	auto_start()

# ---------------------------------------------------------------- internals
## Round-robin over the active waves so several spawners share the ticks fairly
## (deterministic: the waves are always visited in start order).
func _update_spawns(dt: float) -> void:
	Spawn.update_spawns(self, dt)

func _spawn_enemy(entry: Dictionary, index: int, cfg: Dictionary) -> void:
	Spawn.spawn_enemy(self, entry, index, cfg)

## Fork maps: every enemy picks one arm from the SAME entrance and rejoins the
## SAME merge tail, so a fork never creates a second spawn or destination.
## Routes are immutable, but their lifetime is tracked independently. A split
## releases the parent immediately, and siblings may die many ticks apart.
func _register_child_route(parent: Dictionary, child: Dictionary) -> void:
	Spawn.register_child_route(self, parent, child)

func _fresh_id() -> int:
	var i: int = _next_id
	_next_id += 1
	return i

func _update_slow() -> void:
	March.update_slow(self)

func _drop_second_tree_hold(enemy_id: int) -> void:
	March.drop_second_tree_hold(self, enemy_id)

func _update_enemies(dt: float) -> void:
	March.update_enemies(self, dt)

func _route_len(e: Dictionary) -> int:
	return March.route_len(self, e)

func _release_route(e: Dictionary) -> void:
	March.release_route(self, e)

## Resolve one death: chaos settle (split children, parasite penalty) + auras.
func _settle_kill(e: Dictionary) -> void:
	March.settle_kill(self, e)

func try_combo(cell: Vector2i, e: Dictionary) -> bool:
	if not towers.has(cell):
		return false
	var t: Dictionary = towers[cell]
	t.aim = _e_pos(e)
	if t.get("skill_cd",0)>0 or t.get("combo_cd",0)>0 or t.has("salvo"):
		return false
	if t.get("skill_rev",-1)==revision:
		if not t.learned:
			return false
	elif not special_ready(cell):
		return false
	# The solo skill and the combination share a trigger. A supporting tower
	# contributes its unlocked talent, but does not need a simultaneous shot.
	if t.id=="rocket" and t.get("satellites",1)<=0:
		return false
	Talents.activate(self,cell,e)
	return _fire_group(cell,e)

func _fire_group(cell: Vector2i,e: Dictionary) -> bool:
	var fired := Combos.fire(self,cell,e)
	if fired and adaptive(): memory.combo(enemies)
	return fired


const Combat := preload("res://scripts/m2/tower_combat.gd")

func _update_towers(dt: float) -> void:
	Combat.update_towers(self, dt)

func _beam_power(cell: Vector2i,dmg: float,heat: float) -> float:
	var ramp: float = BASE_ATTACK.laser.ramp / _cd_mult(_track_level(cell,"rate"))
	return dmg+ramp*minf(heat,LASER_RAMP_CAP)

func _targets_in_range(origin: Vector2, radius: float, kind: String, priority: int = TARGET_PRIORITY_NEAREST) -> Array:
	var result: Array = []
	var best: Variant = null
	var single := kind=="single"
	for e in enemies:
		if e.hp<=0 or origin.distance_squared_to(_e_pos(e))>radius*radius:
			continue
		if not single:
			result.append(e)
		elif best==null or _priority_better(e,best,priority):
			best = e
	if best!=null: result.append(best)
	return result

## Deterministic target comparison for the four priority modes. Returns true when
## `a` should be chosen over `b`. Equal primary parameter falls back to the stable
## enemy id (smallest wins), so a target never jitters between equal candidates.
func _priority_better(a: Dictionary, b: Dictionary, priority: int) -> bool:
	match priority:
		TARGET_PRIORITY_FIRST:
			return int(a["id"]) < int(b["id"])
		TARGET_PRIORITY_MIN_HP:
			if is_equal_approx(float(a["hp"]), float(b["hp"])):
				return int(a["id"]) < int(b["id"])
			return float(a["hp"]) < float(b["hp"])
		TARGET_PRIORITY_MAX_HP:
			if is_equal_approx(float(a["hp"]), float(b["hp"])):
				return int(a["id"]) < int(b["id"])
			return float(a["hp"]) > float(b["hp"])
		_:
			# Arms can differ in length. Normalize only when comparing the
			# two arms, preserving the original single-route tie breaker.
			var progress_a := float(a["progress"])
			var progress_b := float(b["progress"])
			if a.get("arm",0)!=b.get("arm",0):
				progress_a -= _route_len(a)
				progress_b -= _route_len(b)
			if is_equal_approx(progress_a,progress_b):
				return int(a["id"]) < int(b["id"])
			return progress_a>progress_b

func _update_shots(dt: float) -> void:
	var kept: Array = []
	for s in shots:
		s["ttl"] = float(s["ttl"]) - dt
		if s["ttl"] > 0.0:
			kept.append(s)
	shots = kept

## Append one render event to the public `sim.shots` staging array.
## `from`/`to` are world (grid) units, `kind` is one of the M1 ids, an M2 attacker
## id (rocket/curse/fire/cold/electric/roots/seeds), `portal` (from = entry, to =
## exit of the temporal-loop transfer) or `recipe_roots` (a mine that sprouted a
## roots zone). `radius` (optional) describes an area effect. The array is
## FIFO-capped at MAX_SHOTS so the event stream stays bounded under any load.
func _emit_shot(from: Vector2, to: Vector2, kind: String, radius: float = 0.0) -> void:
	if shots.size() >= MAX_SHOTS:
		shots.pop_front()
	var ev: Dictionary = {"from": from, "to": to, "kind": kind, "ttl": SHOT_TTL}
	if radius > 0.0:
		ev["radius"] = radius
	shots.append(ev)

## Wave-end resolution. In ENDLESS mode a wave is over when its spawner is
## exhausted and none of ITS enemies remain; other waves may still run. In CAMPAIGN
## mode clearing `CAMPAIGN_WAVES` waves sets `phase = "win"` (sprint §2.2).
func _check_wave_end() -> void:
	if active_waves.is_empty():
		return
	var per_wave: Dictionary = {}
	var cores := []
	var support := {}
	for e in enemies:
		var w: int = int(e.get("wave", -1))
		per_wave[w] = 1
		if e.has("shell"):
			cores.append(e)
		elif active_waves.size()>1:
			support[w] = true
		# A single body may be keeping several spawners alive.
		for contributor in e.get("merge_waves",[]):
			per_wave[contributor] = 1
	if not cores.is_empty():
		for entry in active_waves:
			if entry.spawned<entry.total: support[entry.wave] = true
		for core in cores: Confluence.shed(core,support)
	var kept: Array = []
	var finished: int = 0
	for entry in active_waves:
		var n: int = int(entry["wave"])
		if int(entry["spawned"]) < int(entry["total"]) or int(per_wave.get(n, 0)) > 0:
			kept.append(entry)
		else:
			finished += 1
			if int(entry["total"]) > 0:
				material += WAVE_STIPEND
	if finished == 0:
		return

	active_waves = kept
	if active_waves.is_empty():
		_fx.harvest_remaining(self)
		_clear_wave_state()
	prep_timer = _prep_time()
	prep_running = true
	wave = maxi(wave, _last_started + 1)
	best_wave = maxi(best_wave, _last_started)
	revision += 1
	if adaptive():
		memory.finished(active_waves)
		memory.resolve(self)
	# Campaign victory: the finite goal has been reached and the board is clear.
	if mode == MODE_CAMPAIGN and _last_started >= CAMPAIGN_WAVES and active_waves.is_empty():
		phase = "win"
		revision += 1
	# Expedition victory is likewise a terminal CLEAR, never a wave-counter check.
	elif expedition_active() and integrity > 0 and _last_started >= ExpeditionRules.wave_limit(battle_context) and active_waves.is_empty():
		phase = "win"
		revision += 1

# ---------------------------------------------------------------- helpers
func _damage(e: Dictionary, amount: float) -> void:
	# Routed through chaos so a conductor distributes damage (sum preserved).
	if e.get("curse",0)>0 and e.get("doom",0)>0 and e.hp>0:
		e.debt = float(e.get("debt",0))+minf(amount,e.hp)*0.46
	Chaos.hurt(e, amount, enemies, Callable(self, "enemy_position"))

func _apply_poison(e: Dictionary) -> void:
	e["poison"] = minf(float(e.get("poison", 0.0)) + POISON_TIME, POISON_MAX)

func _has_mod(cell: Vector2i, id: String) -> bool:
	if lasers.active.has(cell) and lasers.active[cell].mods.has(id):
		return true
	if not towers.has(cell):
		return false
	for m in towers[cell]["mods"]:
		if towers.has(m) and towers[m]["id"] == id:
			return true
	return false

# --- portal cache -----------------------------------------------------------
func _ensure_portals() -> void:
	if _portal_rev == revision:
		return
	_portal_rev = revision
	_preview_cache.clear()
	_rebuild_portals()

func _portal_routes(primary: Array, layout: Dictionary) -> Array:
	var routes := [primary]
	for arm in range(1,layout.get("branches",[]).size()):
		routes.append(Maps.route_for(layout,arm))
	return routes


func _rebuild_portals() -> void:
	_portals = []
	var routes := _portal_routes(path,Maps.resolve(map_id))
	for cell in _sorted_cells():
		if towers[cell].id!="portal":
			continue
		var plan := Board.portal_plan(routes,cell,_portals,portal_distance(),towers[cell].get("anchor",{}))
		if not plan.has("error"):
			_portals.append_array(plan.gates)


func _portal_candidate_for(cell: Vector2i) -> Dictionary:
	_ensure_portals()
	return Board.portal_plan(_portal_routes(path,Maps.resolve(map_id)),cell,_portals,portal_distance())


func _snapshot() -> Dictionary:
	var list: Array = []
	for cell in _sorted_cells():
		var t: Dictionary = towers[cell]
		var rec: Dictionary = {
			"x": cell.x,
			"y": cell.y,
			"id": t["id"],
			"level": t["level"],
			"host_x": (t["host"] as Vector2i).x,
			"host_y": (t["host"] as Vector2i).y,
			"uid": int(t.get("uid", 0)),
		}
		if t.id=="portal" and t.has("anchor"):
			rec.anchor = t.anchor.duplicate()
		# M6 target priority (defaults to nearest-to-root for legacy saves).
		if int(t.get("priority", TARGET_PRIORITY_NEAREST)) != TARGET_PRIORITY_NEAREST:
			rec["priority"] = int(t.get("priority", TARGET_PRIORITY_NEAREST))
		# 1.1: persist the independent rows and the manual auto-opt-out.
		if t.has("track") and not (t["track"] as Dictionary).is_empty():
			rec["track"] = (t["track"] as Dictionary).duplicate()
		if _no_auto.has(cell):
			rec["no_auto"] = true
		# Exact invested-material history (needed for a correct sell refund, esp.
		# when rows were raised through independent steps).
		rec["invest"] = int(_invest.get(cell, int(TYPES[String(t["id"])]["cost"])))
		list.append(rec)
	var recipes: Array = []
	for leader in _recipe_active:
		var members: Array = []
		for c in _recipe_locks.get(leader, []):
			members.append({"x": (c as Vector2i).x, "y": (c as Vector2i).y})
		recipes.append({"x": (leader as Vector2i).x, "y": (leader as Vector2i).y, "members": members})
	var snapshot := {
		"version": 1,
		"wave": wave,
		"material": material,
		"integrity": integrity,
		"speed": speed,
		"towers": list,
		"recipes": recipes,
		"map": map_id,
		"prep_timer": prep_timer,
		"mode": mode,
		"best_wave": best_wave,
	}
	if adaptive(): snapshot.chaos_memory = memory.snapshot()
	if expedition_active():
		var contract := battle_context.duplicate(true)
		# RunStore owns the outer checkpoint. Never nest the previous snapshot inside
		# every new snapshot when a battle is restored and saved repeatedly.
		contract["checkpoint"] = {}
		snapshot["expedition"] = contract
	return snapshot

func _sorted_cells() -> Array:
	return _sorted_keys(towers)

func _sorted_keys(d: Dictionary) -> Array:
	var keys: Array = d.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y)
	return keys

func _center(cell: Vector2i) -> Vector2:
	return Placement.point(cell)

func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return Placement.near(a,b)

func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < WIDTH and cell.y < HEIGHT

## JSON decodes integers as floats, so accept both representations but never
## silently truncate fractions, infinities or values outside the int64 range.
func _is_num(v: Variant) -> bool:
	if v is int:
		return true
	return v is float and is_finite(v) and floor(v) == v and v >= -9223372036854775808.0 and v < 9223372036854775808.0

func _cell_valid(cell: Vector2i) -> bool:
	return _in_bounds(cell) and not path.has(cell) and not _extra_route_cells.has(cell)

## Independent-track growth. Levels 1..3 reproduce the exact legacy level curves, so
## a legacy group upgrade (which syncs all tracks) yields the old combat numbers; the
## curves extend beyond 3 but stay bounded (no degenerate rate-of-fire battery, and
## continuous laser / zones / mines stay within the caps).
func _dmg_mult(level: int) -> float:
	var L: int = clampi(level, 1, MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.5, 2.2][L]
	return minf(DMG_CAP, 2.2 + float(L - 3) * DMG_STEP)

func _range_mult(level: int) -> float:
	var L: int = clampi(level, 1, MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.15, 1.3][L]
	return minf(RANGE_CAP, 1.3 + float(L - 3) * RANGE_STEP)

func _cd_mult(level: int) -> float:
	var L: int = clampi(level, 1, MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 0.85, 0.7][L]
	return maxf(CD_FLOOR, 0.7 - float(L - 3) * RATE_STEP)

func _slow_mult(level: int) -> float:
	var L: int = clampi(level, 1, MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.25, 1.5][L]
	return minf(2.2, 1.5 + float(L - 3) * 0.04)
