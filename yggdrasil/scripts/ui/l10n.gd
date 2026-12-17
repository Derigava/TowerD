extends RefCounted
## Yggdrasil — Localisation utility (M6).
##
## Thin wrapper over Godot's TranslationServer. Use via preload:
##   const L10n = preload("res://scripts/ui/l10n.gd")
##   var label := String(L10n.tr("ui.title"))
##
## All translation keys are listed as constants so code can use them
## instead of raw strings. The constants are grouped by domain.
##
## Contract:
##   * tr(key, ...)  → returns the translated string, or the key itself as
##     fallback. Format args (%-style) are forwarded to the result.
##   * Every constant listed here has a matching entry in
##     localization/ru.csv (at minimum). Keys absent from the CSV are
##     still usable — tr() returns the key in that case.
##   * This script is NOT an autoload; load it as needed.
##   * TranslationServer must be populated (project.godot →
##     [internationalization] locale/translations) for tr() to return
##     the actual Russian strings.

# =========================================================================
# Tower names            (tower.name.<id>)
# =========================================================================
const TOWER_NAME_TURRET     := "tower.name.turret"
const TOWER_NAME_LASER      := "tower.name.laser"
const TOWER_NAME_TENTACLES  := "tower.name.tentacles"
const TOWER_NAME_POISON     := "tower.name.poison"
const TOWER_NAME_EXPANDER   := "tower.name.expander"
const TOWER_NAME_SLOW       := "tower.name.slow"
const TOWER_NAME_ROCKET     := "tower.name.rocket"
const TOWER_NAME_LINK       := "tower.name.link"
const TOWER_NAME_CURSE      := "tower.name.curse"
const TOWER_NAME_FIRE       := "tower.name.fire"
const TOWER_NAME_COLD       := "tower.name.cold"
const TOWER_NAME_ELECTRIC   := "tower.name.electric"
const TOWER_NAME_PORTAL     := "tower.name.portal"
const TOWER_NAME_HASTE      := "tower.name.haste"
const TOWER_NAME_ROOTS      := "tower.name.roots"
const TOWER_NAME_SEEDS      := "tower.name.seeds"
const TOWER_NAME_COLLECTOR  := "tower.name.collector"
const TOWER_NAME_TRANSMUTE  := "tower.name.transmute"

# =========================================================================
# Tower descriptions     (tower.desc.<id>)
# =========================================================================
const TOWER_DESC_TURRET     := "tower.desc.turret"
const TOWER_DESC_LASER      := "tower.desc.laser"
const TOWER_DESC_TENTACLES  := "tower.desc.tentacles"
const TOWER_DESC_POISON     := "tower.desc.poison"
const TOWER_DESC_EXPANDER   := "tower.desc.expander"
const TOWER_DESC_SLOW       := "tower.desc.slow"
const TOWER_DESC_ROCKET     := "tower.desc.rocket"
const TOWER_DESC_LINK       := "tower.desc.link"
const TOWER_DESC_CURSE      := "tower.desc.curse"
const TOWER_DESC_FIRE       := "tower.desc.fire"
const TOWER_DESC_COLD       := "tower.desc.cold"
const TOWER_DESC_ELECTRIC   := "tower.desc.electric"
const TOWER_DESC_PORTAL     := "tower.desc.portal"
const TOWER_DESC_HASTE      := "tower.desc.haste"
const TOWER_DESC_ROOTS      := "tower.desc.roots"
const TOWER_DESC_SEEDS      := "tower.desc.seeds"
const TOWER_DESC_COLLECTOR  := "tower.desc.collector"
const TOWER_DESC_TRANSMUTE  := "tower.desc.transmute"

# =========================================================================
# Faction names          (faction.name.<id>)
# =========================================================================
const FACTION_LEGION        := "faction.name.legion"
const FACTION_CULT          := "faction.name.cult"
const FACTION_ELEMENTALISTS := "faction.name.elementalists"
const FACTION_CHRONO        := "faction.name.chrono"
const FACTION_NATURE        := "faction.name.nature"
const FACTION_ALCHEMISTS    := "faction.name.alchemists"
const FACTION_OTHER         := "faction.name.other"

# =========================================================================
# Enemy names           (enemy.name.<kind>)
# =========================================================================
const ENEMY_NORMAL       := "enemy.name.normal"
const ENEMY_HEALER       := "enemy.name.healer"
const ENEMY_MERGE        := "enemy.name.merge"
const ENEMY_SPLIT        := "enemy.name.split"
const ENEMY_PARASITE     := "enemy.name.parasite"
const ENEMY_INCUBATOR    := "enemy.name.incubator"
const ENEMY_CONDUCTOR    := "enemy.name.conductor"
const ENEMY_AGITATOR     := "enemy.name.agitator"

# =========================================================================
# Map names / desc      (map.name.<id>, map.desc.<id>)
# =========================================================================
const MAP_NAME_ORIGIN       := "map.name.origin"
const MAP_NAME_SERPENTINE   := "map.name.serpentine"
const MAP_NAME_FORK         := "map.name.fork"
const MAP_NAME_LABYRINTH    := "map.name.labyrinth"
const MAP_DESC_ORIGIN       := "map.desc.origin"
const MAP_DESC_SERPENTINE   := "map.desc.serpentine"
const MAP_DESC_FORK         := "map.desc.fork"
const MAP_DESC_LABYRINTH    := "map.desc.labyrinth"

# =========================================================================
# UI / HUD               (ui.*, hud.*, stat.*, recipe.*, error.*)
# =========================================================================
const UI_TITLE           := "ui.title"
const UI_VICTORY         := "ui.victory"
const UI_DEFEAT          := "ui.defeat"
const UI_PAUSE           := "ui.pause"
const UI_CONTINUE        := "ui.continue"
const UI_RESET_CONFIRM   := "ui.reset_confirm"
const UI_RESET_WARNING   := "ui.reset_warning"
const UI_START_OVER      := "ui.start_over"
const UI_PHASE_PREP      := "ui.phase.prep"
const UI_PHASE_ACTIVE    := "ui.phase.active"
const UI_PHASE_WIN       := "ui.phase.win"
const UI_PHASE_LOSS      := "ui.phase.loss"
const UI_HEALTH          := "ui.health"
const UI_STATUSES        := "ui.statuses"

const HUD_BTN_PAUSE   := "hud.button.pause"
const HUD_BTN_CONTINUE := "hud.button.continue"
const HUD_BTN_WAVE     := "hud.button.wave"
const HUD_BTN_RESET    := "hud.button.reset"
const HUD_BTN_LINKS    := "hud.button.links"
const HUD_BTN_RECIPES  := "hud.button.recipes"
const HUD_BTN_CHAOS    := "hud.button.chaos"
const HUD_BTN_EFFECTS  := "hud.button.effects"
const HUD_BTN_VIEW     := "hud.button.view"
const HUD_BTN_CONNECT  := "hud.button.connect"
const HUD_BTN_DETACH   := "hud.button.detach"
const HUD_BTN_CLOSE    := "hud.button.close"

const RECIPE_NAME      := "recipe.name"

const STAT_RATE        := "stat.name.rate"
const STAT_DAMAGE      := "stat.name.damage"
const STAT_RANGE       := "stat.name.range"

# =========================================================================
# API
# =========================================================================

## CSV translation files (keys,<locale> header). Loaded at runtime so the
## project never depends on the editor CSV->translation import pass, which
## is unavailable in headless/CI and produces locale-mangled artifacts.
const CSV_PATHS: Array = [
	"res://localization/ru.csv",
	"res://localization/en.csv",
]

static var _loaded := false

## Parse the CSV files and register a Godot Translation object per locale.
## Idempotent. Called lazily from tr()/has(), so no autoload is required.
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for path in CSV_PATHS:
		if not FileAccess.file_exists(path):
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var translation := Translation.new()
		var locale := ""
		while not f.eof_reached():
			var cells: PackedStringArray = f.get_csv_line()
			if cells.size() < 2:
				continue
			var key := cells[0].strip_edges()
			var val := cells[1].strip_edges()
			if locale == "":
				# First data-less header row is "keys,<locale>"; a real message
				# row also has two columns, so use the header's 2nd column.
				locale = val
				continue
			# Untranslated English cells repeat the key. Registering those
			# would mask the Russian fallback on an English Android device.
			if key.is_empty() or val.is_empty() or key==val:
				continue
			translation.add_message(key, val)
			# Existing Godot controls use Russian source strings as translation keys.
			if locale == "en" and cells.size() >= 3 and not cells[2].is_empty():
				translation.add_message(cells[2],val)
		f.close()
		if locale != "":
			translation.locale = locale
			TranslationServer.add_translation(translation)


## Translate `key`, returning the locale string when it exists in the
## loaded translations, otherwise the key itself (safe fallback).
## Optional `args` are forwarded to the result via %-formatting.
## Named `t` (not `tr`) because Object already declares a native tr().
static func t(key: String, args = null) -> String:
	if key.is_empty():
		return key
	ensure_loaded()
	var result := TranslationServer.translate(key)
	if result == key or result.is_empty():
		return key
	if args != null:
		if args is Array:
			result = result % args
		else:
			result = result % [args]
	return result


## True when the TranslationServer holds at least one non-empty
## translation for `key` that differs from the key itself.
static func has(key: String) -> bool:
	ensure_loaded()
	var result := TranslationServer.translate(key)
	return result != key and not result.is_empty()


## Count how many known keys currently translate to a non-identity result
## (best-effort diagnostic: iterates the CSV key column again).
static func coverage() -> int:
	var count := 0
	for path in CSV_PATHS:
		if not FileAccess.file_exists(path):
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		while not f.eof_reached():
			var cells: PackedStringArray = f.get_csv_line()
			if cells.size() < 2:
				continue
			var key := cells[0].strip_edges()
			if key.is_empty() or key == "keys":
				continue
			if has(key):
				count += 1
		f.close()
	return count


## All loaded locales (e.g. ["ru", "en"]).
static func locales() -> PackedStringArray:
	ensure_loaded()
	return TranslationServer.get_loaded_locales()