extends SceneTree
## M6 localisation infrastructure test.
##
## Run: ./Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m6_l10n_test.gd
##
## Checks:
##   (a) CSV files exist and parse (key count > 0)
##   (b) [internationalization] in project.godot present and correct
##   (c) l10n.gd tr() / has() / locales() work through TranslationServer
##   (d) all keys unique, non-empty

const L10n = preload("res://scripts/ui/l10n.gd")

var _passed := 0
var _failed := 0

func _init() -> void:
	_run_tests()
	quit(int(_failed>0))


func _ok(cond: bool, label: String) -> void:
	if cond:
		print("[PASS] %s" % label)
		_passed += 1
	else:
		printerr("[FAIL] %s" % label)
		_failed += 1


func _run_tests() -> void:
	# ----------------------------------------------------------------
	# (a) CSV files exist and parse
	# ----------------------------------------------------------------
	var csv_paths := [
		"res://localization/ru.csv",
		"res://localization/en.csv",
	]
	for p in csv_paths:
		if not FileAccess.file_exists(p):
			_ok(false, "CSV missing: %s" % p)
			continue

		var f := FileAccess.open(p, FileAccess.READ)
		if f == null:
			_ok(false, "Cannot open CSV: %s" % p)
			continue

		var lines: Array[String] = []
		while not f.eof_reached():
			var line := f.get_line()
			if not line.strip_edges().is_empty():
				lines.append(line)
		f.close()

		if lines.size() < 2:
			_ok(false, "CSV has < 2 lines (no data): %s" % p)
			continue

		print("       CSV readable: %d lines in %s" % [lines.size(), p])

		# Parse keys from first column (skip the header row).
		var keys: Array[String] = []
		for i in range(1, lines.size()):
			var line: String = lines[i]
			var comma := line.find(",")
			if comma < 1:
				_ok(false, "CSV line %d has no key: %s" % [i + 1, p])
				continue
			var key := line.substr(0, comma).strip_edges()
			if key.is_empty():
				_ok(false, "CSV line %d has empty key" % [i + 1])
				continue
			keys.append(key)

		_ok(keys.size() >= 10, "Parsed %d keys from %s" % [keys.size(), p])

		# (d) Uniqueness
		var seen := {}
		var dupes := 0
		for k in keys:
			if seen.has(k):
				dupes += 1
			else:
				seen[k] = true
		_ok(dupes == 0, "%d duplicate keys in %s" % [dupes, p])

		# (d) Non-empty values
		var empties := 0
		for i in range(1, lines.size()):
			var line: String = lines[i]
			var comma := line.find(",")
			if comma < 1:
				continue
			var value := line.substr(comma + 1).strip_edges()
			if value.is_empty():
				empties += 1
		_ok(empties == 0, "%d empty values in %s" % [empties, p])


	# ----------------------------------------------------------------
	# (b) project.godot [internationalization]
	# ----------------------------------------------------------------
	if not FileAccess.file_exists("res://project.godot"):
		_ok(false, "project.godot missing")
	else:
		var text := FileAccess.get_file_as_string("res://project.godot")
		_ok("internationalization" in text, "[internationalization] section present")
		_ok("locale/fallback" in text, "locale/fallback present")


	# ----------------------------------------------------------------
	# (c) l10n.gd API via TranslationServer
	# ----------------------------------------------------------------
	if L10n == null:
		_ok(false, "Cannot preload l10n.gd")
	else:
		var initial := TranslationServer.get_locale()
		TranslationServer.set_locale("ru")
		L10n.ensure_loaded()

		# tr() with a known key
		var title := L10n.t("ui.title")
		_ok(title != "" and title != "ui.title", "tr('ui.title') = '%s'" % title)

		# tr() fallback
		var missing := L10n.t("nonexistent.key")
		_ok(missing == "nonexistent.key", "tr fallback returns key")

		# has()
		_ok(L10n.has("ui.title"), "has('ui.title') = true")
		_ok(not L10n.has("nonexistent.key"), "has('nonexistent.key') = false")

		# tr() format args
		var fstr := L10n.t("hud.notice.build_ok", ["Турель"])
		_ok("Турель" in fstr, "tr format args: '%s'" % fstr)

		# locales()
		var locs := L10n.locales()
		_ok(locs.size() >= 1, "locales() = %s" % str(locs))

		# Verify key constants
		var tower_name := L10n.t(L10n.TOWER_NAME_TURRET)
		_ok("Турель" in tower_name, "TOWER_NAME_TURRET -> '%s'" % tower_name)

		var faction := L10n.t(L10n.FACTION_LEGION)
		_ok("Леги" in faction, "FACTION_LEGION -> '%s'" % faction)

		var recipe := L10n.t(L10n.RECIPE_NAME)
		_ok("Корни" in recipe, "RECIPE_NAME -> '%s'" % recipe)

		# The HUD wires enemy/map/stat/phase names through these keys too.
		_ok(L10n.t("enemy.name.healer") == "Регенератор", "enemy.name.healer wired")
		_ok(L10n.t("map.name.origin") == "Пролом", "map.name.origin wired")
		_ok(L10n.t("stat.name.rate") == "Темп", "stat.name.rate wired")
		_ok(L10n.t("ui.phase.win") == "победа", "ui.phase.win wired")
		TranslationServer.set_locale("en")
		_ok(L10n.t("tower.name.turret") == "Turret", "English tower name")
		_ok(L10n.t("menu.new") == "New game", "English menu")
		_ok(L10n.t("Новая игра") == "New game", "Godot source label")
		_ok(L10n.t("map.name.root_bend") == "Root Hollow", "English fourth map")
		TranslationServer.set_locale(initial)


	# ----------------------------------------------------------------
	# Summary
	# ----------------------------------------------------------------
	print("")
	print("=== L10N TEST SUMMARY ===")
	if _failed > 0:
		printerr("SOME TESTS FAILED")
	print("m6_l10n_test: %d passed, %d failed" % [_passed, _failed])
