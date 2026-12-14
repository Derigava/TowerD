extends RefCounted
## S6 · Слой анимации атак (частицы) для HUD.
##
## Чистый модуль: превращает РЕАЛЬНЫЕ события `sim.shots` (from/to в мировых
## клетках, kind, опциональный radius) и их остаток ttl в детерминированный список
## примитивов отрисовки. Ничего не знает про sim, ничего не меняет, не использует
## рандом и время движка — поэтому на паузе кадр идентичен (не мигает), а тест
## может проверить геометрию без окна.
##
## Три фазы читаются по возрасту ttl (не по таймеру HUD):
##   impulse — импульс у верхушки атакующей башни (начало);
##   trail   — направленный след от башни к цели (середина);
##   impact  — затухающие искры в точке попадания (конец).
##
## Бюджеты жёсткие: MAX_PRIMITIVES примитивов и MAX_PARTICLES частиц на кадр,
## причём при перегрузе первыми рисуются самые свежие события. Узлы не создаются.

const MAX_PRIMITIVES: int = 320
const MAX_PARTICLES: int = 48
const DEFAULT_TTL: float = 0.09
const IMPULSE_SPAN: float = 0.45
const TRAIL_RAMP: float = 0.12
const IMPACT_START: float = 0.5
const IMPACT_PEAK: float = 0.85
const ALPHA_EPS: float = 0.02
## Доля жизни события, за которую ядро пролетает путь от башни до цели. Дальше
## ядро «растворяется» во вспышке попадания — кадр не застывает статичной линией.
const CORE_SPAN: float = 0.55
## Вершина башни: источник события — центр клетки, сияние поднято над ним.
const GLOW_RISE: float = 0.30
## Дальность брызг попадания в долях клетки: за пределы силуэта врага.
const SPLASH_REACH: float = 0.95

## Резервные цвета (используются только если HUD не передал color_of).
const FAMILY_COLOR: Dictionary = {
	"queue": Color("cfe3ff"),
	"laser": Color("fdfdff"),
	"rocket": Color("ff9a5c"),
	"elemental_fire": Color("ff6a3d"),
	"elemental_cold": Color("9fe6ff"),
	"elemental_electric": Color("ffe066"),
	"poison": Color("7ee08a"),
	"magic": Color("c792ea"),
	"portal": Color("8fd3ff"),
	"roots": Color("6ee7a0"),
	"resonance": Color("9df0ff"),
	"fallback": Color("cfe3ff"),
}


## Семейство атаки по реальному kind из sim.shots. Неизвестный kind безопасно
## уходит в fallback: модуль никогда не выдумывает атаку, которой не было.
static func family(kind: String) -> String:
	match kind:
		"turret", "tentacles":
			return "queue"
		"laser":
			return "laser"
		"resonance":
			return "resonance"
		"rocket":
			return "rocket"
		"fire":
			return "elemental_fire"
		"cold":
			return "elemental_cold"
		"electric":
			return "elemental_electric"
		"poison", "seeds":
			return "poison"
		"curse":
			return "magic"
		"portal":
			return "portal"
		"roots", "recipe_roots":
			return "roots"
		_:
			return "fallback"


## Возрастная доля: 0.0 — событие только что появилось, 1.0 — ttl истёк.
static func age_frac(ttl: float, ttl_max: float) -> float:
	return clampf(1.0 - (ttl / maxf(0.0001, ttl_max)), 0.0, 1.0)


## Веса фаз. Импульс только гаснет, искры только нарастают до пика и гаснут к
## концу жизни события; на границе ttl=0 все веса нулевые.
static func envelope(frac: float) -> Dictionary:
	var f := clampf(frac, 0.0, 1.0)
	var impulse := clampf(1.0 - f / IMPULSE_SPAN, 0.0, 1.0)
	var trail := clampf(f / TRAIL_RAMP, 0.0, 1.0) * clampf((1.0 - f) / 0.3, 0.0, 1.0)
	var impact := clampf((f - IMPACT_START) / 0.3, 0.0, 1.0) \
		* clampf((1.0 - f) / (1.0 - IMPACT_PEAK + 0.0001), 0.0, 1.0)
	return {"impulse": impulse, "trail": trail, "impact": impact}


static func phase_of(frac: float) -> String:
	var env: Dictionary = envelope(frac)
	var imp := float(env["impulse"])
	var tr := float(env["trail"])
	var hit := float(env["impact"])
	if hit >= maxf(imp, tr):
		return "impact"
	if tr >= imp:
		return "trail"
	return "impulse"


## Главный вход. opts: cell, origin, reduced, ttl_max, max_shots, budget,
## particles, color_of(Callable(kind)->Color).
static func build(shots: Array, opts: Dictionary = {}) -> Array:
	var out: Array = []
	if shots == null or shots.is_empty():
		return out
	var cell := maxf(1.0, float(opts.get("cell", 64.0)))
	var origin: Vector2 = opts.get("origin", Vector2.ZERO)
	var reduced := bool(opts.get("reduced", false))
	var ttl_max := maxf(0.0001, float(opts.get("ttl_max", DEFAULT_TTL)))
	var max_shots := maxi(1, int(opts.get("max_shots", 64)))
	var budget := maxi(1, int(opts.get("budget", MAX_PRIMITIVES)))
	var particle_cap := maxi(0, int(opts.get("particles", MAX_PARTICLES)))
	var color_of: Callable = opts.get("color_of", Callable())
	var start := maxi(0, shots.size() - max_shots)
	var live := 0
	for i in range(start, shots.size()):
		var s = shots[i]
		if s is Dictionary and float(s.get("ttl", 0.0)) > 0.0:
			live += 1
	# Частицы делятся поровну на все живые события: сумма никогда не превышает
	# particle_cap. Перегруз (событий больше, чем частиц) — частицы отключаются.
	var per_shot_particles := 0
	if not reduced and live > 0:
		per_shot_particles = int(particle_cap / live)
		if per_shot_particles == 0:
			per_shot_particles = 0
		per_shot_particles = mini(per_shot_particles, 4)
	# Самые свежие события рисуются первыми и первыми занимают бюджет.
	for i in range(shots.size() - 1, start - 1, -1):
		if out.size() >= budget:
			break
		var s = shots[i]
		if not (s is Dictionary):
			continue
		var ttl := float(s.get("ttl", 0.0))
		if ttl <= 0.0:
			continue
		var kind := String(s.get("kind", ""))
		var frac := age_frac(ttl, ttl_max)
		var env: Dictionary = envelope(frac)
		var cnt := mini(budget - out.size(), 12)
		_emit_one(out, s, kind, env, frac, cell, origin, color_of, reduced,
			per_shot_particles, cnt)
	if out.size() > budget:
		out.resize(budget)
	return out


static func _emit_one(out: Array, s: Dictionary, kind: String, env: Dictionary,
		frac: float, cell: float, origin: Vector2, color_of: Callable,
		reduced: bool, particles: int, cap: int) -> void:
	var wf: Vector2 = s.get("from", Vector2.ZERO)
	var wt: Vector2 = s.get("to", Vector2.ZERO)
	var a := origin + wf * cell
	var b := origin + wt * cell
	var dir := b - a
	if dir.length() < 0.001:
		dir = Vector2.RIGHT
	else:
		dir = dir.normalized()
	var base := _base_color(kind, color_of)
	var fam := family(kind)
	var imp := float(env["impulse"])
	var tr := float(env["trail"])
	var hit := float(env["impact"])
	var muzzle := a + dir * cell * 0.24
	var radius := maxf(0.0, float(s.get("radius", 0.0)))
	# Общие для всех атак слои: сияние на вершине башни и подвижное ядро вдоль
	# пути. Без них кадр держится на статичной линии и фазы неразличимы.
	# Ядро нужно семействам без собственного движущегося элемента (обычная
	# турель/лазер/резонанс); у ракет и элементалистов вдоль пути уже летят
	# свои снаряды, и второе ядро только зашумило бы кадр.
	_tower_glow(out, a, base, imp, cell)
	if fam == "queue" or fam == "laser" or fam == "resonance" or fam == "fallback":
		_flight_core(out, a, b, dir, base, frac, cell, reduced, fam)
	# В сокращённом режиме остаётся один след-штрих на событие: эффект читается,
	# но без частиц и лишних слоёв.
	var steps := 1 if reduced else 3
	match fam:
		"queue":
			_phase_pulse(out, muzzle, base, imp, cell, "disc_ring")
			_dash_trail(out, a, b, base, tr, 1 if reduced else 2, cell)
			if hit > ALPHA_EPS:
				_add(out, _disc(b, cell * 0.12 * (0.6 + 0.4 * hit),
					_c(base, 0.7 * hit), "impact"), cap)
			_sparks(out, b, dir, base, hit, particles, cell)
		"laser":
			_phase_pulse(out, muzzle, base, imp, cell, "dot")
			if tr > ALPHA_EPS:
				_add(out, _line(a, b, _c(base, 0.28 + 0.45 * tr), maxf(1.4, cell * 0.035),
					"trail", false, false), cap)
			if hit > ALPHA_EPS:
				_add(out, _ring(b, cell * 0.18, maxf(1.6, cell * 0.03),
					_c(base, 0.85 * hit), "impact"), cap)
				_add(out, _disc(b, cell * 0.08, _c(base, 0.7 * hit), "impact"), cap)
		"rocket":
			_phase_pulse(out, muzzle, base, imp, cell, "disc_ring")
			for k in range(steps):
				if tr <= ALPHA_EPS:
					break
				var t := 0.32 + 0.24 * float(k)
				_add(out, _disc(a.lerp(b, t) - dir * cell * 0.05 * float(k),
					cell * 0.07, _c(base, 0.42 * tr), "trail"), cap)
			if hit > ALPHA_EPS:
				var rr: float = maxf(cell * 0.18, radius * cell)
				_add(out, _ring(b, rr * (0.6 + 0.4 * hit), maxf(1.8, cell * 0.035),
					_c(base, 0.7 * hit), "impact"), cap)
				_sparks(out, b, dir, base, hit, particles, cell)
		"elemental_fire":
			_phase_pulse(out, muzzle, base, imp, cell, "disc_ring")
			for k in range(steps):
				if tr <= ALPHA_EPS:
					break
				var t2 := 0.30 + 0.25 * float(k)
				_add(out, _disc(a.lerp(b, t2), cell * (0.10 - 0.015 * float(k)),
					_c(base, 0.40 * tr), "trail"), cap)
			if hit > ALPHA_EPS:
				_add(out, _ring(b, maxf(cell * 0.18, radius * cell * 0.55),
					maxf(1.4, cell * 0.03), _c(base, 0.75 * hit), "impact"), cap)
				_sparks(out, b, dir, base, hit, particles, cell)
		"elemental_cold":
			_phase_pulse(out, muzzle, base, imp, cell, "ring")
			for k in range(steps):
				if tr <= ALPHA_EPS:
					break
				var t3 := 0.30 + 0.24 * float(k)
				_add(out, _shard(a.lerp(b, t3), dir, cell * 0.07,
					_c(base, 0.55 * tr), "trail", false), cap)
			_shards_impact(out, b, dir, base, hit, particles, cell)
		"elemental_electric":
			_phase_pulse(out, muzzle, base, imp, cell, "spark")
			if tr > ALPHA_EPS:
				_add(out, _jagged(a, b, base, _c(base, 0.75 * tr), 6, cell * 0.10),
					cap)
			_sparks(out, b, dir, base, hit, particles, cell)
		"poison":
			_phase_pulse(out, muzzle, base, imp, cell, "ring")
			for k in range(steps):
				if tr <= ALPHA_EPS:
					break
				var t4 := 0.30 + 0.25 * float(k)
				_add(out, _disc(a.lerp(b, t4) + Vector2(0, cell * 0.05 * float(k + 1)),
					cell * 0.06, _c(base, 0.45 * tr), "trail"), cap)
			if hit > ALPHA_EPS:
				for k in range(particles):
					var drop := b + Vector2(float(k - 1) * cell * 0.06,
						cell * (0.06 + 0.10 * hit))
					_add(out, _line(b, drop, _c(base, 0.65 * hit),
						maxf(1.2, cell * 0.025), "impact", false, true), cap)
		"magic":
			_phase_pulse(out, muzzle, base, imp, cell, "ring")
			if tr > ALPHA_EPS:
				var pts: Array = []
				for k in range(7):
					var t5 := float(k) / 6.0
					var pp := a.lerp(b, t5)
					pp += Vector2(0, sin(t5 * PI * 3.0) * cell * 0.08)
					pts.append(pp)
				_add(out, _poly(pts, _c(base, 0.60 * tr), maxf(1.3, cell * 0.03),
					"trail", false), cap)
			_sparks(out, b, dir, base, hit, particles, cell)
		"portal":
			_phase_pulse(out, muzzle, base, imp, cell, "ring_wide")
			for k in range(1 if reduced else 2):
				if tr <= ALPHA_EPS:
					break
				var t6 := 0.18 + 0.36 * float(k)
				_add(out, _line(a.lerp(b, t6), a.lerp(b, t6 + 0.18),
					_c(base, 0.65 * tr), maxf(1.5, cell * 0.03), "trail", true, false),
					cap)
			if hit > ALPHA_EPS:
				_add(out, _ring(b, cell * 0.22, maxf(1.6, cell * 0.032),
					_c(base, 0.8 * hit), "impact"), cap)
		"roots":
			_phase_pulse(out, muzzle, base, imp, cell, "ring")
			if tr > ALPHA_EPS:
				_add(out, _line(a.lerp(b, 0.35), a.lerp(b, 0.72),
					_c(base, 0.5 * tr), maxf(1.6, cell * 0.035), "trail", true, false),
					cap)
			if hit > ALPHA_EPS:
				_add(out, _ring(b, maxf(cell * 0.16, radius * cell * 0.5),
					maxf(1.4, cell * 0.03), _c(base, 0.7 * hit), "impact"), cap)
				_sparks(out, b, dir, base, hit, particles, cell)
		"resonance":
			_phase_pulse(out, muzzle, base, imp, cell, "spark")
			if tr > ALPHA_EPS or (hit > ALPHA_EPS and not reduced):
				_add(out, _jagged(a, b, base, _c(base, 0.8 * maxf(tr, hit * 0.6)), 7,
					cell * 0.12), cap)
			if hit > ALPHA_EPS:
				_add(out, _ring(b, cell * 0.19, maxf(1.8, cell * 0.035),
					_c(base, 0.9 * hit), "impact"), cap)
				_sparks(out, b, dir, base, hit, particles, cell)
		_:
			_phase_pulse(out, muzzle, base, imp, cell, "dot")
			if tr > ALPHA_EPS:
				_add(out, _line(a, b, _c(base, 0.5 * tr), maxf(1.5, cell * 0.03),
					"trail", false, false), cap)
			_sparks(out, b, dir, base, hit, particles, cell)


# ---------------------------------------------------------------- примитивы
static func _base_color(kind: String, color_of: Callable) -> Color:
	if color_of.is_valid():
		var got = color_of.call(kind)
		if got is Color:
			return got
	return FAMILY_COLOR.get(family(kind), FAMILY_COLOR["fallback"])


static func _c(col: Color, a: float) -> Color:
	return Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0))


static func _add(out: Array, p: Dictionary, cap: int) -> bool:
	if out.size() >= cap:
		return false
	out.append(p)
	return true


static func _line(a: Vector2, b: Vector2, c: Color, w: float, tag: String,
		dash: bool = false, spark: bool = false) -> Dictionary:
	var p: Dictionary = {"t": "line", "a": a, "b": b, "c": c, "w": w,
		"tag": tag, "spark": spark}
	if dash:
		p["dash"] = true
	return p


static func _poly(pts: Array, c: Color, w: float, tag: String,
		spark: bool = false) -> Dictionary:
	return {"t": "poly", "pts": pts, "c": c, "w": w, "tag": tag, "spark": spark}


static func _disc(p: Vector2, r: float, c: Color, tag: String) -> Dictionary:
	return {"t": "disc", "p": p, "r": r, "c": c, "tag": tag, "spark": false}


static func _ring(p: Vector2, r: float, w: float, c: Color, tag: String) -> Dictionary:
	return {"t": "ring", "p": p, "r": r, "w": w, "c": c, "tag": tag, "spark": false}


static func _tri(pts: Array, c: Color, tag: String, spark: bool) -> Dictionary:
	return {"t": "tri", "pts": pts, "c": c, "tag": tag, "spark": spark}


static func _shard(p: Vector2, dir: Vector2, size: float, c: Color, tag: String,
		spark: bool) -> Dictionary:
	var n := Vector2(-dir.y, dir.x)
	var tip := p + dir * size
	var base := p - dir * size * 0.5
	return _tri([tip, base + n * size * 0.45, base - n * size * 0.45], c, tag, spark)


static func _jagged(a: Vector2, b: Vector2, base: Color, c: Color, segs: int,
		amp: float) -> Dictionary:
	var pts: Array = []
	for k in range(segs + 1):
		var t := float(k) / float(segs)
		var p := a.lerp(b, t)
		if k > 0 and k < segs:
			p += Vector2(0, (1.0 if k % 2 == 0 else -1.0) * amp)
		pts.append(p)
	return _poly(pts, c, maxf(1.4, amp * 0.22), "trail", false)


# ---------------------------------------------------------------- фазы
## Импульс у верхушки башни: точка/кольцо ровно там, где атака вышла.
static func _phase_pulse(out: Array, muzzle: Vector2, base: Color, imp: float,
		cell: float, shape: String) -> void:
	if imp <= ALPHA_EPS:
		return
	var a := _c(base, 0.85 * imp)
	match shape:
		"disc_ring":
			out.append(_disc(muzzle, cell * 0.09, a, "pulse"))
			out.append(_ring(muzzle, cell * 0.20 * (0.7 + 0.5 * imp),
				maxf(2.0, cell * 0.04), _c(base, 0.85 * imp), "pulse"))
		"ring":
			out.append(_ring(muzzle, cell * 0.15 * (0.7 + 0.5 * imp),
				maxf(1.6, cell * 0.032), a, "pulse"))
		"ring_wide":
			out.append(_ring(muzzle, cell * 0.20, maxf(1.8, cell * 0.035), a, "pulse"))
		"dot":
			out.append(_disc(muzzle, cell * 0.09, a, "pulse"))
		"spark":
			out.append(_disc(muzzle, cell * 0.07, a, "pulse"))
			out.append(_line(muzzle, muzzle + Vector2(cell * 0.08, -cell * 0.05),
				_c(base, 0.7 * imp), maxf(1.3, cell * 0.026), "pulse"))
		_:
			out.append(_disc(muzzle, cell * 0.05, a, "pulse"))


## Сияние на вершине атакующей башни: мягкое пятно и яркое кольцо над клеткой
## источника. Живёт только в начале атаки (импульс), поэтому не превращается в
## постоянный ореол вокруг башни.
static func _tower_glow(out: Array, a: Vector2, base: Color, imp: float,
		cell: float) -> void:
	if imp <= ALPHA_EPS:
		return
	var top := a + Vector2(0.0, -cell * GLOW_RISE)
	out.append(_disc(top, cell * 0.19,
		_c(base.lightened(0.30), 0.28 * imp), "glow"))
	out.append(_ring(top, cell * 0.30 * (0.8 + 0.4 * imp),
		maxf(2.0, cell * 0.045), _c(base.lightened(0.15), 0.88 * imp), "glow"))


## Яркое подвижное ядро вдоль пути. Позиция зависит только от возраста события,
## поэтому на паузе кадр идентичен, а между фазами ядро реально смещается.
## Портал — мгновенный перенос без летящего снаряда, ему ядро не принадлежит.
static func _flight_core(out: Array, a: Vector2, b: Vector2, dir: Vector2,
		base: Color, frac: float, cell: float, reduced: bool, fam: String) -> void:
	if fam == "portal":
		return
	var u := clampf(frac / CORE_SPAN, 0.0, 1.0)
	var t := 1.0 - pow(1.0 - u, 1.5)
	var p := a.lerp(b, t)
	var fade := clampf((1.0 - frac) / 0.18, 0.25, 1.0)
	var r := cell * (0.10 if reduced else 0.13)
	out.append(_disc(p, cell * (0.16 if reduced else 0.23),
		_c(base.lightened(0.35), 0.20 * fade), "core"))
	out.append(_disc(p, r, _c(base.lightened(0.65), 0.92 * fade), "core"))
	out.append(_line(p - dir * cell * (0.16 if reduced else 0.24), p,
		_c(base.lightened(0.45), 0.42 * fade), maxf(1.5, cell * 0.03), "core"))


## Направленный след: короткие штрихи, ползущие от башни к цели по мере старения.
static func _dash_trail(out: Array, a: Vector2, b: Vector2, base: Color, tr: float,
		count: int, cell: float) -> void:
	if tr <= ALPHA_EPS:
		return
	for k in range(count):
		var t0 := 0.22 + 0.26 * float(k)
		t0 = clampf(t0, 0.0, 0.9)
		out.append(_line(a.lerp(b, t0), a.lerp(b, minf(1.0, t0 + 0.18)),
			_c(base, 0.55 * tr), maxf(1.6, cell * 0.03), "trail"))


## Затухающие искры в точке попадания: направления детерминированы индексом,
## рандома нет — один и тот же кадр даёт один и тот же рисунок.
static func _sparks(out: Array, b: Vector2, dir: Vector2, base: Color, hit: float,
		count: int, cell: float) -> void:
	if hit <= ALPHA_EPS or count <= 0:
		return
	for k in range(count):
		var ang := TAU * float(k) / float(maxi(1, count)) + dir.angle() + 0.4 \
			+ 0.22 * float((k * 5) % 3)
		var v := Vector2(cos(ang), sin(ang))
		var var_len := 0.55 + 0.45 * (float((k * 3) % 4) / 3.0)
		# Брызги вылетают ИЗ-ЗА силуэта: стартуют на его краю и уходят дальше
		# клетки, поэтому монстр их не скрывает целиком.
		var ln: float = cell * SPLASH_REACH * (0.55 + 0.45 * hit) * var_len
		out.append(_line(b + v * cell * 0.18, b + v * ln,
			_c(base, 0.95 * hit), maxf(1.6, cell * 0.035), "impact", false, true))


## Ледяные осколки в точке попадания: те же искры, но читаемым треугольником.
static func _shards_impact(out: Array, b: Vector2, dir: Vector2, base: Color,
		hit: float, count: int, cell: float) -> void:
	if hit <= ALPHA_EPS or count <= 0:
		return
	for k in range(count):
		var ang := TAU * float(k) / float(maxi(1, count)) + dir.angle() + 0.7 \
			+ 0.22 * float((k * 5) % 3)
		var v := Vector2(cos(ang), sin(ang))
		out.append(_shard(b + v * cell * 0.10, v, cell * 0.11,
			_c(base, 0.8 * hit), "impact", true))
