extends "res://scripts/ui/hud_base.gd"
var _combo_energy := preload("res://scripts/ui/combo_energy.gd").new()
var _tower_energy := preload("res://scripts/ui/tower_energy.gd").new()
var _enemy_materials := preload("res://scripts/ui/enemy_materials.gd").new()
var _light := preload("res://scripts/ui/glade_light.gd").new()
var _combat_atlas := preload("res://scripts/ui/combat_atlas.gd").new()
# ----------------------------------------------------------------- state
var sim = null                       ## set by bind()
var _catalog = null                  ## cached tower_catalog.gd (roster fallback)
var _font_head: Font
var _font_body: Font
var _font_mono: Font

var _bw := 15
var _bh := 7
var _cell := 64.0
var _origin := Vector2.ZERO
var _board := Rect2()
var _W := 1152.0
var _H := 648.0

# --- board view (M4): a fitted base plus the user's bounded zoom/pan ---------
var _base_cell := 64.0             ## cell size of the fitted, centred view
var _base_origin := Vector2.ZERO   ## origin of the fitted, centred view
var _view_zoom := 1.0              ## 1.0 = fit, capped at ZOOM_MAX
var _view_pan := Vector2.ZERO      ## board offset (px) applied on top of the fit
# --- gesture tracking (tap vs drag/pinch) ------------------------------------
var _drag_active := false
var _drag_button := 0
var _drag_moved := false
var _drag_start := Vector2.ZERO
var _touches := {}                 ## active screen touches: index -> Vector2
var _pinch_dist := -1.0
var _pinch_active := false         ## >=2 fingers down: ignore emulated mouse
var _suppress_tap := false         ## swallow the emulated tap that ends a pinch
# --- enemy inspection (M4: neutral-mode tap on an enemy) --------------------
var _enemy_id := -1

var _build_type := ""                ## selected palette type, "" = none
var _selected := Vector2i(-1, -1)    ## selected built tower cell
var _attach_src := Vector2i(-1, -1)  ## attach mode source (modifier) cell
var _hover := Vector2i(-1, -1)
var _mobile := OS.has_feature("mobile")
var _pointer := Vector2.ZERO         ## last pointer position (board space)
var _notice := ""
const WeatherArt := preload("res://scripts/ui/weather_art.gd")
const EventBanner := preload("res://scripts/ui/event_banner.gd")
var _sky := preload("res://scripts/ui/epoch_sky.gd").new()
var _epoch_t := 0.0
var _epoch_slots := 0
var _notice_t := 0.0
# Large golden achievement-style banner for world events (epochs, reactions, hunts).
var _event_text := ""
var _event_t := 0.0
var _event_duration := 0.0
var _event_queue: Array = []

# --- 1.0.1 drag & drop palette -> board -------------------------------------
var _drag_type := ""                 ## palette id being dragged ("" = no drag)
var _drag_on := false                ## travel passed the slop: a real drag is in flight
var _pal_drag_pressed := false        ## a press began on a palette button
var _pal_touch_index := -1            ## owning finger, -1 for a physical mouse
var _pdrag_start := Vector2.ZERO      ## press position (HUD space)
var _drag_pos := Vector2.ZERO         ## live pointer position (HUD space)
var _drag_cell := Vector2i(-1, -1)    ## candidate cell under the pointer
var _suppress_palette_tap := false    ## swallow the button "pressed" that ends a drag

# --- 1.0.1 movable selected-tower panel -------------------------------------
var _panel_dragged := false           ## user moved the panel by its handle
var _panel_pos := Vector2.ZERO        ## stored user position (HUD space)
var _panel_drag_active := false
var _panel_drag_grab := Vector2.ZERO

var _confirm_open := false           ## reset confirmation is the top-most modal
var _quality := -1
var _reduce_motion := false
var _reduced_effects: bool:
	get: return _reduce_motion or _quality == 0
	set(value): _reduce_motion = value
var settings_path := "user://hud_settings.cfg"  ## separate effects ConfigFile
## S7: очередь рисованных анимаций. События sim.shots живут 0.09 c, поэтому HUD
## ловит каждое ровно один раз и доигрывает анимацию сам (пауза замораживает,
## смена матча сбрасывает). Владелец — HUD, sim не меняется.
var _shot_batch := preload("res://scripts/ui/shot_batch.gd").new()
var _painted_fx = PaintedFx.new()
var _painted_sim_id := 0

# A single modal owns input and drawing at any time. Priority, highest first:
# confirm > end-of-game. Only the active modal is shown, so the
# reset confirmation can never sit behind the victory overlay (§17.3 HUD gate).
const MODAL_NONE := ""
const MODAL_CONFIRM := "confirm"
const MODAL_END := "end"

# M6 audio/combat event detection (transition tracking for one-shot sounds).
var _last_integrity := -1
var _last_phase := ""
## M6: recently-dead enemies for the death animation (id -> {pos, form, t}).
var _dying: Dictionary = {}
const Wardens = preload("res://scripts/m2/wardens.gd")
var _warden: Dictionary = {}
var _hit_clock := {}
var _prev_enemy_pos: Dictionary = {}  ## id -> {pos: Vector2, form: String}

var _factions: Array = []            ## [{name:String, ids:Array[String]}]
var _active_faction := 0
var _faction_tabs: Array = []        ## [Button]
var _shop_icon_cache: Dictionary = {}  ## res path -> Texture2D|nil (грузится один раз)

var _sb_panel: StyleBox
var _sb_bar: StyleBox
var _sb_chip: StyleBox
var _sb_wave_chip: StyleBox
var _sb_notice: StyleBox

# node refs -----------------------------------------------------------------
var _lbl_title: Label
var _lbl_mat: Label
var _lbl_int: Label
var _lbl_wave: Label
var _btn_speed: Button
var _speed_hold: Timer
var _speed_consumed := false
var _menu_was_paused := false
var _btn_wave: Button
var _btn_reset: Button

const Combos = preload("res://scripts/m2/combos.gd")
const ComboKit = preload("res://scripts/ui/ui_kit.gd")

var _palette: Array[Dictionary] = []  ## active faction button slots

var _action_panel: PanelContainer
var _lbl_action_title: Label
var _lbl_action_info: Label
var _lbl_recipe: Label
var _btn_recipe: Button
var _btn_upgrade: Button
var _btn_learn: Button
var _btn_sell: Button
var _btn_connect: Button
var _btn_detach: Button
var _btn_priority: Button       ## M6 target-priority cycle button (4 modes)
var _btn_close: Button          ## action-panel «Закрыть» (pinned footer)
## 1.1: the panel's middle block (info text, stat rows, priority, recipe) scrolls
## when the play band is too short for it, so the pinned footer never leaves the
## screen and no control becomes unreachable on a 960×540 phone.
var _scroll_body: ScrollContainer
var _btn_mode: Button           ## M6 game-mode toggle (campaign ↔ endless)
var _btn_menu: Button           ## M6 main menu button (top bar)
var _menu_overlay: Control      ## M6 menu/settings overlay instance
var _expedition_overlay: Control = null
var expedition_session := false ## controller swaps in a separate expedition Sim
var expedition_store = null
var _btn_bag: Button = null
var _btn_mirror_axis: Button = null
var _bag_panel: PanelContainer = null
var _bag_box: VBoxContainer = null
var _bag_open := false
var _bag_sig := ""
var _supply_mode := ""
var _supply_uid := ""
var _supply_id := ""
var _supply_cell := Vector2i(-1, -1)
var _supply_point: Dictionary = {}
var _supply_wave := -1
var _supply_coin_source := Vector2i(-1, -1)
var _supply_coin_positions: Array = []
var _supply_message := ""
var _supply_was_paused := false
var _axis_mode := false
var _axis_pending_a: Variant = null
var _exp_tex_cache: Dictionary = {}
var _settings_store = null      ## M6 SettingsStore shared with the overlay
var _onboarding: Control        ## M6 onboarding overlay instance
var _sprites = SpriteRenderer.new()  ## M6 sprite renderer (Phase B)
var _anim_t := 0.0              ## M6 animation clock for enemy walk cycles
## 1.1 per-stat upgrade rows: stat id -> Button (rate/damage/range). Empty on a
## legacy sim without upgrade_tracks(), so the single group button is used.
var _stat_buttons: Dictionary = {}
var _lbl_stat_hint: Label              ## threshold/no-combat-effect note (1.1)
var _panel_handle: Button               ## explicit drag handle for the panel (1.0.1)

var _desc_panel: PanelContainer         ## pre-purchase palette description (1.0.1)
var _lbl_desc: Label

var _confirm_panel: PanelContainer
var _end_panel: PanelContainer
var _lbl_end: Label
var _lbl_end_record: Label     ## M6: reached wave / local best on the result screen
var _btn_end: Button

var _notice_panel: PanelContainer
var _lbl_notice: Label

# M4 additions
var _lbl_wave_preview: Label
var _enemy_panel: PanelContainer
var _lbl_enemy: Label

var journal := preload("res://scripts/discoveries.gd").new()
const Spells := preload("res://scripts/ui/spell_art.gd")

const Lore := preload("res://scripts/ui/chronicle.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const Tendril := preload("res://scripts/ui/tendril.gd")
const Projectiles := preload("res://scripts/ui/projectiles.gd")
const Impacts := preload("res://scripts/ui/impacts.gd")
const BondArt := preload("res://scripts/ui/bond_art.gd")
var _routes := preload("res://scripts/ui/route_motion.gd").new()
var _bonds := preload("res://scripts/ui/bonds.gd").new()

# ==========================================================================
# widget sync
# ==========================================================================
var _forecast_detail := ""
var _forecast_key := []
var _forecast_line := ""

var _world := preload("res://scripts/ui/living_world.gd").new()
var _forest := preload("res://scripts/ui/forest_edges.gd").new()
var _terrain_cache: Dictionary = {}
var _tower_decor_cache: Dictionary = {}
var _tower_bakes: Dictionary = {}
var _tower_bakes_order: Array = []
var _bake_sig: Array = []

# Place health bars once, after the combat layer.
var _victim_points := {}
var _health_bars := []
var _statuses := preload("res://scripts/ui/status_icons.gd").new()
var _active_areas := []

## Long-lived zones (fire/roots/recipe growth) reuse the runtime list as safe,
## read-only cosmetic data.
var _fires := preload("res://scripts/ui/road_fire.gd").new()
var _vines := preload("res://scripts/ui/road_vines.gd").new()

# The ground pivot never turns. The upper assembly has its own bearing,
# and the same local pivot is used when a projectile leaves the sprite.
var _bearing := {}
var _recoil := {}
var _last_pose := {}
var _tracking := {}
var _aim_clock := 0.0

const Actors := preload("res://scripts/ui/board_actors.gd")

var _actor_projection := preload("res://scripts/ui/actor_projection.gd").new()
