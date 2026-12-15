extends Control
const Widgets := preload("res://scripts/ui/hud_widgets.gd")
const Bag := preload("res://scripts/ui/bag_controls.gd")
const Terrain := preload("res://scripts/ui/terrain_layer.gd")
const SupplyArt := preload("res://scripts/ui/supply_layer.gd")
const Shots := preload("res://scripts/ui/shot_layer.gd")
const Trails := preload("res://scripts/ui/impact_layer.gd")
const Ghost := preload("res://scripts/ui/placement_layer.gd")
const WaveBar := preload("res://scripts/ui/wave_bar.gd")
const Info := preload("res://scripts/ui/enemy_info.gd")
## Yggdrasil — HUD (board + controls).
##
## Contract: extends Control, standalone full-rect. The controller calls
##   bind(sim), refresh() (per tick/frame) and set_notice(text).
## The HUD owns presentation and input; every state change goes through the
## sim public API (§ prototype-contract). No simulation logic lives here.
##
## Automatic connections use the same ordered participants as the simulation.
## M2 layers (all optional — graceful fallback to the M1 sim):
##   * six faction tabs read from the tower catalog (sim.FACTIONS)
##   * animated formation and support links
##   * portrait markers + legend for the eight Chaos functions (§8.2)
##   * portal build previews from sim.portal_preview(cell) (§7, §11.3)
##   * recipe UX via sim.recipe_cells / recipe_active / toggle_recipe (§6.2)
##   * build feedback via sim.build_error(cell, id)
##
## Owned scope: scripts/hud.gd + assets/. Nothing else is touched.

signal match_started
signal reset_requested          ## user confirmed a full reset
signal resume_requested         ## reserved (autosave auto-loads by default)
signal expedition_requested
signal normal_game_requested(map_id: String, game_mode: String)
signal axis_changed(a: Vector2, b: Vector2)
signal axis_cleared
signal supply_use_requested(uid: String, target: Dictionary)

## M6 localisation (sprint §9): a thin tr() wrapper over the runtime CSV loader.
## Used for tower/enemy/map names so a new locale needs no GDScript edits. Fallback
## is the key itself, so a missing translation degrades to the sim's Russian name.
const Parts = preload("res://scripts/ui/tower_parts.gd")
const Talents = preload("res://scripts/m2/talents.gd")
const Placement = preload("res://scripts/m2/placement.gd")
const L10n := preload("res://scripts/ui/l10n.gd")
## S6 · слои анимации атак (импульс/след/искры) поверх событий sim.shots.
const AttackFx := preload("res://scripts/ui/attack_fx.gd")
## S7 · рисованные анимации атак и зон из прозрачных атласов Luna.
const LaserArt := preload("res://scripts/ui/laser_art.gd")
const VolleyArt := preload("res://scripts/ui/volley_art.gd")
const PaintedFx := preload("res://scripts/ui/painted_fx.gd")
## M6 main menu / map select / settings overlay (sprint Phase A §4).
const MenuOverlay := preload("res://scripts/ui/menu_overlay.gd")
const ExpeditionOverlay := preload("res://scripts/ui/expedition_overlay.gd")
const ExpeditionCatalog := preload("res://scripts/expedition/catalog.gd")
const SettingsStore := preload("res://scripts/ui/settings_store.gd")
## M6 onboarding (sprint Phase F «Онбординг»): a short, skippable hint sequence.
const Onboarding := preload("res://scripts/ui/onboarding.gd")
## M6 sprite renderer (Phase B): draws the integrated tower/enemy/rift sprites.
const SpriteRenderer := preload("res://scripts/ui/sprite_renderer.gd")
## S6 actor art: silhouette geometry/colour for enemies and towers (pure data —
## the same numbers are checked by tests/actor_art_test.gd).
const Bestiary := preload("res://scripts/ui/bestiary.gd")
## S5 road geometry: cells/segments/tile kinds from the REAL routes (both fork
## arms, the Sim path, mock/custom routes). Pure data — the HUD only draws it.
const RoadLayout := preload("res://scripts/ui/road_layout.gd")
## Map catalog: a fork map's arms are the route data the Sim walks, so the drawn
## road must come from the same source (`Maps.route_for`) — not from `sim.path`.
const Maps := preload("res://scripts/m2/maps.gd")

# ----------------------------------------------------------------- palette
## S6 northern fantasy: one shared visual language with the overlays
## (scripts/ui/world_theme.gd). Yggdrasil Ash typography and gameplay colours: valid link #B8FF2C, coral
## enemies. Surfaces moved from neutral slate to deep pine, the accent from
## cyan to turquoise, material and headings to gold.
const WorldTheme := preload("res://scripts/ui/world_theme.gd")
# S7: the painted glade field + the console kit (rail / shelf / tiles / crest).
const GroveUI := preload("res://scripts/ui/grove_ui.gd")
const C_BG      := WorldTheme.C_PINE_DEEP   # background
const C_PANEL   := WorldTheme.C_PINE        # raised surface
const C_PANEL_2 := WorldTheme.C_PINE_2      # button surface
const C_GRID    := WorldTheme.C_GRID        # grid / hairlines
const C_ACCENT  := WorldTheme.C_TURQ        # active accent (turquoise)
const C_DEEP    := WorldTheme.C_TURQ_DEEP   # active plate
const C_PAPER   := WorldTheme.C_PAPER       # paper (text)
const C_MUTED   := WorldTheme.C_MUTED       # secondary text
const C_ENEMY   := WorldTheme.C_ENEMY       # enemies (Personal coral)
const C_OK      := WorldTheme.C_OK          # success / valid link (Management green)
const C_GOLD    := WorldTheme.C_GOLD        # incisions / headings
const C_MATTER  := WorldTheme.C_MATTER      # material, in gold
const C_HEALTH  := WorldTheme.C_HEALTH      # integrity meter
const C_WAVE    := WorldTheme.C_WAVE        # wave meter and wave ink
const C_TURQ    := WorldTheme.C_TURQ        # direct name for canvas code
const C_GOLD_DIM := WorldTheme.C_GOLD_DIM   # thin incision
const C_PINE_DEEP := WorldTheme.C_PINE_DEEP # bar background
const C_NAVY_DEEP := WorldTheme.C_NAVY_DEEP # S7 command/shop console
const C_NAVY      := WorldTheme.C_NAVY      # S7 raised navy plate
const C_NAVY_2    := WorldTheme.C_NAVY_2    # S7 navy control surface

# ----------------------------------------------------------------- layout
const PAD         := 12.0
const TOPBAR_H    := 52.0
const WAVE_STRIP_H := 40.0   # touch-readable wave preview line (below the topbar)
const PALETTE_H   := 128.0

# --- topbar stat blocks (S5) ------------------------------------------------
# Health, resources and the wave must stay readable at 1152×648 AND 960×540.
# One line cannot hold «МАТЕРИЯ 99999 · ЦЕЛОСТНОСТЬ 17/20 · ВОЛНА 50/50 · идёт»
# without clipping (277+ px of mono text in a 143 px chip on the shipped frame),
# so each readout is a two-line block and the wordmark yields the width:
#   МАТЕРИЯ 99999        ВОЛНА 50/50
#   ЦЕЛОСТНОСТЬ 17/20    подготовка
const STAT_FONT   := 13      # mono px, verified against the real font in tests
const STAT_PAD    := 14.0    # letters keep clear of the painted ornament band
const STAT_GAP    := 8.0     # gap between the two stat blocks
const STAT_Y      := 2.0     # first block's top edge inside the topbar
const STAT_H      := 42.0    # two 13 px lines; the meter band lives BELOW this

# --- 1.0.1 gameplay feedback / UX (docs/hotfix-1.0.1.md) --------------------
# Bounded visual events: only the newest MAX_SHOT_VFX shots are drawn so a
# crowded wave can never flood the board (presentation-only, never the sim).
const MAX_SHOT_VFX := 64
const PANEL_HANDLE_W := 30.0
const PANEL_HANDLE_H := 24.0

# ----------------------------------------------------------------- view (M4 §3.2)
# Bounded board zoom + pan: the camera lives entirely in the HUD and never
# changes the sim. Zoom is clamped to the fitted view (1.0) up to ZOOM_MAX so
# the map can never be lost off-screen; the pan is clamped to the board band.
const ZOOM_MIN    := 1.0
const ZOOM_MAX    := 3.0
const ZOOM_STEP   := 1.15
const TAP_SLOP    := 12.0    # px of travel above which a touch is a drag, not a tap
const TAB_H       := 30.0
const TOWER_BTN_H := 68.0
## S5 · магазин: настоящие иконки Luna вместо буквенного глифа у всех 18 типов.
## Картинки лежат в assets/shop/<фракция> как обычные PNG (без .import в дереве
## проекта), поэтому читаются с диска ОДИН раз и кешируются: кадр и пересчёт
## раскладки никогда не трогают файловую систему. Глиф (_type_glyph) остаётся
## в дереве у каждого типа и служит fallback, если файл не читается.
## Три иконки Легиона (turret/laser/rocket) уже были в игре и не менялись.
const SHOP_ICONS: Dictionary = {
	# Легион
	"turret": "res://assets/shop/legion/turret.png",
	"laser": "res://assets/shop/legion/laser.png",
	"rocket": "res://assets/shop/legion/rocket.png",
	# Культ
	"tentacles": "res://assets/shop/cult/tentacles.png",
	"link": "res://assets/shop/cult/link.png",
	"curse": "res://assets/shop/cult/curse.png",
	# Элементалисты
	"fire": "res://assets/shop/elements/fire.png",
	"cold": "res://assets/shop/elements/cold.png",
	"electric": "res://assets/shop/elements/electric.png",
	# Хроно
	"slow": "res://assets/shop/chrono/slow.png",
	"portal": "res://assets/shop/chrono/portal.png",
	"haste": "res://assets/shop/chrono/haste.png",
	# Природа
	"roots": "res://assets/shop/nature/roots.png",
	"seeds": "res://assets/shop/nature/seeds.png",
	"collector": "res://assets/shop/nature/collector.png",
	# Алхимики
	"poison": "res://assets/shop/alchemy/poison.png",
	"expander": "res://assets/shop/alchemy/expander.png",
	"transmute": "res://assets/shop/alchemy/transmute.png",
}
const SHOP_ICON_PX := 40.0   ## размер иконки на карте палитры (design px)

# Fallback faction grouping, used only when the sim does not expose FACTIONS.
# Membership is filtered against sim.TYPES, so it degrades cleanly: an M1 sim
# (turret/laser/tentacles/poison/expander/slow) yields four populated tabs.
const FACTION_DEFAULTS: Array = [
	{"name": "Легион", "ids": ["laser", "turret", "rocket"]},
	{"name": "Культ", "ids": ["tentacles", "link", "curse"]},
	{"name": "Элементалисты", "ids": ["fire", "cold", "electric"]},
	{"name": "Хроно", "ids": ["slow", "portal", "haste"]},
	{"name": "Природа", "ids": ["roots", "seeds", "collector"]},
	{"name": "Алхимики", "ids": ["poison", "expander", "transmute"]},
]

# Chaos functions (§8.2 GDD): id, Russian name, short description.
const CHAOS_TYPES: Array = [
	["normal", "Обычный", "Идёт к корню, без особых свойств"],
	["healer", "Регенератор", "Лечит раненого рядом"],
	["merge", "Слияние", "Объединяется с соседом, масса сохраняется"],
	["split", "Делитель", "При гибели делится на два меньших"],
	["parasite", "Паразит", "Снижает награду за убийства на 1"],
	["incubator", "Инкубатор", "Выпускает ограниченное число потомков"],
	["conductor", "Проводник", "Распределяет урон между соседями"],
	["agitator", "Возбудитель", "Периодически ускоряет соседей"],
]

const RECIPE_NAME := "Корни-сборщики"
# 1.1 independent upgrade tracks (contract §Контракт интерфейса): the fixed row
# order and the Russian captions for each stat's effect.
const STAT_ORDER: Array = ["rate", "damage", "range"]
## Longest readable line of the action panel's info block; a link caption longer
## than this is wrapped at a word boundary instead of clipping on a phone.
const LINK_LINE_MAX: int = 56
const STAT_LABEL: Dictionary = {"rate": "Темп", "damage": "Сила", "range": "Радиус"}

