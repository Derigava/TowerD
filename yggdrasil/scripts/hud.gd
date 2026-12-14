extends Control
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
const ActorArt := preload("res://scripts/ui/actor_art.gd")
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
var _notice_t := 0.0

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
var _reduced_effects := false        ## compact visual mode (purely presentation)
var settings_path := "user://hud_settings.cfg"  ## separate effects ConfigFile
## S7: очередь рисованных анимаций. События sim.shots живут 0.09 c, поэтому HUD
## ловит каждое ровно один раз и доигрывает анимацию сам (пауза замораживает,
## смена матча сбрасывает). Владелец — HUD, sim не меняется.
var _painted_fx = PaintedFx.new()
var _painted_sim_id := 0

# A single modal owns input and drawing at any time. Priority, highest first:
# confirm > end-of-game > legend > pause. Only the active modal is shown, so the
# reset confirmation can never sit behind the victory overlay (§17.3 HUD gate).
const MODAL_NONE := ""
const MODAL_CONFIRM := "confirm"
const MODAL_END := "end"
const MODAL_PAUSE := "pause"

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
var _btn_pause: Button
var _btn_roots := Button.new()
var _btn_auto := Button.new()
var _btn_speed: Button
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


# ==========================================================================
# lifecycle
# ==========================================================================
func _ready() -> void:
	# Own the rect explicitly: full-rect anchors on a late-sized Control parent
	# can leave size at (0,0) (input dead). Track the viewport/parent instead.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	_font_head = ComboKit.font_head()
	_font_body = ComboKit.font_body()
	_font_mono = ComboKit.font_mono()
	_load_settings()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_world.prepare()
	_build_styles()
	_build_theme()
	_setup_nodes()
	resized.connect(_relayout)
	get_viewport().size_changed.connect(_on_vp_resized)
	if get_parent() is Control:
		get_parent().resized.connect(_relayout)
	set_process(true)
	_relayout()
	if sim == null:
		_lbl_title.queue_redraw()
	queue_redraw()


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

func _on_formation(shot: Dictionary) -> void:
	_bonds.fired(sim.towers,shot)

func _on_launch(number: int) -> void:
	if sim.has_method("adaptive") and sim.adaptive() and sim.memory.notice!="":
		set_notice(sim.memory.notice)
		_sfx("danger")
		_notice_t = 4.5
		return
	if _sim_mode()=="campaign" and not Lore.campaign(number).is_empty():
		set_notice(Lore.campaign(number))
		_notice_t = 4.5

func bind(s) -> void:
	if _ok() and sim.has_signal("formation_fired") and sim.formation_fired.is_connected(_on_formation):
		sim.formation_fired.disconnect(_on_formation)
		sim.wave_launched.disconnect(_on_launch)
	_cancel_supply_mode(false)
	_bag_open = false
	_axis_mode = false
	_axis_pending_a = null
	sim = s
	if _ok() and sim.has_signal("formation_fired"):
		sim.formation_fired.connect(_on_formation)
		sim.wave_launched.connect(_on_launch)
		_bonds.tick(sim,0,_selected)
	journal.watch(sim)
	if _menu_overlay:
		_menu_overlay.journal = journal
	# S7: другой матч — другая очередь эффектов (сброс на смене матча/карты).
	var sid: int = 0
	if s != null and s.has_method("get_instance_id"):
		sid = int(s.get_instance_id())
	if sid != _painted_sim_id:
		_painted_fx.reset()
		_painted_sim_id = sid
	_sync_board_size()
	_build_palette()
	if _menu_overlay:
		_menu_overlay.bind(sim, _settings_store)
	# Apply persisted settings (audio volumes etc.) so a saved preference takes
	# effect on boot, not only when the user touches a control (sprint §4/D).
	_apply_settings_to_audio()
	if is_inside_tree():
		_relayout()
	refresh()


## Push the persisted SettingsStore audio section into the AudioEngine autoload.
func _apply_settings_to_audio() -> void:
	var eng = get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("apply_settings") and _settings_store != null:
		eng.apply_settings(_settings_store)


func refresh() -> void:
	if not _ok():
		_update_topbar()
		_sync_modals()
		queue_redraw()
		return
	_detect_battle_events()
	_track_enemy_deaths()
	_update_topbar()
	_refresh_supply_ui()
	_update_palette()
	_update_action_panel()
	_sync_modals()
	_update_enemy_panel()
	queue_redraw()


## Preserve the last visible form, facing and stride when the sim releases an
## enemy. Both the live and dying sprites sample the same distance-based pose.
func _track_enemy_deaths() -> void:
	var live := {}
	var absorbed := {}
	_warden = {}
	for e in sim.enemies:
		var id := int(e.get("id",-1))
		if id<0:
			continue
		if e.has("warden") and (_warden.is_empty() or e.windup < _warden.windup):
			_warden = e
		var hp := float(e.get("hp",0.0))
		for lost in e.get("merged_ids",[]):
			absorbed[lost] = true
			if lost == _enemy_id:
				_enemy_id = id
		var previous: Dictionary = _prev_enemy_pos.get(id,{})
		var taking_damage := hp<float(previous.get("hp",hp))-0.001
		if taking_damage and not previous.get("taking_damage",false) and not _hit_clock.has(id):
			_hit_clock[id] = 0.0
		var form := _enemy_form(e)
		var stride: float = {"small":0.44,"medium":0.53,"large":0.66}[form]
		live[id] = {
			"key": e.get("warden",e.get("kind","normal")), "form": form,
			"pos": _lane_position(e), "scale": _actor_scale(e,form), "dir": _enemy_dir(e),
			"pose": 0.0 if _reduced_effects else float(e.progress)/stride*0.6+0.217*id,
			"hp": hp, "taking_damage": taking_damage
		}
		_dying.erase(id)
	for id in _prev_enemy_pos:
		if not live.has(id) and not absorbed.has(id):
			var rec: Dictionary = _prev_enemy_pos[id]
			rec.t = 0.0
			_dying[id] = rec
	_prev_enemy_pos = live


## Advance the death-animation clock and drop finished clips. Called from _process.
func _tick_dying(dt: float) -> void:
	for id in _dying.keys():
		_dying[id]["t"] = float(_dying[id]["t"]) + dt
		var dur: float = 0.8
		if float(_dying[id]["t"]) >= dur:
			_dying.erase(id)


## M6 audio: one-shot sounds driven by state TRANSITIONS, so they fire exactly once
## per event (not once per frame). Detection reads public sim state only.
func _detect_battle_events() -> void:
	var integ: int = int(sim.integrity)
	var ph: String = String(sim.phase)
	if _last_integrity >= 0 and integ < _last_integrity:
		_sfx("danger")
	if _last_phase != "" and _last_phase != ph:
		if ph == "win":
			_sfx("victory")
		elif ph == "loss":
			_sfx("defeat")
	_last_integrity = integ
	_last_phase = ph


func set_notice(text: String) -> void:
	_notice = text
	_notice_t = 3.0
	if _lbl_notice:
		_lbl_notice.text = text
		_notice_panel.visible = text != "" and _settings_store.get_bool("interface", "notices")
		if _notice_panel.visible:
			_notice_panel.reset_size()
			_notice_panel.position = Vector2((_W - _notice_panel.size.x) / 2.0, TOPBAR_H + WAVE_STRIP_H + 8.0)
			_avoid_notice_overlap()


func _process(dt: float) -> void:
	if _ok() and sim.has_signal("formation_fired"):
		var audio = get_node_or_null("/root/AudioEngine")
		if audio!=null:
			audio.observe_battle(sim,dt)
		_bonds.tick(sim,0 if sim.paused else dt*minf(float(sim.speed),1.35),_selected)
		_world.tick(sim,0 if sim.paused else dt*sim.speed,not _reduced_effects,_settings_store.get_bool("effects","shot_effects"))
		_routes.tick(sim,0 if sim.paused else dt*sim.speed)
	_tick_aim(dt*float(sim.speed) if _ok() else dt)
	_tick_painted(dt)
	if _ok() and not sim.paused:
		var elapsed := dt * float(sim.speed)
		_anim_t += elapsed
		_tick_dying(elapsed)
		for id in _hit_clock.keys():
			_hit_clock[id] += elapsed
			if _hit_clock[id] >= 0.18:
				_hit_clock.erase(id)
	if _notice_t > 0.0:
		_notice_t -= dt
		if _notice_t <= 0.0 and _notice_panel:
			_notice_panel.visible = false
	queue_redraw()


func _on_vp_resized() -> void:
	_relayout()


# ==========================================================================
# font / theme helpers
# ==========================================================================
func _flat(bg: Color, border: Color, radius: int = 8, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _build_styles() -> void:
	# Styleboxes come from the shared theme so the bars, the action card and the
	# overlays cannot drift apart: pine plates, gold incisions, turquoise actives.
	_sb_panel = WorldTheme.panel_style()
	_sb_bar = WorldTheme.bar_style()
	_sb_chip = WorldTheme.chip_style(C_MATTER)      # material, in gold
	_sb_wave_chip = WorldTheme.chip_style(C_WAVE)   # the wave keeps its own ink
	_sb_notice = WorldTheme.notice_style()


func _build_theme() -> void:
	# One Theme for the whole HUD (labels, buttons, panels, scrollbar) built by
	# the shared northern-fantasy module. Selectors are unchanged from before.
	set("theme", WorldTheme.theme(_font_body, _font_mono))


## Thin palette-coloured grabber for the action-panel scrollbar.
func _sb_grab(highlight: bool = false) -> StyleBoxFlat:
		return WorldTheme.grabber_style(highlight)


func _ovf(node: Control, font: Font, size_px: int, col: Color) -> void:
	ComboKit.style_text(node,font,size_px,col)


## Play a sound through the AudioEngine autoload when it is present. A no-op in
## headless/legacy contexts where the autoload is absent, so the HUD never
## hard-depends on audio (sprint §7, Phase D).
func _sfx(name: String) -> void:
	if name.begins_with("ui_") and _settings_store != null and not _settings_store.get_bool("audio", "ui_sounds"):
		return
	var eng = get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("play"):
		eng.play(name)


## The current game mode ("endless" by default). Robust against mock/legacy sims
## that have no `mode` property (returns the key only when it is a real mode).
func _sim_mode() -> String:
	if not _ok():
		return "endless"
	var m = sim.get("mode")
	if m is String and (m == "campaign" or m == "endless"):
		return m
	return "endless"

func _integrity_cap() -> int:
	if _ok() and sim.has_method("integrity_cap"):
		return int(sim.integrity_cap())
	return int(_sim_const("MAX_INTEGRITY", 20))


# ==========================================================================
# node construction (fully programmatic — no .tscn)
# ==========================================================================
func _setup_nodes() -> void:
	# --- title ---
	# The wordmark sits in the topbar only while the stat blocks keep their best
	# size next to it (see _place_topbar); on 960×540 the tree mark alone brands
	# the bar so health/material/wave never lose width to the title.
	_lbl_title = Label.new()
	_lbl_title.text = "ИГГДРАСИЛЬ"
	_ovf(_lbl_title, _font_head, 16, C_PAPER)
	_lbl_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_lbl_title)

	# --- stat readouts (mono, two lines each) ---
	_lbl_mat = Label.new()
	_lbl_int = Label.new()
	_lbl_wave = Label.new()
	for l in [_lbl_mat, _lbl_int, _lbl_wave]:
		_ovf(l, _font_mono, STAT_FONT, C_PAPER)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# let the topbar honour the assigned width on narrow/wide phones (a
		# Label otherwise clamps size to its text's minimum width and overruns)
		l.clip_text = true
		add_child(l)
	# S6: material is written in gold, the wave in its own blue — the two inks
	# never mix, so a glance separates the economy from the threat.
	_lbl_mat.add_theme_color_override("font_color", C_MATTER)
	_lbl_wave.add_theme_color_override("font_color", C_WAVE)
	_lbl_int.add_theme_color_override("font_color", C_HEALTH)
	_lbl_int.visible = false

	# --- touch-readable wave preview line (M4 §11.1: text, not a tooltip) ---
	_lbl_wave_preview = Label.new()
	_ovf(_lbl_wave_preview, _font_body, 14, C_PAPER)
	_lbl_wave_preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_wave_preview.clip_text = true
	_lbl_wave_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_wave_preview.add_theme_constant_override("line_spacing", 0)
	_lbl_wave_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_wave_preview.text = "ВОЛНА —"
	add_child(_lbl_wave_preview)
	for b in [_btn_roots, _btn_auto]:
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_color_override("font_color", C_TURQ)
		b.custom_minimum_size = Vector2(110, 34)
		add_child(b)
	_btn_roots.tooltip_text = ("" if _mobile else "R · ") + "Остановить всех врагов на 2,5 с. Заряд вернётся после полной зачистки."
	_btn_roots.pressed.connect(_cast_roots)
	_btn_auto.tooltip_text = "После зачистки отсчитывать время до новой волны. Первую запустите вручную."
	_btn_auto.pressed.connect(_toggle_auto)

	# --- control buttons ---
	_btn_pause = Button.new(); _btn_pause.text = "Пауза"
	_btn_speed = Button.new(); _btn_speed.text = "×1"
	_btn_wave = Button.new();  _btn_wave.text = "Волна"
	_btn_reset = Button.new(); _btn_reset.text = "Сброс"
	_btn_mode = Button.new();  _btn_mode.text = "Режим: ∞"
	_btn_menu = Button.new();  _btn_menu.text = "Меню"
	_btn_bag = Button.new(); _btn_bag.text = "Сумка"
	_btn_bag.visible = false
	_btn_bag.tooltip_text = "Припасы экспедиции: выберите предмет, затем цель"
	_btn_bag.add_theme_font_size_override("font_size", 13)
	_btn_bag.add_theme_color_override("font_color", C_TURQ)
	_btn_bag.custom_minimum_size = Vector2(78, 34)
	_btn_mirror_axis = Button.new(); _btn_mirror_axis.text = "Ось"
	_btn_mirror_axis.visible = false
	_btn_mirror_axis.tooltip_text = "Ось Зеркала: коснитесь двух точек поля до первой волны"
	_btn_mirror_axis.add_theme_font_size_override("font_size", 13)
	_btn_mirror_axis.add_theme_color_override("font_color", C_GOLD)
	_btn_mirror_axis.custom_minimum_size = Vector2(78, 34)
	add_child(_btn_bag)
	add_child(_btn_mirror_axis)
	_btn_bag.pressed.connect(_toggle_bag)
	_btn_mirror_axis.pressed.connect(_toggle_axis_mode)
	_bag_panel = PanelContainer.new()
	_bag_panel.visible = false
	_bag_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_bag_panel.add_theme_stylebox_override("panel", WorldTheme.panel_style(false, 150.0))
	_bag_panel.z_index = 35
	_bag_box = VBoxContainer.new()
	_bag_box.add_theme_constant_override("separation", 6)
	_bag_panel.add_child(_bag_box)
	add_child(_bag_panel)
	_btn_pause.tooltip_text = "Пауза / продолжить" if _mobile else "Пробел · Пауза / продолжить"
	_btn_speed.tooltip_text = "Скорость ×1 / ×2" if _mobile else "F · Скорость ×1 / ×2"
	_btn_wave.tooltip_text = "Начать волну"
	_btn_reset.tooltip_text = "Сбросить прогресс"
	_btn_mode.tooltip_text = "Режим: бесконечный (∞) / кампания (50 волн до победы)"
	_btn_menu.tooltip_text = "Главное меню: новая игра, карта, настройки"
	for b in [_btn_pause, _btn_speed, _btn_wave, _btn_reset, _btn_mode, _btn_menu]:
		add_child(b)
	_btn_pause.pressed.connect(_toggle_pause)
	_btn_speed.pressed.connect(_toggle_speed)
	_btn_wave.pressed.connect(_start_wave)
	_btn_reset.pressed.connect(_ask_reset)
	_btn_mode.pressed.connect(_cycle_mode)
	_btn_menu.pressed.connect(_open_menu)

	# --- mode toggles (bottom bar header) ---
	# --- action panel (selected tower) ---
	_action_panel = PanelContainer.new()
	_action_panel.visible = false
	_action_panel.visibility_changed.connect(_fit_inspector_view)
	_action_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_action_panel.add_theme_stylebox_override("panel", WorldTheme.panel_style(false, 150.0))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_action_panel.add_child(vbox)
	# header row: the title doubles as a label, with an EXPLICIT drag handle so
	# the panel can be moved by a deliberate grab (1.0.1) — never by dragging its
	# body, so a stray touch on a button never shifts the window.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	vbox.add_child(header)
	_lbl_action_title = Label.new()
	_ovf(_lbl_action_title, _font_head, 15, C_GOLD)
	_lbl_action_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_action_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_action_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := Control.new()
	inset.custom_minimum_size.x = 10
	header.add_child(inset)
	header.add_child(_lbl_action_title)
	_panel_handle = Button.new()
	_panel_handle.text = "⠿"
	_panel_handle.tooltip_text = "Перетащите, чтобы переместить панель"
	_panel_handle.custom_minimum_size = Vector2(PANEL_HANDLE_W, PANEL_HANDLE_H)
	_panel_handle.focus_mode = Control.FOCUS_NONE
	_panel_handle.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel_handle.gui_input.connect(_on_panel_handle_gui)
	header.add_child(_panel_handle)
	# Middle block: everything informational — plus the per-stat rows, the
	# priority cycle and the recipe section — lives in a scroll container. On a
	# tall (desktop) screen it simply takes its natural height; on a short one
	# _fit_action_panel() caps it, so the footer («Продать» / «Закрыть») and the
	# connection controls stay on screen instead of the panel sliding off the top.
	_scroll_body = ScrollContainer.new()
	_scroll_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# AUTO from the start: _fit_action_panel() owns the height via the custom
	# minimum, so the block never collapses before the first selection.
	_scroll_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_scroll_body)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_body.add_child(body)
	_lbl_action_info = Label.new()
	_ovf(_lbl_action_info, _font_body, 14, C_GOLD)
	_lbl_action_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_action_info.custom_minimum_size = Vector2(200, 0)
	_lbl_action_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_lbl_action_info)
	_btn_learn = ComboKit.button("",Vector2(0,30),true)
	_btn_learn.visible = false
	_btn_learn.pressed.connect(_learn_talent)
	body.add_child(_btn_learn)
	_btn_upgrade = Button.new(); body.add_child(_btn_upgrade)
	# 1.1 independent upgrade tracks: one row per applicable stat (rate / damage /
	# range), each with its own level, price and threshold. A legacy sim (no
	# upgrade_tracks()) hides these and keeps the group button above.
	_stat_buttons = {}
	for st in STAT_ORDER:
		var sb := Button.new()
		sb.visible = false
		sb.focus_mode = Control.FOCUS_NONE
		sb.pressed.connect(_do_upgrade_stat.bind(st))
		body.add_child(sb)
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sb.custom_minimum_size.y = 31
		var price := ComboKit.label("",_font_mono,14,C_GOLD,false)
		price.name = "Price"
		sb.add_child(price)
		price.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		price.offset_right = -12
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_stat_buttons[st] = sb
	_lbl_stat_hint = Label.new()
	_ovf(_lbl_stat_hint, _font_body, 11, C_MUTED)
	_lbl_stat_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_stat_hint.custom_minimum_size = Vector2(200, 0)
	_lbl_stat_hint.visible = false
	body.add_child(_lbl_stat_hint)
	# M6 target priority: a single compact button cycles the four modes AND shows
	# the active one (GDD §9.3, sprint §6.1). Hidden for legacy sims without the API.
	_btn_priority = Button.new()
	_btn_priority.text = "Приоритет цели"
	_btn_priority.focus_mode = Control.FOCUS_NONE
	_btn_priority.pressed.connect(_cycle_priority)
	body.add_child(_btn_priority)
	# recipe section (§6.2, §11.1 "Комбинации") — contextual, so it scrolls with
	# the middle block instead of pushing the footer out of the band.
	_lbl_recipe = Label.new()
	_ovf(_lbl_recipe, _font_body, 12, C_OK)
	_lbl_recipe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_recipe.custom_minimum_size = Vector2(200, 0)
	_lbl_recipe.visible = false
	body.add_child(_lbl_recipe)
	_btn_recipe = Button.new()
	_btn_recipe.visible = false
	body.add_child(_btn_recipe)
	# Pinned footer: selling and closing are always one tap away.
	_btn_sell = Button.new()
	_btn_sell.add_theme_color_override("font_color",C_ENEMY)
	_btn_sell.add_theme_stylebox_override("normal",WorldTheme.surface(Color("3b241b"),Color("8d5944")))
	vbox.add_child(_btn_sell)
	_btn_connect = Button.new(); _btn_connect.text = "Соединить с…"
	vbox.add_child(_btn_connect)
	_btn_detach = Button.new(); _btn_detach.text = "Отсоединить"
	vbox.add_child(_btn_detach)
	_btn_close = Button.new(); _btn_close.text = "Закрыть"
	vbox.add_child(_btn_close)
	_btn_upgrade.pressed.connect(_do_upgrade)
	_btn_sell.pressed.connect(_do_sell)
	_btn_connect.pressed.connect(_start_attach)
	_btn_detach.pressed.connect(_do_detach)
	_btn_recipe.pressed.connect(_do_toggle_recipe)
	_btn_close.pressed.connect(_clear_selection)
	add_child(_action_panel)

	# --- pre-purchase description panel (1.0.1: readable on touch, not a hover) ---
	# Shown the moment a palette button is tapped, so a player learns what a tower
	# does BEFORE spending material. Never a modal; it sits in the board band.
	_desc_panel = PanelContainer.new()
	_desc_panel.visible = false
	_desc_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_desc = Label.new()
	_ovf(_lbl_desc, _font_body, 13, C_PAPER)
	_lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_desc.custom_minimum_size = Vector2(300, 0)
	_lbl_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_panel.add_child(_lbl_desc)
	add_child(_desc_panel)

	# --- enemy inspection panel (M4 §11.1: tap an enemy for type + statuses) ---
	_enemy_panel = PanelContainer.new()
	_enemy_panel.visible = false
	_enemy_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var evbox := VBoxContainer.new()
	evbox.add_theme_constant_override("separation", 4)
	_enemy_panel.add_child(evbox)
	_lbl_enemy = Label.new()
	_ovf(_lbl_enemy, _font_body, 13, C_PAPER)
	_lbl_enemy.custom_minimum_size = Vector2(254, 0)
	_lbl_enemy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	evbox.add_child(_lbl_enemy)
	add_child(_enemy_panel)

	# --- reset confirmation ---
	_confirm_panel = PanelContainer.new()
	_confirm_panel.visible = false
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 12)
	_confirm_panel.add_child(cv)
	var cl := Label.new()
	cl.text = "Сбросить прогресс?"
	_ovf(cl, _font_head, 15, C_PAPER)
	cv.add_child(cl)
	var cl2 := Label.new()
	cl2.text = "Текущая сессия и сохранение будут потеряны."
	_ovf(cl2, _font_body, 13, C_MUTED)
	cv.add_child(cl2)
	var chb := HBoxContainer.new()
	chb.add_theme_constant_override("separation", 10)
	cv.add_child(chb)
	var yes := Button.new(); yes.text = "Да, сбросить"
	yes.add_theme_color_override("font_color", C_ENEMY)
	var no := Button.new(); no.text = "Отмена"
	chb.add_child(yes); chb.add_child(no)
	yes.pressed.connect(_do_reset_confirm)
	no.pressed.connect(_hide_confirm)
	add_child(_confirm_panel)
	_confirm_panel.z_index = 20

	# --- end-of-game panel ---
	_end_panel = PanelContainer.new()
	_end_panel.visible = false
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 12)
	_end_panel.add_child(ev)
	_lbl_end = Label.new()
	_ovf(_lbl_end, _font_head, 22, C_ACCENT)
	_lbl_end.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_lbl_end)
	_lbl_end_record = Label.new()
	_ovf(_lbl_end_record, _font_body, 14, C_PAPER)
	_lbl_end_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_lbl_end_record)
	_btn_end = Button.new(); _btn_end.text = "Начать заново"
	ev.add_child(_btn_end)
	_btn_end.pressed.connect(_ask_reset)
	var choose := Button.new()
	choose.text = "Выбрать карту"
	choose.pressed.connect(func() -> void:
		_menu_overlay.can_continue = true
		_menu_overlay.open("maps"))
	ev.add_child(choose)
	add_child(_end_panel)
	_end_panel.z_index = 10

	# --- notice chip ---
	_notice_panel = PanelContainer.new()
	_notice_panel.visible = false
	_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_panel.add_theme_stylebox_override("panel", _sb_notice)
	_lbl_notice = Label.new()
	_ovf(_lbl_notice, _font_body, 14, C_PAPER)
	_lbl_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_panel.add_child(_lbl_notice)
	add_child(_notice_panel)
	_notice_panel.z_index = 30

	# --- main menu / map select / settings overlay (M6) ---
	_style_grove_controls()
	_settings_store = SettingsStore.new()
	_menu_overlay = MenuOverlay.new()
	_menu_overlay.bind(sim, _settings_store)
	_menu_overlay.continue_requested.connect(_menu_continue)
	_menu_overlay.new_game_requested.connect(_menu_new_game)
	_menu_overlay.exit_requested.connect(_menu_exit)
	_menu_overlay.onboarding_requested.connect(_show_onboarding)
	_menu_overlay.expedition_requested.connect(_menu_expedition)
	add_child(_menu_overlay)
	_expedition_overlay = ExpeditionOverlay.new()
	add_child(_expedition_overlay)
	# --- onboarding overlay (M6) ---
	_onboarding = Onboarding.new()
	_onboarding.finished.connect(_onboarding_finished)
	add_child(_onboarding)
	_menu_overlay.enemy_data = CHAOS_TYPES
	_menu_overlay.journal = journal


func _style_grove_controls() -> void:
	for tool in [_btn_menu,_btn_reset,_btn_mode,_btn_speed,_btn_pause,_btn_roots,_btn_auto,_btn_bag,_btn_mirror_axis]:
		tool.add_theme_stylebox_override("normal",WorldTheme.tab_style())
		tool.add_theme_stylebox_override("hover",WorldTheme.tab_style(false,true))
		tool.add_theme_color_override("font_color",C_PAPER)
	var call: Dictionary = WorldTheme.call_styles(36.0)
	if _btn_wave != null and call.get("normal") != null:
		for k in ["normal", "hover", "pressed", "focus", "disabled"]:
			_btn_wave.add_theme_stylebox_override(k, call[k])
		_btn_wave.add_theme_color_override("font_color", C_NAVY_DEEP)
		_btn_wave.add_theme_color_override("font_hover_color", C_NAVY_DEEP)
		_btn_wave.add_theme_color_override("font_pressed_color", C_NAVY_DEEP)
		_btn_wave.add_theme_color_override("font_disabled_color", C_MUTED)
		_btn_wave.add_theme_font_size_override("font_size", 14)
		_btn_wave.add_theme_constant_override("outline_size",0)


func _ok() -> bool:
	return sim != null and is_instance_valid(sim)


func _phase() -> String:
	return String(sim.phase) if _ok() else ""


## The one modal that currently owns input and drawing ("" = none).
func _active_modal() -> String:
	if _expedition_overlay != null and _expedition_overlay.visible:
		return MODAL_NONE # The expedition screen owns input, including terminal battles.
	if _confirm_open:
		return MODAL_CONFIRM
	var ph := _phase()
	if ph == "win" or ph == "loss":
		return MODAL_END
	if _ok() and bool(sim.paused) and ph == "active" and _supply_mode == "" and not _axis_mode:
		return MODAL_PAUSE
	return MODAL_NONE


## Make exactly one modal visible: everything below the active one is hidden so
## the panels can never overlap (the reset confirmation must be the only window).
func _sync_modals() -> void:
	var m := _active_modal()
	if _confirm_panel:
		_confirm_panel.visible = m == MODAL_CONFIRM
	if _end_panel:
		_end_panel.visible = m == MODAL_END
		if m == MODAL_END:
			var won := _phase() == "win"
			_lbl_end.text = "ПОБЕДА" if won else "ПОРАЖЕНИЕ"
			# M6: a readable record line (reached wave + local best), never a tooltip.
			if _lbl_end_record:
				var mode_label := "бесконечный" if _sim_mode() == "endless" else "кампания"
				if _ok() and int(sim.get("best_wave")) > 0:
					_lbl_end_record.text = "Волна %d · режим: %s" % [int(sim.get("best_wave")), mode_label]
				else:
					_lbl_end_record.text = "Режим: %s" % mode_label
			if sim.has_method("cast_roots"):
				_lbl_end_record.text += "\n%s  ·  Башен: %d  ·  Целостность: %d/%d" % [sim.Maps.resolve(sim.map_id).name, sim.towers.size(), sim.integrity, _integrity_cap()]
			_center(_end_panel, _W, _H)
	if m == MODAL_CONFIRM and _confirm_panel:
		_center(_confirm_panel, _W, _H)
	if m != MODAL_NONE and _action_panel:
		_action_panel.visible = false
	if m != MODAL_NONE and _enemy_panel:
		_enemy_panel.visible = false
	# the wave preview is a child Label (drawn above _draw), so hide it while a
	# modal owns the screen — a modal must never overlap it (§17.3 / M4 gate).
	if _lbl_wave_preview:
		_lbl_wave_preview.visible = m == MODAL_NONE and _settings_store.get_bool("interface", "show_wave_strip")
		_btn_roots.visible = m == MODAL_NONE and _ok() and sim.has_method("cast_roots")
		_btn_auto.visible = _btn_roots.visible
	# the pre-purchase description belongs to an active palette selection only,
	# and is never drawn under a modal
	if _desc_panel:
		if m != MODAL_NONE or _build_type == "":
			_desc_panel.visible = false


# ----------------------------------------------------------------- settings
## Reduced-effects mode is presentation-only: it never touches sim state.
func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(settings_path) == OK:
		_reduced_effects = bool(cf.get_value("hud", "reduced_effects", false))


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("hud", "reduced_effects", _reduced_effects)
	# A failed write must not crash the game; the mode simply is not persisted.
	cf.save(settings_path)


func reduced_effects() -> bool:
	return _reduced_effects


func set_reduced_effects(on: bool) -> void:
	_reduced_effects = on
	_save_settings()
	queue_redraw()


func _catalog_script():
	# The M2 catalog lives in its own module (no class_name, preload-accessible).
	# Loading it lazily lets the HUD render the full 6-faction roster even before
	# sim integration, while never hard-failing when the module is absent.
	if _catalog == null:
		var p := "res://scripts/m2/tower_catalog.gd"
		if ResourceLoader.exists(p):
			_catalog = load(p)
	return _catalog


func _sim_const(name: String, default = null):
	# Constants are not object properties — read the script constant map.
	if not _ok():
		return default
	var sc = sim.get_script()
	if sc == null:
		return default
	return (sc.get_script_constant_map() as Dictionary).get(name, default)


func _cat_const(name: String, default = null):
	var cs = _catalog_script()
	if cs == null:
		return default
	return (cs.get_script_constant_map() as Dictionary).get(name, default)


func _c(name: String, default = null):
	# Prefer the sim's own constant, fall back to the catalog module.
	var v = _sim_const(name, "__MISSING__")
	if v != "__MISSING__" and v != null:
		return v
	return _cat_const(name, default)


func _types() -> Dictionary:
	# Merge: M1 ids from sim.gd, M2 ids from the catalog; sim wins on overlap.
	var out: Dictionary = {}
	var ct = _cat_const("TYPES")
	if ct is Dictionary:
		for k in ct:
			out[k] = ct[k]
	var st = _sim_const("TYPES")
	if st is Dictionary:
		for k in st:
			out[k] = st[k]
	return out


func _factions_source():
	var f = _sim_const("FACTIONS")
	if f is Dictionary and not (f as Dictionary).is_empty():
		return f
	return _cat_const("FACTIONS", {})


func _role_ids(name: String) -> Array:
	var out: Array = []
	for src in [_sim_const(name), _cat_const(name)]:
		if src is Array:
			for id in src:
				if not out.has(String(id)):
					out.append(String(id))
	return out


func _catalog_factions() -> Array:
	var out: Array = []
	var types := _types()
	if types.is_empty():
		return out
	var facs = _factions_source()
	if facs is Dictionary and not (facs as Dictionary).is_empty():
		for name in (facs as Dictionary).keys():
			var ids: Array = []
			for id in facs[name]:
				if types.has(String(id)) and (not sim.has_method("tower_allowed") or sim.tower_allowed(String(id))):
					ids.append(String(id))
			if not ids.is_empty():
				out.append({"name": String(name), "ids": ids})
		if not out.is_empty():
			return out
	# Fallback: group known ids by HUD defaults, keep only those present.
	var seen := {}
	for grp in FACTION_DEFAULTS:
		var ids: Array = []
		for id in grp["ids"]:
			if types.has(id):
				ids.append(id)
				seen[id] = true
		if not ids.is_empty():
			out.append({"name": String(grp["name"]), "ids": ids})
	# Anything left over (unknown ids) becomes a trailing group.
	var leftovers: Array = []
	for id in types.keys():
		if not seen.has(String(id)):
			leftovers.append(String(id))
	if not leftovers.is_empty():
		out.append({"name": "Прочее", "ids": leftovers})
	return out


func _build_palette() -> void:
	for b in _faction_tabs:
		(b as Button).queue_free()
	_faction_tabs.clear()
	_factions = _catalog_factions()
	if _active_faction >= _factions.size():
		_active_faction = 0
	for i in range(_factions.size()):
		var tb := Button.new()
		tb.text = String(_factions[i]["name"])
		tb.toggle_mode = true
		tb.mouse_filter = Control.MOUSE_FILTER_STOP
		tb.add_theme_stylebox_override("normal", WorldTheme.tab_style(false, false))
		tb.add_theme_stylebox_override("hover", WorldTheme.tab_style(false, true))
		tb.add_theme_stylebox_override("pressed", WorldTheme.tab_style(true, false))
		tb.add_theme_stylebox_override("hover_pressed", WorldTheme.tab_style(true, false))
		tb.add_theme_stylebox_override("focus", WorldTheme.button_styles()["focus"])
		# S7 calm navigation: idle tabs are ink on the navy band (one dim
		# baseline), the active one alone wears the lit carved rail.
		tb.add_theme_color_override("font_color", C_MUTED.lightened(0.30))
		tb.add_theme_color_override("font_hover_color", C_PAPER)
		tb.add_theme_color_override("font_pressed_color", C_TURQ)
		tb.add_theme_font_size_override("font_size", 13)
		tb.pressed.connect(_select_faction.bind(i))
		add_child(tb)
		_faction_tabs.append(tb)
	# The active faction must LOOK active from the first frame: the caption
	# already names it, so the tab plate has to agree with the caption.
	for i in range(_faction_tabs.size()):
		if i == _active_faction:
			(_faction_tabs[i] as Button).button_pressed = true
	_rebuild_tower_buttons()


func _select_faction(idx: int) -> void:
	if idx < 0 or idx >= _factions.size():
		return
	_active_faction = idx
	for i in range(_faction_tabs.size()):
		(_faction_tabs[i] as Button).button_pressed = (i == idx)
	_rebuild_tower_buttons()
	_relayout()
	queue_redraw()


func _rebuild_tower_buttons() -> void:
	_reset_palette_drag()
	for d in _palette:
		(d["button"] as Button).queue_free()
	_palette.clear()
	if not _ok() or _factions.is_empty():
		return
	var types := _types()
	var ids: Array = _factions[_active_faction]["ids"]
	for id in ids:
		var sid := String(id)
		var info: Dictionary = types.get(sid, {})
		var b := Button.new()
		b.tooltip_text = String(info.get("description", ""))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(150, TOWER_BTN_H)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		# S6 card family: a gold hairline when buyable, a turquoise double line
		# when chosen, a silent dim plate when it is not affordable.
		b.add_theme_stylebox_override("normal", WorldTheme.card_style(false, true))
		b.add_theme_stylebox_override("hover", WorldTheme.card_style(false, true, true))
		b.add_theme_stylebox_override("pressed", WorldTheme.card_style(true, true))
		b.add_theme_stylebox_override("hover_pressed", WorldTheme.card_style(true, true))
		b.add_theme_stylebox_override("disabled", WorldTheme.card_style(false, false))
		b.add_theme_stylebox_override("focus", WorldTheme.button_styles()["focus"])
		var engraving := TextureRect.new()
		engraving.name = "Etching"
		engraving.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		engraving.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		engraving.texture = Spells.texture("tower/"+sid)
		engraving.mouse_filter = Control.MOUSE_FILTER_IGNORE
		engraving.modulate = Color(1,0.88,0.65,0.46)
		var gl := Label.new()
		gl.text = _type_glyph(sid)
		_ovf(gl, _font_head, 22, _role_color(sid))
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(gl)
		# Настоящая иконка вместо буквы — только для трёх карт Легиона и только
		# когда текстура действительно прочиталась: иначе остаётся глиф.
		var icon: TextureRect = null
		var icon_path := String(SHOP_ICONS.get(sid, ""))
		if icon_path != "":
			var tex := _shop_icon(icon_path)
			if tex != null:
				icon = TextureRect.new()
				icon.texture = tex
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				icon.mouse_filter = Control.MOUSE_FILTER_IGNORE   # клик и drag остаются у кнопки
				b.add_child(icon)
				gl.visible = false                                # глиф живёт как fallback
		b.add_child(engraving)
		var nl := Label.new()
		nl.text = String(info.get("name", sid))
		_ovf(nl, _font_body, 16, C_PAPER)
		nl.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.07, 0.95))
		nl.add_theme_constant_override("outline_size", 0)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(nl)
		var cl := Label.new()
		cl.text = "%d материи" % int(info.get("cost", 0))
		_ovf(cl, _font_mono, 13, C_MATTER)
		# a dark contour keeps the gold price readable on the carved tile
		cl.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.07, 0.95))
		cl.add_theme_constant_override("outline_size", 3)
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(cl)
		b.pressed.connect(_on_palette.bind(sid))
		b.gui_input.connect(_on_palette_gui.bind(sid, b))
		add_child(b)
		_palette.append({"id": sid, "button": b, "name_label": nl, "cost_label": cl, "glyph": gl, "icon": icon})


# ==========================================================================
# layout
# ==========================================================================
func _relayout() -> void:
	# The viewport (or a sized Control parent) is the authority, so early calls
	# (set_notice, dialogs, action panel) never land at (0,0) or off-screen.
	var target := get_viewport_rect().size
	var par := get_parent()
	if par is Control and (par as Control).size.x > 1.0:
		target = (par as Control).size
	_W = target.x
	_H = target.y
	if abs(size.x - _W) > 0.5 or abs(size.y - _H) > 0.5:
		size = Vector2(_W, _H)
	position = Vector2.ZERO
	var W := _W
	var H := _H
	_sync_board_size()

	# The fitted base view lives in the board band between the two KPI bars;
	# _clamp_view() then applies the user's bounded zoom/pan on top of it.
	var vp := _board_viewport()
	var avail_w := vp.size.x - 2.0 * PAD
	var avail_h := vp.size.y - 2.0 * PAD
	_base_cell = max(floor(min(avail_w / float(_bw), avail_h / float(_bh))), 8.0)
	var base_board := Vector2(_base_cell * _bw, _base_cell * _bh)
	_base_origin = vp.position + (vp.size - base_board) * 0.5
	_clamp_view()

	_place_topbar(W)
	_place_wave_strip(W)
	_place_palette(W, H)
	_place_overlays(W, H)
	queue_redraw()


func _place_wave_strip(W: float) -> void:
	# leave room on the left for the enemy glyph drawn in the strip
	var extra := 0.0
	if _btn_bag != null and _btn_bag.visible:
		extra += 86.0
	if _btn_mirror_axis != null and _btn_mirror_axis.visible:
		extra += 86.0
	_lbl_wave_preview.position = Vector2(PAD + 30.0, TOPBAR_H)
	_lbl_wave_preview.size = Vector2(maxf(10.0, W - 2.0 * PAD - 266.0 - extra), WAVE_STRIP_H)
	_btn_auto.position = Vector2(W - PAD - 110, TOPBAR_H + 2)
	_btn_roots.position = _btn_auto.position - Vector2(118, 0)
	var next_x: float = _btn_roots.position.x - 6.0
	if _btn_bag != null and _btn_bag.visible:
		_btn_bag.size = Vector2(80, 34)
		_btn_bag.position = Vector2(next_x - 80.0, TOPBAR_H + 2)
		next_x -= 86.0
	if _btn_mirror_axis != null and _btn_mirror_axis.visible:
		_btn_mirror_axis.size = Vector2(80, 34)
		_btn_mirror_axis.position = Vector2(next_x - 80.0, TOPBAR_H + 2)
		next_x -= 86.0


func _place_topbar(W: float) -> void:
	# right-aligned control buttons; reserve their band before the stat blocks
	var bh := 36.0
	var by := (TOPBAR_H - bh) / 2.0
	var specs := [
		[_btn_wave, 118.0], [_btn_speed, 48.0], [_btn_pause, 88.0 if W < 900 else 110.0], [_btn_mode, 106.0], [_btn_reset, 78.0], [_btn_menu, 72.0],
	]
	var gap := 5.0 if W < 1024 else 10.0
	var btn_total := gap * float(specs.size() - 1)
	for s in specs:
		btn_total += float(s[1])
	var buttons_left: float = W - PAD - btn_total
	var x := W - PAD
	for s in specs:
		var b: Button = s[0]
		var w: float = s[1]
		b.size = Vector2(w, bh)
		b.position = Vector2(x - w, by)
		x -= w + gap

	# --- stat blocks (two lines each; see the STAT_* contract above) ----------
	# Blocks are sized from the WIDEST text they can ever hold (five-digit
	# material, the highest integrity, the campaign goal, the longest phase
	# word), so live numbers can never clip a line between relayouts.
	var mark_right := PAD + 56.0          # S7: reserved band for the crest emblem
	var room := maxf(0.0, buttons_left - 10.0 - mark_right)
	var mat_w := _stat_block_w(_widest_mat_lines())
	var wave_w := _stat_block_w(_widest_wave_lines())
	var show_wave := room >= mat_w + STAT_GAP + wave_w
	var title_w := _title_w()

	# The wordmark is a luxury: it only keeps its place when both blocks still
	# fit beside it at full size. Otherwise health/material/wave win the width.
	var with_title := room - title_w - 10.0
	var show_title := title_w > 0.0 and with_title >= mat_w + STAT_GAP + wave_w
	_lbl_title.visible = show_title
	var chips_left := mark_right
	if show_title:
		_lbl_title.position = Vector2(mark_right, 0.0)
		_lbl_title.size = Vector2(title_w + 2.0, TOPBAR_H)
		chips_left = mark_right + title_w + 10.0

	# Two blocks side by side; the wave block degrades to hidden only when the
	# band is too narrow for both (below 960×540), never by silently clipping.
	var span := maxf(0.0, buttons_left - 10.0 - chips_left)
	_lbl_mat.position = Vector2(chips_left + STAT_PAD, STAT_Y)
	_lbl_mat.size = Vector2(maxf(24.0, mat_w - 2.0 * STAT_PAD), STAT_H)
	if show_wave:
		_lbl_wave.position = Vector2(chips_left + mat_w + STAT_GAP + STAT_PAD, STAT_Y)
		_lbl_wave.size = Vector2(maxf(24.0, wave_w - 2.0 * STAT_PAD), STAT_H)
		_lbl_wave.visible = true
	else:
		# tight band: health/resource line takes the remainder, wave chip hides
		_lbl_mat.size = Vector2(maxf(24.0, span - 2.0 * STAT_PAD), STAT_H)
		_lbl_wave.visible = false


## Width the topbar wordmark needs at its own font and size (0 when absent).
func _title_w() -> float:
	if _lbl_title == null or _font_head == null:
		return 0.0
	var fs: int = _lbl_title.get_theme_font_size("font_size")
	return _font_head.get_string_size(_lbl_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Width one stat block needs, chip plate included.
func _stat_block_w(lines: Array) -> float:
	var w := 0.0
	for line in lines:
		w = maxf(w, _font_mono.get_string_size(String(line), HORIZONTAL_ALIGNMENT_LEFT, -1, STAT_FONT).x)
	return w + 2.0 * STAT_PAD


## Widest material/integrity pair the bar must survive: 5-digit material (the
## documented cap) and the maximum integrity twice.
func _widest_mat_lines() -> Array:
	var cap := maxi(1, int(_sim_const("MAX_INTEGRITY", 20)))
	var digits := maxi(2, str(cap).length())
	var big := "9".repeat(digits)
	return ["МАТЕРИЯ " + "0".repeat(5), "ЦЕЛОСТНОСТЬ %s/%s" % [big, big]]


## Widest wave/phase pair: the campaign goal and the longest phase caption.
func _widest_wave_lines() -> Array:
	var goal := maxi(1, int(_sim_const("CAMPAIGN_WAVES", 50)))
	var wave := "ВОЛНА %d/%d" % [goal, goal]
	var phase := ""
	for ph in ["prep", "active", "win", "loss"]:
		var t := _phase_label(ph)
		if t.length() > phase.length():
			phase = t
	return [wave, phase]


func _place_palette(W: float, H: float) -> void:
	var y0 := H - PALETTE_H
	var span := W-2*PAD
	var n := _faction_tabs.size()
	if n>0:
		var tw := (span - (n-1)*4)/n
		for i in n:
			var tb: Button = _faction_tabs[i]
			tb.text = "Стихии" if tw < 150 and _factions[i]["name"] == "Элементалисты" else _factions[i]["name"]
			tb.add_theme_font_size_override("font_size",13 if tw<125 else 15)
			tb.position = Vector2(PAD+i*(tw+4),y0+9)
			tb.size = Vector2(tw,32)
	if _palette.is_empty():
		return
	var m := _palette.size()
	var gapp := 10.0
	var bw := floorf((span-gapp*(m-1))/m)
	var x := PAD
	var by := y0+49.0
	for d in _palette:
		var b: Button = d["button"]
		if d == _palette.back():
			bw = W-PAD-x
		b.size = Vector2(bw, TOWER_BTN_H)
		b.position = Vector2(x, by)
		var seal := b.get_node("Etching") as TextureRect
		seal.visible = bw>=290 and d.icon!=null
		seal.position = Vector2(bw-71,4)
		seal.size = Vector2(60,60)
		var gl: Label = d["glyph"]
		var nl: Label = d["name_label"]
		var cl: Label = d["cost_label"]
		var ic: TextureRect = d.get("icon", null)
		if ic != null:
			# Карта с иконкой: картинка 40×40 слева по центру по вертикали,
			# название и цена — колонкой справа, ни одна пара не пересекается
			# (высота карты 66 px: иконка 13..53, текст 9..36 и 37..57).
			ic.visible = true
			ic.size = Vector2(SHOP_ICON_PX, SHOP_ICON_PX)
			ic.position = Vector2(PAD, (TOWER_BTN_H - SHOP_ICON_PX) * 0.5)
			var tx: float = PAD + SHOP_ICON_PX + 8.0
			var tw: float = maxf(24.0, bw - tx - PAD)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			nl.size = Vector2(tw, TOWER_BTN_H * 0.40)
			nl.position = Vector2(tx, TOWER_BTN_H * 0.14)
			cl.size = Vector2(tw, TOWER_BTN_H * 0.30)
			cl.position = Vector2(tx, TOWER_BTN_H * 0.56)
			gl.visible = false
		else:
			gl.visible = true
			gl.size = Vector2(bw, TOWER_BTN_H * 0.40)
			gl.position = Vector2(0, 0)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nl.size = Vector2(bw, TOWER_BTN_H * 0.32)
			nl.position = Vector2(0, TOWER_BTN_H * 0.38)
			cl.size = Vector2(bw, TOWER_BTN_H * 0.28)
			cl.position = Vector2(0, TOWER_BTN_H * 0.70)
		x += bw + gapp


func _place_overlays(W: float, H: float) -> void:
	if _confirm_panel and _confirm_panel.visible:
		_center(_confirm_panel, W, H)
	if _end_panel and _end_panel.visible:
		_center(_end_panel, W, H)
	if _notice_panel and _notice_panel.visible:
		_notice_panel.reset_size()
		_notice_panel.position = Vector2((W - _notice_panel.size.x) / 2.0, TOPBAR_H + WAVE_STRIP_H + 8.0)
	_position_action_panel()
	if _desc_panel and _desc_panel.visible:
		_position_palette_desc()


func _center(node: Control, W: float, H: float) -> void:
	node.reset_size()
	node.position = Vector2((W - node.size.x) / 2.0, (H - node.size.y) / 2.0)


func _sync_board_size() -> void:
	if _ok():
		_bw = int(sim.WIDTH)
		_bh = int(sim.HEIGHT)


# ==========================================================================
# board view (M4 §3.2): bounded zoom / pan / reset
# ==========================================================================
## The band the board may occupy: below the KPI bars, above the build palette.
## The board is clipped to this band (drawn under the opaque bars), so a
## zoomed/panned board never intrudes on the fixed HUD.
func _board_viewport() -> Rect2:
	return Rect2(0, TOPBAR_H + WAVE_STRIP_H, _W, maxf(0.0, _H - TOPBAR_H - WAVE_STRIP_H - PALETTE_H))


## Recompute _cell/_origin/_board from the fitted base + the user's zoom/pan,
## clamping the board so it always covers the band when zoomed and stays centred
## when it fits (camera bounded by the map, §3.2).
func _fit_inspector_view() -> void:
	if is_inside_tree() and is_equal_approx(_view_zoom,1.0):
		_clamp_view()
		queue_redraw()

func _clamp_view() -> void:
	var vp := _board_viewport()
	_cell = maxf(8.0, _base_cell * _view_zoom)
	if _action_panel and _action_panel.visible and not _panel_dragged and is_equal_approx(_view_zoom,1.0):
		# Leave room for the painted canopy and portal beyond the last cell.
		var margin := _base_cell*0.62
		vp.position.x += margin
		vp.size.x -= _action_panel.size.x+PAD+2*margin
		_cell = clampf((vp.size.x-2*PAD)/maxi(1,_bw),8.0,_cell)
	var bs := Vector2(_cell * _bw, _cell * _bh)
	var o := _base_origin + _view_pan
	if bs.x <= vp.size.x:
		o.x = vp.position.x + (vp.size.x - bs.x) * 0.5
	else:
		o.x = clampf(o.x, vp.end.x - bs.x, vp.position.x)
	if bs.y <= vp.size.y:
		o.y = vp.position.y + (vp.size.y - bs.y) * 0.5
	else:
		o.y = clampf(o.y, vp.end.y - bs.y, vp.position.y)
	_origin = o
	_view_pan = _origin - _base_origin
	_board = Rect2(_origin, bs)


## Zoom about a screen pivot, keeping the world point under it fixed.
func _zoom_at(pivot: Vector2, factor: float) -> void:
	var world := (pivot - _origin) / maxf(1.0, _cell)
	var nz: float = clampf(_view_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(nz, _view_zoom):
		return
	_view_zoom = nz
	_cell = maxf(8.0, _base_cell * _view_zoom)
	_origin = pivot - world * _cell
	_view_pan = _origin - _base_origin
	_clamp_view()
	queue_redraw()


func _pan_by(delta: Vector2) -> void:
	_view_pan += -delta if _settings_store.get_bool("controls", "invert_pan") else delta
	_clamp_view()
	queue_redraw()


## Reset the camera to the fitted, centred view (button / empty-space action).
func _reset_view() -> void:
	_view_zoom = 1.0
	_view_pan = Vector2.ZERO
	_clamp_view()
	position_action_panel_and_enemy()
	queue_redraw()


func position_action_panel_and_enemy() -> void:
	if _action_panel and _action_panel.visible:
		_position_action_panel()
	_update_enemy_panel()


# ==========================================================================
# coordinate helpers
# ==========================================================================
func _cell_center(c: Vector2i) -> Vector2:
	return _origin + Placement.point(c) * _cell


func _w2s(v: Vector2) -> Vector2:
	return _origin + v * _cell


func _pos_to_cell(p: Vector2) -> Vector2i:
	var world := (p - _origin) / _cell
	if not _ok() or not sim.has_method("route_cells"):
		return Vector2i(world.floor())
	var key := Placement.key(world)
	var best := Placement.RADIUS
	for c in sim.towers:
		var delta := world - Placement.point(c)
		var dist := delta.length()
		if _build_type == "" and not _drag_on:
			dist = minf(dist,(delta+Vector2(0,0.48*Placement.ART_SCALE)).length())
		if dist < best:
			best = dist
			key = c
	return key


func _in_board(c: Vector2i) -> bool:
	return Rect2(0,0,_bw,_bh).has_point(Placement.point(c))


func _tower_at(c: Vector2i) -> Dictionary:
	if not _ok():
		return {}
	return sim.towers.get(c, {})


# ==========================================================================
# enemy inspection (M4 §11.1): tap an enemy in neutral mode for type + statuses
# ==========================================================================
## The enemy nearest the screen point `p`, within a touch-friendly radius.
func _enemy_at(p: Vector2) -> Dictionary:
	if not _ok():
		return {}
	var best: Dictionary = {}
	var best_d: float = maxf(24.0, _cell * 0.6)
	for e in sim.enemies:
		var ep := _w2s(_enemy_draw_pos(e))
		var d := ep.distance_to(p)
		if d <= best_d:
			best_d = d
			best = e
	return best


func _find_enemy(id: int) -> Dictionary:
	if not _ok() or id < 0:
		return {}
	for e in sim.enemies:
		if int(e.get("id", -1)) == id:
			return e
	return {}


func _chaos_name(kind: String) -> String:
	var key := "enemy.name." + kind
	var tr := L10n.t(key)
	if tr != key:
		return tr
	for row in CHAOS_TYPES:
		if String(row[0]) == kind:
			return String(row[1])
	return kind


func _chaos_desc(kind: String) -> String:
	var key := "enemy.desc." + kind
	var tr := L10n.t(key)
	if tr != key:
		return tr
	for row in CHAOS_TYPES:
		if String(row[0]) == kind:
			return String(row[2])
	return ""


func _enemy_text(e: Dictionary) -> String:
	var lines: Array[String] = []
	if e.has("warden"):
		lines.append(String(e.warden))
		lines.append("Победа +2 к целостности · Прорыв −4")
	else:
		lines.append(_chaos_name(String(e.get("kind", "normal"))))
	if e.get("merge_count",1)>1:
		lines.append("В одном теле — %d. Здоровье и награда сложены." % e.merge_count)
		if e.get("merge_waves",[]).size()>1:
			var nums := PackedStringArray()
			for num in e.merge_waves:
				nums.append(str(num))
			lines.append("Волны " + ", ".join(nums))
	var hp: float = float(e.get("hp", 0.0))
	var mhp: float = maxf(1.0, float(e.get("max_hp", 1.0)))
	lines.append("Здоровье: %d / %d" % [int(round(hp)), int(round(mhp))])
	var st: Array[String] = []
	if float(e.get("poison", 0.0)) > 0.0:
		st.append("отравление %.1f с" % float(e.get("poison", 0.0)))
	if float(e.get("slow", 0.0)) > 0.0:
		st.append("замедление %d%%" % int(round(float(e.get("slow", 0.0)) * 100.0)))
	if _ok() and sim.has_method("enemy_position"):
		for tag in _enemy_marks(e):
			if tag not in ["poison","slow","crown"]:
				st.append(_statuses.NAMES[_statuses.KINDS.find(tag)].to_lower())
	elif float(e.get("speed_mult", 1.0)) > 1.001:
		st.append("ускорение")
	lines.append("Статусы: " + ("нет" if st.is_empty() else ", ".join(st)))
	return "\n".join(lines)


## Show the info panel for `e`, keeping its live id so statuses stay current.
func _inspect_enemy(e: Dictionary) -> void:
	_enemy_id = int(e.get("id", -1))
	_selected = Vector2i(-1, -1)
	if _action_panel:
		_action_panel.visible = false
	_update_enemy_panel()
	queue_redraw()


func _update_enemy_panel() -> void:
	if not _enemy_panel:
		return
	var e := _find_enemy(_enemy_id)
	if e.is_empty() or _active_modal() != MODAL_NONE:
		_enemy_panel.visible = false
		return
	_lbl_enemy.text = _enemy_text(e)
	_enemy_panel.visible = true
	_position_enemy_panel(e)


func _position_enemy_panel(e: Dictionary) -> void:
	_enemy_panel.reset_size()
	var p := _w2s(_enemy_draw_pos(e))
	var pw := _enemy_panel.size.x
	var ph := _enemy_panel.size.y
	var x := p.x + _cell * 0.6
	if x + pw > _W - PAD:
		x = p.x - pw - _cell * 0.6
	x = clampf(x, PAD, maxf(PAD, _W - pw - PAD))
	var vp := _board_viewport()
	var y := clampf(p.y - ph * 0.5, vp.position.y + 2.0, _H - PALETTE_H - ph - 2.0)
	_enemy_panel.position = Vector2(x, y)


# ==========================================================================
# input
# ==========================================================================
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_board_gesture()
		_reset_palette_drag()
		_panel_drag_active = false
		if _supply_mode != "":
			_cancel_supply_mode(true)
			set_notice("Выбор припаса отменён")
		_axis_mode = false
		_axis_pending_a = null


func _reset_board_gesture() -> void:
	_drag_active = false
	_drag_moved = false
	_touches.clear()
	_pinch_active = false
	_pinch_dist = -1.0


func _camera_locked() -> bool:
	return _pal_drag_pressed or _drag_on or _supply_mode != "" or _axis_mode or _bag_open

func _gui_input(event: InputEvent) -> void:
	if _pal_drag_pressed:
		return  # A second finger must not start a pan, pinch or board tap.
	if event is InputEventMouseButton:
		_on_mouse_button(event)
		return
	if event is InputEventMouseMotion:
		_on_mouse_motion(event)
		return
	if event is InputEventScreenTouch:
		_on_screen_touch(event)
		return
	if event is InputEventScreenDrag:
		_on_screen_drag(event)
		return


## Mouse + emulated touch (pointing/emulate_mouse_from_touch=true): a press
## that does not travel beyond TAP_SLOP is a tap; further travel pans the board.
func _on_mouse_button(e: InputEventMouseButton) -> void:
	if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
		if not _camera_locked():
			_zoom_at(e.position, _settings_store.get_float("controls", "zoom_step"))
		return
	if e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
		if not _camera_locked():
			_zoom_at(e.position, 1.0 / _settings_store.get_float("controls", "zoom_step"))
		return
	if _pinch_active:
		return   # two fingers own the view; ignore the emulated mouse stream
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_suppress_tap = false
			_drag_active = true
			_drag_button = e.button_index
			_drag_moved = false
			_drag_start = e.position
			_pointer = e.position
		else:
			var was_left: bool = _drag_active and _drag_button == MOUSE_BUTTON_LEFT
			_drag_active = false
			if was_left and not e.canceled and not _drag_moved and not _suppress_tap:
				_handle_tap(e.position)
		return
	if e.button_index == MOUSE_BUTTON_MIDDLE or e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			_drag_active = true
			_drag_button = e.button_index
			_drag_moved = false
			_drag_start = e.position
		else:
			_drag_active = false


func _on_mouse_motion(e: InputEventMouseMotion) -> void:
	_pointer = e.position
	_update_hover(e.position)
	if _pinch_active:
		return
	if _drag_active:
		if not _drag_moved and e.position.distance_to(_drag_start) <= TAP_SLOP:
			return
		_drag_moved = true
		if _camera_locked():
			return
		if _board_viewport().has_point(_drag_start):
			_pan_by(e.relative)


func _on_screen_touch(e: InputEventScreenTouch) -> void:
	if _camera_locked():
		_touches.erase(e.index)
		if _touches.size() < 2:
			_pinch_active = false
			_pinch_dist = -1.0
		return
	if e.pressed and not e.canceled:
		if not _board_viewport().has_point(e.position):
			return
		_touches[e.index] = e.position
		if _touches.size() >= 2:
			_pinch_active = true
			_pinch_dist = _two_dist()
			_drag_active = false
			_suppress_tap = true
	else:
		_touches.erase(e.index)
		if _touches.size() < 2:
			_pinch_active = false
			_pinch_dist = -1.0


## Touch drags: a single finger is delivered through the emulated mouse stream
## (panning), so only a two-finger pinch is handled here — this keeps a device
## from panning twice for one finger and keeps pinch and tap from fighting.
func _on_screen_drag(e: InputEventScreenDrag) -> void:
	if _camera_locked():
		return
	if _touches.has(e.index):
		_touches[e.index] = e.position
	if _touches.size() < 2:
		return
	var d := _two_dist()
	if _pinch_dist > 0.0 and d > 0.0:
		_zoom_at(_two_mid(), d / _pinch_dist)
	_pinch_dist = d
	_pinch_active = true


func _two_dist() -> float:
	var keys: Array = _touches.keys()
	if keys.size() < 2:
		return -1.0
	return (_touches[keys[0]] as Vector2).distance_to(_touches[keys[1]] as Vector2)


func _two_mid() -> Vector2:
	var keys: Array = _touches.keys()
	if keys.size() < 2:
		return _pointer
	return ((_touches[keys[0]] as Vector2) + (_touches[keys[1]] as Vector2)) * 0.5


func _update_hover(p: Vector2) -> void:
	var c := _pos_to_cell(p)
	if c != _hover:
		_hover = c
		# live link feedback while choosing a host
		if _attach_src.x >= 0 and _in_board(c):
			var err := String(sim.attach_error(_attach_src, c))
			if err == "" and _tower_at(c).size() > 0:
				set_notice("Соединение возможно — нажмите на башню-носитель")
		queue_redraw()


func _handle_tap(p: Vector2) -> void:
	var m := _active_modal()
	if m == MODAL_PAUSE and _mobile and _board_viewport().has_point(p):
		_toggle_pause()
		return
	if m != MODAL_NONE:
		# confirm / end / pause own the input; their own Buttons handle clicks
		return
	if _bag_panel != null and _bag_panel.visible and _bag_panel.get_rect().has_point(p):
		return
	if _axis_mode:
		_handle_axis_tap(p)
		return
	if _supply_mode != "":
		_handle_supply_tap(p)
		return
	if _lbl_wave_preview.visible and _lbl_wave_preview.get_rect().has_point(p):
		set_notice(_forecast_detail)
		return
	var c := _pos_to_cell(p)
	if _attach_src.x >= 0:
		if _in_board(c):
			_confirm_attach(c)
		return
	if _in_board(c) and _tower_at(c).size() > 0:
		_select(c)
		return
	if _build_type != "":
		if _in_board(c):
			_do_build(c)
		return
	# neutral mode: a tap on an enemy shows its type + statuses; it never blocks
	# building (that branch is handled above while a build type is selected).
	var e := _enemy_at(p)
	if not e.is_empty():
		_inspect_enemy(e)
		return
	_clear_selection()


# ==========================================================================
# actions (all via sim API)
# ==========================================================================
func _on_palette(id: String) -> void:
	# A drag that ended over the board also fires this button's `pressed`
	# signal; swallow it so a single gesture never buys twice (1.0.1).
	if _suppress_palette_tap:
		_suppress_palette_tap = false
		return
	if _build_type == id:
		_build_type = ""
		_hide_palette_desc()
	else:
		_build_type = id
		if _mobile:
			_hover = Vector2i(-1,-1)
		_clear_selection()
		_show_palette_desc(id)
		if _ok():
			var info: Dictionary = _types().get(id, {})
			set_notice("Выбрано: %s (%d материи). Перетащите на поле или выберите свободное место." % [String(info.get("name", id)), int(info.get("cost", 0))])
	queue_redraw()


# ==========================================================================
# 1.0.1 — palette pre-purchase description (touch, not hover)
# ==========================================================================
func _describe(id: String) -> String:
	var types := _types()
	var info: Dictionary = types.get(id, {})
	var lines: Array[String] = []
	lines.append("%s · %d материи" % [String(info.get("name", id)), int(info.get("cost", 0))])
	var role := _role_of(id)
	if role != "":
		lines.append("Роль: %s" % role)
	var desc := String(info.get("description", ""))
	if desc != "":
		lines.append(desc)
	if Talents.DATA.has(id):
		lines.append("%s · %s" % [Talents.DATA[id][0],Talents.hint(id)])
	else:
		lines.append("Перетащите на поле или выберите свободное место.")
	return "\n".join(lines)


func _show_palette_desc(id: String) -> void:
	if not _desc_panel or not _lbl_desc:
		return
	var txt := _describe(id)
	if _lbl_desc.text != txt:
		_lbl_desc.text = txt
		_desc_panel.reset_size()
	_desc_panel.visible = _active_modal() == MODAL_NONE
	_position_palette_desc()


func _hide_palette_desc() -> void:
	if _desc_panel:
		_desc_panel.visible = false


## Place the description just above the palette bar, inside the board band and
## clear of the top bar (so it never runs under a fixed element).
func _position_palette_desc() -> void:
	if not _desc_panel or not _desc_panel.visible:
		return
	_desc_panel.reset_size()
	var pw := _desc_panel.size.x
	var ph := _desc_panel.size.y
	var x: float = clampf(PAD, PAD, maxf(PAD, _W - pw - PAD))
	var y: float = _H - PALETTE_H - ph - 8.0
	var band_top := TOPBAR_H + WAVE_STRIP_H
	y = clampf(y, band_top + PAD, maxf(band_top + PAD, _H - PALETTE_H - ph - 4.0))
	_desc_panel.position = Vector2(x, y)


func _do_build(c: Vector2i, id: String = "") -> void:
	if not _ok():
		return
	# `id` lets a drag & drop place a specific type without disturbing the
	# current palette selection (1.0.1); a plain tap passes nothing.
	var bid := id if id != "" else _build_type
	if bid == "":
		return
	var ok: bool = sim.build(c, bid)
	if ok:
		set_notice("Построено: %s" % _type_name(bid))
		_sfx("tower_build")
		# Touch has no resting pointer. Clear the floating preview after
		# success, but keep the selection on a rejected spot for retry.
		if _mobile and id.is_empty():
			_build_type = ""
			_hover = Vector2i(-1,-1)
			_hide_palette_desc()
	else:
		set_notice(_build_message(c, bid))
		_sfx("ui_error")
	refresh()


func _build_message(c: Vector2i, id: String) -> String:
	# New sim exposes build_error(cell,id); M1 sim only has last_error.
	if sim.has_method("build_error"):
		var e := String(sim.build_error(c, id))
		if e != "":
			return e
	var le := String(sim.last_error)
	return le if le != "" else "Нельзя построить здесь"


# ==========================================================================
# 1.0.1 — real drag & drop: palette -> board
# ==========================================================================
## Palette buttons forward their input here. A press that travels past TAP_SLOP
## starts a drag (never a board pan — the button owns the gesture), a release
## over a valid cell builds once, and every ending path clears the drag state so
## no incomplete gesture is ever left dangling.
func _on_palette_gui(ev: InputEvent, sid: String, btn: Button) -> void:
	# Godot sends an emulated mouse event *before* the first finger's event,
	# but none for other fingers. Use the captured touch stream for every card.
	var touch := ev is InputEventScreenTouch or ev is InputEventScreenDrag
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
		btn.accept_event()
		return
	var motion := ev is InputEventScreenDrag or ev is InputEventMouseMotion
	if not motion and not touch and not (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	var index: int = ev.index if touch else -1
	if _pal_drag_pressed and _pal_touch_index != index:
		btn.accept_event()
		return
	if touch:
		btn.accept_event()
	if btn.disabled or _palette_blocked() or ev.is_canceled():
		_reset_palette_drag()
		btn.accept_event()
		return
	var p := _pal_gui_pos(btn, ev.position)
	if motion:
		if _pal_drag_pressed:
			_move_palette_drag(p, sid)
			if _drag_on:
				btn.accept_event()
	elif ev.pressed:
		_reset_board_gesture()
		_pal_drag_pressed = true
		_pal_touch_index = index
		_suppress_palette_tap = false
		_pdrag_start = p
		_drag_pos = p
	elif _pal_drag_pressed:
		_move_palette_drag(p, sid)  # a quick swipe may only deliver press and release
		if _drag_on:
			_end_palette_drag()
			btn.accept_event()
		else:
			_reset_palette_drag()
			if touch and btn.get_rect().has_point(p):
				_on_palette(sid)


func _palette_blocked() -> bool:
	return _active_modal() != MODAL_NONE or _menu_overlay.visible or _onboarding.visible or (_expedition_overlay != null and _expedition_overlay.visible) or _bag_open or _supply_mode != "" or _axis_mode


func _reset_palette_drag() -> void:
	_pal_drag_pressed = false
	_pal_touch_index = -1
	_drag_on = false
	_drag_type = ""
	_drag_cell = Vector2i(-1, -1)
	queue_redraw()


func _move_palette_drag(p: Vector2, sid: String) -> void:
	_drag_pos = p
	_pointer = p
	if not _drag_on and p.distance_to(_pdrag_start) > TAP_SLOP:
		_drag_on = true
		_drag_type = sid
		_build_type = ""
		_hide_palette_desc()
		# Closing an inspector at fit would move and rescale the field
		# underneath the finger. Leave it open for this one-shot gesture.
		if not _action_panel.visible or not is_equal_approx(_view_zoom, 1.0):
			_clear_selection()
		set_notice("Перетащите «%s» на свободное место" % _type_name(sid))
	if _drag_on:
		var covered := _action_panel.visible and _action_panel.get_rect().has_point(p)
		_drag_cell = _pos_to_cell(p) if not covered and _board_viewport().has_point(p) else Vector2i(-1, -1)
		queue_redraw()


## Map a palette button's LOCAL event position into HUD space (the button owns
## the pointer while pressed, so its local coords stay valid off its rect).
func _pal_gui_pos(btn: Button, local: Vector2) -> Vector2:
	return btn.get_global_position() + local - get_global_position()


## Finish a drag: build on a free cell, select an occupied one, otherwise cancel.
func _end_palette_drag() -> void:
	var dropped := _drag_type
	var cell := _drag_cell
	var on_board := _in_board(cell) and dropped != ""
	# Only the real mouse can trigger Button.pressed at the end of a drag.
	_suppress_palette_tap = _pal_touch_index < 0
	_reset_palette_drag()
	if not on_board:
		set_notice("Перетаскивание отменено")
		queue_redraw()
		return
	if _ok() and _tower_at(cell).size() > 0:
		_select(cell)
		return
	_do_build(cell, dropped)
	queue_redraw()


func _select(c: Vector2i) -> void:
	_selected = c
	_build_type = ""
	_enemy_id = -1
	_panel_dragged = false      # a fresh selection starts at the auto position
	_panel_drag_active = false
	if _enemy_panel:
		_enemy_panel.visible = false
	_update_action_panel()
	queue_redraw()


func _clear_selection() -> void:
	_selected = Vector2i(-1, -1)
	_attach_src = Vector2i(-1, -1)
	_enemy_id = -1
	_panel_dragged = false
	_panel_drag_active = false
	if _action_panel:
		_action_panel.visible = false
	if _enemy_panel:
		_enemy_panel.visible = false
	queue_redraw()


func _do_upgrade() -> void:
	if not _ok() or _selected.x < 0:
		return
	if sim.upgrade(_selected):
		set_notice("Улучшено до ур. %d" % int(sim.towers.get(_selected, {}).get("level", 1)))
		_sfx("tower_upgrade")
	else:
		set_notice(String(sim.last_error) if String(sim.last_error) != "" else "Улучшение недоступно")
		_sfx("ui_error")
	_update_action_panel()
	queue_redraw()


# ------------------------------------------------- per-stat upgrade tracks (1.1)
## The sim's independent upgrade rows for a cell, or {} when the sim predates the
## 1.1 contract (no upgrade_tracks) — the HUD then keeps its single group button.
func _upgrade_rows(s) -> Dictionary:
	if s == null or not is_instance_valid(s) or not s.has_method("upgrade_tracks"):
		return {}
	var rows = s.upgrade_tracks(_selected)
	if rows is Dictionary:
		return rows
	return {}


## One per-stat row's caption: effect, current level, the value the row has and the
## one a purchase grants, then the price or the threshold. Every number comes from
## the sim's row (current/next/unit): the HUD never recomputes a formula, so the
## forecast cannot drift from the fight. A row without those fields keeps the old
## caption, and at the row maximum the sim omits `next`, so no arrow is drawn.
func _stat_row_text(st: String, row: Dictionary) -> String:
	var label := _stat_label(st)
	var lvl: int = int(row.get("level", 1))
	var target: int = int(row.get("target", 0))
	var cost: int = int(row.get("cost", -1))
	var head := "%s · ур. %d/%d" % [label, lvl, target] if target > 0 else "%s · ур. %d" % [label, lvl]
	var preview := _stat_preview_text(row)
	if preview != "":
		head += " · " + preview
	if cost < 0:
		return head + " · порог достигнут"
	return head + " · %d" % cost


## «4 → 6 урона» — the magnitude the row has and the one the next level grants, in
## the unit the sim reported. No current/next means the mechanic has no honest
## number here (a beam's interval, an aura strength), so nothing is printed; at the
## maximum only the current value remains, without an arrow.
func _stat_preview_text(row: Dictionary) -> String:
	var cur = row.get("current")
	if typeof(cur) != TYPE_INT and typeof(cur) != TYPE_FLOAT:
		return ""
	var unit := _stat_unit_caption(String(row.get("unit", "")))
	var text := _stat_value_text(float(cur))
	var nxt = row.get("next")
	if typeof(nxt) == TYPE_INT or typeof(nxt) == TYPE_FLOAT:
		text += " → " + _stat_value_text(float(nxt))
	return text + unit


## Russian suffix for the sim's unit, so «4 → 6 урона» reads as a quantity and not
## as a bare unit label. Unknown units stay as given — never silently dropped.
func _stat_unit_caption(unit: String) -> String:
	match unit:
		"":
			return ""
		"урон":
			return " урона"
	return " " + unit


## A row magnitude for the button caption: integers without a fraction, otherwise
## up to two decimals with a Russian comma and no trailing zeros (4 → 6, 2,5 → 2,88).
func _stat_value_text(v: float) -> String:
	var rounded := roundf(v)
	if absf(v - rounded) < 0.0005:
		return str(int(rounded))
	var s := "%.2f" % v
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", ",")


## True when the live sim role list (not a hard-coded 1.0.1 one) calls this id a
## modifier — so a newly-promoted modifier (fire/electric, 1.1) is recognised and
## the connection controls are never shown for a non-modifier.
func _is_modifier(id: String) -> bool:
	return _role_ids("MODIFIERS").has(id)


## One link's caption, wrapped at a word boundary when it would not fit a readable
## panel line. The continuation line does NOT repeat the «Связь» prefix, so the
## panel still shows exactly one link row (the effect is wrapped, never cloned).
func _link_row_lines(mid: String, eff: String) -> Array[String]:
	var prefix := "Связь «%s»: " % _type_name(mid)
	var out: Array[String] = []
	var rest := eff
	while prefix.length() + rest.length() > LINK_LINE_MAX:
		var cut := rest.rfind(" ", LINK_LINE_MAX - prefix.length())
		if cut <= 0:
			break
		out.append(prefix + rest.substr(0, cut))
		rest = rest.substr(cut + 1).strip_edges()
		prefix = ""
	if rest != "":
		out.append(prefix + rest)
	return out


## What a CONNECTED modifier adds to its host, in one short Russian row. Wording
## follows the live mechanics of scripts/m2/tower_effects.gd: on-hit statuses
## (poison pool with a rate-limited burst on an already poisoned target, frost mark
## consumed by the next hit, burning, charge, curse), the expander's range bonus and
## the link's damage transfer. Deliberately no numbers — the tuning is an experiment
## (docs/planning/merge.md §Границы) — and no copy of the catalogue blurb, so the
## host panel never repeats itself.
func _mod_bonus_text(id: String) -> String:
	match id:
		"poison":
			return "повторные удары по отравленной цели дают доп. урон с ограничением частоты"
		"cold":
			return "обморожение усиливает следующее попадание"
		"expander":
			return "радиус атаки увеличен"
		"fire":
			return "попадания поджигают цель"
		"electric":
			return "попадания заряжают цель"
		"curse":
			return "проклятие повторяет часть урона через секунду"
		"link":
			return "часть урона переходит другим врагам"
	return ""


## Tallest size the action panel may take inside the play band (below the KPI
## bars, above the palette). The top PAD is not reserved: _position_action_panel
## already starts the panel below the top bar, so the panel may use the full
## distance down to the palette edge. Used by _fit_action_panel().
func _action_panel_band_height() -> float:
	return _H - PALETTE_H - PAD - (TOPBAR_H + WAVE_STRIP_H)


## Keep the action panel inside the play band. On a tall screen the middle block
## shows in full; on a short one (960×540) it is capped and scrolls, so the
## pinned footer and the connection controls stay reachable instead of the panel
## sliding off the top edge. Presentation only — never the sim.
func _fit_action_panel() -> void:
	if not _action_panel or not _scroll_body:
		return
	var vbox := _scroll_body.get_parent() as VBoxContainer
	var body := _scroll_body.get_child(0) as Control
	if vbox == null or body == null:
		return
	var max_h := _action_panel_band_height()
	var sep := float(vbox.get_theme_constant("separation"))
	var frame := float(_action_panel.get_theme_stylebox("panel").get_minimum_size().y)
	# Fixed rows: the header (title + drag handle) and the pinned footer. Only the
	# middle block gives way, so the controls that decide the match never move.
	var fixed := 0.0
	var fixed_gaps := 0
	for c in vbox.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible or ctl == _scroll_body:
			continue
		fixed += ctl.get_combined_minimum_size().y
		fixed_gaps += 1
	var budget := max_h - frame - fixed - sep * float(fixed_gaps)
	# Natural height of the middle block: info text + stat rows + priority + recipe.
	var body_sep := sep
	if body is VBoxContainer:
		body_sep = float((body as VBoxContainer).get_theme_constant("separation"))
	var natural := 0.0
	var body_rows := 0
	for c in body.get_children():
		var bctl := c as Control
		if bctl == null or not bctl.visible:
			continue
		natural += bctl.get_combined_minimum_size().y
		body_rows += 1
	natural += body_sep * float(maxi(body_rows - 1, 0))
	# AUTO leaves the block at its natural height; the custom minimum is what turns
	# it into a scroll area when the play band is too short for it.
	_scroll_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll_body.custom_minimum_size.y = minf(natural, maxf(24.0, budget))
	_action_panel.reset_size()


func _learn_talent() -> void:
	if not _ok() or not sim.towers.has(_selected):
		return
	if sim.learn_talent(_selected):
		_sfx("tower_upgrade")
		set_notice("Открыто · " + Talents.DATA[sim.towers[_selected].id][0])
	else:
		set_notice(sim.last_error)
	refresh()


func _do_upgrade_stat(st: String) -> void:
	if not _ok() or _selected.x < 0 or not sim.has_method("upgrade_stat"):
		return
	if bool(sim.upgrade_stat(_selected, st)):
		var row: Dictionary = _upgrade_rows(sim).get(st, {})
		set_notice("%s: ур. %d" % [_stat_label(st), int(row.get("level", 1))])
		_sfx("tower_upgrade")
	else:
		var le := String(sim.last_error)
		set_notice(le if le != "" else "Улучшение недоступно")
		_sfx("ui_error")
	_update_action_panel()
	queue_redraw()


func _do_sell() -> void:
	if not _ok() or _selected.x < 0:
		return
	var refund: int = sim.sell_value(_selected)
	if sim.sell(_selected):
		set_notice("Продано, возвращено %d материи" % refund)
		_sfx("tower_sell")
		_clear_selection()
	else:
		set_notice(String(sim.last_error))
		_sfx("ui_error")
	queue_redraw()


func _start_attach() -> void:
	if not _ok() or _selected.x < 0:
		return
	_attach_src = _selected
	_action_panel.visible = false
	set_notice("Соединение: выберите башню-носитель")
	queue_redraw()


func _confirm_attach(host: Vector2i) -> void:
	if not _ok():
		_clear_selection()
		return
	if _tower_at(host).is_empty():
		set_notice("Нужна башня-носитель")
		return
	var src := _attach_src
	var err := String(sim.attach_error(src, host))
	if err != "":
		set_notice("Нельзя соединить: " + err)
		_attach_src = Vector2i(-1, -1)
		queue_redraw()
		return
	if sim.attach(src, host):
		set_notice("Соединено: %s → %s" % [_type_name(_tower_at(src).get("id", "")), _type_name(_tower_at(host).get("id", ""))])
		_sfx("link_connect")
		_selected = host
	else:
		set_notice(String(sim.last_error) if String(sim.last_error) != "" else "Соединение невозможно")
	_attach_src = Vector2i(-1, -1)
	_update_action_panel()
	queue_redraw()


func _do_detach() -> void:
	if not _ok() or _selected.x < 0:
		return
	if sim.detach(_selected):
		set_notice("Соединение удалено")
	else:
		set_notice(String(sim.last_error))
	_update_action_panel()
	queue_redraw()


## M6: cycle the selected tower's target priority through the four modes.
func _cycle_priority() -> void:
	if not _ok() or _selected.x < 0:
		return
	if not (sim.has_method("set_target_priority") and sim.has_method("target_priority")):
		return
	var next_mode: int = (int(sim.target_priority(_selected)) + 1) % 4
	if bool(sim.set_target_priority(_selected, next_mode)):
		set_notice("Приоритет: %s" % _priority_name(next_mode))
	_sfx("ui_click")
	_update_action_panel()
	queue_redraw()


## Russian name of a priority mode id (falls back to the mode number).
func _priority_name(mode: int) -> String:
	# The four names are stable (GDD §9.3 / sim.TARGET_PRIORITIES); prefer the sim's
	# own table when readable, otherwise the fixed Russian labels.
	if sim != null:
		var prios: Variant = sim.get("TARGET_PRIORITIES") if sim.get("TARGET_PRIORITIES") != null else []
		if prios is Array and mode >= 0 and mode < (prios as Array).size() and ((prios as Array)[mode] is Dictionary):
			return String((prios as Array)[mode].get("name", str(mode)))
	return ["Ближайший к Иггдрасилю", "Первый вошедший", "Минимальное здоровье", "Максимальное здоровье"][clampi(mode, 0, 3)]


func _do_toggle_recipe() -> void:
	if not _ok() or _selected.x < 0:
		return
	if not sim.has_method("toggle_recipe"):
		set_notice("Рецепты недоступны")
		return
	if sim.toggle_recipe(_selected):
		set_notice("Рецепт «%s» активирован" % _recipe_name())
		_sfx("recipe_activate")
	else:
		var le := String(sim.last_error)
		set_notice(le if le != "" else "Рецепт «%s» отключён" % _recipe_name())
	_update_action_panel()
	queue_redraw()


func _toggle_pause() -> void:
	if not _ok():
		return
	sim.paused = not sim.paused
	_sfx("ui_click")
	_update_action_panel()
	queue_redraw()


func _toggle_speed() -> void:
	if not _ok():
		return
	sim.set_speed(2 if int(sim.speed) == 1 else 1)
	_sfx("ui_click")
	queue_redraw()


## M6: switch game mode (campaign ↔ endless) via a fresh run on the current map.
func _cycle_mode() -> void:
	if not _ok():
		return
	if expedition_session:
		set_notice("Режим экспедиции нельзя сменить на обычную партию")
		return
	var next := "endless" if _sim_mode() == "campaign" else "campaign"
	# Only allowed in preparation or after a finished run — never mid-wave, so the
	# mid-wave checkpoint is not silently discarded under the player.
	if String(sim.phase) != "prep" and String(sim.phase) != "win" and String(sim.phase) != "loss":
		set_notice("Режим меняется между волнами")
		return
	var map_id: String = String(sim.map_id)
	_build_type = ""
	sim.new_game(map_id, next)
	match_started.emit()
	_sfx("ui_click")
	set_notice("Режим: %s" % ("кампания" if next == "campaign" else "бесконечный"))
	refresh()
	queue_redraw()


# ----------------------------------------------------------------- main menu (M6)
func _menu_expedition() -> void:
	if _menu_overlay:
		_menu_overlay.close()
	_reset_board_gesture()
	expedition_requested.emit()
	_sfx("ui_click")

func _open_menu() -> void:
	if not _ok():
		return
	# Pause the match while the menu is open (qa-ux-iteration-1 §6).
	if String(sim.phase) == "active" and not sim.paused:
		sim.paused = true
	if _menu_overlay:
		_menu_overlay.can_continue = true
		_menu_overlay.bind(sim, _settings_store)
		_menu_overlay.open("menu")
	_sfx("ui_click")


func _menu_continue() -> void:
	# Resume: un-pause only if the run is still active (a finished run stays ended).
	if _ok() and String(sim.phase) == "active" and sim.paused:
		sim.paused = false
	if _menu_overlay:
		_menu_overlay.close()
	_sfx("ui_click")
	refresh()
	queue_redraw()


func _menu_new_game(map_id: String, game_mode: String) -> void:
	if not _ok():
		return
	if expedition_session:
		# Game must restore the suspended normal Sim BEFORE this method resets it.
		normal_game_requested.emit(map_id, game_mode)
		return
	_build_type = ""
	sim.new_game(map_id, game_mode)
	match_started.emit()
	_confirm_open = false
	_reset_view()
	if _menu_overlay:
		_menu_overlay.close()
	_sfx("wave_start")
	set_notice("%s · %s" % [String(sim.Maps.resolve(map_id).get("name", map_id)), "кампания" if game_mode == "campaign" else "бесконечный"])
	_clear_selection()
	# Show onboarding once (persisted "seen" flag), only on a fresh first game.
	if _settings_store != null and not _settings_store.get_bool("interface", "onboarding_seen"):
		_show_onboarding()
	refresh()
	queue_redraw()


func _menu_exit() -> void:
	# The controller owns process exit; signal the reset path is not appropriate.
	# A graceful exit is requested via the engine; on a desktop build this quits.
	_sfx("ui_click")
	if _menu_overlay:
		_menu_overlay.close()
	get_tree().quit()


# ----------------------------------------------------------------- onboarding (M6)
## Show the onboarding hint sequence (skippable). Called from the menu and, once,
## automatically at the first new game (persisted "seen" flag in settings).
func _show_onboarding() -> void:
	if _onboarding:
		_onboarding.move_to_front()
		_onboarding.start()
	_sfx("ui_click")


func _onboarding_finished() -> void:
	# Mark it seen so it is not re-shown automatically (still reachable via menu).
	if _settings_store != null:
		_settings_store.set_value("interface", "onboarding_seen", true)
		_settings_store.flush()
	_sfx("ui_click")


func _toggle_auto() -> void:
	if expedition_session and (sim.battle_context.get("vows", []) as Array).has("haste"):
		set_notice("Нетерпение: автозапуск нельзя отключить")
		return
	sim.auto_waves = not sim.auto_waves
	set_notice("Автозапуск после зачистки" if sim.auto_waves else "Волны запускаются вручную")
	refresh()


func _expedition_field() -> bool:
	return _ok() and sim.has_method("expedition_active") and bool(sim.expedition_active())

func _supply_title(id: String) -> String:
	return String(ExpeditionCatalog.supply(id).get("title", id))

func _supply_slots() -> Array:
	if expedition_store == null or expedition_store.run == null:
		return []
	return expedition_store.run.bag

func _freeze_for_supply() -> void:
	if _supply_mode == "" and _ok():
		_supply_was_paused = bool(sim.paused)
		sim.paused = true

func _cancel_supply_mode(restore_pause: bool = true) -> void:
	var had_mode: bool = _supply_mode != ""
	_supply_mode = ""
	_supply_uid = ""
	_supply_id = ""
	_supply_cell = Vector2i(-1, -1)
	_supply_point = {}
	_supply_wave = -1
	_supply_coin_source = Vector2i(-1, -1)
	_supply_coin_positions = []
	_supply_message = ""
	if had_mode and restore_pause and _ok() and sim.has_method("expedition_active") and bool(sim.expedition_active()):
		sim.paused = _supply_was_paused

func _toggle_bag() -> void:
	if not _expedition_field():
		return
	if _supply_mode != "":
		_cancel_supply_mode(true)
		_bag_open = false
	else:
		_bag_open = not _bag_open
	_refresh_supply_ui()
	queue_redraw()

func _begin_supply(uid: String) -> void:
	if not _expedition_field() or expedition_store == null or expedition_store.run == null:
		return
	var run = expedition_store.run
	if run.state != "battle":
		set_notice("Припас можно применить только в бою")
		return
	var index: int = run.find_supply(uid)
	if index < 0:
		set_notice("Экземпляр припаса не найден")
		return
	_cancel_supply_mode(true)
	var item_id: String = String((run.bag[index] as Dictionary).get("id", ""))
	_supply_uid = uid
	_supply_id = item_id
	_bag_open = true
	_freeze_for_supply()
	match item_id:
		"last_argument":
			_supply_mode = "last_argument_cell"
			_supply_message = "Выберите свою атакующую башню на поле."
		"second_tree":
			_supply_mode = "second_tree"
			_supply_message = "Коснитесь линии движения внутри поля. Затем подтвердите посадку."
		"giant_ashes":
			_supply_mode = "giant_ashes"
			_supply_wave = -1
			_supply_message = "Выберите активную волну с двумя и более живыми врагами."
			for src in sim.giant_ashes_sources():
				if int(src.get("count", 0)) >= 2:
					_supply_wave = int(src.get("wave", -1))
					break
		"twin_coin":
			var source: Vector2i = sim.twin_coin_source(uid)
			if String(sim.last_error) != "" or source == Vector2i(-1, -1):
				_supply_mode = "twin_coin_blocked"
				_supply_coin_source = Vector2i(-1, -1)
				_supply_message = String(sim.last_error) if String(sim.last_error) != "" else "Нет подходящей башни."
			else:
				_supply_mode = "twin_coin_positions"
				_supply_coin_source = source
				_supply_coin_positions = []
				_supply_message = "Источник: %s. Поставьте три копии (0/3); касание метки убирает её." % _type_name(String(sim.towers[source].get("id", "")))
		"time_tear":
			_supply_mode = "time_tear"
			_supply_message = "Отмотать боевое состояние назад."
		_:
			_supply_mode = ""
	set_notice(_supply_message)
	_refresh_supply_ui()
	queue_redraw()

func _select_ashes_wave(wave_no: int) -> void:
	if _supply_mode != "giant_ashes":
		return
	var error: String = String(sim.giant_ashes_error(wave_no))
	if error != "":
		_supply_message = error
	else:
		_supply_wave = wave_no
		var count: int = 0
		for e in sim.enemies:
			if int(e.get("wave", -1)) == wave_no and float(e.get("hp", 0.0)) > 0.0:
				count += 1
		_supply_message = "Волна %d: %d тел будут объединены. Подтвердите применение." % [wave_no, count]
	set_notice(_supply_message)
	_refresh_supply_ui()
	queue_redraw()

func _supply_can_confirm() -> bool:
	match _supply_mode:
		"last_argument_target":
			return not _supply_point.is_empty() and String(sim.last_argument_preview(_supply_cell, _supply_point).get("error", "x")) == ""
		"second_tree":
			return not _supply_point.is_empty() and String(sim.second_tree_preview(_supply_point).get("error", "x")) == ""
		"giant_ashes":
			return _supply_wave >= 0 and String(sim.giant_ashes_error(_supply_wave)) == ""
		"twin_coin_positions":
			return _supply_coin_positions.size() == 3 and _supply_coin_source != Vector2i(-1, -1) and String(sim.twin_coin_error(_supply_coin_source, _supply_coin_positions)) == ""
		"time_tear":
			return bool((sim.time_tear_info() as Dictionary).get("available", false))
	return false

func _confirm_supply() -> void:
	if not _expedition_field() or _supply_uid == "" or not _supply_can_confirm():
		return
	var target: Dictionary = {}
	match _supply_mode:
		"last_argument_target":
			target = {"cell": _supply_cell, "target": _supply_point.duplicate(true)}
		"second_tree":
			target = {"point": _supply_point.duplicate(true)}
		"giant_ashes":
			target = {"wave": _supply_wave}
		"twin_coin_positions":
			target = {"source": _supply_coin_source, "positions": _supply_coin_positions.duplicate()}
		"time_tear":
			target = {}
		_:
			return
	supply_use_requested.emit(_supply_uid, target)

func _handle_supply_tap(p: Vector2) -> void:
	if not _expedition_field() or not _board_viewport().has_point(p):
		return
	var world: Vector2 = (p - _origin) / _cell
	var cell: Vector2i = _pos_to_cell(p)
	match _supply_mode:
		"last_argument_cell":
			var t: Dictionary = _tower_at(cell)
			if t.is_empty():
				_supply_message = "Коснитесь построенной атакующей башни."
			elif not sim.ATTACKERS.has(String(t.get("id", ""))):
				_supply_message = "Эта башня не наносит урон и не подходит для залпа."
			else:
				_supply_cell = cell
				_supply_point = {}
				_supply_mode = "last_argument_target"
				_supply_message = "Выберите точку дороги в радиусе башни."
		"last_argument_target":
			var route: Dictionary = sim.supply_route_point(world)
			if not bool(route.get("valid", false)):
				_supply_point = {}
				_supply_message = String(route.get("error", "Нужна точка дороги"))
			else:
				var preview: Dictionary = sim.last_argument_preview(_supply_cell, route)
				if not bool(preview.get("valid", false)):
					_supply_point = {}
					_supply_message = String(preview.get("error", "Цель недоступна"))
				else:
					_supply_point = route
					_supply_message = "Продать за %d · Последний залп %d по %d врагам. Подтвердите." % [int(preview.get("sell_value", 0)), int(preview.get("budget", 0)), int(preview.get("enemies", 0))]
		"second_tree":
			var route: Dictionary = sim.supply_route_point(world)
			var preview: Dictionary = sim.second_tree_preview(route)
			if not bool(preview.get("valid", false)):
				_supply_point = {}
				_supply_message = String(preview.get("error", "Нужна точка на маршруте"))
			else:
				_supply_point = route
				_supply_message = "Семя второго Древа: рост на 8 секунд. Подтвердите посадку."
		"twin_coin_positions":
			if _supply_coin_source == Vector2i(-1, -1):
				_supply_message = "Башня-исходник не выбрана."
			elif _supply_coin_positions.has(cell):
				_supply_coin_positions.erase(cell)
				_supply_message = "Метка убрана. Расставьте три копии (%d/3)." % _supply_coin_positions.size()
			elif _supply_coin_positions.size() >= 3:
				_supply_message = "Все три метки поставлены. Коснитесь метки, чтобы передвинуть её."
			else:
				var candidate: Array = _supply_coin_positions.duplicate()
				candidate.append(cell)
				var error: String = String(sim.twin_coin_error(_supply_coin_source, candidate))
				if error != "":
					_supply_message = error
				else:
					_supply_coin_positions = candidate
					_supply_message = "Копии расставлены (%d/3)." % _supply_coin_positions.size()
		_:
			pass
	set_notice(_supply_message)
	_refresh_supply_ui()
	queue_redraw()

func _toggle_axis_mode() -> void:
	if not _expedition_field() or not bool(sim.mirror_enabled):
		return
	if bool(sim.battle_context.get("started", false)):
		set_notice("Ось фиксируется после старта первой волны")
		return
	if _axis_mode:
		_axis_mode = false
		_axis_pending_a = null
		set_notice("Установка оси отменена")
	else:
		_cancel_supply_mode(true)
		_axis_mode = true
		_axis_pending_a = null
		set_notice("Ось: коснитесь первой точки на поле")
	_refresh_supply_ui()
	queue_redraw()

func _handle_axis_tap(p: Vector2) -> void:
	if not _board_viewport().has_point(p):
		return
	var world: Vector2 = (p - _origin) / _cell
	if world.x < 0.0 or world.y < 0.0 or world.x > float(_bw) or world.y > float(_bh):
		return
	if _axis_pending_a == null:
		_axis_pending_a = world
		set_notice("Ось: коснитесь второй точки на поле")
	else:
		var a: Vector2 = _axis_pending_a
		if sim.set_mirror_axis(a, world):
			axis_changed.emit(a, world)
			_axis_mode = false
			_axis_pending_a = null
			set_notice("Ось Зеркала установлена")
		else:
			set_notice(String(sim.last_error) if String(sim.last_error) != "" else "Ось не установлена")
			_axis_pending_a = null
	_refresh_supply_ui()
	queue_redraw()

func _clear_mirror_axis_ui() -> void:
	if not _expedition_field() or not bool(sim.mirror_enabled):
		return
	if bool(sim.battle_context.get("started", false)):
		set_notice("Ось фиксируется после старта первой волны")
		return
	if not sim.clear_mirror_axis():
		set_notice(String(sim.last_error))
		return
	axis_cleared.emit()
	_axis_mode = false
	_axis_pending_a = null
	set_notice("Ось убрана; отражения погашены")
	_refresh_supply_ui()
	queue_redraw()

func _clear_bag_box() -> void:
	if _bag_box == null:
		return
	for c in _bag_box.get_children():
		_bag_box.remove_child(c)
		c.queue_free()

func _rebuild_bag_panel() -> void:
	_clear_bag_box()
	if _bag_box == null or not _expedition_field():
		if _bag_panel != null:
			_bag_panel.visible = false
		return
	var title_text := "Сумка экспедиции"
	if _supply_id != "":
		title_text = _supply_title(_supply_id)
	var title := ComboKit.label(title_text, _font_head, 17, C_GOLD, false)
	_bag_box.add_child(title)
	if _supply_mode != "":
		var msg := ComboKit.label(_supply_message, _font_body, 13, C_PAPER, true)
		msg.custom_minimum_size = Vector2(330, 0)
		_bag_box.add_child(msg)
		if _supply_mode == "giant_ashes":
			for src in sim.giant_ashes_sources():
				var wave_no: int = int(src.get("wave", -1))
				var count: int = int(src.get("count", 0))
				var wb := ComboKit.button("Волна %d · тел %d" % [wave_no, count], Vector2(0, 34))
				wb.disabled = count < 2
				wb.pressed.connect(_select_ashes_wave.bind(wave_no))
				_bag_box.add_child(wb)
		if _supply_mode == "time_tear":
			var info: Dictionary = sim.time_tear_info()
			var eta := ComboKit.label("Доступно: %.1f с · возврат на %.1f с" % [float(info.get("available_seconds", 0.0)), float(info.get("seconds", 0.0))], _font_body, 13, C_MUTED, true)
			_bag_box.add_child(eta)
		if _supply_can_confirm():
			var confirm := ComboKit.button("Подтвердить", Vector2(0, 38), true)
			confirm.pressed.connect(_confirm_supply)
			_bag_box.add_child(confirm)
		var cancel := ComboKit.button("Отмена", Vector2(0, 34))
		cancel.pressed.connect(func() -> void:
			_cancel_supply_mode(true)
			set_notice("Действие припаса отменено")
			_refresh_supply_ui()
			queue_redraw())
		_bag_box.add_child(cancel)
	if _supply_mode == "":
		var bag: Array = _supply_slots()
		if bag.is_empty():
			_bag_box.add_child(ComboKit.label("Сумка пуста", _font_body, 13, C_MUTED, true))
		for item_value in bag:
			var item: Dictionary = item_value
			var item_id: String = String(item.get("id", ""))
			var b := ComboKit.button(_supply_title(item_id), Vector2(0, 38))
			b.icon = load("res://assets/expedition/small/%s.png" % item_id)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 28)
			b.pressed.connect(_begin_supply.bind(String(item.get("uid", ""))))
			_bag_box.add_child(b)
			var desc := ComboKit.label(String(ExpeditionCatalog.supply(item_id).get("desc", "")), _font_body, 11, C_MUTED, true)
			desc.custom_minimum_size = Vector2(330, 0)
			_bag_box.add_child(desc)
		if _expedition_field() and bool(sim.mirror_enabled) and not bool(sim.battle_context.get("started", false)):
			if sim.mirror_axis_set:
				var clear_axis := ComboKit.button("Убрать ось Зеркала", Vector2(0, 34))
				clear_axis.pressed.connect(_clear_mirror_axis_ui)
				_bag_box.add_child(clear_axis)
			else:
				_bag_box.add_child(ComboKit.label("Ось Зеркала не задана (отражения выключены).", _font_body, 12, C_MUTED, true))
	if _axis_mode:
		var hint := ComboKit.label("Ось: %s" % ("выберите вторую точку" if _axis_pending_a != null else "коснитесь первой точки"), _font_body, 13, C_GOLD, true)
		_bag_box.add_child(hint)
		var acancel := ComboKit.button("Отменить ось", Vector2(0, 34))
		acancel.pressed.connect(_toggle_axis_mode)
		_bag_box.add_child(acancel)
	var close := ComboKit.button("Закрыть", Vector2(0, 34))
	close.pressed.connect(func() -> void:
		_cancel_supply_mode(true)
		_bag_open = false
		_refresh_supply_ui()
		queue_redraw())
	_bag_box.add_child(close)
	for node in _bag_box.find_children("*", "Button", true, false):
		if node is Button:
			(node as Button).focus_mode = Control.FOCUS_ALL

func _refresh_supply_ui() -> void:
	if _btn_bag == null:
		return
	var field: bool = _expedition_field()
	var old_bag_visible: bool = _btn_bag.visible
	var old_axis_visible: bool = _btn_mirror_axis.visible
	_btn_bag.visible = field and expedition_store != null
	if field:
		var bag: Array = _supply_slots()
		_btn_bag.text = "Сумка %d/2" % bag.size()
		var started: bool = bool(sim.battle_context.get("started", false))
		_btn_mirror_axis.visible = bool(sim.mirror_enabled) and not started
		_btn_mirror_axis.text = "Ось ✓" if bool(sim.mirror_axis_set) else "Ось"
	else:
		_btn_mirror_axis.visible = false
	if old_bag_visible != _btn_bag.visible or old_axis_visible != _btn_mirror_axis.visible:
		_place_wave_strip(_W)
	if not field:
		_bag_panel.visible = false
		if _supply_mode != "" or _axis_mode:
			_supply_mode = ""
			_axis_mode = false
		return
	if _supply_mode != "":
		if expedition_store == null or expedition_store.run == null or expedition_store.run.state != "battle" or expedition_store.run.find_supply(_supply_uid) < 0:
			_cancel_supply_mode(true)
			_bag_open = false
	if _axis_mode and expedition_store != null and expedition_store.run != null and bool(sim.battle_context.get("started", false)):
		_axis_mode = false
		_axis_pending_a = null
	var visible_panel: bool = _bag_open or _supply_mode != "" or _axis_mode
	_bag_panel.visible = visible_panel
	if not visible_panel:
		return
	var sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		str(_bag_open), _supply_mode, _supply_uid, _supply_id, str(_supply_cell),
		str(_supply_wave), str(_supply_coin_source), str(_supply_coin_positions), _supply_message, str(_axis_mode)
	]
	for item_value in _supply_slots():
		var item: Dictionary = item_value
		sig += "|" + String(item.get("uid", "")) + ":" + String(item.get("id", ""))
	sig += "|" + str(bool(sim.mirror_axis_set)) + "|" + str(_axis_pending_a)
	if sig != _bag_sig:
		_bag_sig = sig
		_rebuild_bag_panel()
	_bag_panel.reset_size()
	var px: float = maxf(PAD, _W - _bag_panel.size.x - PAD)
	var py: float = TOPBAR_H + WAVE_STRIP_H + 8.0
	_bag_panel.position = Vector2(px, py)
	_bag_panel.size = _bag_panel.get_combined_minimum_size()

func _cast_roots() -> void:
	if sim.cast_roots():
		_sfx("world_roots")
		refresh()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not _ok():
		return
	if event.keycode == KEY_ESCAPE:
		if _pal_drag_pressed:
			_reset_palette_drag()
		elif _supply_mode != "":
			_cancel_supply_mode(true)
			_bag_open = false
			set_notice("Действие припаса отменено")
			_refresh_supply_ui()
		elif _axis_mode:
			_toggle_axis_mode()
		elif _bag_open:
			_bag_open = false
			_refresh_supply_ui()
		elif _expedition_overlay != null and _expedition_overlay.visible:
			_expedition_overlay.back()
		elif _onboarding.visible:
			_onboarding.finish()
		elif _menu_overlay.visible:
			_menu_overlay.back()
		elif _confirm_open:
			_hide_confirm()
		elif _active_modal() == MODAL_PAUSE:
			_toggle_pause()
		elif _selected.x >= 0 or _build_type != "" or _enemy_id >= 0:
			_build_type = ""
			_clear_selection()
			_hide_palette_desc()
		else:
			_open_menu()
		get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or _menu_overlay.visible or _onboarding.visible or (_expedition_overlay != null and _expedition_overlay.visible):
		return
	var modal := _active_modal()
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if modal == MODAL_PAUSE and key == KEY_SPACE:
		_toggle_pause()
	elif modal != MODAL_NONE:
		return
	elif key == KEY_SPACE and _phase() == "active":
		_toggle_pause()
	elif key == KEY_R and _btn_roots.visible:
		_cast_roots()
	elif key == KEY_F:
		_toggle_speed()
	elif key == KEY_W:
		_start_wave()
	else:
		return
	get_viewport().set_input_as_handled()


func _start_wave() -> void:
	if not _ok():
		return
	if _btn_wave.disabled:
		return
	var launching := int(sim.next_wave()) if sim.has_method("next_wave") else int(sim.wave)
	if sim.start_wave():
		if not (sim.has_method("adaptive") and sim.adaptive() and sim.memory.notice!="") and (_sim_mode()!="campaign" or Lore.campaign(launching).is_empty()):
			set_notice("Волна %d началась" % launching)
		_sfx("wave_start")
	else:
		set_notice(String(sim.last_error))
		_sfx("ui_error")
	refresh()


func _ask_reset() -> void:
	# The reset confirmation becomes the single active window: the victory /
	# defeat screen (or pause) it was opened from is hidden until cancelled.
	_confirm_open = true
	_sync_modals()
	_place_overlays(_W, _H)
	queue_redraw()


func _hide_confirm() -> void:
	# Cancel returns to whatever was underneath: the result screen or the pause
	# overlay, both restored by _active_modal from the live sim state.
	_confirm_open = false
	_sync_modals()
	queue_redraw()


func _do_reset_confirm() -> void:
	_build_type = ""
	_confirm_open = false
	emit_signal("reset_requested")
	_sync_modals()
	set_notice("Прогресс сброшен")
	_clear_selection()
	queue_redraw()


# ==========================================================================
# widget sync
# ==========================================================================
var _forecast_detail := ""
var _forecast_key := []
var _forecast_line := ""

func _forecast(flying: bool) -> String:
	if not sim.has_method("wave_config"):
		_forecast_detail = sim.wave_preview()
		return _forecast_detail
	var n: int = sim.next_wave()
	var adaptive: bool = sim.has_method("adaptive") and sim.adaptive()
	var key := [n,sim.map_id,sim.phase,sim.mode,flying,journal.enemies.keys(),_W,sim.memory.pending if adaptive else ""]
	if key==_forecast_key:
		return _forecast_line
	_forecast_key = key
	_forecast_detail = sim.wave_preview()
	_forecast_line = _forecast_detail
	if n<1 or not _forecast_line.begins_with("Волна "):
		return _forecast_line
	var cfg: Dictionary = sim.wave_config(n)
	var traits: Dictionary = cfg.specials.duplicate()
	if cfg.healers>0:
		traits["healer"] = cfg.healers
	var known := PackedStringArray()
	var hidden := 0
	for row in CHAOS_TYPES:
		var id: String = row[0]
		if not traits.has(id):
			continue
		if journal.enemies.has(id):
			known.append("%s ×%d" % [row[1],traits[id]])
		else:
			hidden += traits[id]
	if hidden>0:
		known.append("Неизвестные ×%d"%hidden)
	if not known.is_empty():
		var caption := "Волна %d · Врагов %d" % [n,cfg.count]
		if cfg.spike:
			caption += " · Натиск"
		var full := caption+" · "+" · ".join(known)
		_forecast_detail = caption+" · Здоровье %d · Интервал %.2f с"%[roundi(cfg.hp),cfg.interval]
		for j in range(0,known.size(),3):
			_forecast_detail += "\n"+" · ".join(known.slice(j,j+3))
		var free := maxf(100,_W-370)
		while known.size()>1 and _font_body.get_string_size(full,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>free:
			known.resize(known.size()-1)
			full = caption+" · "+" · ".join(known)+" …"
		_forecast_line = full
	if adaptive:
		var hunt: Dictionary = sim.memory.hunt(n)
		if not hunt.is_empty():
			_forecast_line = hunt.name+" · "+_forecast_line
			_forecast_detail = hunt.name+" · "+Wardens.describe(hunt.profile)+"\n"+_forecast_detail
		elif not sim.memory.pending.is_empty():
			_forecast_line = sim.memory.title()+" · "+_forecast_line
			_forecast_detail = sim.memory.detail()+"\n"+_forecast_detail
	if flying:
		_forecast_line = "Далее  ·  "+_forecast_line
	return _forecast_line


func _update_topbar() -> void:
	if not _ok():
		_lbl_mat.text = "МАТЕРИЯ —\nЦЕЛОСТНОСТЬ —"
		_lbl_int.text = "ЦЕЛОСТНОСТЬ —"
		_lbl_wave.text = "ВОЛНА —\n—"
		if _lbl_wave_preview:
			_lbl_wave_preview.text = "ВОЛНА —"
		return
	# Two lines per block: the numbers stay whole at 960×540, where one line of
	# «МАТЕРИЯ · ЦЕЛОСТНОСТЬ · ВОЛНА · фаза» cannot fit inside the topbar.
	var integrity_cap := int(sim.integrity_cap()) if sim.has_method("integrity_cap") else int(sim.MAX_INTEGRITY)
	_lbl_mat.text = "МАТЕРИЯ %d\nЦЕЛОСТНОСТЬ %d/%d" % [int(sim.material), int(sim.integrity), integrity_cap]
	var phase := String(sim.phase)
	var phase_ru := _phase_label(phase)
	var flying: bool = sim.has_method("waves_in_flight") and sim.waves_in_flight()
	var shown := int(sim.wave) - (1 if flying or phase == "win" or phase == "loss" else 0)
	var goal := "/%d" % int(_sim_const("CAMPAIGN_WAVES", 50)) if _sim_mode() == "campaign" else ""
	if expedition_session:
		goal = "/8"
	if phase == "active" and not flying:
		phase_ru = _phase_label("prep")
	elif phase == "active" and flying:
		phase_ru = "На пути: %d" % sim.enemies.size()
	_lbl_wave.text = "ВОЛНА %d%s\n%s" % [maxi(1, shown), goal, phase_ru]
	var preview := _forecast(flying)
	if flying and sim.has_method("adaptive") and sim.adaptive():
		var risk: int = sim.fusion_risk()
		if risk>=2:
			preview = "Слияние ×%d · "%risk+preview
		for foe in sim.enemies:
			if foe.get("shell",0)>0:
				preview = "Панцирь ×%d · Убейте свиту, чтобы разрушить панцирь" % foe.merge_count
				break
	_btn_wave.tooltip_text = ("" if _mobile else "W · ") + _forecast_detail
	if _lbl_wave_preview:
		_lbl_wave_preview.text = preview
		_lbl_wave_preview.modulate = Color.WHITE
		if not _warden.is_empty() and flying:
			var action: String = Wardens.caption(_warden)
			var hint := "Оковы прервут приём" if not sim.roots_spent else "Оковы потрачены"
			if sim.roots_left >= _warden.windup:
				hint = "Приём заблокирован"
			if _warden.get("interrupted", false) and _warden.windup > 4:
				hint = "Приём сорван!"
			_lbl_wave_preview.text = "%s  ·  %d / %d  ·  %s через %.1f с  ·  %s" % [_warden.warden, ceili(_warden.hp), ceili(_warden.max_hp), action, _warden.windup, hint]
			_lbl_wave_preview.modulate = Color("ffae88") if _warden.windup < Wardens.WARNING else Color("ffe5a3")
		elif _sim_mode() == "campaign" and sim.has_method("next_wave") and Wardens.NAMES.has(sim.next_wave()) and journal.enemies.has(Wardens.NAMES[sim.next_wave()]):
			_lbl_wave_preview.text = "Страж: %s   ·   %s" % [Wardens.NAMES[sim.next_wave()], preview]
	if sim.has_method("cast_roots"):
		_btn_roots.disabled = not sim.can_cast_roots()
		_btn_roots.text = "Оковы" if _mobile else "Оковы · R"
		if sim.has_method("roots_allowed") and not sim.roots_allowed():
			_btn_roots.text = "Безмолвие"
		elif sim.roots_left > 0:
			_btn_roots.text = "Оковы %.1f" % sim.roots_left
		elif sim.roots_spent:
			_btn_roots.text = "Нет заряда"
		_btn_auto.text = "Авто: вкл" if sim.auto_waves else "Авто: выкл"
		_btn_auto.disabled = expedition_session and (sim.battle_context.get("vows", []) as Array).has("haste")
		if _btn_auto.disabled:
			_btn_auto.text = "Авто: обет"
		if sim.auto_waves and not flying and phase == "active" and sim.can_start():
			_btn_auto.text = "Старт %d с" % ceili(sim.prep_timer)
	_btn_pause.text = "Продолжить" if bool(sim.paused) else "Пауза"
	_btn_speed.text = "×2" if int(sim.speed) == 2 else "×1"
	var bonus := int(sim.early_start_bonus()) if sim.has_method("early_start_bonus") else 0
	var ready: bool = sim.can_start() if sim.has_method("can_start") else phase == "prep"
	_btn_wave.text = "Волна %d · +%d" % [sim.next_wave(),bonus] if ready and bonus > 0 else "Волна"
	_btn_wave.disabled = not ready or bool(sim.paused) or (flying and bonus == 0)
	_btn_pause.disabled = phase == "win" or phase == "loss"
	_btn_speed.disabled = phase == "win" or phase == "loss"
	_btn_reset.disabled = expedition_session
	_btn_mode.disabled = expedition_session
	# M6 game mode: label the active mode; a campaign run shows its goal progress.
	if _btn_mode:
		if expedition_session:
			_btn_mode.text = "Экспедиция"
			_btn_mode.tooltip_text = "Отдельный поход · обычная кампания и рекорды не изменяются"
		elif _sim_mode() == "campaign":
			_btn_mode.text = "Кампания"
			_btn_mode.tooltip_text = "Кампания: победа после волны %d. Нажмите, чтобы сменить на бесконечный." % int(_sim_const("CAMPAIGN_WAVES", 50))
		else:
			_btn_mode.text = "Режим: ∞"
			_btn_mode.tooltip_text = "Бесконечный режим: без искусственного поражения. Нажмите, чтобы сменить на кампанию."


func _update_palette() -> void:
	if _pal_drag_pressed and _palette_blocked():
		_reset_palette_drag()
	if not _ok():
		return
	var types := _types()
	for d in _palette:
		var id: String = d["id"]
		var cost := int(types.get(id, {}).get("cost", 0))
		var b: Button = d["button"]
		var affordable := int(sim.material) >= cost
		b.disabled = not affordable
		b.button_pressed = _build_type == id
		if d.icon != null:
			d.icon.modulate = Color.WHITE if affordable else Color(0.55,0.64,0.68)
		var nl: Label = d["name_label"]
		nl.add_theme_color_override("font_color", C_ACCENT if _build_type == id else (C_PAPER if affordable else C_MUTED))


func _lore(id: String) -> String:
	return Lore.tower(id)

func _update_action_panel() -> void:
	# Any active modal (confirm / end / pause / legend) sits above the action
	# panel, so it must not draw over it.
	if not _ok() or _selected.x < 0 or _tower_at(_selected).is_empty() or _active_modal() != MODAL_NONE:
		if _action_panel:
			_action_panel.visible = false
		return
	var t := _tower_at(_selected)
	var id := String(t.get("id", ""))
	var lvl := int(t.get("level", 1))
	_lbl_action_title.text = _type_name(id)

	var lines: Array[String] = []
	var info: Dictionary = _types().get(id, {})
	lines.append(String(info.get("description", "")))
	var host = t.get("host", Vector2i(-1, -1))
	var mods: Array = t.get("mods", [])
	if host is Vector2i and host.x >= 0:
		lines.append("Носитель: %s" % _type_name(_tower_at(host).get("id", "?")))
	# 1.1: a link is only worth a slot when the player knows what it DOES, so the
	# host panel names each connected modifier AND its effect on this tower. The
	# caption replaces the old bare name list — nothing is said twice.
	for m in mods:
		var mt := _tower_at(m)
		if mt.is_empty():
			continue            # stale cell (host sold) — never a ghost row
		var mid := String(mt.get("id", "?"))
		var eff := _mod_bonus_text(mid)
		if eff == "":
			# unknown modifier: fall back to its real catalogue line, then the name
			eff = String(_types().get(mid, {}).get("description", ""))
		if eff == "":
			lines.append("Связь: %s" % _type_name(mid))
		else:
			for ln in _link_row_lines(mid, eff):
				lines.append(ln)
	# Range and role share one row: the panel is height-bound, and a host with two
	# links must still show its stat rows without scrolling at 1152×648.
	var role := _role_of(id)
	if role != "":
		lines.append("Роль: %s · Дальность: %.1f" % [role, float(sim.tower_range(_selected))])
	else:
		lines.append("Дальность: %.1f" % float(sim.tower_range(_selected)))
	# 1.0.1: a manual modifier always advertises its concrete next step. 1.1 reads
	# the LIVE modifier list, so fire/electric (newly promoted) are covered and a
	# pure attacker is never told about connecting.
	var is_mod: bool = _is_modifier(id)
	var connected: bool = host is Vector2i and host.x >= 0
	if is_mod:
		if not connected:
			lines.append("Действие: нажмите «Соединить с…» и выберите соседнюю атаку.")
		else:
			lines.append("Действие: связано с носителем. Можно переподключить через «Соединить с…».")
	# Legacy HUD fixtures can expose upgrade rows without the talent system.
	var rows: Dictionary = _upgrade_rows(sim)
	if not rows.is_empty():
		if sim.has_method("cast_roots"):
			if not sim.ATTACKERS.has(id):
				lines.append("Поддержка комбо · нужен III уровень" if lvl < 3 else "Поддержка комбо готова")
		else:
			lines.append("За максимум ветки особого бонуса нет.")
		var capped := 0
		for row in rows.values():
			if int(row.get("target", 0)) > 0 and int(row.level) >= int(row.target):
				capped += 1
		if capped > 0 and not sim.has_method("cast_roots"):
			lines.append("Условие выполнено для веток: %d из %d" % [capped, rows.size()])
	if sim.has_method("special_ready") and sim.has_method("cast_roots"):
		var skill: Array = Talents.DATA[id]
		var status_skill := Talents.hint(id)
		if sim.special_ready(_selected):
			var delay := maxf(t.get("skill_cd",0),t.get("combo_cd",0))
			status_skill = "🙂 готово" if delay <= 0 else "%.1f с" % delay
		lines.append("%s · %s" % [skill[0],status_skill])
		lines.append(skill[3])
	if t.get("combo_cd",0)>0 and Combos.TABLE.has(t.get("last_combo","")):
		var formation_role := "Ведущая" if t.combo_lead==_selected else "Помощник"
		lines.append("%s · %s · %.1f с" % [formation_role,Combos.TABLE[t.last_combo][0],t.combo_cd])
	_lbl_action_info.text = _lore(id)
	_lbl_action_info.mouse_filter = Control.MOUSE_FILTER_PASS
	_lbl_action_info.tooltip_text = "\n".join(lines)

	# Upgrade control: per-stat rows when the sim exposes independent tracks,
	# otherwise the single legacy group button (fixed-geometry roles / M2 sims).
	var has_rows: bool = not rows.is_empty()
	_btn_learn.visible = false
	if sim.has_method("talent_plan"):
		var plan: Dictionary = sim.talent_plan(_selected)
		if not plan.is_empty():
			_btn_learn.visible = true
			_btn_learn.disabled = plan.cost > sim.material
			_btn_learn.text = "%s · %d мат." % [Talents.DATA[id][0],plan.cost]
			_btn_learn.tooltip_text = "Открыть способность. " + Talents.DATA[id][3] if not _btn_learn.disabled else "Не хватает %d материи" % (plan.cost-sim.material)
	_btn_upgrade.visible = not has_rows
	if not has_rows:
		var uc: int = int(sim.upgrade_cost(_selected))
		_btn_upgrade.text = ("Улучшить · %d" % uc) if uc >= 0 else "Улучшить (макс.)"
		_btn_upgrade.disabled = uc < 0 or int(sim.material) < uc
	_bind_stat_rows(rows)
	_lbl_stat_hint.hide()
	var sv: int = int(sim.sell_value(_selected))
	_btn_sell.text = "Продать · +%d" % sv
	_btn_sell.disabled = sv < 0
	_btn_sell.tooltip_text = "Продать башню"
	if sim.has_method("sell_error"):
		var sell_reason := String(sim.sell_error(_selected))
		_btn_sell.disabled = sell_reason != ""
		if sell_reason != "":
			_btn_sell.tooltip_text = sell_reason
	# 1.1: the connection controls belong to actual modifiers only.
	_btn_connect.visible = is_mod
	_btn_detach.visible = is_mod and connected
	if _btn_connect != null:
		var attach_blocked: bool = sim.has_method("attach_allowed") and not bool(sim.attach_allowed())
		_btn_connect.disabled = attach_blocked
		_btn_connect.tooltip_text = "Разобщение: подключение модификаторов запрещено" if attach_blocked else "Подключить модификатор к носителю"
	# M6 target priority: only when the sim exposes the API; the button shows the mode.
	if _btn_priority:
		var has_prio: bool = sim.has_method("set_target_priority") and sim.has_method("target_priority")
		_btn_priority.visible = has_prio
		if has_prio:
			var mode := int(sim.target_priority(_selected))
			_btn_priority.text = "Цель · " + ["У корня","Первый","Слабейший","Сильнейший"][mode]
			_btn_priority.tooltip_text = _priority_name(mode)

	_update_recipe_section(id)

	_action_panel.visible = _attach_src.x < 0
	_position_action_panel()


## Fill the per-stat upgrade buttons from the sim's track rows (1.1). A stat with
## no row is hidden, so a non-attacking role never shows a deceptive parameter.
func _bind_stat_rows(rows: Dictionary) -> void:
	for st in STAT_ORDER:
		if not _stat_buttons.has(st):
			continue
		var b: Button = _stat_buttons[st]
		if not rows.has(st):
			b.visible = false
			continue
		var row: Dictionary = rows[st]
		b.visible = true
		b.text = _stat_label(st)
		var price := b.get_node("Price") as Label
		price.text = "%d мат." % row.cost if row.cost>=0 else ("✕" if bool(row.get("locked", false)) else "✓")
		price.modulate = Color.WHITE if row.cost<=sim.material else C_ENEMY
		var cost: int = int(row.get("cost", -1))
		b.disabled = cost < 0 or int(sim.material) < cost
		b.tooltip_text = _stat_row_text(st,row)
		if bool(row.get("locked", false)):
			b.tooltip_text = String(row.get("reason", "Параметр закрыт веригой"))
		if cost > sim.material:
			b.tooltip_text += "\nНе хватает %d материи" % (cost-sim.material)
		b.add_theme_color_override("font_disabled_color", C_TURQ if cost < 0 else C_MUTED)


func _update_recipe_section(id: String) -> void:
	if not _lbl_recipe or not _btn_recipe:
		return
	if not (_ok() and sim.has_method("recipe_cells") and sim.has_method("recipe_active")):
		_lbl_recipe.visible = false
		_btn_recipe.visible = false
		return
	var active: bool = bool(sim.recipe_active(_selected))
	var cells: Array = sim.recipe_cells(_selected)
	# The recipe is led by the seeds tower: toggle_recipe is only usable at the
	# leader (§6.2), so a member that belongs to a recipe gets the indication but
	# never a dead-end button. 1.0.1 adds a CONCRETE diagnosis on the leader: the
	# missing towers/levels/adjacency are named, not just "unavailable".
	_lbl_recipe.tooltip_text = ""
	var is_leader := id == "seeds"
	if active and is_leader:
		_lbl_recipe.text = "Рецепт «%s»: активен" % _recipe_name()
		_lbl_recipe.visible = true
		_btn_recipe.text = "Отключить рецепт"
		_btn_recipe.visible = true
	elif active:
		_lbl_recipe.text = "«%s» · Семена" % _recipe_name()
		_lbl_recipe.visible = true
		_btn_recipe.visible = false
	elif is_leader:
		var diag := _recipe_diagnosis(_selected)
		_lbl_recipe.tooltip_text = String(diag["text"])
		if bool(diag["can_activate"]):
			_lbl_recipe.text = _recipe_name()
			_lbl_recipe.visible = true
			_btn_recipe.text = "Активировать рецепт"
			_btn_recipe.visible = true
		else:
			_lbl_recipe.visible = false
			_lbl_action_info.tooltip_text += "\n" + String(diag["text"])
			_btn_recipe.visible = false
	elif not cells.is_empty():
		_lbl_recipe.text = "«%s» · Семена" % _recipe_name()
		_lbl_recipe.visible = true
		_btn_recipe.visible = false
	else:
		_lbl_recipe.visible = false
		_btn_recipe.visible = false


## Concrete «Корни-сборщики» guidance for a seeds leader (1.0.1): names the
## missing towers / levels / adjacency. Presentation-only and tolerant of a sim
## that lacks the recipe API (falls back to "unavailable").
func _recipe_diagnosis(leader: Vector2i) -> Dictionary:
	var cells: Array = []
	if _ok() and sim.has_method("recipe_cells"):
		cells = sim.recipe_cells(leader)
	var can: bool = cells.size() == 3
	var missing: Array[String] = []
	var lt := _tower_at(leader)
	if lt.is_empty() or String(lt.get("id", "")) != "seeds":
		missing.append("лидер «Семена»")
	elif int(lt.get("level", 1)) < 3:
		missing.append("Семена до III уровня")
	if not _member_near(leader, "roots"):
		missing.append("Корни III рядом")
	if not _member_near(leader, "collector"):
		missing.append("Сборщик III рядом")
	var text: String
	if can:
		text = "Лидер — «Семена». «Корни» и «Сборщик» III уровня связаны соседством."
	else:
		text = "Лидер — «Семена». Не хватает: " + ", ".join(missing) + ". Нужны III уровень и соседство."
	return {"can_activate": can, "missing": missing, "text": text}


## True when a level-III member of `id` is reachable from `leader` through the
## member-only 8-neighbourhood graph (mirrors board_rules locality, read-only).
func _member_near(leader: Vector2i, id: String) -> bool:
	for cell in _recipe_component(leader):
		if String(_tower_at(cell).get("id", "")) == id:
			return true
	return false


func _recipe_component(leader: Vector2i) -> Array:
	var out: Array = []
	if not _ok() or _tower_at(leader).is_empty():
		return out
	var seen := {leader: true}
	var queue: Array = [leader]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		out.append(cur)
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var nb := Vector2i(cur.x + dx, cur.y + dy)
				if seen.has(nb):
					continue
				var t := _tower_at(nb)
				if t.is_empty():
					continue
				if int(t.get("level", 1)) < 3:
					continue
				if not ["seeds", "roots", "collector"].has(String(t.get("id", ""))):
					continue
				seen[nb] = true
				queue.append(nb)
	return out


func _avoid_notice_overlap() -> void:
	if not _notice_panel or not _notice_panel.visible or not _action_panel.visible:
		return
	var panel := _action_panel.get_rect().grow(8)
	var notice := _notice_panel.get_rect()
	if panel.intersects(notice):
		_notice_panel.position.x = panel.end.x if panel.end.x+notice.size.x+PAD <= _W else maxf(PAD,panel.position.x-notice.size.x)

func _position_action_panel() -> void:
	if not _action_panel or not _action_panel.visible or _selected.x < 0:
		return
	_fit_action_panel()
	_action_panel.reset_size()
	# a user-moved panel keeps its stored position (clamped), surviving refresh()
	if _panel_dragged:
		_panel_pos = _clamp_panel_pos(_panel_pos)
		_action_panel.position = _panel_pos
		_avoid_notice_overlap()
		return
	_fit_inspector_view()
	var x := _W-PAD-_action_panel.size.x
	if not is_equal_approx(_view_zoom,1.0) and _cell_center(_selected).x > x-_cell:
		x = PAD
	_action_panel.position = _clamp_panel_pos(Vector2(x,_board_viewport().get_center().y-_action_panel.size.y*0.5))
	_avoid_notice_overlap()


## Keep the panel inside the play band: below the KPI bars, above the palette.
func _clamp_panel_pos(p: Vector2) -> Vector2:
	if not _action_panel:
		return p
	var pw := _action_panel.size.x
	var ph := _action_panel.size.y
	var top := TOPBAR_H + WAVE_STRIP_H + PAD
	var bottom := _H - PALETTE_H - ph - PAD
	var x := clampf(p.x, PAD, maxf(PAD, _W - pw - PAD))
	var y := clampf(p.y, top, maxf(top, bottom))
	return Vector2(x, y)


## The panel's explicit handle: a deliberate grab moves the window; the panel
## body never moves it, so a stray touch on a button cannot displace it.
func _on_panel_handle_gui(ev: InputEvent) -> void:
	if not _action_panel or not _action_panel.visible:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_panel_drag_active = true
			_panel_dragged = true
			_fit_inspector_view()
			_panel_pos = _action_panel.position
			_panel_drag_grab = _pal_gui_pos(_panel_handle, ev.position) - _panel_pos
		else:
			_panel_drag_active = false
		_panel_handle.accept_event()
		return
	if ev is InputEventMouseMotion and _panel_drag_active:
		var p := _pal_gui_pos(_panel_handle, ev.position)
		_panel_pos = _clamp_panel_pos(p - _panel_drag_grab)
		_action_panel.position = _panel_pos
		_panel_handle.accept_event()
		queue_redraw()


func _type_name(id: String) -> String:
	# Prefer the localised tower name (l10n.gd), falling back to the sim's Russian
	# name when the key is absent or a legacy sim has no TYPES entry.
	var key := "tower.name." + id
	var tr := L10n.t(key)
	if tr != key:
		return tr
	return String(_types().get(id, {}).get("name", id))


## Localised stat label (rate/damage/range) with a fixed Russian fallback.
func _stat_label(st: String) -> String:
	var tr := L10n.t("stat.name." + st)
	if tr != "stat.name." + st:
		return tr
	return String(STAT_LABEL.get(st, st))


## Localised phase caption with a fixed Russian fallback.
func _phase_label(phase: String) -> String:
	var tr := L10n.t("ui.phase." + phase)
	if tr != "ui.phase." + phase:
		return tr
	return {"prep": "подготовка", "active": "идёт", "win": "😄 победа", "loss": "😟 поражение"}.get(phase, phase)


## Localised recipe name with a fixed Russian fallback.
func _recipe_name() -> String:
	var tr := L10n.t("recipe.name")
	if tr != "recipe.name":
		return tr
	return RECIPE_NAME


# ==========================================================================
# drawing
# ==========================================================================
func _draw() -> void:
	var W := _W
	var H := _H
	draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)), C_BG, true)

	# S7: the whole band between the command bar and the shop is the painted
	# glade, drawn once (no repeated grass squares, no seam). The board keeps its
	# coordinates and is drawn on top of it.
	_board_backdrop()
	_draw_board()
	if _ok():
		_draw_path()
		if _settings_store.get_bool("graphics", "show_grid"):
			_draw_grid()
		# Reduced-effects mode drops decorative overlays only — entities, path,
		# grid and selection feedback stay, so play remains fully legible.
		_draw_ranges()
		_draw_expedition_world()
		# 1.0.1: direct anchors of every BUILT loop come from sim.portal_endpoints()
		_draw_built_portals()
		# Long-lived zones/mines are gameplay-critical, so they render in every mode.
		_draw_zones()
		_draw_mines()
		_draw_links()
		_draw_towers()
		if _settings_store.get_bool("effects","shot_effects"):
			_bonds.draw_preparation(self,_reduced_effects)
			for event in _bonds.casts:
				_bonds.draw_cast(self,event,_reduced_effects)
		_draw_enemies()
		_vines.draw_bank(self,_origin,_cell,true)
		# S6: эффекты атак рисуются ПОВЕРХ тел (брызги попадания не должны прятаться
		# за силуэтом монстра) и всегда, но сокращённый режим обходится без частиц
		# (см. _shot_fx_primitives -> attack_fx.build(reduced=true)).
		_draw_shots()
		if _settings_store.get_bool("effects","shot_effects"):
			for event in _bonds.casts:
				_draw_combo(event)
			_draw_chorus_names()
		# HP — поверх эффектов: полоска здоровья всегда читается в бою.
		_draw_enemy_hp_over_fx()
		_draw_preview()
		if sim.has_method("try_combo"):
			var dragging_laser := _drag_on and _drag_type=="laser"
			var ghost := _drag_cell if dragging_laser else _hover
			if dragging_laser or (_build_type=="laser" and not _drag_on):
				if _in_board(ghost) and sim.build_error(ghost,"laser")=="":
					LaserArt.hint(self,ghost,true)
			elif _selected.x>=0 and sim.towers.has(_selected) and sim.towers[_selected].id=="laser":
				LaserArt.hint(self,_selected,false)

	_draw_bars(W, H)
	if _ok() and _settings_store.get_bool("graphics", "show_fps"):
		draw_string(_font_mono, Vector2(PAD, H - PALETTE_H - 8), "%d FPS" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_PAPER)

	# Exactly one modal draws at a time, mirroring _sync_modals()/_active_modal():
	# confirm > end > legend > pause. The end panel is a child Control and needs
	# no canvas dim; the others are drawn here.
	match _active_modal():
		MODAL_PAUSE:
			_draw_pause_overlay(W, H)
		MODAL_CONFIRM:
			_draw_dim(W, H)
		_:
			pass


## The fitted illustration occupies the whole band. Transform that base rect
## exactly like a world point: this preserves the fit composition and gives the
## backdrop the same zoom pivot and pan delta as the road, cells and entities.
func _board_backdrop_rect() -> Rect2:
	var band := _board_viewport()
	var view_scale := _cell / maxf(1.0, _base_cell)
	return Rect2(_origin + (band.position - _base_origin) * view_scale, band.size * view_scale)


## S7 field: art/glade.png across the FULL band — both empty side areas
## included, waterfalls untouched, one draw call so there is no seam anywhere.
func _board_backdrop() -> void:
	var band := _board_viewport()
	if GroveUI.field(self, _board_backdrop_rect(), Color(0.94, 0.99, 0.96)):
		for i in 12:
			var shade := Color(0.02,0.08,0.05,0.28*pow(1.0-i/12.0,2))
			draw_rect(Rect2(band.position+Vector2.DOWN*i*2,Vector2(band.size.x,2)),shade)
			draw_rect(Rect2(band.position+Vector2.DOWN*(band.size.y-2-i*2),Vector2(band.size.x,2)),shade)
		return
	# fallback: the carved plate (the S6 language) still fills the band.
	draw_style_box(_sb_panel, band)


var _world := preload("res://scripts/ui/living_world.gd").new()
var _forest := preload("res://scripts/ui/forest_edges.gd").new()

func _draw_board() -> void:
	if _grid_building():
		draw_rect(_board.grow(-Placement.RADIUS*_cell),Color(C_GOLD,0.48),false,1.0)


## S7: on the painted glade the grid is a whisper while the player is only
## looking at the field, and a clear guide the moment a build / link / attach is
## in hand. Same cells, same coordinates — only the contrast changes.
func _grid_building() -> bool:
	if _build_type != "" or _drag_on or _drag_type != "":
		return true
	if _attach_src.x >= 0:
		return true
	return false


func _draw_grid() -> void:
	var building := _grid_building()
	var a := 0.13 if building else 0.085
	var c := Color(C_GRID.r, C_GRID.g, C_GRID.b, a)
	for x in range(_bw + 1):
		var px := _origin.x + x * _cell
		draw_line(Vector2(px, _board.position.y), Vector2(px, _board.end.y), c, 1.0)
	for y in range(_bh + 1):
		var py := _origin.y + y * _cell
		draw_line(Vector2(_board.position.x, py), Vector2(_board.end.x, py), c, 1.0)

## Ordered routes the drawn road is built from (S5).
##   1. the Sim's actual path (what the primary wave walks);
##   2. on a fork map — BOTH arms via `Maps.route_for`, i.e. the same data the
##      Sim walks, so an arm with no enemy on screen still has its road;
##   3. every route an enemy really walks (`route_of`) — mock/custom sims that
##      carry their own routes without a map catalog.
## Duplicates are dropped, so the shared entrance/merge tail is one route.
func _road_routes() -> Array:
	var routes: Array = []
	if not (sim.path as Array).is_empty():
		routes.append(sim.path)
	var mid := ""
	if sim != null and sim is Object:
		var v: Variant = sim.get("map_id")
		if v != null:
			mid = String(v)
	if mid != "" and Maps.has(mid) and Maps.is_fork(mid):
		var m: Dictionary = Maps.resolve(mid)
		for arm in range((m.get("branches", []) as Array).size()):
			_append_route(routes, Maps.route_for(m, arm))
	if sim != null and sim.has_method("route_of"):
		for e in sim.enemies:
			var r: Variant = sim.route_of(e)
			if r is Array:
				_append_route(routes, r as Array)
	return routes


func _append_route(routes: Array, route: Array) -> void:
	if route.is_empty():
		return
	for known in routes:
		if known == route:
			return
	routes.append(route)


## The geometry the draw pass uses — exposed so tests judge the REAL data
## (cells, one pass per cell, segments, T-junctions), not a screenshot.
func _road_layout() -> Dictionary:
	return RoadLayout.build(_road_routes())


func _road_tiles() -> Array:
	return RoadLayout.tiles(_road_layout())


func _draw_path() -> void:
	# S5: the road is the full set of walkable cells (Sim.route_cells()), not just
	# sim.path — on a fork the second arm carries enemies and needs its road too.
	# One tile per cell: a shared entrance or merge tail is drawn exactly once.
	var layout: Dictionary = _road_layout()
	_forest.prepare(layout,Vector2(_bw,_bh))
	_forest.ground(self,_origin,_cell)
	for t in RoadLayout.tiles(layout):
		_draw_road_tile(t as Dictionary)
	if _settings_store.get_bool("effects","shot_effects"):
		_world.ground(self,_origin,_cell,_reduced_effects)
	_forest.foliage(self,_origin,_cell,sim.towers,0.0 if _reduced_effects else _anim_t,_grid_building(),_world.feet,_world.pressure)
	if not bool(layout.get("has_route", false)):
		return
	# start / end markers: one entrance, one tree (from the layout, not sim.path).
	var p0 := _cell_center(layout["entrance"] as Vector2i)
	var rf: Dictionary = _sprites.rift_draw(p0, _cell)
	if rf.has("texture"):
		_world.rift(self,p0,_cell,_reduced_effects)
		var r: Rect2 = rf.rect
		r = Rect2(p0+(r.position-p0)*(1+_world.pressure*0.16),r.size*(1+_world.pressure*0.16))
		draw_texture_rect(rf.texture,r,false,Color.WHITE.lerp(Color("e698ba"),_world.pressure*0.66))
		_draw_motes(r.get_center(), Color("df9eb5"), true)
	else:
		draw_circle(p0, _cell * 0.22, C_PAPER)
		_text_c(_font_mono, p0, "ВХОД", 11, C_BG)
	_draw_marker_end(_cell_center(layout["exit"] as Vector2i))


## One road cell. Straight/turn/cross use the road sprites; a T-junction has no
## sprite of its own, so it is a straight through-tile plus a stub of exactly the
## same width (a cross_4 tile would add a fourth, non-existent branch). Missing
## sprites keep the procedural dark-cell fallback.
func _draw_road_tile(t: Dictionary) -> void:
	var c: Vector2i = t["cell"] as Vector2i
	var kind := String(t["kind"])
	if kind == "":
		return
	var base_kind := kind
	if kind == "t_junction":
		var axis: Vector2i = t["axis"] as Vector2i
		base_kind = "horizontal" if axis.x != 0 else "vertical"
	var rd: Dictionary = _sprites.road_draw(base_kind, _cell_center(c), _cell)
	if not rd.has("texture"):
		var r := Rect2(Vector2(c) * _cell + _origin, Vector2(_cell, _cell))
		draw_rect(r, Color(C_DEEP.r, C_DEEP.g, C_DEEP.b, 0.5), true)
		return
	draw_texture_rect(rd["texture"], rd["rect"], false)
	if kind == "t_junction":
		_draw_road_stub(_cell_center(c), t["stub"] as Vector2i, t["axis"] as Vector2i)


## T-junction stub: the half of a straight tile's road band that lies outside the
## through band, taken from the sprite itself (same width, same texture, and the
## cut lands exactly on the through band's edge — no overlap, no extra arm).
func _draw_road_stub(ctr: Vector2, dir: Vector2i, axis: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	var vertical := absi(dir.y) == 1
	var probe: Dictionary = _sprites.road_draw("vertical" if vertical else "horizontal", ctr, _cell)
	if not probe.has("texture"):
		return
	var tex: Texture2D = probe["texture"]
	var rect: Rect2 = probe["rect"]
	var s := tex.get_size()
	var edge := RoadLayout.ROAD_EDGE
	var src := Rect2()
	var dst := Rect2()
	if dir == Vector2i(0, -1):
		src = Rect2(0, 0, s.x, s.y * edge)
		dst = Rect2(rect.position, Vector2(rect.size.x, rect.size.y * edge))
	elif dir == Vector2i(0, 1):
		src = Rect2(0, s.y * (1.0 - edge), s.x, s.y * edge)
		dst = Rect2(rect.position + Vector2(0, rect.size.y * (1.0 - edge)),
			Vector2(rect.size.x, rect.size.y * edge))
	elif dir == Vector2i(1, 0):
		src = Rect2(s.x * (1.0 - edge), 0, s.x * edge, s.y)
		dst = Rect2(rect.position + Vector2(rect.size.x * (1.0 - edge), 0),
			Vector2(rect.size.x * edge, rect.size.y))
	else:
		src = Rect2(0, 0, s.x * edge, s.y)
		dst = Rect2(rect.position, Vector2(rect.size.x * edge, rect.size.y))
	draw_texture_rect_region(tex, dst, src)


func _draw_motes(source: Vector2, tint: Color, rising: bool) -> void:
	if _reduced_effects:
		return
	for i in (11+_world.stage if rising else roundi(_world.health*13)):
		var seed := i * 2.39996
		var age := fposmod(seed + _anim_t * (0.20 + sin(seed) * 0.06), 1.0)
		var offset := Vector2(0.61 * sin(seed) + sin(5 * age + seed) * 0.21, age * 1.65 - 0.68)
		if rising:
			offset.y = -age * 1.4 + 0.18
			offset.x *= 0.73
		var p := source + offset * _cell
		var alpha := sin(age * PI)
		draw_circle(p, _cell * 0.065, Color(tint, 0.16 * alpha))
		draw_circle(p, _cell * 0.024, Color(tint, alpha))


func _draw_marker_end(e: Vector2) -> void:
	var yg: Dictionary = _sprites.yggdrasil_draw(e, _cell)
	if yg.has("texture"):
		_world.tree(self,yg.rect,yg.texture,_cell,_reduced_effects)
		_draw_motes(yg.rect.get_center(), Color("b86838").lerp(Color("ffda77"),_world.health), false)
		return
	var r := _cell * 0.26
	var col := C_ACCENT
	# diamond crystal = the tree to defend
	var pts := PackedVector2Array([e + Vector2(0, -r), e + Vector2(r, 0), e + Vector2(0, r), e + Vector2(-r, 0)])
	draw_colored_polygon(pts, col)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), C_PAPER, 1.5, true)


func _draw_ranges() -> void:
	# range of selected tower, or of the tower type being previewed
	if _selected.x >= 0 and not _tower_at(_selected).is_empty():
		_draw_range_ring(_selected, float(sim.tower_range(_selected)), C_ACCENT)
	elif _drag_on and _settings_store.get_bool("effects","range_hint") and _in_board(_drag_cell):
		_draw_range_ring(_drag_cell,float(_types().get(_drag_type,{}).get("range",0)),C_ACCENT,true)
	elif _settings_store.get_bool("effects", "range_hint") and _build_type != "" and _in_board(_hover) and _tower_at(_hover).is_empty():
		var info: Dictionary = _types().get(_build_type, {})
		_draw_range_ring(_hover, float(info.get("range", 0.0)), C_ACCENT, true)


func _draw_range_ring(c: Vector2i, rng: float, col: Color, ghost: bool = false) -> void:
	if rng <= 0.0:
		return
	var rr := rng * _cell
	var ctr := _cell_center(c)
	var gold := Color("ffe29c") if not ghost else Color("c4deb3")
	draw_circle(ctr,rr,Color(gold,0.043),true,-1,true)
	for step in 6:
		draw_arc(ctr,rr-step*1.7,0,TAU,112,Color(gold,0.11*(1.0-step/6.0)),2,true)
	draw_arc(ctr,rr,0,TAU,120,Color(gold,0.7),1.35,true)
	var phase := 0.0 if _reduced_effects else _anim_t*0.075
	for i in 16:
		var a := TAU*i/16
		var v := Vector2.from_angle(a)
		var tangent := v.orthogonal()
		var p := ctr+v*rr
		if i%4==0:
			var gem := PackedVector2Array([p-v*7,p+tangent*4,p+v*7,p-tangent*4])
			draw_colored_polygon(gem,Color("58391b"))
			gem.append(gem[0])
			draw_polyline(gem,gold,1.5,true)
			draw_circle(p,1.8,C_PAPER)
		else:
			draw_line(p-v*3,p+v*2,Color(gold,0.8),1.4,true)
	for j in 4:
		var start := phase+j*PI*0.5
		draw_arc(ctr,rr-5,start,start+0.38,18,Color(gold,0.64),1.4,true)


func _exp_texture(path: String) -> Texture2D:
	if not _exp_tex_cache.has(path):
		_exp_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _exp_tex_cache[path] as Texture2D

func _route_screen_point(route: Array, progress: float) -> Vector2:
	if route.is_empty():
		return Vector2.ZERO
	if progress <= 0.0:
		return _w2s(Placement.point(route[0]))
	if progress >= float(route.size() - 1):
		return _w2s(Placement.point(route[route.size() - 1]))
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	var a: Vector2 = Placement.point(route[i])
	var b: Vector2 = Placement.point(route[i + 1])
	return _w2s(a.lerp(b, f))

func _draw_supply_preview_world() -> void:
	if not _expedition_field():
		return
	var trees: Variant = sim.get("_second_trees")
	if trees is Array:
		for tree_value in trees as Array:
			var tree: Dictionary = tree_value
			var wp: Vector2 = tree.get("point", Vector2.ZERO)
			var sp: Vector2 = _w2s(wp)
			var ttl: float = float(tree.get("ttl", 0.0))
			draw_arc(sp, _cell * 0.36, 0.0, TAU, 20, Color(0.75, 0.95, 0.45, 0.65), 2.0, true)
			draw_line(sp + Vector2(0, _cell * 0.22), sp + Vector2(0, -_cell * 0.24), Color(0.84, 0.67, 0.32), 3.0, true)
			draw_circle(sp + Vector2(0, -_cell * 0.26), _cell * 0.11, Color(0.55, 0.86, 0.42, 0.85))
			draw_string(_font_mono, sp + Vector2(_cell * 0.42, -_cell * 0.18), "%.1f" % ttl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)
	if _supply_mode == "":
		return
	if _supply_mode in ["last_argument_target", "second_tree"] and not _supply_point.is_empty():
		var route: Array = _supply_point.get("route", [])
		var progress: float = float(_supply_point.get("progress", 0.0))
		var span: float = 1.2 if _supply_mode == "last_argument_target" else 0.5
		if not route.is_empty():
			var lo: float = clampf(progress - span, 0.0, float(route.size() - 1))
			var hi: float = clampf(progress + span, 0.0, float(route.size() - 1))
			var a: Vector2 = _route_screen_point(route, lo)
			var b: Vector2 = _route_screen_point(route, hi)
			var col := Color("ffb35c") if _supply_mode == "last_argument_target" else Color("79d76a")
			draw_line(a, b, Color(col, 0.78), 7.0, true)
			draw_arc(b, 8.0, 0.0, TAU, 20, col, 2.0, true)
			var center: Vector2 = _route_screen_point(route, progress)
			draw_circle(center, 6.0, col)
			if _supply_mode == "last_argument_target":
				draw_line(_cell_center(_supply_cell), center, Color("ffcf8a"), 2.0, true)
				draw_string(_font_mono, center + Vector2(10, -10), "Последний залп", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)
	if _supply_mode == "last_argument_cell" or _supply_mode == "last_argument_target":
		for c in sim.towers:
			var t: Dictionary = sim.towers[c]
			if sim.ATTACKERS.has(String(t.get("id", ""))):
				var p: Vector2 = _cell_center(c)
				draw_arc(p, _cell * 0.34, 0.0, TAU, 24, Color("ffcf8a") if c == _supply_cell or _supply_mode == "last_argument_cell" else Color("ffe29c66"), 2.0, true)
		if _supply_cell != Vector2i(-1, -1) and _supply_mode == "last_argument_cell":
			draw_arc(_cell_center(_supply_cell), _cell * 0.38, 0.0, TAU, 24, Color("ffcf8a"), 3.0, true)
	if _supply_mode == "second_tree" and not _supply_point.is_empty():
		pass
	if _supply_mode == "giant_ashes" and _supply_wave >= 0:
		for e in sim.enemies:
			if int(e.get("wave", -1)) == _supply_wave and float(e.get("hp", 0.0)) > 0.0:
				var ep: Vector2 = _w2s(sim._e_pos(e))
				draw_arc(ep, _cell * 0.42, 0.0, TAU, 20, Color("c895ff"), 2.0, true)
	if _supply_mode == "twin_coin_positions":
		if _supply_coin_source != Vector2i(-1, -1):
			draw_arc(_cell_center(_supply_coin_source), _cell * 0.42, 0.0, TAU, 28, Color("ffcf6a"), 3.0, true)
		for pcell in _supply_coin_positions:
			var sp2: Vector2 = _cell_center(pcell)
			var anchor: Texture2D = _exp_texture("res://assets/expedition/fx/anchor.svg")
			if anchor != null:
				draw_texture_rect(anchor, Rect2(sp2 - Vector2(20, 20), Vector2(40, 40)), false, Color(1.0, 0.86, 0.52, 0.92))
			else:
				draw_arc(sp2, _cell * 0.28, 0.0, TAU, 24, Color("ffcf6a"), 2.0, true)
			draw_circle(sp2, _cell * 0.13, Color(0.85, 0.62, 0.88, 0.7))

func _draw_expedition_world() -> void:
	if not _expedition_field():
		return
	var mirror_on: bool = bool(sim.mirror_enabled)
	if mirror_on and bool(sim.mirror_axis_set):
		var sa: Vector2 = _w2s(sim.mirror_axis_a)
		var sb: Vector2 = _w2s(sim.mirror_axis_b)
		draw_line(sa, sb, Color(0.72, 0.45, 0.96, 0.72), 2.0, true)
		var axis_tex: Texture2D = _exp_texture("res://assets/expedition/fx/axis.svg")
		for point in [sa, sb]:
			if axis_tex != null:
				draw_texture_rect(axis_tex, Rect2(point - Vector2(18, 18), Vector2(36, 36)), false, Color(0.90, 0.72, 1.0, 0.95))
			else:
				draw_circle(point, 6.0, Color("c38bff"))
		var projections: Dictionary = sim.mirror_projections()
		for src in projections.keys():
			var proj: Vector2i = projections[src]
			var from: Vector2 = _cell_center(src)
			var to: Vector2 = _cell_center(proj)
			draw_line(from, to, Color(0.62, 0.39, 0.82, 0.18), 1.0, true)
			draw_circle(to, _cell * 0.24, Color(0.55, 0.30, 0.72, 0.16))
			draw_arc(to, _cell * 0.29, 0.0, TAU, 28, Color("b884ff"), 2.0, true)
			draw_arc(to, _cell * 0.22, 0.0, TAU, 24, Color("e8c56a"), 1.0, true)
	if _axis_mode and _axis_pending_a != null:
		var pa: Vector2 = _w2s(_axis_pending_a as Vector2)
		draw_circle(pa, 7.0, Color("f0c46a"))
		draw_arc(pa, 13.0, 0.0, TAU, 20, Color("f0c46a"), 2.0, true)
	_draw_supply_preview_world()

func _draw_links() -> void:
	if sim.has_signal("formation_fired"):
		_bonds.draw(self,_reduced_effects,_settings_store.get_bool("effects","shot_effects"))
	if _attach_src.x >= 0:
		for cell in sim.towers:
			if cell!=_attach_src and sim.attach_error(_attach_src,cell)=="":
				BondArt.light(self,_cell_center(cell),_cell*0.63,C_GOLD,0.84)


func _draw_combo(event: Dictionary) -> void:
	if event.code[0] in ["R","T","S","I","B","G","Y","P"]:
		return # The object on the board carries its own impact.
	var id: String = Combos.TYPES[event.code[0]]
	var age: float = event.age
	var p := _w2s(event.to+PaintedFx.HIT_OFFSET)
	var start := _w2s(PaintedFx.muzzle(id,event.from,event.to))
	var onset := 0.0 if _reduced_effects else _bonds.Chorus.IMPACT
	var t := (age-onset)/0.83
	if t<=0 or t>=1:
		return
	var hits := PackedVector2Array()
	for i in mini(event.targets.size(),4 if _bonds.quiet else 7):
		var point: Vector2 = _victim_points.get(event.targets[i],_w2s(event.hits[i]+PaintedFx.HIT_OFFSET))
		hits.append(point)
	Magic.combo(self,event,p,start,_cell,t,hits,_reduced_effects)


func _draw_chorus_names() -> void:
	# Anchor each caption to the actual group. Do not pile titles onto the same
	# target, or let them cover the wave strip at the edge of the field.
	if _reduced_effects or not _settings_store.get_bool("effects","shot_effects"):
		return
	var bounds := _board_viewport().grow(-6)
	var labels := []
	for event in _bonds.casts:
		if _bonds.quiet and labels.size()>=2:
			break
		var title: String = Combos.TABLE[event.code][0]
		var width := _font_head.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+12
		var anchor := _w2s(event.from)
		for cell in event.members:
			anchor.y = minf(anchor.y,_cell_center(cell).y)
		if not bounds.has_point(_w2s(event.from)):
			continue
		var orbiting: bool = event.code.begins_with("R")
		var mid := anchor-Vector2(0,_cell*(1.63 if orbiting else 0.78)+12)
		mid.x = clampf(mid.x,bounds.position.x+width/2,bounds.end.x-width/2)
		if mid.y<bounds.position.y+10:
			mid.y = _w2s(event.from).y+_cell*0.52+12
		var rect := Rect2(mid-Vector2(width*0.5,10),Vector2(width,20))
		if labels.any(func(r): return r.intersects(rect)):
			continue
		labels.append(rect)
		var fade := smoothstep(0.1,0.28,event.age)*(1-smoothstep(0.58 if orbiting else 0.92,0.92 if orbiting else 1.36,event.age))
		_text_c(_font_head,mid,title,14,Color(BondArt.PALE,fade))


func _draw_shots() -> void:
	if not _settings_store.get_bool("effects", "shot_effects"):
		return
	# Bounded: only the newest MAX_SHOT_VFX events are drawn so a crowded wave
	# can never flood the board (1.0.1 "заведомо ограничить визуальные события").
	var n: int = sim.shots.size()
	var start: int = maxi(0, n - MAX_SHOT_VFX)
	_routes.draw(self,_reduced_effects)
	var legacy: Array = []
	for i in range(start, n):
		var s = sim.shots[i]
		if s.get("kind") in ["satellite","nova"] and sim.has_method("try_combo"):
			continue
		if s.get("kind","") in _routes.DURATIONS or s.get("kind","") in ["roots","recipe_roots"]:
			continue # The persistent ground growth already represents this hit.
		if s.get("kind","") in ["talent","relay","focus","arc","satellite"]:
			_draw_talent(s)
			continue
		if s.kind == "combo":
			continue
		# S7: у видов с рисованной анимацией старой геометрии больше нет.
		if _should_draw_legacy_marker(s):
			legacy.append(s)
	# Старый слой: только особые эффекты, которым текстура не замена
	# (портал, резонанс, электричество, семена).
	for ls in legacy:
		_draw_shot_marker(ls)
	for p in _shot_fx_primitives(legacy):
		_draw_fx_primitive(p)
	# S7: рисованные кадры атак из атласов — вместо прежних линий и кругов.
	_draw_painted_fx()
	if sim.has_method("try_combo"):
		LaserArt.links(self,sim.lasers)
		VolleyArt.draw(self,sim.volley,_reduced_effects)


## S7: true, если у вида остался старый маркер (особый эффект).
func _should_draw_legacy_marker(s: Dictionary) -> bool:
	return s.get("kind","") not in ["roots","recipe_roots"] and not _painted_kind(String(s.get("kind", "")))


func _painted_kind(kind: String) -> bool:
	return PaintedFx.is_painted(kind)


## S7: игровые часы эффектов. События sim.shots живут 0.09 c, поэтому каждое
## ловится один раз и доигрывается; на паузе dt=0 (кадр замирает), на смене
## матча (phase=prep) очередь сбрасывается, ускорение боя ускоряет анимацию.
func _tick_painted(dt: float) -> void:
	if not _ok():
		_painted_fx.reset()
		return
	if String(sim.phase) == "prep":
		if not _painted_fx.events.is_empty():
			_painted_fx.reset()
		return
	var speed: float = maxf(1.0, float(sim.get("speed")))
	var paused := bool(sim.get("paused"))
	var sdt: float = 0.0 if paused else minf(dt * speed, 0.10)
	_painted_fx.advance(sdt)
	if paused or String(sim.phase) != "active":
		return
	_painted_fx.observe(sim.shots, {"max_shots": MAX_SHOT_VFX})
	_painted_fx.aim_lashes(_prev_enemy_pos)


## S7: тестовый хук — поставить все живые эффекты на долю жизни (съёмка фаз).
## Работает только на событиях без потока (у лазера своя непрерывная жизнь).
func _painted_seek(frac: float) -> void:
	for ev in _painted_fx.events:
		if bool(ev.get("stream", false)):
			continue
		ev["age"] = float(ev["life"]) * clampf(frac, 0.0, 0.999)


## S7: спрайты атак из атласов. Рисуются в экранных координатах с поворотом
## вокруг центра кадра (ракета/комета — по касательной траектории).
func _draw_painted_fx() -> void:
	var draws: Array = _painted_fx.draw_list({"cell": _cell, "origin": _origin,
		"reduced": _reduced_effects})
	if draws.is_empty():
		return
	# A stream follows the latest aim of one emitter, including moving targets.
	for ev in _painted_fx.events:
		if not ev.stream:
			continue
		var a := _w2s(ev.from + PaintedFx.LASER_OFFSET)
		var b := _w2s(ev.to + PaintedFx.HIT_OFFSET)
		var alpha := clampf((ev.hold - _painted_fx.clock) / 0.06,0,1)
		var source := Placement.key(ev.from)
		var power := 5.0
		if sim.has_method("try_combo"):
			if sim.lasers.feeds.has(source) or not sim.towers.has(source):
				continue
			power = sim.lasers.power.get(source,5)
			if sim.volley.mirrors.has(source):
				var facet := _w2s(sim.volley.mirrors[source]+PaintedFx.HIT_OFFSET)
				LaserArt.stream(self,a,facet,power,alpha,true)
				a = facet
		LaserArt.stream(self,a,b,power,alpha)
	for d in draws:
		draw_set_transform(Vector2.ZERO)
		if d.tag=="tentacle":
			Tendril.draw(self,d,_cell,_reduced_effects)
			continue
		if d.tag=="laser_src":
			BondArt.light(self,d.center,_cell*0.24,BondArt.ink("laser"),d.alpha)
			continue
		if Projectiles.draw(self,d,_cell,_reduced_effects) or Impacts.draw(self,d,_cell,_reduced_effects):
			continue
		var tex: Texture2D = PaintedFx.frame_texture(String(d["book"]), int(d["row"]),
			int(d["col"]))
		if tex == null:
			continue
		var tint: Color = d["tint"]
		if tint.a <= 0.02:
			continue
		var size_v: Vector2 = d["size"]
		draw_set_transform(d["center"], float(d["rot"]), Vector2.ONE)
		draw_texture_rect(tex, Rect2(-size_v * 0.5, size_v), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Place health bars once, after the combat layer.
var _victim_points := {}
var _health_bars := []
var _statuses := preload("res://scripts/ui/status_icons.gd").new()
var _active_areas := []

func _draw_enemy_hp_over_fx() -> void:
	_statuses.draw(self,_health_bars,_board_viewport().grow(-2),_cell)


func _get_tooltip(at_position: Vector2) -> String:
	if _active_modal()==MODAL_NONE:
		return _statuses.tooltip(at_position)
	return ""


## Один маркер события — ровно то, что HUD рисовал до S6 (1.0.1 effects contract).
func _draw_shot_marker(s: Dictionary) -> void:
	var v := _shot_visual(s)
	var col: Color = v["color"]
	var a := _w2s(s.get("from", Vector2.ZERO))
	var b := _w2s(s.get("to", Vector2.ZERO))
	match String(v["style"]):
		"disc":
			var r: float = maxf(3.0, float(v["radius"]) * _cell)
			draw_circle(b, r, Color(col.r, col.g, col.b, 0.16))
			draw_arc(b, r, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.7), 2.0, true)
			draw_circle(b, 3.0, col)
		"burst":
			var r2: float = maxf(3.0, float(v["radius"]) * _cell)
			draw_circle(b, r2, Color(col.r, col.g, col.b, 0.22))
			draw_arc(b, r2, 0.0, TAU, 24, col, 2.0, true)
		"bolt":
			_draw_bolt(a, b, col)
		"teleport":
			draw_dashed_line(a, b, Color(col.r, col.g, col.b, 0.9), float(v["width"]), 10.0, true)
			_draw_arrow_head(a, b, col)
			draw_circle(a, 4.0, col)
			draw_circle(b, 4.0, col)
		"resonance":
			# Amplified electric impulse (Резонансный лазер): a bolt plus a bright
			# ring at the struck point, visually distinct from a plain electric shot.
			_draw_bolt(a, b, col)
			draw_arc(b, maxf(4.0, _cell * 0.28), 0.0, TAU, 28, col, 2.5, true)
			draw_circle(b, 4.0, col)
		"line":
			# Обычная турель: постоянной линии нет. Путь читают сияние на вершине,
			# подвижное ядро и брызги попадания (attack_fx); здесь только точка удара,
			# иначе кадры 10 % и 50 % совпадали.
			draw_circle(b, 3.0, col)
		_:
			draw_line(a, b, Color(col.r, col.g, col.b, 0.85), float(v["width"]), true)
			draw_circle(b, 3.0, col)


## S6: примитивы фаз из scripts/ui/attack_fx.gd. Чистая функция: sim не меняется,
## рандома и времени движка нет, поэтому кадр на паузе идентичен.
func _shot_fx_primitives(shots: Array) -> Array:
	return AttackFx.build(shots, {
		"cell": _cell,
		"origin": _origin,
		"reduced": _reduced_effects,
		"ttl_max": _shot_ttl_max(),
		"max_shots": MAX_SHOT_VFX,
		"budget": AttackFx.MAX_PRIMITIVES,
		"particles": AttackFx.MAX_PARTICLES,
		"color_of": Callable(self, "_shot_color"),
	})


## Порог ttl берётся из sim.SHOT_TTL (событие живёт ровно столько), с безопасным
## резервом, если хост-сим его не объявляет.
func _shot_ttl_max() -> float:
	if sim == null:
		return AttackFx.DEFAULT_TTL
	var sc = sim.get_script()
	if sc != null and sc.has_method("get_script_constant_map"):
		var map: Dictionary = sc.get_script_constant_map()
		if map.has("SHOT_TTL"):
			return maxf(0.0001, float(map["SHOT_TTL"]))
	return AttackFx.DEFAULT_TTL


func _draw_fx_primitive(p: Dictionary) -> void:
	var c: Color = p.get("c", Color.WHITE)
	if c.a <= 0.01:
		return
	match String(p.get("t", "")):
		"line":
			var a: Vector2 = p["a"]
			var b: Vector2 = p["b"]
			if bool(p.get("dash", false)):
				draw_dashed_line(a, b, c, float(p.get("w", 1.5)), 8.0, true)
			else:
				draw_line(a, b, c, float(p.get("w", 1.5)), true)
		"poly":
			var pts: Array = p.get("pts", [])
			if pts.size() >= 2:
				draw_polyline(PackedVector2Array(pts), c, float(p.get("w", 1.5)), true)
		"disc":
			draw_circle(p["p"], float(p.get("r", 2.0)), c)
		"ring":
			draw_arc(p["p"], float(p.get("r", 3.0)), 0.0, TAU, 24, c,
				float(p.get("w", 1.5)), true)
		"tri":
			var tri: Array = p.get("pts", [])
			if tri.size() == 3:
				draw_colored_polygon(PackedVector2Array(tri), c)


## true, если HUD рисует для события статическую линию во всю длину пути.
## У обычной турели её нет: путь читают фазы attack_fx (сияние, ядро, брызги).
func _uses_static_line(s: Dictionary) -> bool:
	return String(_shot_visual(s).get("style", "line")) != "line"


## 1.0.1 effects contract: map one sim.shots entry (from/to world units, kind, and
## an optional radius) to a recognisable cosmetic primitive. Pure and read-only;
## never touches sim state or balance. Falls back to a plain coloured line.
func _shot_visual(s: Dictionary) -> Dictionary:
	var kind := String(s.get("kind", "turret"))
	var col := _shot_color(kind)
	var width := 2.0
	var radius := 0.0
	var style := "line"
	match kind:
		"rocket":
			style = "burst"; width = 3.0; radius = maxf(0.5, float(s.get("radius", 0.9)))
		"curse":
			style = "wavy"; width = 2.0
		"fire":
			style = "disc"; width = 2.0; radius = maxf(1.0, float(s.get("radius", 1.3)))
		"cold":
			style = "shard"; width = 2.5
		"electric":
			style = "bolt"; width = 2.0
		"roots":
			style = "disc"; width = 2.5; radius = maxf(0.8, float(s.get("radius", 1.2)))
		"seeds":
			style = "mine"; width = 2.0
		"portal":
			style = "teleport"; width = 3.0
		"recipe_roots":
			style = "disc"; width = 3.0; radius = maxf(1.0, float(s.get("radius", 1.8)))
		"resonance":
			style = "resonance"; width = 3.0
		_:
			style = "line"; width = 2.0
	return {"kind": kind, "color": col, "width": width, "radius": radius, "style": style}


func _draw_bolt(a: Vector2, b: Vector2, col: Color) -> void:
	# A short jagged polyline reads as an electric discharge without a texture.
	var pts := PackedVector2Array()
	var seg := 5
	for i in range(seg + 1):
		var t := float(i) / float(seg)
		var p := a.lerp(b, t)
		if i > 0 and i < seg:
			p += Vector2(0, (1.0 if i % 2 == 0 else -1.0) * maxf(2.0, _cell * 0.12))
		pts.append(p)
	draw_polyline(pts, col, 2.0, true)
	draw_circle(b, 3.0, col)


func _draw_arrow_head(frm: Vector2, to: Vector2, col: Color) -> void:
	var d := to - frm
	if d.length() < 1.0:
		return
	var n := d.normalized()
	var side := Vector2(-n.y, n.x)
	var tip := frm.lerp(to, 0.6)
	var size := maxf(6.0, _cell * 0.16)
	draw_colored_polygon(PackedVector2Array([tip, tip - n * size + side * size * 0.6, tip - n * size - side * size * 0.6]), col)


## Long-lived zones (fire/roots/recipe growth) reuse the runtime list as safe,
## read-only cosmetic data.
var _fires := preload("res://scripts/ui/road_fire.gd").new()
var _vines := preload("res://scripts/ui/road_vines.gd").new()

func _draw_zones() -> void:
	_active_areas.clear()
	if sim.has_method("route_cells"):
		_fires.prepare(sim.road_strokes)
		_vines.prepare(sim.road_strokes,0.0 if _reduced_effects else _painted_fx.clock)
	var fx = sim.get("_fx")
	if fx == null:
		return
	var zones = fx.get("zones")
	if not (zones is Array):
		return
	_draw_painted_zones(zones)


## Flames and gas rise under the pack. Vines share a road-bound thicket.
func _draw_painted_zones(zones: Array) -> void:
	var towers = sim.towers if sim != null else {}
	var patches := {}
	for z in zones:
		var v := _painted_fx.zone_visual(z,towers,_cell,_origin,_painted_fx.clock,_reduced_effects)
		if v.is_empty() or v.alpha <= 0.0:
			continue
		# Reapplications extend the footprint without stacking brightness.
		v.effect = z.get("effect","fire")
		v.world = z.pos
		v.radius = z.radius
		var key := [z.pos,z.radius,v.row,v.effect]
		if not patches.has(key) or patches[key].alpha < v.alpha:
			patches[key] = v
	_active_areas = patches.values()
	for v in _active_areas:
		if v.rooted or v.effect in ["sprout","bind"]:
			_vines.grow(v.world,v.radius,v.alpha)
			continue
		if v.effect=="fire":
			_fires.burn(v.world,v.radius,v.alpha)
		else:
			Magic.zone(self,v.effect,v.center,v.size.x*0.5,_cell,0.0 if _reduced_effects else _painted_fx.clock,v.alpha)
	if not _fires.burning.is_empty():
		for e in sim.enemies:
			_fires.shade(_enemy_draw_pos(e))
		_fires.draw(self,_origin,_cell,_painted_fx.clock,_reduced_effects)

	var bind := 0.0
	if sim.has_method("cast_roots") and sim.roots_left>0:
		bind = smoothstep(0,0.16,sim.ROOT_DURATION-sim.roots_left)*smoothstep(0,0.3,sim.roots_left)
	if bind>0 or _vines.has_growth():
		for e in sim.enemies:
			var held := smoothstep(0,0.22,e.get("holds",{}).get("snare",0.0))
			_vines.catch_at(_enemy_draw_pos(e),held,bind)
	_vines.draw_bank(self,_origin,_cell,false)


func _draw_mines() -> void:
	var fx = sim.get("_fx")
	if fx == null:
		return
	var mines = fx.get("mines")
	if not (mines is Array):
		return
	for m in mines:
		var c := _w2s(m.get("pos", Vector2.ZERO))
		var r := maxf(6.0, _cell * 0.17)
		if m.get("arming",0)>0:
			r *= 1.0-smoothstep(0.0,0.31,m.arming)
		draw_circle(c+Vector2.DOWN*r*0.25,r,Color("231409aa"))
		if m.get("combo",false):
			Magic.paint(self,Magic.SPIKES,c,r*1.95,0.95)
			if m.has("graft"):
				var letter: String = m.graft[-1]
				Magic.paint(self,Magic.ELEMENT[letter],c-Vector2(0,r*0.64),r*1.31,0.95)
		else:
			draw_texture_rect(Parts.part("seeds"),Rect2(c-Vector2.ONE*r,Vector2.ONE*r*2),false)


func _zone_visual(z: Dictionary) -> Dictionary:
	var recipe: bool = bool(z.get("recipe", false))
	var col: Color = Color("6ee7a0") if recipe else C_ENEMY
	var ttl := float(z.get("ttl", 0.0))
	return {"color": col, "radius": float(z.get("radius", 1.0)), "alpha": clampf(ttl / 2.0, 0.12, 0.5)}


func _mine_visual(_m: Dictionary) -> Dictionary:
	return {"color": C_OK, "radius": 0.22}


## Presentation-only: each attack type gets a recognisable shot colour so an M2
## attack reads on the board. Never touches sim state or balance (M4 optional).
func _shot_color(kind: String) -> Color:
	match kind:
		"laser":
			return C_PAPER
		"poison", "seeds":
			return C_OK
		"fire", "rocket":
			return C_ENEMY
		"cold":
			return C_ACCENT.lightened(0.25)
		"electric":
			return Color("ffe066")
		"curse":
			return Color("c792ea")
		"roots":
			return C_OK.darkened(0.15)
		"portal":
			return Color("8fd3ff")
		"recipe_roots":
			return Color("6ee7a0")
		"resonance":
			return Color("9df0ff")
		_:
			return C_ACCENT


# The ground pivot never turns. The upper assembly has its own bearing,
# and the same local pivot is used when a projectile leaves the sprite.
var _bearing := {}
var _recoil := {}
var _last_pose := {}
var _tracking := {}
var _aim_clock := 0.0

const Actors := preload("res://scripts/ui/board_actors.gd")

func _tick_aim(dt: float) -> void:
	Actors.tick_aim(self, dt)

func _draw_assembly(c: Vector2i,t: Dictionary,center: Vector2) -> void:
	Actors.draw_assembly(self, c, t, center)

func _charge_bar(p: Vector2, unit: float, fill: float, color: Color) -> void:
	Actors.charge_bar(self, p, unit, fill, color)

func _draw_satellite(p: Vector2,angle: float,factor := 1.0) -> void:
	Actors.draw_satellite(self, p, angle, factor)

func _draw_talent(ev: Dictionary) -> void:
	Actors.draw_talent(self, ev)

func _draw_towers() -> void:
	Actors.draw_towers(self)

func _actor_scale(e: Dictionary,form: String) -> float:
	return Actors.actor_scale(self, e, form)

func _lane_position(e: Dictionary) -> Vector2:
	return Actors.lane_position(self, e)

func _enemy_draw_pos(e: Dictionary) -> Vector2:
	return Actors.enemy_draw_pos(self, e)

func _draw_enemies() -> void:
	Actors.draw_enemies(self)

func _enemy_marks(e: Dictionary) -> Array:
	return Actors.enemy_marks(self, e)

func _enemy_form(e: Dictionary) -> String:
	return Actors.enemy_form(self, e)

func _enemy_dir(e: Dictionary) -> String:
	return Actors.enemy_dir(self, e)

func _draw_chaos_marker(c: Vector2, r: float, kind: String, col: Color) -> void:
	Actors.draw_chaos_marker(self, c, r, kind, col)

func _draw_placement(c: Vector2i,id: String,ink: Color) -> void:
	var center := _cell_center(c)
	for other in sim.towers:
		if Placement.near(c,other) and not (id=="laser" and sim.towers[other].id=="laser"):
			draw_line(center,_cell_center(other),Color(ink,0.65),1.5,true)
	# Indicate the actual curb nearest the cursor, including bends.
	if sim.has_method("route_cells"):
		var world := Placement.point(c)
		var nearest := Placement.nearest_road(world,sim.road_strokes,Placement.CLEARANCE+0.28)
		if nearest.is_finite() and world != nearest:
			var outward := nearest.direction_to(world)
			var edge := _w2s(nearest+outward*RoadLayout.BAND*0.5)
			var tangent := outward.orthogonal()*_cell*0.15
			draw_line(edge-tangent,edge+tangent,ink,2.0,true)
			draw_line(edge,center-outward*_cell*Placement.RADIUS,ink,1.6,true)
	draw_circle(center,_cell*Placement.RADIUS,Color(ink,0.16))
	draw_arc(center,_cell*Placement.RADIUS,0,TAU,36,ink,2,true)
	Parts.draw(self,id,center,_cell*Placement.ART_SCALE,center+PaintedFx.pivot(id)*_cell,0,0,0,0,Color(1,1,1,0.72))


func _draw_preview() -> void:
	if sim.has_method("try_combo"):
		preload("res://scripts/ui/crossing_hint.gd").draw(self)
	# 1.0.1 drag & drop ghost: follows the pointer, tinted valid/invalid with the
	# refusal reason drawn on the cell.
	if _drag_on:
		_draw_drag_ghost()
	# ghost of tower being placed (tap-select path)
	if _build_type != "" and _in_board(_hover) and _tower_at(_hover).is_empty():
		var ctr := _cell_center(_hover)
		var s := _cell * 0.74
		var rect := Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s))
		var ok: bool = sim.buildable(_hover)
		if sim.has_method("build_error"):
			ok = ok and String(sim.build_error(_hover, _build_type)) == ""
		var col := C_HEALTH if ok else C_ENEMY
		_draw_placement(_hover,_build_type,col)
	# portal guidance (§7, §11.3; 1.0.1: allowed cells + direction + refusal reason)
	if _build_type == "portal" or (_drag_on and _drag_type=="portal"):
		_draw_portal_guidance()
	# attach preview line
	if _attach_src.x >= 0:
		var a := _cell_center(_attach_src)
		var b := _pointer if not _in_board(_hover) else _cell_center(_hover)
		var col := C_ACCENT
		var valid := false
		if _in_board(_hover) and not _tower_at(_hover).is_empty():
			valid = String(sim.attach_error(_attach_src, _hover)) == ""
			col = C_OK if valid else C_ENEMY
		draw_dashed_line(a, b, col, 2.5, 8.0, true)
		# highlight candidate hosts
		for k in sim.towers.keys():
			var cell := k as Vector2i
			if cell == _attach_src:
				continue
			if String(sim.attach_error(_attach_src, cell)) == "":
				var hr := Rect2(_cell_center(cell) - Vector2.ONE*_cell*0.5, Vector2(_cell, _cell)).grow(-4)
				draw_rect(hr, Color(C_OK.r, C_OK.g, C_OK.b, 0.12), true)
				draw_rect(hr, C_OK, false, 3.0)


## 1.0.1: persistent anchors for every BUILT temporal loop, taken from the sim's
## portal_endpoints() (entry/exit path indices). A sim without the method simply
## draws nothing — the HUD never invents anchors or crashes.
func _draw_built_portals() -> void:
	if not _ok():
		return
	if not sim.has_method("portal_endpoints"):
		return
	for k in sim.towers.keys():
		var cell := k as Vector2i
		if String((sim.towers[k] as Dictionary).get("id", "")) != "portal":
			continue
		var ep := _portal_endpoints(cell)
		if ep.is_empty() or String(ep.get("error", "")) != "":
			continue
		_draw_gate(ep,_selected==cell,false)


func _draw_gate(ep: Dictionary,arrows: bool,preview: bool) -> void:
	var anchors := {}
	for trace: PackedVector2Array in ep.traces:
		if trace.size()<2:
			continue
		var path := _routes.on_road(trace,sim.road_strokes)
		if arrows:
			_routes.trace(self,path,0.0 if _reduced_effects else _anim_t,0.95)
		anchors[path[0]] = true
		anchors[path[-1]] = false
	# A shared entrance at a fork can have two different exits.
	for point in anchors:
		var entry: bool = anchors[point]
		var center := _w2s(point)
		var dial := _sprites.tex("rift.entry" if entry else "rift.exit")
		if dial!=null:
			draw_texture_rect(dial,_portal_dial_rect(dial,center,_cell),false,Color(1,0.89,0.80))
		if preview or dial==null:
			var label := "ВХОД" if entry else "ВЫХОД"
			var offset := _cell*0.42+8
			if center.y-offset<_board_viewport().position.y+8:
				offset = -_cell*0.25-10
			var mid := center-Vector2(0,offset)
			var size := Vector2(48 if entry else 54,17)
			var box := Rect2(mid-size*0.5,size)
			draw_rect(box,Color("24160dea"))
			draw_rect(box,Color("ad8849"),false,1)
			_text_c(_font_head,mid,label,12,Color("ffda98" if entry else "d7e5ac"))


## Destination rect for a Chrono-portal dial centred on a route cell. The note gives
## scale 0.16 at a 96px cell; we rescale linearly to the actual `cell_px`.
func _portal_dial_rect(t: Texture2D, center: Vector2, cell_px: float) -> Rect2:
	var s := t.get_size()
	var k := cell_px / 96.0
	var kscale := 0.16 * k
	var kpivot := Vector2(194, 282) * kscale
	var ksize := s * kscale
	return Rect2(center - kpivot, ksize)


## 1.0.1: the ghost of the tower being dragged from the palette.
func _draw_drag_ghost() -> void:
	if not _in_board(_drag_cell):
		return
	var ctr := _cell_center(_drag_cell)
	var s := _cell * 0.74
	var rect := Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s))
	var ok: bool = sim.buildable(_drag_cell)
	if sim.has_method("build_error"):
		ok = ok and String(sim.build_error(_drag_cell, _drag_type)) == ""
	var col := C_HEALTH if ok else C_ENEMY
	_draw_placement(_drag_cell,_drag_type,col)
	# a small label follows the pointer so the payload is always legible
	var tag := _type_name(_drag_type)
	draw_string(_font_mono, _drag_pos + Vector2(14, -10), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_PAPER)
	if not ok:
		_text_c(_font_mono, ctr + Vector2(0, _cell * 0.72), _build_message(_drag_cell, _drag_type), 11, C_ENEMY)


## Follow the candidate along both straight sections and corners. Draw the path and
## the refusal reason for the active (hovered or dragged) candidate cell.
func _draw_portal_guidance() -> void:
	if not _ok():
		return
	var cell := _drag_cell if _drag_on else _hover
	if _in_board(cell):
		_draw_portal_preview(cell)


## Every empty cell where a portal build would be accepted (presentation only).
func _portal_allowed_cells() -> Array:
	var out: Array = []
	if not _ok():
		return out
	for y in range(_bh):
		for x in range(_bw):
			var cell := Vector2i(x, y)
			if not _tower_at(cell).is_empty():
				continue
			if _portal_reason(cell) == "":
				out.append(cell)
	return out


## Why a portal cannot be built at `cell` ("" = it can). Uses the sim's own
## build_error when available, else the portal preview error.
func _portal_reason(cell: Vector2i) -> String:
	if not _ok():
		return ""
	if sim.has_method("build_error"):
		var e := String(sim.build_error(cell, "portal"))
		if e != "":
			return e
	if sim.has_method("portal_preview"):
		return String(sim.portal_preview(cell).get("error", ""))
	return ""


## Direct anchors of a BUILT loop (1.0.1 sim API). A missing method must never
## crash the HUD — it degrades to an empty result.
func _portal_endpoints(cell: Vector2i) -> Dictionary:
	if not (_ok() and sim.has_method("portal_endpoints")):
		return {}
	var pv = sim.portal_endpoints(cell)
	if not (pv is Dictionary):
		return {}
	return _normalise_portal_anchor(pv)


## Normalise a {entry, exit, error} anchor (path indices or cells) into cells.
func _normalise_portal_anchor(pv: Dictionary) -> Dictionary:
	var points: PackedVector2Array = pv.get("points",PackedVector2Array())
	var entry := _portal_cell(pv.get("entry",null))
	var exit := _portal_cell(pv.get("exit",null))
	if points.size()>=2:
		entry = Placement.key(points[0])
		exit = Placement.key(points[-1])
	elif entry.x>=0 and exit.x>=0:
		points = PackedVector2Array([Placement.point(entry),Placement.point(exit)])
	return {"entry_cell":entry,"exit_cell":exit,"points":points,"traces":pv.get("traces",[points]),"error":String(pv.get("error",""))}


func _draw_portal_preview(cell: Vector2i) -> void:
	if not (_ok() and sim.has_method("portal_preview")):
		return
	var pv: Dictionary = sim.portal_preview(cell)
	var err := String(pv.get("error", ""))
	if err != "":
		var hr := Rect2(_cell_center(cell) - Vector2.ONE*_cell*0.5, Vector2(_cell, _cell)).grow(-3)
		draw_rect(hr, Color(C_ENEMY.r, C_ENEMY.g, C_ENEMY.b, 0.12), true)
		draw_rect(hr, C_ENEMY, false, 2.0)
		_text_c(_font_mono, _cell_center(cell) + Vector2(0, _cell * 0.7), err, 11, C_ENEMY)
		return
	var ep := _normalise_portal_anchor(pv)
	_draw_gate(ep,true,true)


func _portal_cell(v) -> Vector2i:
	# entry/exit may be a path index (int) or an explicit cell (Vector2i).
	if v is Vector2i:
		return v
	if v is int or v is float:
		var idx := int(v)
		if _ok() and idx >= 0 and idx < sim.path.size():
			return sim.path[idx] as Vector2i
	return Vector2i(-1, -1)


# ----------------------------------------------------------------- bars
func _draw_bars(W: float, H: float) -> void:
	# Top bar: a deep pine plate closed by a thin gold incision, with a small
	# branch motif between the stats and the controls. Nothing here is a plain
	# rectangle any more — the bars belong to the same world as the board.
	# S7: the command bar is a MATTE deep-navy plate closed by one gold incision.
	# No carved frame on top of it, so the crest and the stat inks carry the art.
	draw_style_box(WorldTheme.panel_style(false,92), Rect2(0,0,W,TOPBAR_H+WAVE_STRIP_H))
	# the heraldic crest sits with the resources, not in the middle of the text:
	# a small emblem in the reserved mark band at the very left of the bar.
	GroveUI.crest(self, Rect2(PAD - 8.0, (TOPBAR_H - 30.0) * 0.5, 56.0, 30.0),
		Color(1.0, 0.96, 0.86, 0.95))
	draw_line(Vector2(0,TOPBAR_H),Vector2(W,TOPBAR_H),C_GRID,1)
	# wave preview strip (M4 §11.1: a readable line, not a hover tooltip). It is
	# opaque and drawn after the board, so a zoomed/panned board is clipped here.
	var sy := TOPBAR_H
	var pip := Vector2(PAD+12,sy+WAVE_STRIP_H*0.5)
	if not _warden.is_empty() and _lbl_wave_preview.visible:
		var emblem := "warning" if _warden.windup<Wardens.WARNING else "crown"
		draw_texture_rect_region(_statuses.Sheet,Rect2(pip-Vector2.ONE*11,Vector2.ONE*22),_statuses.source(emblem))
	else:
		for dx in [-4,2]:
			draw_polyline(PackedVector2Array([pip+Vector2(dx-3,-4),pip+Vector2(dx+1,0),pip+Vector2(dx-3,4)]),C_TURQ,2,true)
	if not _warden.is_empty() and _lbl_wave_preview.visible:
		var fill := clampf(float(_warden.hp) / float(_warden.max_hp), 0, 1)
		draw_rect(Rect2(_lbl_wave_preview.position.x, sy + WAVE_STRIP_H - 3, _lbl_wave_preview.size.x * fill, 3), C_ENEMY)
	# chip backgrounds: material in gold, the wave in its own blue
	if _ok():
		_chip(_lbl_mat, _sb_chip)
		if _lbl_wave.visible:
			_chip(_lbl_wave, _sb_wave_chip)
		# Health and the wave are two separate meters, never one blended bar.
		for seg in theme_meters():
			WorldTheme.draw_meter(self, seg)
	# bottom palette bar: same plate, gold incision, turquoise tick under the
	# chosen faction tab so the active tab is readable at a glance.
	for tool in [_btn_reset,_btn_mode,_btn_pause,_btn_speed]:
		var x: float = tool.position.x-5
		draw_line(Vector2(x,17),Vector2(x,TOPBAR_H-17),C_GRID,1)
	var y0 := H - PALETTE_H
	draw_style_box(WorldTheme.panel_style(false,PALETTE_H),Rect2(0,y0,W,PALETTE_H))


func _chip(lbl: Label, sb: StyleBox) -> void:
	draw_style_box(sb, Rect2(lbl.position - Vector2(STAT_PAD, 0),
		Vector2(lbl.size.x + STAT_PAD * 2.0, lbl.size.y)))


## The two meters of the top bar, computed from the LIVE label geometry (so a
## narrow screen cannot clip them): integrity under the material chip, the wave
## under its own chip — or, when the band is too narrow for the wave chip, along
## the right end of the wave strip. Exposed for the layout gate (S6).
func theme_meters() -> Array:
	if sim == null or _lbl_mat == null or _lbl_mat.size.x < 2.0:
		return []
	var mat_chip := Rect2(_lbl_mat.position - Vector2(STAT_PAD, 0),
		Vector2(_lbl_mat.size.x + STAT_PAD * 2.0, _lbl_mat.size.y))
	# the meter sits in its own band UNDER the chip: the two stat lines never
	# share a pixel with the bar, and the band stays inside the topbar
	var health := Rect2(mat_chip.position.x + STAT_PAD, mat_chip.end.y + 4.0,
		maxf(24.0, minf(mat_chip.size.x - STAT_PAD * 2.0, 200.0)), 3.0)
	var wave: Rect2
	if _lbl_wave != null and _lbl_wave.visible and _lbl_wave.size.x > 2.0:
		var wc := Rect2(_lbl_wave.position - Vector2(STAT_PAD, 0),
			Vector2(_lbl_wave.size.x + STAT_PAD * 2.0, _lbl_wave.size.y))
		wave = Rect2(wc.position.x + STAT_PAD, wc.end.y + 4.0,
			maxf(24.0, minf(wc.size.x - STAT_PAD * 2.0, 200.0)), 3.0)
	else:
		wave = Rect2(maxf(PAD, _W - PAD - 200.0), TOPBAR_H + WAVE_STRIP_H - 5.0, 200.0, 3.0)
	var cap: float = maxf(1.0, float(_integrity_cap()))
	var health_frac: float = clampf(float(sim.integrity) / cap, 0.0, 1.0)
	# The wave meter shows real progress of the campaign when there is a goal;
	# in endless mode the plate stays empty rather than inventing a fraction.
	var wave_frac := 0.0
	if _sim_mode() == "campaign" or expedition_session:
		var goal: float = 8.0 if expedition_session else maxf(1.0, float(_sim_const("CAMPAIGN_WAVES", 50)))
		wave_frac = clampf(float(int(sim.wave) - 1) / goal, 0.0, 1.0)
	return WorldTheme.meter_segments(health, wave, health_frac, wave_frac)


func _draw_tree_mark(c: Vector2, s: float) -> void:
	var w: float = max(1.5, s * 0.06)
	var col := C_ACCENT
	draw_line(c + Vector2(0, s * 0.5), c + Vector2(0, -s * 0.55), col, w)
	draw_line(c + Vector2(0, -s * 0.05), c + Vector2(-s * 0.38, -s * 0.38), col, w)
	draw_line(c + Vector2(0, -s * 0.05), c + Vector2(s * 0.38, -s * 0.38), col, w)
	draw_line(c + Vector2(0, -s * 0.32), c + Vector2(-s * 0.22, -s * 0.55), col, w)
	draw_line(c + Vector2(0, -s * 0.32), c + Vector2(s * 0.22, -s * 0.55), col, w)
	draw_line(c + Vector2(0, s * 0.5), c + Vector2(-s * 0.32, s * 0.62), col, w)
	draw_line(c + Vector2(0, s * 0.5), c + Vector2(s * 0.32, s * 0.62), col, w)


func _draw_pause_overlay(W: float, H: float) -> void:
	_draw_dim(W, H, 0.55)
	var mid := Vector2(W * 0.5, H * 0.5)
	var txt := "ПАУЗА"
	var sz := 46
	var tw := _font_head.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_style_box(_sb_panel, Rect2(mid.x - tw / 2.0 - 40, mid.y - 56, tw + 80, 112))
	draw_string(_font_head, Vector2(mid.x - tw / 2.0, mid.y + 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, C_ACCENT)
	var sub := "Коснитесь для продолжения" if _mobile else "Пробел · продолжить бой"
	var ssz := 14 if _mobile else 15
	var sw := _font_body.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz).x
	draw_string(_font_body, Vector2(mid.x - sw / 2.0, mid.y + 36), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz, C_PAPER)


func _draw_dim(W: float, H: float, a: float = 0.6) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, a), true)


# ----------------------------------------------------------------- text util
func _text_c(font: Font, center: Vector2, s: String, size_px: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var pos := Vector2(center.x-w/2,center.y+size_px*0.34)
	draw_string_outline(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,3,Color(0.06,0.03,0.01,col.a*0.9))
	draw_string(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,col)


# ----------------------------------------------------------------- roles
func _is_attacker(id: String) -> bool:
	var atk := _role_ids("ATTACKERS")
	if not atk.is_empty():
		return atk.has(id)
	return ["turret", "laser", "tentacles", "poison", "rocket", "curse", "fire", "cold", "electric", "roots", "seeds"].has(id)


func _role_of(id: String) -> String:
	var is_atk: bool = _role_ids("ATTACKERS").has(id)
	var is_mod: bool = _role_ids("MODIFIERS").has(id)
	if is_atk and is_mod:
		return "атака + модификатор"
	if is_mod:
		return "модификатор"
	if is_atk:
		return "атака"
	match id:
		"portal":
			return "маршрутный триггер"
		"slow", "haste", "collector":
			return "аура"
		"transmute":
			return "доход"
		"expander":
			return "модификатор"
	return ""


func _role_color(id: String) -> Color:
	match id:
		"laser", "electric", "transmute":
			return C_PAPER
		"fire", "curse":
			return C_ENEMY
		"portal":
			return C_DEEP.lightened(0.45)
		"poison", "seeds", "roots", "collector", "haste":
			return C_OK
		_:
			return C_ACCENT


## Текстура иконки магазина, ровно одна загрузка на путь за всю сессию.
## null кешируется тоже: нечитаемый файл не превращается в попытку чтения
## с диска на каждом пересборе палитры. Карта тогда показывает глиф.
func _shop_icon(path: String) -> Texture2D:
	if _shop_icon_cache.has(path):
		return _shop_icon_cache[path]
	var id = SHOP_ICONS.find_key(path)
	if id != null and Parts.part(id) != null:
		_shop_icon_cache[path] = Parts.part(id)
		return _shop_icon_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path) or FileAccess.file_exists(path):
		var img: Image = load(path).get_image() if ResourceLoader.exists(path) else Image.load_from_file(path)
		if img != null and not img.is_empty():
			# мип-уровни: 128 px ужимаются до 40 px на карте без мерцания тонких линий
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_shop_icon_cache[path] = tex
	return tex


func _type_glyph(id: String) -> String:
	match id:
		"turret": return "Т"
		"laser": return "Л"
		"rocket": return "Р"
		"tentacles": return "Щ"
		"link": return "С"
		"curse": return "К"
		"fire": return "О"
		"cold": return "Х"
		"electric": return "Э"
		"slow": return "З"
		"portal": return "В"
		"haste": return "У"
		"roots": return "И"
		"seeds": return "М"
		"collector": return "Б"
		"poison": return "Я"
		"expander": return "Ш"
		"transmute": return "Ц"
		_: return "?"
