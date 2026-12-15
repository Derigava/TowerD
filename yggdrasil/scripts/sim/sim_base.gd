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



























































# ---------------------------------------------------------------- time tear
const TOWER_RUNTIME_KEYS: Array = [
	"skill_cd", "flash", "salvo", "delay", "satellites", "spin", "aim",
	"skill_rev", "learned", "burst_count", "rack_time", "rack_cap",
	"combo_cd", "last_combo", "combo_lead",
]


















const Combat := preload("res://scripts/m2/tower_combat.gd")






















