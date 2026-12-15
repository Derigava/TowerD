extends RefCounted
# generated module: hud_draw.gd

## The fitted illustration occupies the whole band. Transform that base rect
## exactly like a world point: this preserves the fit composition and gives the
## backdrop the same zoom pivot and pan delta as the road, cells and entities.
static func _board_backdrop_rect(_hudr) -> Rect2:
	var band = _hudr._board_viewport()
	var view_scale = _hudr._cell / maxf(1.0, _hudr._base_cell)
	return Rect2(_hudr._origin + (band.position - _hudr._base_origin) * view_scale, band.size * view_scale)



## S7 field: art/glade.png across the FULL band — both empty side areas
## included, waterfalls untouched, one draw call so there is no seam anywhere.
static func _board_backdrop(_hudr) -> void:
	_hudr.Terrain.board_backdrop(_hudr)

static func _draw_board(_hudr) -> void:
	_hudr.Terrain.draw_board(_hudr)


## S7: on the painted glade the grid is a whisper while the player is only
## looking at the field, and a clear guide the moment a build / link / attach is
## in hand. Same cells, same coordinates — only the contrast changes.
static func _grid_building(_hudr) -> bool:
	return _hudr.Terrain.grid_building(_hudr)

static func _draw_grid(_hudr) -> void:
	_hudr.Terrain.draw_grid(_hudr)


## Ordered routes the drawn road is built from (S5).
##   1. the Sim's actual path (what the primary wave walks);
##   2. on a fork map — BOTH arms via `Maps.route_for`, i.e. the same data the
##      Sim walks, so an arm with no enemy on screen still has its road;
##   3. every route an enemy really walks (`route_of`) — mock/custom sims that
##      carry their own routes without a map catalog.
## Duplicates are dropped, so the shared entrance/merge tail is one route.
## The geometry the draw pass uses — exposed so tests judge the REAL data
## (cells, one pass per cell, segments, T-junctions), not a screenshot.
static func _road_layout(_hudr) -> Dictionary:
	return _hudr.Terrain.road_layout(_hudr)

static func _road_tiles(_hudr) -> Array:
	return _hudr.Terrain.road_tiles(_hudr)

static func _draw_path(_hudr) -> void:
	_hudr.Terrain.draw_path(_hudr)

static func _draw_ranges(_hudr) -> void:
	_hudr.Terrain.draw_ranges(_hudr)

static func _draw_expedition_world(_hudr) -> void:
	_hudr.SupplyArt.draw_expedition_world(_hudr)

static func _draw_links(_hudr) -> void:
	if _hudr.sim.has_signal("formation_fired"):
		_hudr._bonds.draw(_hudr,_hudr._reduced_effects,_hudr._settings_store.get_bool("effects","shot_effects"))
	if _hudr._attach_src.x >= 0:
		for cell in _hudr.sim.towers:
			if cell!=_hudr._attach_src and _hudr.sim.attach_error(_hudr._attach_src,cell)=="":
				_hudr.BondArt.light(_hudr,_hudr._cell_center(cell),_hudr._cell*0.63,_hudr.C_GOLD,0.84)

static func _draw_combo(_hudr, event: Dictionary) -> void:
	_hudr.Shots.draw_combo(_hudr, event)

static func _draw_chorus_names(_hudr) -> void:
	_hudr.Shots.draw_chorus_names(_hudr)

static func _draw_shots(_hudr) -> void:
	_hudr.Shots.draw_shots(_hudr)


## S7: true, если у вида остался старый маркер (особый эффект).
static func _should_draw_legacy_marker(_hudr, s: Dictionary) -> bool:
	return _hudr.Shots.should_draw_legacy_marker(_hudr, s)

static func _painted_kind(_hudr, kind: String) -> bool:
	return _hudr.Shots.painted_kind(_hudr, kind)


## S7: игровые часы эффектов. События sim.shots живут 0.09 c, поэтому каждое
## ловится один раз и доигрывается; на паузе dt=0 (кадр замирает), на смене
## матча (phase=prep) очередь сбрасывается, ускорение боя ускоряет анимацию.
static func _tick_painted(_hudr, dt: float) -> void:
	_hudr.Shots.tick_painted(_hudr, dt)


## S7: тестовый хук — поставить все живые эффекты на долю жизни (съёмка фаз).
## Работает только на событиях без потока (у лазера своя непрерывная жизнь).
static func _painted_seek(_hudr, frac: float) -> void:
	_hudr.Shots.painted_seek(_hudr, frac)


## S7: спрайты атак из атласов. Рисуются в экранных координатах с поворотом
## вокруг центра кадра (ракета/комета — по касательной траектории).
static func _draw_painted_fx(_hudr) -> void:
	_hudr.Shots.draw_painted_fx(_hudr)


static func _draw_enemy_hp_over_fx(_hudr) -> void:
	_hudr._statuses.draw(_hudr,_hudr._health_bars,_hudr._board_viewport().grow(-2),_hudr._cell)

static func get_tooltip_cb(_hudr, at_position: Vector2) -> String:
	if _hudr._active_modal()==_hudr.MODAL_NONE:
		return _hudr._statuses.tooltip(at_position)
	return ""



## Один маркер события — ровно то, что HUD рисовал до S6 (1.0.1 effects contract).
static func _draw_shot_marker(_hudr, s: Dictionary) -> void:
	_hudr.Trails.draw_shot_marker(_hudr, s)


## S6: примитивы фаз из scripts/ui/attack_fx.gd. Чистая функция: sim не меняется,
## рандома и времени движка нет, поэтому кадр на паузе идентичен.
static func _shot_fx_primitives(_hudr, shots: Array) -> Array:
	return _hudr.Trails.shot_fx_primitives(_hudr, shots)


## Порог ttl берётся из sim.SHOT_TTL (событие живёт ровно столько), с безопасным
## резервом, если хост-сим его не объявляет.
static func _shot_ttl_max(_hudr) -> float:
	return _hudr.Trails.shot_ttl_max(_hudr)

static func _draw_fx_primitive(_hudr, p: Dictionary) -> void:
	_hudr.Trails.draw_fx_primitive(_hudr, p)


## true, если HUD рисует для события статическую линию во всю длину пути.
## У обычной турели её нет: путь читают фазы attack_fx (сияние, ядро, брызги).
static func _uses_static_line(_hudr, s: Dictionary) -> bool:
	return _hudr.Trails.uses_static_line(_hudr, s)


## 1.0.1 effects contract: map one sim.shots entry (from/to world units, kind, and
## an optional radius) to a recognisable cosmetic primitive. Pure and read-only;
## never touches sim state or balance. Falls back to a plain coloured line.
static func _shot_visual(_hudr, s: Dictionary) -> Dictionary:
	return _hudr.Trails.shot_visual(_hudr, s)


static func _draw_zones(_hudr) -> void:
	_hudr.Trails.draw_zones(_hudr)


## Flames and gas rise under the pack. Vines share a road-bound thicket.
static func _draw_painted_zones(_hudr, zones: Array) -> void:
	_hudr.Trails.draw_painted_zones(_hudr, zones)

static func _draw_mines(_hudr) -> void:
	_hudr.Trails.draw_mines(_hudr)

static func _zone_visual(_hudr, z: Dictionary) -> Dictionary:
	return _hudr.Trails.zone_visual(_hudr, z)

static func _mine_visual(_hudr, _m: Dictionary) -> Dictionary:
	return _hudr.Trails.mine_visual(_hudr, _m)


## Presentation-only: each attack type gets a recognisable shot colour so an M2
## attack reads on the board. Never touches sim state or balance (M4 optional).
static func _shot_color(_hudr, kind: String) -> Color:
	return _hudr.Trails.shot_color(_hudr, kind)


static func _tick_aim(_hudr, dt: float) -> void:
	_hudr.Actors.tick_aim(_hudr, dt)

static func _draw_assembly(_hudr, c: Vector2i, t: Dictionary, center: Vector2) -> void:
	_hudr.Actors.draw_assembly(_hudr, c, t, center)

static func _charge_bar(_hudr, p: Vector2, unit: float, fill: float, color: Color) -> void:
	_hudr.Actors.charge_bar(_hudr, p, unit, fill, color)

static func _draw_satellite(_hudr, p: Vector2, angle: float, factor :) -> void:
	_hudr.Actors.draw_satellite(_hudr, p, angle, factor)

static func _draw_talent(_hudr, ev: Dictionary) -> void:
	_hudr.Actors.draw_talent(_hudr, ev)

static func _actor_scale(_hudr, e: Dictionary, form: String) -> float:
	return _hudr.Actors.actor_scale(_hudr, e, form)

static func _lane_position(_hudr, e: Dictionary) -> Vector2:
	return _hudr.Actors.lane_position(_hudr, e)

static func _enemy_draw_pos(_hudr, e: Dictionary) -> Vector2:
	return _hudr.Actors.enemy_draw_pos(_hudr, e)

static func _enemy_marks(_hudr, e: Dictionary) -> Array:
	return _hudr.Actors.enemy_marks(_hudr, e)

static func _enemy_form(_hudr, e: Dictionary) -> String:
	return _hudr.Actors.enemy_form(_hudr, e)

static func _enemy_dir(_hudr, e: Dictionary) -> String:
	return _hudr.Actors.enemy_dir(_hudr, e)

static func _draw_chaos_marker(_hudr, c: Vector2, r: float, kind: String, col: Color) -> void:
	_hudr.Actors.draw_chaos_marker(_hudr, c, r, kind, col)

static func _draw_preview(_hudr) -> void:
	_hudr.Ghost.draw_preview(_hudr)


## 1.0.1: persistent anchors for every BUILT temporal loop, taken from the sim's
## portal_endpoints() (entry/exit path indices). A sim without the method simply
## draws nothing — the HUD never invents anchors or crashes.
static func _draw_built_portals(_hudr) -> void:
	_hudr.Ghost.draw_built_portals(_hudr)


## Destination rect for a Chrono-portal dial centred on a route cell. The note gives
## scale 0.16 at a 96px cell; we rescale linearly to the actual `cell_px`.
## 1.0.1: the ghost of the tower being dragged from the palette.
## Follow the candidate along both straight sections and corners. Draw the path and
## the refusal reason for the active (hovered or dragged) candidate cell.
## Every empty cell where a portal build would be accepted (presentation only).
static func _portal_allowed_cells(_hudr) -> Array:
	return _hudr.Ghost.portal_allowed_cells(_hudr)


## Why a portal cannot be built at `cell` ("" = it can). Uses the sim's own
## build_error when available, else the portal preview error.
static func _portal_reason(_hudr, cell: Vector2i) -> String:
	return _hudr.Ghost.portal_reason(_hudr, cell)


## Direct anchors of a BUILT loop (1.0.1 sim API). A missing method must never
## crash the HUD — it degrades to an empty result.
static func _portal_endpoints(_hudr, cell: Vector2i) -> Dictionary:
	return _hudr.Ghost.portal_endpoints(_hudr, cell)


## Normalise a {entry, exit, error} anchor (path indices or cells) into cells.
static func _normalise_portal_anchor(_hudr, pv: Dictionary) -> Dictionary:
	return _hudr.Ghost.normalise_portal_anchor(_hudr, pv)

static func _portal_cell(_hudr, v) -> Vector2i:
	return _hudr.Ghost.portal_cell(_hudr, v)


# ----------------------------------------------------------------- bars
static func _draw_bars(_hudr, W: float, H: float) -> void:
	# Top bar: a deep pine plate closed by a thin gold incision, with a small
	# branch motif between the stats and the controls. Nothing here is a plain
	# rectangle any more — the bars belong to the same world as the board.
	# S7: the command bar is a MATTE deep-navy plate closed by one gold incision.
	# No carved frame on top of it, so the crest and the stat inks carry the art.
	_hudr.draw_style_box(_hudr.WorldTheme.panel_style(false,92), Rect2(0,0,W,_hudr.TOPBAR_H+_hudr.WAVE_STRIP_H))
	# the heraldic crest sits with the resources, not in the middle of the text:
	# a small emblem in the reserved mark band at the very left of the bar.
	_hudr.GroveUI.crest(_hudr, Rect2(_hudr.PAD - 8.0, (_hudr.TOPBAR_H - 30.0) * 0.5, 56.0, 30.0),
		Color(1.0, 0.96, 0.86, 0.95))
	_hudr.draw_line(Vector2(0,_hudr.TOPBAR_H),Vector2(W,_hudr.TOPBAR_H),_hudr.C_GRID,1)
	# wave preview strip (M4 §11.1: a readable line, not a hover tooltip). It is
	# opaque and drawn after the board, so a zoomed/panned board is clipped here.
	var sy = _hudr.TOPBAR_H
	var pip = Vector2(_hudr.PAD+12,sy+_hudr.WAVE_STRIP_H*0.5)
	if not _hudr._warden.is_empty() and _hudr._lbl_wave_preview.visible:
		var emblem = "warning" if _hudr._warden.windup<_hudr.Wardens.WARNING else "crown"
		_hudr.draw_texture_rect_region(_hudr._statuses.Sheet,Rect2(pip-Vector2.ONE*11,Vector2.ONE*22),_hudr._statuses.source(emblem))
	else:
		for dx in [-4,2]:
			_hudr.draw_polyline(PackedVector2Array([pip+Vector2(dx-3,-4),pip+Vector2(dx+1,0),pip+Vector2(dx-3,4)]),_hudr.C_TURQ,2,true)
	if not _hudr._warden.is_empty() and _hudr._lbl_wave_preview.visible:
		var fill = clampf(float(_hudr._warden.hp) / float(_hudr._warden.max_hp), 0, 1)
		_hudr.draw_rect(Rect2(_hudr._lbl_wave_preview.position.x, sy + _hudr.WAVE_STRIP_H - 3, _hudr._lbl_wave_preview.size.x * fill, 3), _hudr.C_ENEMY)
	# chip backgrounds: material in gold, the wave in its own blue
	if _hudr._ok():
		_hudr._chip(_hudr._lbl_mat, _hudr._sb_chip)
		if _hudr._lbl_wave.visible:
			_hudr._chip(_hudr._lbl_wave, _hudr._sb_wave_chip)
		# Health and the wave are two separate meters, never one blended bar.
		for seg in _hudr.theme_meters():
			_hudr.WorldTheme.draw_meter(_hudr, seg)
	# bottom palette bar: same plate, gold incision, turquoise tick under the
	# chosen faction tab so the active tab is readable at a glance.
	for tool in [_hudr._btn_reset,_hudr._btn_mode,_hudr._btn_pause,_hudr._btn_speed]:
		var x: float = tool.position.x-5
		_hudr.draw_line(Vector2(x,17),Vector2(x,_hudr.TOPBAR_H-17),_hudr.C_GRID,1)
	var y0 = H - _hudr.PALETTE_H
	_hudr.draw_style_box(_hudr.WorldTheme.panel_style(false,_hudr.PALETTE_H),Rect2(0,y0,W,_hudr.PALETTE_H))

static func _chip(_hudr, lbl: Label, sb: StyleBox) -> void:
	_hudr.draw_style_box(sb, Rect2(lbl.position - Vector2(_hudr.STAT_PAD, 0),
		Vector2(lbl.size.x + _hudr.STAT_PAD * 2.0, lbl.size.y)))



## The two meters of the top bar, computed from the LIVE label geometry (so a
## narrow screen cannot clip them): integrity under the material chip, the wave
## under its own chip — or, when the band is too narrow for the wave chip, along
## the right end of the wave strip. Exposed for the layout gate (S6).
static func theme_meters(_hudr) -> Array:
	if _hudr.sim == null or _hudr._lbl_mat == null or _hudr._lbl_mat.size.x < 2.0:
		return []
	var mat_chip = Rect2(_hudr._lbl_mat.position - Vector2(_hudr.STAT_PAD, 0),
		Vector2(_hudr._lbl_mat.size.x + _hudr.STAT_PAD * 2.0, _hudr._lbl_mat.size.y))
	# the meter sits in its own band UNDER the chip: the two stat lines never
	# share a pixel with the bar, and the band stays inside the topbar
	var health = Rect2(mat_chip.position.x + _hudr.STAT_PAD, mat_chip.end.y + 4.0,
		maxf(24.0, minf(mat_chip.size.x - _hudr.STAT_PAD * 2.0, 200.0)), 3.0)
	var wave: Rect2
	if _hudr._lbl_wave != null and _hudr._lbl_wave.visible and _hudr._lbl_wave.size.x > 2.0:
		var wc = Rect2(_hudr._lbl_wave.position - Vector2(_hudr.STAT_PAD, 0),
			Vector2(_hudr._lbl_wave.size.x + _hudr.STAT_PAD * 2.0, _hudr._lbl_wave.size.y))
		wave = Rect2(wc.position.x + _hudr.STAT_PAD, wc.end.y + 4.0,
			maxf(24.0, minf(wc.size.x - _hudr.STAT_PAD * 2.0, 200.0)), 3.0)
	else:
		wave = Rect2(maxf(_hudr.PAD, _hudr._W - _hudr.PAD - 200.0), _hudr.TOPBAR_H + _hudr.WAVE_STRIP_H - 5.0, 200.0, 3.0)
	var cap: float = maxf(1.0, float(_hudr._integrity_cap()))
	var health_frac: float = clampf(float(_hudr.sim.integrity) / cap, 0.0, 1.0)
	# The wave meter shows real progress of the campaign when there is a goal;
	# in endless mode the plate stays empty rather than inventing a fraction.
	var wave_frac = 0.0
	if _hudr._sim_mode() == "campaign" or _hudr.expedition_session:
		var goal: float = 8.0 if _hudr.expedition_session else maxf(1.0, float(_hudr._sim_const("CAMPAIGN_WAVES", 50)))
		wave_frac = clampf(float(int(_hudr.sim.wave) - 1) / goal, 0.0, 1.0)
	return _hudr.WorldTheme.meter_segments(health, wave, health_frac, wave_frac)

static func _draw_tree_mark(_hudr, c: Vector2, s: float) -> void:
	var w: float = max(1.5, s * 0.06)
	var col = _hudr.C_ACCENT
	_hudr.draw_line(c + Vector2(0, s * 0.5), c + Vector2(0, -s * 0.55), col, w)
	_hudr.draw_line(c + Vector2(0, -s * 0.05), c + Vector2(-s * 0.38, -s * 0.38), col, w)
	_hudr.draw_line(c + Vector2(0, -s * 0.05), c + Vector2(s * 0.38, -s * 0.38), col, w)
	_hudr.draw_line(c + Vector2(0, -s * 0.32), c + Vector2(-s * 0.22, -s * 0.55), col, w)
	_hudr.draw_line(c + Vector2(0, -s * 0.32), c + Vector2(s * 0.22, -s * 0.55), col, w)
	_hudr.draw_line(c + Vector2(0, s * 0.5), c + Vector2(-s * 0.32, s * 0.62), col, w)
	_hudr.draw_line(c + Vector2(0, s * 0.5), c + Vector2(s * 0.32, s * 0.62), col, w)

static func _draw_pause_overlay(_hudr, W: float, H: float) -> void:
	_hudr._draw_dim(W, H, 0.55)
	var mid = Vector2(W * 0.5, H * 0.5)
	var txt = "ПАУЗА"
	var sz = 46
	var tw = _hudr._font_head.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	_hudr.draw_style_box(_hudr._sb_panel, Rect2(mid.x - tw / 2.0 - 40, mid.y - 56, tw + 80, 112))
	_hudr.draw_string(_hudr._font_head, Vector2(mid.x - tw / 2.0, mid.y + 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, _hudr.C_ACCENT)
	var sub = "Коснитесь для продолжения" if _hudr._mobile else "Пробел · продолжить бой"
	var ssz = 14 if _hudr._mobile else 15
	var sw = _hudr._font_body.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz).x
	_hudr.draw_string(_hudr._font_body, Vector2(mid.x - sw / 2.0, mid.y + 36), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz, _hudr.C_PAPER)

static func _draw_dim(_hudr, W: float, H: float, a: float) -> void:
	_hudr.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, a), true)



# ----------------------------------------------------------------- text util
static func _text_c(_hudr, font: Font, center: Vector2, s: String, size_px: int, col: Color) -> void:
	var w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var pos = Vector2(center.x-w/2,center.y+size_px*0.34)
	_hudr.draw_string_outline(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,3,Color(0.06,0.03,0.01,col.a*0.9))
	_hudr.draw_string(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,col)


