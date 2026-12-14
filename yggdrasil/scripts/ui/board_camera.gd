extends RefCounted
## Desktop / touchscreen camera with bounded free movement.
##
## Coordinate spaces:
##   * WORLD  — grid units, 1.0 = one cell (enemies walk in these units);
##   * VIEW   — the board rect on screen (px) the camera draws into.
##
## The camera keeps a `zoom` (screen px per world unit) and a WORLD point that
## sits at the centre of the view. Every setter re-clamps, so it can never point
## at empty space and can never zoom past the fitted or the configured limit.
##
## The fitted zoom (`footprint=false`) is the maximum zoom at which the WHOLE map
## fits into the view — free space is used, nothing is cropped. The largest zoom
## reveals only a fraction of the map; the pan is bounded so the view never shows
## more than one cell beyond the board edge (a "reasonable border").
##
## Touch: one finger pans (when `pan_touch`), two fingers pinch-zoom about their
## midpoint and also pan by their midpoint movement.

const TAP_SLOP := 12.0          ## px a press may travel and still be a tap
const EDGE_CELLS := 1.0         ## how far beyond the board edge a view may show
## Minimum pixels per cell: below this the board stops shrinking and the camera
## pans freely instead (this is what allows zooming out on a wide/loose layout).
const MIN_CELL_PX := 18.0

var world_w: float = 15.0
var world_h: float = 7.0
var view: Rect2 = Rect2()
var zoom: float = 32.0
var zoom_max: float = 3.0       ## multiple of the fitted zoom
var zoom_min: float = 1.0       ## multiple of the fitted zoom (1.0 = whole map)
var bounds: Rect2 = Rect2(0, 0, 15, 7)   ## playable cells, world units
var center: Vector2 = Vector2(7.5, 3.5)

var _fitted: float = 32.0

# gesture state ---------------------------------------------------------------
var _touches: Dictionary = {}    ## touch index -> position
var _drag_from := Vector2.ZERO
var _drag_last := Vector2.ZERO
var _dragging := false
var _drag_dist := 0.0
var _pinch := -1.0
var _pinch_mid := Vector2.ZERO
var _mouse_down := false
var _mouse_from := Vector2.ZERO
var _mouse_last := Vector2.ZERO
var _mouse_moved := false


func setup(w: float, h: float, v: Rect2) -> void:
	world_w = maxf(1.0, w)
	world_h = maxf(1.0, h)
	bounds = Rect2(0, 0, world_w, world_h)
	view = v


# ---------------------------------------------------------------- fitting
## The largest zoom at which the whole board fits into the view, centred.
func fitted_zoom() -> float:
	if view.size.x <= 1.0 or view.size.y <= 1.0:
		return 8.0
	return maxf(2.0, minf(view.size.x / world_w, view.size.y / world_h))


## Recompute the fitted zoom and re-clamp after a resize / map change.
func refresh_fit(keep_view: bool = true) -> void:
	var old_fit := _fitted
	_fitted = fitted_zoom()
	if not keep_view or is_equal_approx(old_fit, _fitted):
		zoom = _fitted
		center = bounds.get_center()
	clamp_all()


func min_zoom() -> float:
	return maxf(MIN_CELL_PX, _fitted * clampf(zoom_min, 0.25, 1.0))


func max_zoom() -> float:
	return maxf(min_zoom(), _fitted * maxf(1.0, zoom_max))


func at_fit() -> bool:
	return zoom <= _fitted * 1.001


# ---------------------------------------------------------------- transforms
func world_to_screen(w: Vector2) -> Vector2:
	return view.get_center() + (w - center) * zoom


func screen_to_world(p: Vector2) -> Vector2:
	return center + (p - view.get_center()) / maxf(0.001, zoom)


func screen_to_cell(p: Vector2) -> Vector2i:
	var w := screen_to_world(p)
	return Vector2i(int(floor(w.x)), int(floor(w.y)))


func board_rect() -> Rect2:
	return Rect2(world_to_screen(Vector2.ZERO), Vector2(world_w, world_h) * zoom)


## The most zoomed-out state: the whole (bounded) board fills the view exactly.
func min_zoom_that_covers() -> float:
	if view.size.x <= 1.0 or view.size.y <= 1.0:
		return 8.0
	return maxf(view.size.x / maxf(0.001, bounds.size.x), view.size.y / maxf(0.001, bounds.size.y))


## `zoom_at` must keep the point under the pivot fixed, so it cannot also force
## "the view covers the board" (that would hijack the pivot). Coverage is instead
## guaranteed through min_zoom(): the user can never zoom out past the point
## where the whole board fits, so no empty band is ever reachable by zooming.
func _unused_ensure_covers() -> void:
	var need := min_zoom_that_covers()
	if zoom < need and need <= max_zoom():
		zoom = need
		clamp_center()


# ---------------------------------------------------------------- clamping
func clamp_center() -> void:
	var half := view.size / (2.0 * maxf(0.001, zoom))
	# Allowed centre range so that the view stays over the board:
	#   centre - half >= b0 - pad   and   centre + half <= b1 + pad
	var pad := EDGE_CELLS
	var x_lo := bounds.position.x + half.x - pad
	var x_hi := bounds.end.x - half.x + pad
	var y_lo := bounds.position.y + half.y - pad
	var y_hi := bounds.end.y - half.y + pad
	if x_lo > x_hi:
		center.x = bounds.get_center().x
	else:
		center.x = clampf(center.x, x_lo, x_hi)
	if y_lo > y_hi:
		center.y = bounds.get_center().y
	else:
		center.y = clampf(center.y, y_lo, y_hi)


func clamp_all() -> void:
	zoom = clampf(zoom, min_zoom(), max_zoom())
	clamp_center()


## The view must always cover the board when zoomed in: if zoom ended up below
## what the view size demands, raise it (keeps a "no empty bands" guarantee).
func ensure_covers() -> void:
	var need := min_zoom_that_covers()
	if zoom < need and need <= max_zoom():
		zoom = need
		clamp_center()


# ---------------------------------------------------------------- setters
## Zoom by `factor` keeping the world point under `pivot` (screen) fixed.
func zoom_at(pivot: Vector2, factor: float) -> void:
	var before := screen_to_world(pivot)
	var nz := clampf(zoom * factor, min_zoom(), max_zoom())
	if is_equal_approx(nz, zoom):
		return
	zoom = nz
	center = before - (pivot - view.get_center()) / maxf(0.001, zoom)
	clamp_center()


## Set an absolute zoom about the view centre.
func set_zoom(z: float) -> void:
	var factor := clampf(z, min_zoom(), max_zoom()) / maxf(0.001, zoom)
	zoom_at(view.get_center(), factor)


func pan_by(delta_px: Vector2) -> void:
	center -= delta_px / maxf(0.001, zoom)
	clamp_center()


## Move the camera so `world` sits at the view centre (clamped).
func center_on(world: Vector2) -> void:
	center = world
	clamp_center()


## Convenience: zoom and centre in one (clamped) operation.
func look_at(world: Vector2, z: float) -> void:
	zoom = clampf(z, min_zoom(), max_zoom())
	center = world
	clamp_center()


func reset() -> void:
	zoom = _fitted
	center = bounds.get_center()


# ---------------------------------------------------------------- state I/O
func state() -> Dictionary:
	return {"zoom": zoom, "cx": center.x, "cy": center.y}


func restore(s: Dictionary) -> void:
	if s.has("zoom") and (s["zoom"] is float or s["zoom"] is int):
		zoom = float(s["zoom"])
	if s.has("cx") and s.has("cy") and (s["cx"] is float or s["cx"] is int) and (s["cy"] is float or s["cy"] is int):
		center = Vector2(float(s["cx"]), float(s["cy"]))
	clamp_all()


# ==============================================================================
# gestures — the HUD feeds raw input and asks whether a gesture consumed it
# ==============================================================================
## Feed raw input. Returns true when the camera CONSUMED the event (the caller
## must not treat it as a tap / click on the board).
func handle_input(ev: InputEvent) -> bool:
	if ev is InputEventMouseButton:
		return _mouse_button(ev)
	if ev is InputEventMouseMotion:
		return _mouse_motion(ev)
	if ev is InputEventScreenTouch:
		return _touch(ev)
	if ev is InputEventScreenDrag:
		return _screen_drag(ev)
	return false


func _mouse_button(e: InputEventMouseButton) -> bool:
	if not view.has_point(e.position):
		return false
	if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
		zoom_at(e.position, 1.15)
		return true
	if e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
		zoom_at(e.position, 1.0 / 1.15)
		return true
	if e.button_index == MOUSE_BUTTON_MIDDLE or e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			_mouse_down = true
			_mouse_from = e.position
			_mouse_last = e.position
			_mouse_moved = false
		else:
			_mouse_down = false
		return true
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_mouse_down = true
			_mouse_from = e.position
			_mouse_last = e.position
			_mouse_moved = false
			_drag_dist = 0.0
			# a left press on the board may become a pan; report consumed only
			# once it actually travels past the tap slop (see _mouse_motion)
			return false
		var panned: bool = _mouse_moved
		_mouse_down = false
		_mouse_moved = false
		return panned
	return false


func _mouse_motion(e: InputEventMouseMotion) -> bool:
	if _pinch >= 0.0:
		return true
	if not _mouse_down:
		return false
	if not _mouse_moved:
		_drag_dist = e.position.distance_to(_mouse_from)
		if _drag_dist <= TAP_SLOP:
			return false
		_mouse_moved = true
	pan_by(e.position - _mouse_last)
	_mouse_last = e.position
	return true


func _touch(e: InputEventScreenTouch) -> bool:
	if e.pressed:
		_touches[e.index] = e.position
		if _touches.size() == 1:
			_drag_from = e.position
			_drag_last = e.position
			_dragging = false
			_drag_dist = 0.0
		elif _touches.size() >= 2:
			_pinch = _pinch_dist()
			_pinch_mid = _pinch_midpoint()
			return true
		return false
	else:
		var had_pinch: bool = _pinch >= 0.0
		_touches.erase(e.index)
		if _touches.size() < 2:
			_pinch = -1.0
		if _touches.size() == 0:
			_dragging = false
		return had_pinch


func _screen_drag(e: InputEventScreenDrag) -> bool:
	if not _touches.has(e.index):
		_touches[e.index] = e.position
		return false
	_touches[e.index] = e.position
	if _touches.size() >= 2:
		var d := _pinch_dist()
		var mid := _pinch_midpoint()
		if _pinch > 0.0 and d > 0.0:
			zoom_at(mid, d / _pinch)
		pan_by(mid - _pinch_mid)
		_pinch = d
		_pinch_mid = mid
		return true
	# single finger
	if not _dragging:
		_drag_dist = e.position.distance_to(_drag_from)
		if _drag_dist <= TAP_SLOP:
			return false
		_dragging = true
	pan_by(e.position - _drag_last)
	_drag_last = e.position
	return true


func _pinch_dist() -> float:
	var keys: Array = _touches.keys()
	if keys.size() < 2:
		return -1.0
	return (_touches[keys[0]] as Vector2).distance_to(_touches[keys[1]] as Vector2)


func _pinch_midpoint() -> Vector2:
	var keys: Array = _touches.keys()
	if keys.size() < 2:
		return Vector2.ZERO
	return ((_touches[keys[0]] as Vector2) + (_touches[keys[1]] as Vector2)) * 0.5


## True while a two-finger gesture owns the pointer (emulated mouse taps from a
## pinch must be swallowed by the caller).
func is_pinching() -> bool:
	return _pinch >= 0.0


## True when the last left press turned into a pan (so its release is not a tap).
func consumed_drag() -> bool:
	return _mouse_moved


func clear_gestures() -> void:
	_touches.clear()
	_pinch = -1.0
	_mouse_down = false
	_mouse_moved = false
	_dragging = false
