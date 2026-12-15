extends RefCounted
## Serializable five-battle state machine. No Node, Callable, supply effect or
## simulation object is retained; Sim catalogs are consumed only at validation.

const Rules = preload("res://scripts/expedition/rules.gd")
const Catalog = preload("res://scripts/expedition/catalog.gd")
const Supply = preload("res://scripts/expedition/supply.gd")

const STATES: Array = ["prepare", "route", "battle", "result", "lost"]
const MAP_OPTIONS: Array = [
	["origin"],
	["serpentine", "root_bend"],
	["fork"],
	["labyrinth", "serpentine"],
	["root_bend"],
]
const ROUTE_OPTIONS: Dictionary = {
	0: ["serpentine", "root_bend"],
	2: ["labyrinth", "serpentine"],
}
const FIXED_NEXT_MAP: Dictionary = {
	1: "fork",
	3: "root_bend",
}
const MAX_BAG: int = 2
const OFFER_SIZE: int = 3

var id: String = ""
var ruleset: int = Rules.RULESET_VERSION
var seed: int = 0
var start: Dictionary = {}
var state: String = "idle"
var stage: int = 0
var path: Array = []
var integrity: int = 0
## One terminal result per stage. A route state has already completed its current
## stage; prepare/battle/lost have not. Result requires all five entries.
var completed: Array = []
var bag: Array = []
var offer: Variant = null
var axis: Variant = null
var battle: Variant = null
var last_error: String = ""

var _tower_ids: Array = []
























































