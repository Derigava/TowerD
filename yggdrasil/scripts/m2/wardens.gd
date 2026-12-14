extends RefCounted

const Chaos := preload("res://scripts/m2/chaos.gd")
const NAMES := {10:"Гончая мглы", 20:"Певец тумана", 30:"Вожак стаи", 40:"Пожиратель света", 50:"Сердце Хаоса"}
enum { DASH, SONG, RUSH, POUNCE, REFRAIN, RELAY, FEAST, HEART, RUPTURE }
const SKILLS := ["Рывок", "Исцеление стаи", "Натиск стаи", "Два прыжка", "Второй куплет",
	"Перекличка", "Сбор света", "Пульс", "Разрыв"]
const MOVES := {10:[DASH,POUNCE],20:[SONG,REFRAIN],30:[RUSH,RELAY],40:[DASH,FEAST],50:[DASH,HEART,RUPTURE]}
const INTERVAL := 5.0
const WARNING := 1.65
const SIGNS := ["I","II","III"]

static func describe(wave: int) -> String:
	var text: String = {
		10:"После рывка учится прыгать дважды. Оковы срывают прыжок.",
		20:"Лечит стаю. Второй куплет достаётся самому раненому.",
		30:"Ускоряет стаю. Затем бойцы подхватывают зов по очереди.",
		40:"После рывка поглощает вредные чары и лечится ими.",
		50:"Рывок, пульс и разрыв. Оковы могут сорвать всю серию."
	}.get(wave,"")
	return "Страж %d-й волны. "%wave+text

static func caption(e: Dictionary) -> String:
	return "%s · %s" % [SIGNS[int(e.get("stage",1))-1],SKILLS[int(e.skill)]]

static func mark(e: Dictionary, profile_wave: int = -1) -> void:
	var wave := int(e.wave) if profile_wave < 0 else profile_wave
	# `wave` continues to own spawner/accounting; the optional profile only picks
	# the moveset. Expeditions use this to place the hound on local wave eight.
	e.warden_profile = wave
	e.warden = NAMES[wave]
	e.kind = "normal"
	e.erase("fn2")
	e.hp *= 2.0 + wave * 0.025
	e.max_hp = e.hp
	e.speed_base *= 0.73
	e.reward += 12 + wave / 5
	e.windup = INTERVAL
	e.cast_index = 0
	e.stage = 1
	e.skill = skill(wave,0)

static func skill(wave: int,cast: int) -> int:
	var sequence: Array = MOVES[wave]
	return sequence[mini(cast,sequence.size()-1)]

# Damage can force a new phase early. Even a completely unhurt warden will
# progress through its repertoire. Never silently replace a telegraphed move.
static func _advance_stage(e: Dictionary) -> void:
	var ratio: float = e.hp/e.max_hp
	var profile_wave := int(e.get("warden_profile", e.wave))
	var stage := 1
	if ratio<=0.55 or e.cast_index>=1:
		stage = 2
	if profile_wave==50 and (ratio<=0.28 or e.cast_index>=2):
		stage = 3
	if stage>e.stage:
		e.stage = stage
		e.skill = skill(profile_wave,stage-1)
		e.stage_left = 0.65
		e.windup = minf(e.windup,3.85 if stage==3 else 4.65)

static func tick(foes: Array, dt: float, held: bool) -> void:
	if dt<=0:
		return
	# Settle old timers first so a rally lasts equally long for enemies before
	# and after its caster in the simulation's update order.
	for e in foes:
		if e.has("surge"):
			e.surge = maxf(0, float(e.surge)-dt)
		if e.has("rally_in"):
			e.rally_in -= dt
			if e.rally_in<=0:
				if not held and e.hp>0:
					_haste(e,0.93)
				e.erase("rally_in")
	for e in foes:
		if not e.has("warden") or e.hp<=0:
			continue
		if e.has("stage_left"):
			e.stage_left = maxf(0,e.stage_left-dt)
		if e.has("echo_in"):
			e.echo_in -= dt
			if e.echo_in<=0:
				e.erase("echo_in")
				if held:
					_interrupt(e)
				else:
					_follow_up(foes,e)
		if e.windup>WARNING:
			_advance_stage(e)
		e.windup = maxf(0.0,float(e.windup)-dt)
		if e.windup>0:
			continue
		e.cast_index += 1
		e.interrupted = held
		if held:
			_interrupt(e)
		else:
			_cast(foes,e)
		e.windup = INTERVAL if e.stage<3 else 3.85
		_advance_stage(e)


static func _interrupt(e: Dictionary) -> void:
	e.erase("echo_move")
	e.erase("echo_in")
	e.interrupted = true
	Chaos.act(e,"break")


static func _haste(e: Dictionary,duration: float) -> void:
	e.surge = maxf(e.get("surge",0),duration)


static func _heal_wave(foes: Array,e: Dictionary,fraction: float) -> void:
	for ally in foes:
		if ally.hp>0 and ally.wave==e.wave:
			Chaos.heal(ally,ally.max_hp*fraction)


static func _cast(foes: Array,e: Dictionary) -> void:
	var move: int = e.skill
	match move:
		DASH:
			_haste(e,1.25)
			Chaos.act(e,"leap")
		POUNCE:
			_haste(e,0.62)
			_echo(e,move,0.97)
			Chaos.act(e,"leap")
		SONG,REFRAIN:
			_heal_wave(foes,e,0.085)
			Chaos.act(e,"song")
			if move==REFRAIN:
				_echo(e,move,0.7)
		RUSH,RELAY:
			_haste(e,0.85)
			Chaos.act(e,"call")
			var index := 0
			for ally in foes:
				if ally.hp<=0 or ally.wave!=e.wave or is_same(ally,e):
					continue
				if move==RUSH:
					_haste(ally,0.85)
				else:
					ally.rally_in = 0.12+0.14*mini(index,4)
					index += 1
		FEAST:
			# One status at a time. Currently immobilising effects, including
			# the player's global roots, are never eligible for consumption.
			for tag in ["charge","frost","curse","burn","poison","res_mark"]:
				if e.get(tag,0)>0:
					e[tag] = 0.0
					Chaos.heal(e,e.max_hp*0.05)
					Chaos.act(e,"devour")
					return
			_haste(e,0.75)
			Chaos.act(e,"leap")
		HEART:
			_heal_wave(foes,e,0.064)
			Chaos.act(e,"pulse")
			_echo(e,move,0.64)
		RUPTURE:
			_haste(e,0.62)
			Chaos.act(e,"rupture")
			_echo(e,move,0.47)


static func _echo(e: Dictionary,move: int,delay: float) -> void:
	e.echo_move = move
	e.echo_in = delay


static func _follow_up(foes: Array,e: Dictionary) -> void:
	var move: int = e.echo_move
	e.erase("echo_move")
	match move:
		POUNCE:
			_haste(e,0.77)
			Chaos.act(e,"leap")
		REFRAIN:
			var weakest := {}
			var min_fraction := 1.0
			for ally in foes:
				if ally.hp>0 and ally.wave==e.wave and ally.hp/ally.max_hp<min_fraction:
					weakest = ally
					min_fraction = ally.hp/ally.max_hp
			if not weakest.is_empty():
				Chaos.heal(weakest,weakest.max_hp*0.065)
				Chaos.act(e,"song")
		HEART:
			_haste(e,0.57)
			Chaos.act(e,"leap")
		RUPTURE:
			_heal_wave(foes,e,0.035)
			Chaos.act(e,"pulse")
			_echo(e,RUSH,0.51)
		RUSH:
			for ally in foes:
				if ally.hp>0 and ally.wave==e.wave:
					_haste(ally,0.68)
			Chaos.act(e,"call")
