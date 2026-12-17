extends Control
## Read-only route preview for the map picker (S4).
##
## Draws the grid and the walkable route of one catalog map exactly as the sim
## reads it (`Maps.routes(id)` / `Maps.resolve(id)`): every arm in its own colour,
## the shared entrance, the shared exit and — for a fork — the merge tail. Pure
## presentation: no sim access, no state, no fixed map list or map count, so the
## catalog (or a future map added by another module) is rendered as-is.

const Kit := preload("res://scripts/ui/ui_kit.gd")
const Maps := preload("res://scripts/m2/maps.gd")

const COL_ARMS: Array = [Color("ffe095"), Color("90ddff"), Kit.C_ACCENT]
const GROUND = preload("res://assets/sprites/environment/twilight_forest_ground.png")
var clock := 0.0
var animate := true

func _process(delta: float) -> void:
	if animate and is_visible_in_tree():
		clock += delta
		queue_redraw()

func _trail(cells: Array, cell: float, origin: Vector2, tint: Color) -> void:
	if cells.size() < 2:
		return
	var path := PackedVector2Array()
	for c in cells:
		path.append(_cell_rect(c, cell, origin).get_center())
	draw_polyline(path, Color(0.02, 0.07, 0.1, 0.8), cell * 0.53, true)
	draw_polyline(path, Color(tint, 0.24), cell * 0.38, true)
	draw_polyline(path, tint, 2.0, true)
	for p in path:
		draw_circle(p, 2.5, tint)
	if animate:
		for j in range(0, path.size() - 1, 4):
			var t := j + fposmod(clock * 1.65, 4.0)
			if t < path.size() - 1:
				var p := path[int(t)].lerp(path[int(t)+1], t - floorf(t))
				draw_circle(p, 7, Color(tint, 0.28))
				draw_circle(p, 3, Color.WHITE)


var COL_MERGE: Color = Color("edb6ff")
const PAD := 8.0
## Legend metrics: readable at 960x540 (the old 10/11 px muted line melted into
## the schema). Text sits on a dark plate, entries are spaced apart and the row
## WRAPS instead of silently dropping the tail.
const LEGEND_GAP := 18.0        ## px between two legend entries
const LEGEND_DOT := 5.0         ## marker radius
const LEGEND_LINE := 22.0       ## one legend row
const LEGEND_TOP := 6.0
const LEGEND_BOTTOM := 6.0
## The whole menu is laid out at the 1152x648 design resolution and then scaled
## into a 960x540 window (~0.83), so the design-size font has to be bigger than
## the size the player actually sees.
const LEGEND_FS_MIN := 13
const LEGEND_FS_MAX := 15
const COL_LEGEND_TEXT := Kit.C_PAPER   ## primary, high-contrast legend text
const COL_LEGEND_PLATE := Color(0.043, 0.082, 0.106, 0.9)

var map_id: String = ""
var grid: Vector2i = Vector2i(1, 1)

var _arms: Array = []
var _merge: Array = []
var _entry := Vector2i.ZERO
var _exit := Vector2i.ZERO
var _bounds := Rect2i()


func _init() -> void:
	custom_minimum_size = Vector2(300, 160)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


## Point the preview at a catalog map id. Pure read: never mutates the catalog.
func load_map(id: String) -> void:
	map_id = id
	_arms = Maps.routes(id)
	var m: Dictionary = Maps.resolve(id)
	_merge = []
	if String(m.get("kind", "linear")) == "fork":
		for c in m.get("merge", []):
			_merge.append(c)
	_entry = (_arms[0] as Array)[0] if not _arms.is_empty() and not (_arms[0] as Array).is_empty() else Vector2i.ZERO
	if not _merge.is_empty():
		_exit = _merge[_merge.size() - 1]
	elif not _arms.is_empty() and not (_arms[0] as Array).is_empty():
		var arm: Array = _arms[0]
		_exit = arm[arm.size() - 1]
	_recompute_bounds()
	queue_redraw()


# ----------------------------------------------------------------- contract
func routes() -> Array:
	return _arms


func arm_count() -> int:
	return _arms.size()


func arm_lengths() -> Array:
	var out: Array = []
	for arm in _arms:
		out.append((arm as Array).size())
	return out


func merge_cells() -> Array:
	return _merge


func start_cell() -> Vector2i:
	return _entry


func end_cell() -> Vector2i:
	return _exit


func map_name() -> String:
	return String(Maps.resolve(map_id).get("name", map_id))


func hint() -> String:
	return String(Maps.resolve(map_id).get("preview", ""))


func is_fork() -> bool:
	return not _merge.is_empty() or _arms.size() > 1


func is_loaded() -> bool:
	return not _arms.is_empty()


# ----------------------------------------------------------------- legend
## Legend text size for the current width: 15 px on the normal panel, 13 px on a
## very narrow one (the menu is canvas-scaled to 960x540, so 15 design px is what
## the player reads as ~12 px). Never the old 10/11 px.
func legend_font_size() -> int:
	return LEGEND_FS_MIN if size.x < 380.0 else LEGEND_FS_MAX


## The legend rows as `[[label, colour], ...]` — pure data, straight from the
## loaded map, so the picker and the tests see exactly what is drawn.
func legend_entries() -> Array:
	if not is_loaded():
		return []
	if is_fork():
		return [[tr("рукав 1"), COL_ARMS[0]], [tr("рукав 2"), COL_ARMS[1]], [tr("слияние"), COL_MERGE],
			[tr("вход"), Kit.C_ACCENT], [tr("выход"), Kit.C_ENEMY]]
	return [[tr("вход"), Kit.C_ACCENT], [tr("выход"), Kit.C_ENEMY]]


## Lay the legend out for `width` px of usable row width. Items WRAP into extra
## rows instead of being dropped, so nothing is clipped at 960x540; `fits` is
## false only if a single entry is wider than the preview itself.
func legend_measure(width: float) -> Dictionary:
	var font := Kit.font_body()
	var fs := legend_font_size()
	var items := legend_entries()
	var out := {
		"font": fs,
		"gap": LEGEND_GAP,
		"dot": LEGEND_DOT,
		"line": LEGEND_LINE,
		"width": width,
		"rows": 0,
		"widest": 0.0,
		"row_width": 0.0,
		"height": 0.0,
		"fits": true,
		"text_color": COL_LEGEND_TEXT,
	}
	if items.is_empty():
		return out
	var rows := 1
	var widest := 0.0
	var row_width := 0.0
	var cur := 0.0
	for it in items:
		var w := _legend_item_width(String(it[0]), font, fs)
		widest = maxf(widest, w)
		if cur > 0.0 and cur + w > width:
			row_width = maxf(row_width, cur - LEGEND_GAP)
			rows += 1
			cur = 0.0
		cur += w + LEGEND_GAP
	row_width = maxf(row_width, cur - LEGEND_GAP)
	out["rows"] = rows
	out["widest"] = widest
	out["row_width"] = row_width
	out["height"] = float(rows) * LEGEND_LINE + LEGEND_TOP + LEGEND_BOTTOM
	out["fits"] = widest <= width
	return out


func _legend_item_width(label: String, font: Font, fs: int) -> float:
	return LEGEND_DOT * 2.0 + 8.0 + font.get_string_size(
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


# ----------------------------------------------------------------- geometry
func _recompute_bounds() -> void:
	var min_c := Vector2i(1 << 20, 1 << 20)
	var max_c := Vector2i(-1, -1)
	for arm in _arms:
		for c in arm:
			min_c.x = mini(min_c.x, (c as Vector2i).x)
			min_c.y = mini(min_c.y, (c as Vector2i).y)
			max_c.x = maxi(max_c.x, (c as Vector2i).x)
			max_c.y = maxi(max_c.y, (c as Vector2i).y)
	for c in _merge:
		min_c.x = mini(min_c.x, (c as Vector2i).x)
		min_c.y = mini(min_c.y, (c as Vector2i).y)
		max_c.x = maxi(max_c.x, (c as Vector2i).x)
		max_c.y = maxi(max_c.y, (c as Vector2i).y)
	if max_c.x < min_c.x:
		_bounds = Rect2i(Vector2i.ZERO, Vector2i(1, 1))
	else:
		_bounds = Rect2i(min_c, max_c - min_c + Vector2i.ONE)
	grid = Vector2i(maxi(1, _bounds.size.x), maxi(1, _bounds.size.y))


func _cell_size(area: Vector2) -> float:
	return maxf(2.0, minf(area.x / float(grid.x), area.y / float(grid.y)))


func _origin(area: Vector2, cell: float) -> Vector2:
	return Vector2(
		(area.x - cell * float(grid.x)) * 0.5,
		(area.y - cell * float(grid.y)) * 0.5)


func _cell_rect(c: Vector2i, cell: float, origin: Vector2) -> Rect2:
	var local := Vector2i(c.x - _bounds.position.x, c.y - _bounds.position.y)
	return Rect2(origin + Vector2(float(local.x), float(local.y)) * cell,
		Vector2(cell, cell))


# ----------------------------------------------------------------- drawing
func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	draw_rect(full, Kit.C_BG.darkened(0.25), true)
	draw_rect(full, Kit.C_GRID, false, 1.0)
	if not is_loaded():
		_center_text("маршрут не выбран", 12, Kit.C_MUTED)
		return

	var legend_w := maxf(40.0, size.x - PAD * 2.0)
	var lm: Dictionary = legend_measure(legend_w)
	var legend_h := float(lm["height"])
	if size.y - legend_h < 60.0:
		legend_h = 0.0
	var area := Vector2(size.x - PAD * 2.0, size.y - PAD * 2.0 - legend_h)
	if area.x < 20.0 or area.y < 20.0:
		return
	var cell := _cell_size(area)
	var origin := Vector2(PAD, PAD) + _origin(area, cell)

	var canvas := Rect2(Vector2.ZERO, Vector2(size.x, size.y - legend_h))
	var crop := GROUND.get_size()
	crop.y = minf(crop.y, crop.x * canvas.size.y / canvas.size.x)
	draw_texture_rect_region(GROUND, canvas, Rect2((GROUND.get_size() - crop) / 2, crop), Color(0.48, 0.58, 0.61))
	for i in _arms.size():
		var cells: Array = _arms[i].duplicate()
		if not _merge.is_empty() and cells.back() != _merge.front():
			cells.append(_merge.front())
		_trail(cells, cell, origin, COL_ARMS[i % COL_ARMS.size()])
	_trail(_merge, cell, origin, COL_MERGE)
	if _arms.size() == 2:
		var split := 0
		while split+1<mini(_arms[0].size(),_arms[1].size()) and _arms[0][split+1]==_arms[1][split+1]:
			split += 1
		var junction := _cell_rect(_arms[0][split],cell,origin).get_center()
		for i in 2:
			if split+1<_arms[i].size():
				draw_line(junction,_cell_rect(_arms[i][split+1],cell,origin).get_center(),COL_ARMS[i],2.5,true)
		draw_circle(junction,cell*0.17,Kit.C_GOLD)
		draw_circle(junction,cell*0.09,Kit.C_BG)

	# entrance / exit markers
	var r_start := _cell_rect(_entry, cell, origin)
	var r_end := _cell_rect(_exit, cell, origin)
	draw_circle(r_start.get_center(), cell * 0.26, Kit.C_PAPER)
	draw_circle(r_start.get_center(), cell * 0.16, Kit.C_ACCENT)
	draw_circle(r_end.get_center(), cell * 0.26, Kit.C_PAPER)
	draw_circle(r_end.get_center(), cell * 0.16, Kit.C_ENEMY)

	if legend_h > 0.0:
		_draw_legend(full, lm)


func _draw_legend(full: Rect2, lm: Dictionary) -> void:
	var items := legend_entries()
	if items.is_empty():
		return
	var font := Kit.font_body()
	var fs := int(lm["font"])
	var width := float(lm["width"])
	var h := float(lm["height"])
	# A dark plate separates the legend from the schema underneath.
	var plate := Rect2(Vector2(0.0, full.size.y - h), Vector2(full.size.x, h))
	draw_rect(plate, COL_LEGEND_PLATE, true)
	draw_line(Vector2(0.0, plate.position.y), Vector2(full.size.x, plate.position.y),
		Kit.C_GRID, 1.0)
	var x := PAD
	var row := 0
	var cur := 0.0
	for it in items:
		var col: Color = it[1]
		var label := String(it[0])
		var w := _legend_item_width(label, font, fs)
		if cur > 0.0 and cur + w > width:
			row += 1
			x = PAD
			cur = 0.0
		var row_top := plate.position.y + LEGEND_TOP + float(row) * LEGEND_LINE
		var cy := row_top + LEGEND_LINE * 0.5
		draw_circle(Vector2(x + LEGEND_DOT, cy + 1.0), LEGEND_DOT, col)
		draw_string(font, Vector2(x + LEGEND_DOT * 2.0 + 8.0, cy + float(fs) * 0.36),
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_LEGEND_TEXT)
		x += w + LEGEND_GAP
		cur += w + LEGEND_GAP


func _center_text(text: String, fs: int, col: Color) -> void:
	var font := Kit.font_body()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2((size.x - w) * 0.5, size.y * 0.5), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
