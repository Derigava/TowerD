extends RefCounted
## S7 · Рисованные анимации атак и зон из атласов Luna.
##
## Два PNG (assets/animation/flight.png, lash.png) — прозрачные 4x4 атласа
## 1254x1254, нарезанные по round(i*1254/4) = 0/314/627/941/1254. Файлы НЕ
## импортируются как ресурсы: они читаются Image.load_from_file и кэшируются
## (кадр -> ImageTexture), как иконки магазина и painted_ui.
##
## Часть 1 (static) — атлас: image/slice/frame_texture.
## Часть 2 (instance) — очередь событий. Она превращает РЕАЛЬНЫЕ sim.shots
## (ttl 0.09 c) в живущие дольше анимации:
##   * один выстрел ловится ровно один раз (окно дедупликации > SHOT_TTL),
##     повторные кадры того же события и area-атака по многим целям не плодят
##     копии (щупальце — одно на башню);
##   * событие переживает исчезновение из sim.shots;
##   * очередь жёстко ограничена MAX_EVENTS (сначала вытесняются старые);
##   * advance(0.0) на паузе = замороженный кадр, reset() на смене матча;
##   * часы идут в игровом времени (HUD умножает dt на sim.speed), поэтому
##     ускорение боя ускоряет и анимацию.
## Никакого рандома и времени движка: кадр детерминирован, тест читает
## геометрию (flight_pose/tentacle_pose/draw_list) без окна.

const DIR := "res://assets/animation/"
const FLIGHT := "flight"
const LASH := "lash"

## Нарезка 4x4 по round(i*1254/4).
const EDGES: Array = [0, 314, 627, 941, 1254]

## Ряды flight: ракета (нос вправо, выхлоп слева), взрыв-дым, бирюзовая комета
## вправо, энергетический удар.
const R_ROCKET := 0
const R_BOOM := 1
const R_COMET := 2
const R_IMPACT := 3
## Ряды lash: щупальце (основание у левого края, рост вправо), фиолетовый
## всплеск, бирюзовая руническая аура, зелёная аура листьев.
const L_TENTACLE := 0
const L_SPLASH := 1
const L_RUNE := 2
const L_LEAF := 3

const FLIGHT_TIME := 0.25      ## 0.20-0.30 c полёта снаряда
const BOOM_TIME := 0.28        ## вспышка/дым ракеты
const IMPACT_TIME := 0.26      ## вспышка удара кометы
const LASH_TIME := 0.54        ## замах-удар-возврат щупальца
const ARC := 0.22              ## высота дуги в долях длины пути
## Кадр атласа несёт большие поля: содержимое ракеты занимает ~82 % ширины кадра,
## кометы ~61 %, взрыва ~28 %, щупальца ~68 %. Размеры подобраны так, чтобы В
## ИГРЕ содержимое читалось в клетку-полторы, а не тонуло в прозрачных полях.
const ROCKET_SIZE := 0.45      ## кадр ракеты в клетках (содержимое ~0.37 клетки)
const PROJECTILE_SIZE := {"turret":0.22, "poison":0.25, "fire":0.52, "cold":0.33, "curse":0.32}
const MAX_EVENTS := 48
const DEDUPE := 0.12           ## окно дедупликации, больше SHOT_TTL (0.09)
# Simulation positions are feet. Anchor the beam to the crystal and torso.
const SCALE := preload("res://scripts/m2/placement.gd").ART_SCALE
const LASER_OFFSET := Vector2(0,-0.49)*SCALE
const HIT_OFFSET := Vector2(0,-0.24)
const STREAM_HOLD := 0.12      ## лазер: столько живёт непрерывный источник
const MIN_ALPHA := 0.02

## Виды, у которых старая геометрия _draw_shots заменена текстурой.
## Лазер — источник и удар текстурой, но луч идёт по непрерывному потоку.
const PAINTED: Array = ["rocket", "tentacles", "turret", "poison", "fire", "cold",
	"curse", "laser"]
## Непрерывные источники: пока sim.shots повторяется, событие одно и живёт.
const STREAM_KINDS: Array = ["laser"]

## Тёплый/холодный/ядовитый оттенок поверх общего атласа.
const TINT: Dictionary = {
	"rocket": Color(1.0, 1.0, 1.0),
	"turret": Color(0.86, 0.97, 1.0),
	"poison": Color(0.62, 1.0, 0.66),
	"fire": Color(1.0, 0.72, 0.40),
	"cold": Color(0.72, 0.90, 1.0),
	"curse": Color(0.84, 0.62, 1.0),
	"tentacles": Color(1.0, 1.0, 1.0),
	"laser": Color(1.0, 1.0, 1.0),
}

static var _images: Dictionary = {}      # book -> Image
static var _slices: Dictionary = {}      # book:row:col -> Image
static var _textures: Dictionary = {}    # book:row:col -> ImageTexture
static var _sheets: Dictionary = {}      # book -> full atlas ImageTexture

var events: Array = []
var clock: float = 0.0
var _last_spawn: Dictionary = {}


# ==========================================================================
# atlas (static)
# ==========================================================================
static func pivot(id: String) -> Vector2:
	match id:
		"turret": return Vector2(0,-0.39)*SCALE
		"rocket": return Vector2(0,-0.39)*SCALE
		"laser": return LASER_OFFSET
		_: return Vector2(0,-0.46)*SCALE

static func barrel(id: String) -> float:
	return SCALE*(0.49 if id=="turret" else (0.51 if id=="rocket" else 0.17))

# The top of the plinth projects to an ellipse. Invert it before aiming,
# so that the projected barrel still points directly at its target.
const FORESHORTEN := 0.61

static func axle(angle: float) -> Vector2:
	var ray := Vector2.from_angle(angle)
	return (ray / Vector2(1,FORESHORTEN)).normalized()

static func barrel_vector(id: String,angle: float) -> Vector2:
	if id in ["turret","rocket"]:
		return axle(angle)*Vector2(1,FORESHORTEN)*barrel(id)
	return Vector2.from_angle(angle)*barrel(id)

static func muzzle(id: String,a: Vector2,b: Vector2) -> Vector2:
	var hub := a+pivot(id)
	return hub+barrel_vector(id,hub.angle_to_point(b+HIT_OFFSET))


static func abs_path(book: String) -> String:
	return ProjectSettings.globalize_path(DIR + book + ".png")


static func image(book: String) -> Image:
	if _images.has(book):
		return _images[book]
	var img: Image = null
	var path := DIR + book + ".png"
	if ResourceLoader.exists(path):
		img = load(path).get_image()
	elif FileAccess.file_exists(path):
		img = Image.load_from_file(path)
		if img != null and img.is_empty():
			img = null
	_images[book] = img
	return img


## Кадр атласа как Image. Границы — EDGES, поэтому кадры 314/313/314/313 px.
static func slice(book: String, row: int, col: int) -> Image:
	var key := "%s:%d:%d" % [book, row, col]
	if _slices.has(key):
		return _slices[key]
	var src: Image = image(book)
	var out: Image = null
	if src != null and row >= 0 and row < 4 and col >= 0 and col < 4:
		var x0: int = int(EDGES[col])
		var x1: int = int(EDGES[col + 1])
		var y0: int = int(EDGES[row])
		var y1: int = int(EDGES[row + 1])
		out = src.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))
		if out != null and out.is_empty():
			out = null
	_slices[key] = out
	return out


static func frame_texture(book: String, row: int, col: int) -> Texture2D:
	var key := "%s:%d:%d" % [book, row, col]
	if _textures.has(key):
		return _textures[key]
	var img: Image = slice(book, row, col)
	var tex: Texture2D = null
	if img != null:
		tex = ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex


static func sheet_texture(book: String) -> Texture2D:
	if _sheets.has(book):
		return _sheets[book]
	var img: Image = image(book)
	var tex: Texture2D = null
	if img != null:
		tex = ImageTexture.create_from_image(img)
	_sheets[book] = tex
	return tex

static func is_painted(kind: String) -> bool:
	return PAINTED.has(kind)


static func is_stream(kind: String) -> bool:
	return STREAM_KINDS.has(kind)


static func tint_for(kind: String) -> Color:
	return TINT.get(kind, Color.WHITE)


# ==========================================================================
# events (instance)
# ==========================================================================
func reset() -> void:
	events.clear()
	_last_spawn.clear()
	clock = 0.0


## Поймать новые выстрелы. Возвращает число созданных событий.
## opts: max_shots (сколько последних событий sim читать).
func observe(shots: Array, opts: Dictionary = {}) -> int:
	if shots == null or shots.is_empty():
		return 0
	var max_shots := maxi(1, int(opts.get("max_shots", 64)))
	var start: int = maxi(0, shots.size() - max_shots)
	var spawned: int = 0
	for i in range(start, shots.size()):
		var s = shots[i]
		if not (s is Dictionary):
			continue
		var kind := String(s.get("kind", ""))
		if not is_painted(kind):
			continue
		var from: Vector2 = s.get("from", Vector2.ZERO)
		var to: Vector2 = s.get("to", Vector2.ZERO)
		var radius := float(s.get("radius", 0.0))
		if is_stream(kind):
			spawned += _refresh_stream(kind, from, to, radius)
			continue
		var key := _key(kind, from, to)
		if clock - float(_last_spawn.get(key, -1000.0)) < DEDUPE:
			continue
		_last_spawn[key] = clock
		_spawn(kind, from, to, radius)
		if kind=="tentacles":
			events.back().victim = s.get("victim",-1)
			events.back().hand = 1.0 if to.x>=from.x else -1.0
		spawned += 1
	return spawned


# Lead a moving target only during wind-up. A death or a portal transfer
# leaves contact on the last reachable paving stone. Never flip the curve
# when a creature crosses the socket's vertical axis midway through a strike.
func aim_lashes(poses: Dictionary) -> void:
	for ev in events:
		if ev.kind!="tentacles" or ev.age>ev.life*0.46 or not poses.has(ev.victim):
			continue
		var p: Vector2 = poses[ev.victim].pos
		if p.distance_squared_to(ev.to)<0.25:
			ev.to = p
		else:
			ev.victim = -1


## Щупальце — одно на башню: цель выбирает первый реальный выстрел, повторные
## цели той же area-атаки не печатают ещё двадцать щупалец из одной точки.
func _key(kind: String, from: Vector2, to: Vector2) -> String:
	var f := "%d:%d" % [int(round(from.x * 100.0)), int(round(from.y * 100.0))]
	if kind == "tentacles" or is_stream(kind):
		return kind + "|" + f
	var t := "%d:%d" % [int(round(to.x * 100.0)), int(round(to.y * 100.0))]
	return "%s|%s|%s" % [kind, f, t]


func _refresh_stream(kind: String, from: Vector2, to: Vector2, radius: float) -> int:
	var key := _key(kind, from, to)
	for ev in events:
		if String(ev.get("key", "")) == key:
			ev["to"] = to
			ev["radius"] = radius
			ev["hold"] = maxf(float(ev.get("hold", 0.0)), clock + STREAM_HOLD)
			return 0
	_spawn(kind, from, to, radius)
	return 1


func _spawn(kind: String, from: Vector2, to: Vector2, radius: float) -> void:
	if events.size() >= MAX_EVENTS:
		events.pop_front()
	var dist: float = (to - from).length()
	var flight := FLIGHT_TIME
	if kind != "tentacles":
		# Полёт масштабируется реальной дистанцией цели: 0.20-0.30 c.
		flight = clampf(FLIGHT_TIME * clampf(dist / 3.0, 0.78, 1.15), 0.20, 0.30)
	if PROJECTILE_SIZE.has(kind):
		flight = clampf(dist * (0.035 if kind == "turret" else 0.055), 0.065, 0.19)
	var ev: Dictionary = {
		"key": _key(kind, from, to),
		"kind": kind,
		"from": from,
		"to": to,
		"radius": radius,
		"age": 0.0,
		"flight": flight,
		"boom": BOOM_TIME,
		"stream": is_stream(kind),
		"hold": clock + STREAM_HOLD,
		"life": flight + (BOOM_TIME if kind == "rocket" else IMPACT_TIME),
	}
	if kind == "tentacles":
		ev["life"] = LASH_TIME
	elif is_stream(kind):
		ev["life"] = STREAM_HOLD
	events.append(ev)


## Шаг анимации в игровом времени. dt = 0.0 — пауза: кадр не меняется.
func advance(dt: float) -> void:
	clock += dt
	var kept: Array = []
	for ev in events:
		ev["age"] = float(ev["age"]) + dt
		if bool(ev.get("stream", false)):
			if clock <= float(ev.get("hold", 0.0)):
				kept.append(ev)
			continue
		if float(ev["age"]) < float(ev["life"]):
			kept.append(ev)
	events = kept
	if _last_spawn.size() > 256:
		var fresh: Dictionary = {}
		for k in _last_spawn.keys():
			if clock - float(_last_spawn[k]) < 2.0:
				fresh[k] = _last_spawn[k]
		_last_spawn = fresh


# ==========================================================================
# geometry
# ==========================================================================
## Точка и касательная снаряда на доле полёта t (0..1).
func flight_pose(ev: Dictionary, opts: Dictionary) -> Dictionary:
	var cell := maxf(1.0, float(opts.get("cell", 64.0)))
	var origin: Vector2 = opts.get("origin", Vector2.ZERO)
	var a: Vector2 = origin + (ev["from"] as Vector2) * cell
	var b: Vector2 = origin + (ev["to"] as Vector2) * cell
	var d: Vector2 = b - a
	var length: float = d.length()
	var arc_h: float = ARC * maxf(length, cell * 0.5) if ev.kind == "rocket" else 0.0
	var flight: float = maxf(0.0001, float(ev.get("flight", FLIGHT_TIME)))
	var t: float = clampf(float(ev.get("age", 0.0)) / flight, 0.0, 1.0)
	var n: Vector2 = d / maxf(length, 0.0001)
	var perp := Vector2(-n.y, n.x)
	# sin^2: снаряд стартует по линии к цели и плавно уходит в дугу (касательная
	# в начале полёта совпадает с направлением на цель, а не задирается вверх).
	var bulge: float = sin(PI * t)
	var pos: Vector2 = a.lerp(b, t) + perp * (bulge * bulge * arc_h)
	var vel: Vector2 = d + perp * (arc_h * PI * sin(2.0 * PI * t))
	return {"pos": pos, "angle": vel.angle(), "t": t}


## Основание, угол и длина щупальца: замах -> растяжение к цели -> возврат.
func tentacle_pose(ev: Dictionary, opts: Dictionary) -> Dictionary:
	var cell := maxf(1.0, float(opts.get("cell", 64.0)))
	var origin: Vector2 = opts.get("origin", Vector2.ZERO)
	var base: Vector2 = origin + (ev["from"] as Vector2) * cell
	var target: Vector2 = origin + (ev["to"] as Vector2) * cell
	var d: Vector2 = target - base
	var dist: float = d.length()
	var angle: float = d.angle() if dist > 0.5 else 0.0
	var life: float = maxf(0.0001, float(ev.get("life", LASH_TIME)))
	var t: float = clampf(float(ev.get("age", 0.0)) / life, 0.0, 1.0)
	var reach: float = _lash_reach(t)
	return {"base": base, "target": target, "angle": angle, "dist": dist,
		"reach": reach, "length": maxf(cell * 0.30, dist * reach), "t": t}


## Доля дистанции: короткий замах, полное растяжение на ударе, возврат.
func _lash_reach(t: float) -> float:
	return preload("res://scripts/ui/tendril.gd").reach(t)


func _lash_col(t: float) -> int:
	if t < 0.18:
		return 0
	if t < 0.30:
		return 1
	if t < 0.62:
		return 2
	return 3


# ==========================================================================
# draw list
# ==========================================================================
## Список спрайтов для CanvasItem: {book,row,col,center,size,rot,tint,alpha,tag}.
## opts: cell, origin, reduced.
func draw_list(opts: Dictionary = {}) -> Array:
	var out: Array = []
	var cell := maxf(1.0, float(opts.get("cell", 64.0)))
	var origin: Vector2 = opts.get("origin", Vector2.ZERO)
	var reduced := bool(opts.get("reduced", false))
	for ev in events:
		var kind := String(ev.get("kind", ""))
		var first := out.size()
		if kind == "rocket" or PROJECTILE_SIZE.has(kind):
			# The model stores the cell centre. Lift only the visual trajectory.
			ev = ev.duplicate()
			ev.from = muzzle(kind,ev.from,ev.to)
			ev.to += HIT_OFFSET
		if kind == "tentacles":
			ev = ev.duplicate()
			ev.from += pivot(kind)
			ev.to += HIT_OFFSET
			_emit_lash(out, ev, cell, origin, reduced)
		elif is_stream(kind):
			_emit_stream(out, ev, cell, origin, reduced)
		elif kind == "rocket":
			_emit_rocket(out, ev, cell, origin, reduced)
		else:
			_emit_comet(out, ev, cell, origin, kind, reduced)
		for i in range(first,out.size()):
			out[i].kind = kind
			if kind=="tentacles":
				out[i].hand = ev.hand
			out[i].start = origin+ev.from*cell
			out[i].goal = origin+ev.to*cell
			out[i].age = ev.age
			out[i].flight = ev.flight
			out[i].phase = clampf(ev.age/maxf(0.001,ev.life if kind=="tentacles" else ev.flight),0,1)
			if out[i].tag=="impact":
				out[i].rot = (ev.to-ev.from).angle()
	return out


func _sprite(out: Array, book: String, row: int, col: int, center: Vector2,
		size_v: Vector2, rot: float, tint: Color, alpha: float, tag: String) -> void:
	if alpha <= MIN_ALPHA:
		return
	out.append({"book": book, "row": row, "col": clampi(col, 0, 3),
		"center": center, "size": size_v, "rot": rot,
		"tint": Color(tint.r, tint.g, tint.b, tint.a * alpha),
		"alpha": alpha, "tag": tag})


func _emit_rocket(out: Array, ev: Dictionary, cell: float, origin: Vector2,
		reduced: bool) -> void:
	var age: float = float(ev["age"])
	var flight: float = float(ev["flight"])
	var tint: Color = tint_for("rocket")
	if age < flight:
		var pose: Dictionary = flight_pose(ev, {"cell": cell, "origin": origin})
		var t: float = float(pose["t"])
		var col := clampi(int(t * 4.0), 0, 3)
		var size_v := Vector2(cell * ROCKET_SIZE, cell * ROCKET_SIZE)
		if reduced:
			size_v *= 0.85
		_sprite(out, FLIGHT, R_ROCKET, col, pose["pos"], size_v, float(pose["angle"]),
			tint, 1.0, "rocket")
		return
	var boom: float = maxf(0.0001, float(ev["boom"]))
	var u: float = clampf((age - flight) / boom, 0.0, 1.0)
	var center: Vector2 = origin + (ev["to"] as Vector2) * cell
	var base: float = 0.52 if reduced else 0.58
	var grow: float = 0.48 if reduced else 0.62
	_sprite(out, FLIGHT, R_BOOM, clampi(int(u * 4.0), 0, 3), center,
		Vector2.ONE * cell * (base + grow * u), 0.0, tint, 1.0 - u * 0.85, "boom")


func _emit_comet(out: Array, ev: Dictionary, cell: float, origin: Vector2,
		kind: String, reduced: bool) -> void:
	var age: float = float(ev["age"])
	var flight: float = float(ev["flight"])
	var tint: Color = tint_for(kind)
	var impact_row: int = R_IMPACT
	var impact_book: String = FLIGHT
	if kind == "curse":
		impact_book = LASH
		impact_row = L_SPLASH
	elif kind == "poison":
		impact_book = LASH
		impact_row = L_LEAF
	if age < flight:
		var pose: Dictionary = flight_pose(ev, {"cell": cell, "origin": origin})
		var t: float = float(pose["t"])
		var size_v := Vector2.ONE * cell * SCALE * float(PROJECTILE_SIZE[kind])
		if reduced:
			size_v *= 0.85
		_sprite(out, FLIGHT, R_COMET, clampi(int(t * 4.0), 0, 3), pose["pos"], size_v,
			float(pose["angle"]), tint, 1.0, "comet")
		out.back().kind = kind
		return
	var u: float = clampf((age - flight) / IMPACT_TIME, 0.0, 1.0)
	var center: Vector2 = origin + (ev["to"] as Vector2) * cell
	var grow: float = 0.33 if reduced else 0.55
	_sprite(out, impact_book, impact_row, clampi(int(u * 4.0), 0, 3), center,
		Vector2.ONE * cell * (0.32 + grow * u) * (0.65 if kind == "turret" else 1.0), 0.0, tint, 1.0 - u * 0.9, "impact")


func _emit_lash(out: Array, ev: Dictionary, cell: float, origin: Vector2,
		reduced: bool) -> void:
	var pose: Dictionary = tentacle_pose(ev, {"cell": cell, "origin": origin})
	var t: float = float(pose["t"])
	var dir := Vector2(cos(float(pose["angle"])), sin(float(pose["angle"])))
	var length: float = float(pose["length"])
	var base: Vector2 = pose["base"]
	# Основание щупальца — у левого края кадра, поэтому кадр растягивается так,
	# чтобы содержимое (68 % ширины) дотянулось до реальной цели.
	var width: float = maxf(cell * 0.5, length / 0.72)
	var center: Vector2 = base + dir * (length * 0.5)
	var h: float = cell * SCALE * (0.52 if reduced else 0.69)
	_sprite(out, LASH, L_TENTACLE, _lash_col(t), center, Vector2(width, h),
		float(pose["angle"]), tint_for("tentacles"), 1.0, "tentacle")
	# Всплеск в точке реальной цели — только на ударе.
	if t >= 0.39 and t <= 0.75:
		var u: float = clampf((t - 0.39) / 0.36, 0.0, 1.0)
		var alpha: float = sin(PI * u)
		var size_v: float = cell * (0.39 + (0.24 if reduced else 0.39) * u)
		_sprite(out, LASH, L_SPLASH, clampi(int(u * 4.0), 0, 3), pose["target"],
			Vector2.ONE * size_v, u * 0.6, tint_for("tentacles"), alpha, "splash")


func _emit_stream(out: Array, ev: Dictionary, cell: float, origin: Vector2,
		reduced: bool) -> void:
	var remain: float = maxf(0.0, float(ev.get("hold", 0.0)) - clock)
	var alpha: float = clampf(remain / 0.06, 0.0, 1.0)
	var a: Vector2 = origin + ((ev["from"] as Vector2) + LASER_OFFSET) * cell
	var b: Vector2 = origin + ((ev["to"] as Vector2) + HIT_OFFSET) * cell
	var pulse: float = 1.0 + (0.0 if reduced else 0.10 * sin(clock * 17.0))
	_sprite(out, LASH, L_RUNE, int(clock * 3.0) % 4, a, Vector2.ONE * cell * 0.36 * pulse,
		0.0, tint_for("laser"), alpha, "laser_src")
	var ang: float = (b - a).angle() if b.distance_to(a) > 0.5 else 0.0
	_sprite(out, FLIGHT, R_IMPACT, int(clock * 12.0) % 4, b, Vector2.ONE * cell * 0.34,
		ang, tint_for("laser"), alpha, "laser_hit")


# ==========================================================================
# zones (long-lived sim._fx.zones, read-only)
# ==========================================================================
## Текстура зоны реального радиуса под врагами: огонь — тёплый оттенок,
## корни и действующая поддержка (рецепт) — зелёная аура.
## Возвращает {book,row,col,center,size,tint,alpha} или {} если зоны нет.
func zone_visual(z: Dictionary, towers, cell: float, origin: Vector2, t: float,
		reduced: bool = false) -> Dictionary:
	if not (z is Dictionary):
		return {}
	var radius: float = float(z.get("radius", 0.0))
	if radius <= 0.0:
		return {}
	var pos: Vector2 = origin + (z.get("pos", Vector2.ZERO) as Vector2) * maxf(1.0, cell)
	var recipe: bool = bool(z.get("recipe", false))
	var tid := ""
	var zc = z.get("cell", Vector2i(-1, -1))
	if towers is Dictionary and zc is Vector2i:
		var tw = towers.get(zc, {})
		if tw is Dictionary:
			tid = String(tw.get("id", ""))
	var row: int = L_LEAF
	var tint := Color(0.55, 1.0, 0.62)
	if recipe or z.get("rooted",tid == "roots"):
		row = L_LEAF
		tint = Color(0.55, 1.0, 0.62)
	elif tid == "fire":
		row = L_RUNE
		tint = Color(1.0, 0.66, 0.36)
	else:
		row = L_RUNE
		tint = Color(0.55, 0.95, 0.90)
	var ttl: float = float(z.get("ttl", 0.0))
	var age := float(z.get("lifetime",ttl+1.0))-ttl
	var alpha := smoothstep(0,0.42,age)*smoothstep(0,0.65,ttl)
	if reduced:
		alpha *= 0.75
	var phase := 0.0 if reduced else fposmod(t*1.3+posmod(zc.x,7)*0.3,4.0)
	var col := floori(phase)
	return {"book": LASH, "row": row, "col": col, "blend": smoothstep(0,1,phase-col), "rooted": row==L_LEAF, "center": pos,
		"size": Vector2.ONE * (radius * 2.0 * maxf(1.0, cell)),
		"tint": Color(tint.r, tint.g, tint.b, alpha), "alpha": alpha}
