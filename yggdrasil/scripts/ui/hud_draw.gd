extends RefCounted

## The fitted illustration occupies the whole band. Transform that base rect
## exactly like a world point: this preserves the fit composition and gives the
## backdrop the same zoom pivot and pan delta as the road, cells and entities.
static func _board_backdrop_rect(hud) -> Rect2:
	var band = hud._board_viewport()
	var view_scale = hud._cell / maxf(1.0, hud._base_cell)
	return Rect2(hud._origin + (band.position - hud._base_origin) * view_scale, band.size * view_scale)

static func _draw_links(hud) -> void:
	if hud.sim.has_signal("formation_fired"):
		hud._bonds.draw(hud,hud._reduced_effects,hud._settings_store.get_bool("effects","shot_effects"))
	if hud._attach_src.x >= 0:
		for cell in hud.sim.towers:
			if cell!=hud._attach_src and hud.sim.attach_error(hud._attach_src,cell)=="":
				hud.BondArt.light(hud,hud._cell_center(cell),hud._cell*0.63,hud.C_GOLD,0.84)

static func _draw_enemy_hp_over_fx(hud) -> void:
	hud._statuses.draw(hud,hud._health_bars,hud._board_viewport().grow(-2),hud._cell)

static func get_tooltip_cb(hud, at_position: Vector2) -> String:
	if hud._active_modal()==hud.MODAL_NONE:
		return hud._statuses.tooltip(at_position)
	return ""

# ----------------------------------------------------------------- bars
static func _draw_bars(hud, W: float, H: float) -> void:
	# Top bar: a deep pine plate closed by a thin gold incision, with a small
	# branch motif between the stats and the controls. Nothing here is a plain
	# rectangle any more — the bars belong to the same world as the board.
	# S7: the command bar is a MATTE deep-navy plate closed by one gold incision.
	# No carved frame on top of it, so the crest and the stat inks carry the art.
	hud.draw_style_box(hud.WorldTheme.panel_style(false,92), Rect2(0,0,W,hud.TOPBAR_H+hud.WAVE_STRIP_H))
	# the heraldic crest sits with the resources, not in the middle of the text:
	# a small emblem in the reserved mark band at the very left of the bar.
	hud.GroveUI.crest(hud, Rect2(hud.PAD - 8.0, (hud.TOPBAR_H - 30.0) * 0.5, 56.0, 30.0),
		Color(1.0, 0.96, 0.86, 0.95))
	hud.draw_line(Vector2(0,hud.TOPBAR_H),Vector2(W,hud.TOPBAR_H),hud.C_GRID,1)
	# wave preview strip (M4 §11.1: a readable line, not a hover tooltip). It is
	# opaque and drawn after the board, so a zoomed/panned board is clipped here.
	var sy = hud.TOPBAR_H
	hud.WeatherArt.strip(hud)
	var pip = Vector2(hud._lbl_wave_preview.position.x-18,sy+hud.WAVE_STRIP_H*0.5)
	if not hud._warden.is_empty() and hud._lbl_wave_preview.visible:
		var emblem = "warning" if hud._warden.windup<hud.Wardens.WARNING else "crown"
		hud.draw_texture_rect_region(hud._statuses.Sheet,Rect2(pip-Vector2.ONE*11,Vector2.ONE*22),hud._statuses.source(emblem))
	else:
		for dx in [-4,2]:
			hud.draw_polyline(PackedVector2Array([pip+Vector2(dx-3,-4),pip+Vector2(dx+1,0),pip+Vector2(dx-3,4)]),hud.C_TURQ,2,true)
	if not hud._warden.is_empty() and hud._lbl_wave_preview.visible:
		var fill = clampf(float(hud._warden.hp) / float(hud._warden.max_hp), 0, 1)
		hud.draw_rect(Rect2(hud._lbl_wave_preview.position.x, sy + hud.WAVE_STRIP_H - 3, hud._lbl_wave_preview.size.x * fill, 3), hud.C_ENEMY)
	# chip backgrounds: material in gold, the wave in its own blue
	if hud._ok():
		hud._chip(hud._lbl_mat, hud._sb_chip)
		if hud._lbl_wave.visible:
			hud._chip(hud._lbl_wave, hud._sb_wave_chip)
		# Health and the wave are two separate meters, never one blended bar.
		for seg in theme_meters(hud):
			hud.WorldTheme.draw_meter(hud, seg)
	# bottom palette bar: same plate, gold incision, turquoise tick under the
	# chosen faction tab so the active tab is readable at a glance.
	for tool in [hud._btn_reset,hud._btn_mode,hud._btn_pause,hud._btn_speed]:
		var x: float = tool.position.x-5
		hud.draw_line(Vector2(x,17),Vector2(x,hud.TOPBAR_H-17),hud.C_GRID,1)
	var y0 = H - hud.PALETTE_H
	hud.draw_style_box(hud.WorldTheme.panel_style(false,hud.PALETTE_H),Rect2(0,y0,W,hud.PALETTE_H))

static func _chip(hud, lbl: Label, sb: StyleBox) -> void:
	hud.draw_style_box(sb, Rect2(lbl.position - Vector2(hud.STAT_PAD, 0),
		Vector2(lbl.size.x + hud.STAT_PAD * 2.0, lbl.size.y)))

## The two meters of the top bar, computed from the LIVE label geometry (so a
## narrow screen cannot clip them): integrity under the material chip, the wave
## under its own chip — or, when the band is too narrow for the wave chip, along
## the right end of the wave strip. Exposed for the layout gate (S6).
static func theme_meters(hud) -> Array:
	if hud.sim == null or hud._lbl_mat == null or hud._lbl_mat.size.x < 2.0:
		return []
	var mat_chip = Rect2(hud._lbl_mat.position - Vector2(hud.STAT_PAD, 0),
		Vector2(hud._lbl_mat.size.x + hud.STAT_PAD * 2.0, hud._lbl_mat.size.y))
	# the meter sits in its own band UNDER the chip: the two stat lines never
	# share a pixel with the bar, and the band stays inside the topbar
	var health = Rect2(mat_chip.position.x + hud.STAT_PAD, mat_chip.end.y + 4.0,
		maxf(24.0, minf(mat_chip.size.x - hud.STAT_PAD * 2.0, 200.0)), 3.0)
	var wave: Rect2
	if hud._lbl_wave != null and hud._lbl_wave.visible and hud._lbl_wave.size.x > 2.0:
		var wc = Rect2(hud._lbl_wave.position - Vector2(hud.STAT_PAD, 0),
			Vector2(hud._lbl_wave.size.x + hud.STAT_PAD * 2.0, hud._lbl_wave.size.y))
		wave = Rect2(wc.position.x + hud.STAT_PAD, wc.end.y + 4.0,
			maxf(24.0, minf(wc.size.x - hud.STAT_PAD * 2.0, 200.0)), 3.0)
	else:
		wave = Rect2(maxf(hud.PAD, hud._W - hud.PAD - 200.0), hud.TOPBAR_H + hud.WAVE_STRIP_H - 5.0, 200.0, 3.0)
	var cap: float = maxf(1.0, float(hud._integrity_cap()))
	var health_frac: float = clampf(float(hud.sim.integrity) / cap, 0.0, 1.0)
	# The wave meter shows real progress of the campaign when there is a goal;
	# in endless mode the plate stays empty rather than inventing a fraction.
	var wave_frac = 0.0
	if hud._sim_mode() == "campaign" or hud.expedition_session:
		var goal: float = 8.0 if hud.expedition_session else maxf(1.0, float(hud._sim_const("CAMPAIGN_WAVES", 50)))
		wave_frac = clampf(float(int(hud.sim.wave) - 1) / goal, 0.0, 1.0)
	return hud.WorldTheme.meter_segments(health, wave, health_frac, wave_frac)

static func _draw_tree_mark(hud, c: Vector2, s: float) -> void:
	var w: float = max(1.5, s * 0.06)
	var col = hud.C_ACCENT
	hud.draw_line(c + Vector2(0, s * 0.5), c + Vector2(0, -s * 0.55), col, w)
	hud.draw_line(c + Vector2(0, -s * 0.05), c + Vector2(-s * 0.38, -s * 0.38), col, w)
	hud.draw_line(c + Vector2(0, -s * 0.05), c + Vector2(s * 0.38, -s * 0.38), col, w)
	hud.draw_line(c + Vector2(0, -s * 0.32), c + Vector2(-s * 0.22, -s * 0.55), col, w)
	hud.draw_line(c + Vector2(0, -s * 0.32), c + Vector2(s * 0.22, -s * 0.55), col, w)
	hud.draw_line(c + Vector2(0, s * 0.5), c + Vector2(-s * 0.32, s * 0.62), col, w)
	hud.draw_line(c + Vector2(0, s * 0.5), c + Vector2(s * 0.32, s * 0.62), col, w)

static func _draw_pause_overlay(hud, W: float, H: float) -> void:
	hud._draw_dim(W, H, 0.55)
	var mid = Vector2(W * 0.5, H * 0.5)
	var txt = "ПАУЗА"
	var sz = 46
	var tw = hud._font_head.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	hud.draw_style_box(hud._sb_panel, Rect2(mid.x - tw / 2.0 - 40, mid.y - 56, tw + 80, 112))
	hud.draw_string(hud._font_head, Vector2(mid.x - tw / 2.0, mid.y + 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, hud.C_ACCENT)
	var sub = "Коснитесь для продолжения" if hud._mobile else "Пробел · продолжить бой"
	var ssz = 14 if hud._mobile else 15
	var sw = hud._font_body.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz).x
	hud.draw_string(hud._font_body, Vector2(mid.x - sw / 2.0, mid.y + 36), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz, hud.C_PAPER)

static func _draw_dim(hud, W: float, H: float, a: float) -> void:
	hud.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, a), true)

# ----------------------------------------------------------------- text util
static func _text_c(hud, font: Font, center: Vector2, s: String, size_px: int, col: Color) -> void:
	var w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var pos = Vector2(center.x-w/2,center.y+size_px*0.34)
	hud.draw_string_outline(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,3,Color(0.06,0.03,0.01,col.a*0.9))
	hud.draw_string(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,col)
