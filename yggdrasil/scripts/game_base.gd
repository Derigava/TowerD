extends Node

const Sim = preload("res://scripts/sim.gd")
const CheckpointStore = preload("res://scripts/checkpoint_store.gd")
const RecordStore = preload("res://scripts/record_store.gd")
const ExpeditionStore = preload("res://scripts/expedition/store.gd")
const ExpeditionCatalog = preload("res://scripts/expedition/catalog.gd")

const Schema = preload("res://scripts/persistence/checkpoint_schema.gd")
const SAVE_FORMAT := Schema.CURRENT

var sim = Sim.new()
var save_path := "user://checkpoint-v1.json"
## Expeditions use their own file/profile and never touch checkpoint-v1/records.
var expedition_path := ExpeditionStore.PATH
var expedition_store = null
## Local best-wave records (sprint §2.3) — a separate store from the run checkpoint
## so they survive reset/new game, with NO unlocks or inter-run currency.
var records = RecordStore.new()
## Save file used by the headless test harnesses. `user://` is not always
## writable (a sandboxed or read-only user directory), so every suite writes its
## checkpoint into the project directory instead and cleans it up afterwards.
const TEST_SAVE_PATH := "res://tests/.tmp_checkpoint_test.json"
var saved_revision := -1
var save_retry := 0.0
var _store = CheckpointStore.new()
var _save_blocked := false   ## damaged/unknown on-disk state: never auto-overwrite
var _writing := false        ## a background write is in flight
var _writing_revision := -1  ## revision captured when that write started
var _normal_sim = null       ## suspended campaign/endless Sim while in expedition
var _expedition_sim = null   ## active expedition field
var _expedition_mode := false
var _expedition_saved_rev := -1
var _expedition_terminal_handled := false
var _expedition_awaiting_commit := false
var _expedition_commit_retry := 0.0
var _expedition_run_seq := 0
var _normal_has_save := false
@onready var hud = $HUD
