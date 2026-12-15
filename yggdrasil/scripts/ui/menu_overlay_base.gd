extends Control
## Main-menu / map-select / settings overlay (sprint Phase A §4 «Меню», §«Настройки»).
##
## A full-rect Control the HUD owns and shows/hides. It presents three screens:
##   * menu    — Продолжить / Новая игра / Выбор карты / Настройки / Выход
##   * maps    — map selection from the Maps catalog + mode (campaign/endless)
##   * settings— rows built from SettingsStore.rows(), applied immediately
##
## It never mutates the sim directly: it emits signals the HUD routes through the
## public sim API (new_game, mode, reset). Audio changes call AudioEngine.apply_settings.
## Pause on open is the HUD's concern (the overlay is inert on its own).

signal continue_requested
signal new_game_requested(map_id: String, game_mode: String)
signal exit_requested
signal closed
signal onboarding_requested
signal expedition_requested

const Kit := preload("res://scripts/ui/ui_kit.gd")
const Painted := preload("res://scripts/ui/painted_ui.gd")
const Grove := preload("res://scripts/ui/grove_ui.gd")
const SettingsStore := preload("res://scripts/ui/settings_store.gd")
const L10n := preload("res://scripts/ui/l10n.gd")
const MapPreview := preload("res://scripts/ui/map_preview.gd")

const MAPS_PANEL_MAX := Vector2(900.0, 560.0)
const VIEW_MARGIN := 20.0

var _sim = null
var _settings = null
var _screen := "menu"
var _branch := 0
var _relic := 0
var can_continue := true
var _embers := preload("res://scripts/ui/embers.gd").new()
var _mode := "campaign"          ## pending campaign/endless choice for a new game

var _root: VBoxContainer
var _landscape := TextureRect.new()
var _cover: TextureRect = null     ## full-bleed grove illustration (menu only)
var _scrim: TextureRect = null     ## soft veil over the LEFT forest, tree stays lit
# maps screen (S4): catalog-driven rows, separate selection and explicit actions
var _map_buttons: Dictionary = {}   ## map id -> Button row
var _mode_buttons: Dictionary = {}  ## "endless"/"campaign" -> Button
var _selected_map: String = ""
var _preview = null
var _preview_title: Label = null
var _preview_meta: Label = null
var _preview_hint = null
var _preview_route = null
var _map_list: ScrollContainer = null
var _btn_start: Button = null
var _btn_back: Button = null






























const CodexArt := preload("res://scripts/ui/spell_art.gd")
const Bestiary := preload("res://scripts/ui/bestiary.gd")
const Towers := preload("res://scripts/ui/tower_parts.gd")
const Combos := preload("res://scripts/m2/combos.gd")
const Wardens := preload("res://scripts/m2/wardens.gd")
var journal := preload("res://scripts/discoveries.gd").new()
var enemy_data := []
var sprites := preload("res://scripts/ui/sprite_renderer.gd").new()






const Lore := preload("res://scripts/ui/chronicle.gd")
const Talents := preload("res://scripts/m2/talents.gd")
const Model := preload("res://scripts/ui/chronicle_model.gd")
const Scenes := preload("res://assets/animation/chronicle.png")
const Catalog := preload("res://scripts/sim.gd")



