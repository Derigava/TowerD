extends Control
## Expedition preparation, route and result screens.
##
## This Control only presents ExpeditionStore state and emits player commands.
## Battle outcomes and awards never come from these buttons: Game drives the real
## Sim and commits its terminal result through the expedition model.

signal start_requested(factions: Array, vows: Array)
signal continue_requested
signal route_requested(map_id: String)
signal menu_requested
signal result_acknowledged
signal offer_chosen(supply_id: String, replace_slot: int)
signal offer_skipped
signal mirror_acknowledged
signal gift_chosen(supply_id: String)
signal gift_skipped

const Kit := preload("res://scripts/ui/ui_kit.gd")
const SupplyCatalog := preload("res://scripts/expedition/catalog.gd")
const Catalog := preload("res://scripts/expedition/catalog.gd")
const Run := preload("res://scripts/expedition/run.gd")
const Maps := preload("res://scripts/m2/maps.gd")
const Sim := preload("res://scripts/sim.gd")

var screen := ""
var _store = null
var _root: VBoxContainer = null
var _selected_factions: Array = []
var _selected_vows: Array = []
var _focused_vow := ""
var _confirm_replace := false
var _status := ""
var _blocked_reason := ""
var _faction_buttons: Dictionary = {}
var _vow_buttons: Dictionary = {}
var _status_label: Label = null
var _start_button: Button = null
var _continue_button: Button = null
var selected_mirror: bool = false
var _pending_offer_id: String = ""
var _selected_offer_id: String = ""

































