extends SceneTree
## Yggdrasil — S5 status bar gate (scripts/hud.gd).
## Run from the project root:
##   XDG_DATA_HOME=$(mktemp -d) ../tools/godot.sh --headless --path . -s tests/status_bar_test.gd
##
## Resources, event glyphs and controls must share one row at both sizes.
const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")

const SIZES: Array = [Vector2(1152, 648), Vector2(960, 540)]
const PHASES: Array = ["prep", "active", "win", "loss"]

var _pass: int = 0
var _fail: int = 0
var _cfg_idx: int = 0
var _cfg_paths: Array = []

func _initialize() -> void:
	call_deferred("_run")

func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func _tmp_settings() -> String:
	var p := "res://tests/.tmp_status_bar_%d.cfg" % _cfg_idx
	_cfg_idx += 1
	_cfg_paths.append(p)
	DirAccess.remove_absolute(p)
	return p

## HUD inside a sized Control so a non-reference window size is exercised
## deterministically (the HUD takes its rect from a sized Control parent).
func _mk_hud(s, w: float, h: float) -> Control:
	var holder := Control.new()
	holder.size = Vector2(w, h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	hud.settings_path = _tmp_settings()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	return hud

## The sim state of the shipped frame, pushed to its widest: 5-digit material,
## a damaged tree, the last campaign wave.
func _worst_sim() -> Object:
	var s = Sim.new()
	s.material = 99999
	s.integrity = int(s.MAX_INTEGRITY) - 3
	s.mode = Sim.MODE_CAMPAIGN
	s.wave = int(Sim.CAMPAIGN_WAVES)
	s.phase = "prep"
	return s

# --------------------------------------------------------------------- width
func _lines(lbl: Label) -> Array:
	return Array(lbl.text.split("\n"))

## Width the label's text really occupies at its own font and size.
func _needed(lbl: Label) -> float:
	var f: Font = lbl.get_theme_font("font")
	var fs: int = lbl.get_theme_font_size("font_size")
	var w := 0.0
	for line in _lines(lbl):
		w = maxf(w, f.get_string_size(String(line), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return w

func _chip_rect(lbl: Label) -> Rect2:
	# _draw::_chip draws the plate grown by 10 px on each side of the label box.
	return Rect2(lbl.position - Vector2(10.0, 0.0), Vector2(lbl.size.x + 20.0, lbl.size.y))

func _btn_left(hud: Control) -> float:
	var left := 1.0e9
	for b in [hud._btn_wave,hud._btn_speed,hud._btn_menu]:
		left = minf(left, (b as Control).position.x)
	return left

func _overlaps(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and b.position.x < a.end.x - 0.5 \
		and a.position.y < b.end.y - 0.5 and b.position.y < a.end.y - 0.5

func _run() -> void:
	for sz in SIZES:
		_check_size(Vector2(sz.x, sz.y))
	_check_narrow_degrade()
	_check_button_strip_intact()

	for p in _cfg_paths:
		DirAccess.remove_absolute(p)
	if _fail == 0:
		print("STATUS_BAR_OK (%d checks)" % _pass)
		quit(0)
	else:
		printerr("STATUS_BAR_FAILED (%d failed, %d passed)" % [_fail, _pass])
		quit(1)

func _check_size(sz: Vector2) -> void:
	var tag := "%dx%d" % [int(sz.x), int(sz.y)]
	var s = _worst_sim()
	var hud = _mk_hud(s, sz.x, sz.y)
	hud.refresh()
	var btn_left := _btn_left(hud)
	var mat: Label = hud._lbl_mat
	eq(mat.visible,true,"combined readout visible")
	# --- the numbers themselves are in the text ---
	ok(mat.text.contains("99999"), "material up to 99999 shown in %s (text %s)" % [tag, mat.text])
	ok(mat.text.contains("ЦЕЛОСТНОСТЬ"), "integrity is named in %s (text %s)" % [tag, mat.text])
	ok(mat.text.contains("%d/%d" % [int(s.integrity), int(s.MAX_INTEGRITY)]),
		"current/max integrity shown in %s (text %s)" % [tag, mat.text])
	ok(mat.text.contains("50/50"),"wave visible in combined readout")
	ok(mat.get_theme_font_size("font_size")>=13,"legible stats")
	ok(_chip_rect(mat).end.x<btn_left,"stats clear of buttons")
	s.memory.known=["fire","frost","roots","venom","loop","charge","beam","gold"]
	s.shaman_due=52
	var slots = hud.WeatherArt.slots(hud)
	ok(slots.size()==9,"active events all visible")
	for i in slots.size():
		var rect = hud.WeatherArt.slot(hud,i)
		ok(not _overlaps(_chip_rect(mat),rect) and rect.end.x<=btn_left,"glyph %d fits"%i)
	for ph in PHASES:
		s.phase=ph
		hud.refresh()
		ok(mat.visible and mat.text.contains("ВОЛНА") and _needed(mat)<=mat.size.x,"readable stats "+ph)
	# --- material digits never re-clip the line at runtime ---
	s.phase = "prep"
	for m in [0, 7, 4903, 99999]:
		s.material = int(m)
		hud.refresh()
		ok(_needed(mat) <= mat.size.x + 0.5,
			"material %d is not clipped in %s (needs %.1f, has %.1f)" % [int(m), tag, _needed(mat), mat.size.x])

	ok(not hud._lbl_wave_preview.visible, "no second strip")
	ok(hud._board_viewport().position.y==Hud.TOPBAR_H, "board follows single row")
	hud.queue_free()
	hud.get_parent().queue_free()

## Below the two target sizes the layout may drop the wave block, but whatever
## remains must still be inside the bar and clear of the buttons (m3 contract).
func _check_narrow_degrade() -> void:
	var s = _worst_sim()
	var hud = _mk_hud(s, 800.0, 600.0)
	hud.refresh()
	var btn_left := _btn_left(hud)
	for lbl in [hud._lbl_mat, hud._lbl_wave]:
		if not (lbl as Label).visible:
			continue
		var r := _chip_rect(lbl)
		ok(r.end.x <= btn_left + 0.5, "narrow: chip clear of the buttons (ends %.1f, buttons %.1f)" % [r.end.x, btn_left])
		ok(r.position.x >= Hud.PAD, "narrow: chip starts inside the padding")
	hud.queue_free()
	hud.get_parent().queue_free()

func _check_button_strip_intact() -> void:
	var s = Sim.new()
	var hud = _mk_hud(s, 960.0, 540.0)
	hud.refresh()
	for b in [hud._btn_speed,hud._btn_wave,hud._btn_menu]:
		var c: Button = b
		eq(c.visible, true, "topbar button %s stays visible" % c.text)
		ok(c.size.x > 0.0 and c.size.y > 0.0, "topbar button %s keeps a real size" % c.text)
		ok(c.position.x >= 0.0 and c.position.x + c.size.x <= 960.5, "topbar button %s stays on screen" % c.text)
	hud.queue_free()
	hud.get_parent().queue_free()
