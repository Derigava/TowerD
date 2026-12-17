extends RefCounted

static func _clear_wave_state(sim) -> void:
	sim._e_pos_cache.clear()
	sim._ep_cache.clear()
	sim.lasers.clear()
	sim.volley.clear()
	for tower in sim.towers.values():
		for key in ["skill_cd","flash","salvo","delay","satellites","spin","aim","skill_rev","learned","burst_count","rack_time","rack_cap"]:
			tower.erase(key)
		tower.erase("combo_cd")
		tower.erase("last_combo")
		tower.erase("stone")
		tower.erase("combo_lead")
	sim._spawned = 0
	sim._spawn_total = 0
	sim._spawn_timer = 0.0
	sim._spawn_plan = []
	sim._wave_cfg = {}
	sim._cd = {}
	sim._ramp = {}

static func _reset_portals(sim) -> void:
	sim._portals = []
	sim._portal_rev = -1
	sim._preview_cache = {}

# ---------------------------------------------------------------- wave control
## The configuration of wave `n` for the ACTIVE map (unbounded; n >= 1).
## The mode is routed through: a campaign run gets the finite campaign curve on
## waves 11..50, an endless run keeps the endless ramp. ONE entry point for both
## the battle and the forecast, so the HUD can never show a different wave.
static func wave_config(sim, n: int) -> Dictionary:
	var cfg: Dictionary = sim.WaveGen.wave_config(n, sim.Maps.resolve(sim.map_id), sim.mode)
	if sim.expedition_active():
		cfg.hp *= sim.ExpeditionRules.stage_load(sim.battle_context)
	else:
		preload("res://scripts/m2/formations.gd").arrange(cfg,n,sim.wave_seed)
	return cfg

## Backwards-compatible random access into the endless progression.
static func wave_cfg(sim, n: int) -> Dictionary:
	return wave_config(sim, n if n >= 1 else sim.wave)

## The wave the player can launch RIGHT NOW (-1 when the board is not ready).
## `wave` always points at this wave: it is the head of the queue when a wave is
## waiting in the slot, otherwise the next wave after the newest active one.
static func next_wave(sim) -> int:
	if sim.phase == "win" or sim.phase == "loss":
		return -1
	if not sim._queue.is_empty():
		return int(sim._queue[0])
	if sim.active_waves.is_empty():
		return sim.wave
	return maxi(sim.wave, sim._last_started + 1)

static func queued_count(sim) -> int:
	return sim._queue.size()

## True when the slot already holds a queued wave with a preparation countdown.
static func has_prep(sim) -> bool:
	return sim.prep_running and not sim._queue.is_empty() and sim.phase != "win" and sim.phase != "loss"

static func can_start(sim) -> bool:
	return sim.phase != "win" and sim.phase != "loss" and active_count(sim) < sim.MAX_ACTIVE_WAVES \
		and _launchable(sim, next_wave(sim)) and (not sim.expedition_active() or sim.active_waves.is_empty())

static func max_active_waves(sim) -> int:
	return sim.MAX_ACTIVE_WAVES

## Includes pauses between detachments.
static func waves_in_flight(sim) -> bool:
	return not sim.active_waves.is_empty()

static func active_count(sim) -> int:
	return sim.active_waves.size()

## The wave numbers currently in flight (for the HUD and for tests).
static func active_wave_numbers(sim) -> Array:
	var out: Array = []
	for w in sim.active_waves:
		out.append(int(w["wave"]))
	return out

## The launch button's caption payload: wave number, material bonus, tier.
static func start_label(sim) -> Dictionary:
	return {
		"wave": next_wave(sim),
		"bonus": early_start_bonus(sim),
		"while_active": waves_in_flight(sim),
		"enabled": can_start(sim),
	}

## Start the wave waiting in the slot, paying the early-start bonus.
## * The unit of a launch is the WHOLE pending slot: 1 wave right after a wave
##   has fully finished (the preparation countdown runs for it), or N waves while
##   waves are still in flight (everything launched since the previous start).
## * A press while waves are in flight therefore cancels the countdown and starts
##   all of the pending waves at once — this is what makes the maximum bonus tier
##   reachable; the count never exceeds MAX_ACTIVE_WAVES.
## A wave is launched at most once: the slot is consumed by the launch, and a
## second press in the same instant (double click / double signal) is refused.
static func start_wave(sim) -> bool:
	sim.last_error = ""
	if sim.phase == "win" or sim.phase == "loss":
		sim.last_error = "Игра завершена"
		return false
	if sim._start_rev == sim.revision:
		sim.last_error = "Волна уже запущена"
		return false
	if sim.expedition_active() and not sim.active_waves.is_empty():
		sim.last_error = "В экспедиции волны не перекрываются"
		return false
	var bonus: int = early_start_bonus(sim)
	var pending: Array = sim._queue.duplicate()
	sim._queue.clear()
	if pending.is_empty():
		pending.append(sim.wave)
	var launched: Array = []
	var i: int = 0
	for n in pending:
		if not _launch_wave(sim, int(n), false):
			# Budget exhausted: keep the rest queued for the next press — but only
			# the waves this mode can still launch, so a refused start never leaves
			# an unlaunchable wave stuck in the slot.
			var rest: Array = []
			for m in pending.slice(i):
				if _launchable(sim, int(m)):
					rest.append(int(m))
			sim._queue = rest
			break
		launched.append(int(n))
		i += 1
	if launched.is_empty():
		return false
	sim._start_rev = sim.revision + 1
	if bonus>0:
		sim.memory.reactions.pay(sim,bonus,launched.back(),0,0.0,true)
	_after_start(sim)
	return true

## Material a start RIGHT NOW would pay (0 when no wave is available).
static func early_start_bonus(sim) -> int:
	if sim.phase == "win" or sim.phase == "loss" or sim.expedition_active():
		return 0
	# The next detachment is already committed, even on an empty road.
	if not waves_in_flight(sim) or sim.active_waves.size() >= sim.MAX_ACTIVE_WAVES:
		return 0
	return sim.OVERLAP_BONUS

## Add `n` waves to the queue (each start consumes exactly one).
## The queue is bounded by what the mode can actually launch: a campaign never
## queues a wave above `CAMPAIGN_WAVES`, so a wave the game would refuse forever
## can never get stuck in the slot (endless keeps its hard limit only).
static func queue_waves(sim, n: int) -> int:
	if sim.expedition_active():
		return 0 # Overlapping waves are closed until Tear/Ashes are proven safe.
	var added: int = 0
	for i in range(maxi(0, n)):
		if not _launchable(sim, sim.wave):
			break
		sim._queue.append(sim.wave)
		sim.wave += 1
		added += 1
	if added > 0:
		sim.revision += 1
	return added

## True when the current mode can ever launch wave `n` (the single wave ceiling
## shared by the queue, start_wave and start_specific: endless is unbounded up
## to WAVE_HARD_LIMIT, a campaign stops after CAMPAIGN_WAVES).
static func _launchable(sim, n: int) -> bool:
	return n >= 1 and n <= sim.WAVE_HARD_LIMIT and (sim.mode != sim.MODE_CAMPAIGN or n <= sim.CAMPAIGN_WAVES) \
		and (not sim.expedition_active() or n <= sim.ExpeditionRules.wave_limit(sim.battle_context))

## Start the wave `n` directly (advanced UI / tests). Independent of the queue.
static func start_specific(sim, n: int) -> bool:
	if n < 1:
		sim.last_error = "Нет доступной волны"
		return false
	sim.last_error = ""
	if sim.phase == "win" or sim.phase == "loss":
		sim.last_error = "Игра завершена"
		return false
	if sim._start_rev == sim.revision:
		sim.last_error = "Волна уже запущена"
		return false
	if sim.expedition_active() and (not sim.active_waves.is_empty() or n != next_wave(sim)):
		sim.last_error = "В экспедиции доступна только следующая волна"
		return false
	if n<next_wave(sim) or not _launch_wave(sim, n, false):
		return false
	sim._start_rev = sim.revision + 1
	_after_start(sim)
	return true

## Common tail of every start: queue re-arm, timers, revision.
static func _after_start(sim) -> void:
	sim._last_started = int(sim.active_waves[-1]["wave"])
	sim.phase = "active"
	if sim.expedition_active():
		sim.auto_waves = sim.ExpeditionRules.forced_auto_waves(sim.battle_context)
	# Re-arm the preparation countdown for whichever wave is next in the slot.
	sim.prep_timer = _prep_time(sim)
	sim.prep_running = true
	sim.revision += 1

static func _prep_time(sim) -> float:
	return maxf(2.0, sim.PREP_TIME * float(sim._map_tuning.get("timer", 1.0)))

## Create the runtime state of one wave: own spawner, own budget, own plan.
static func _launch_wave(sim, n: int, _auto: bool) -> bool:
	if not _launchable(sim, n) or n<=sim._last_started:
		sim.last_error = "Нет доступной волны"
		return false
	if sim.active_waves.size() >= sim.MAX_ACTIVE_WAVES or (sim.expedition_active() and not sim.active_waves.is_empty()):
		sim.last_error = "Слишком много одновременных волн"
		return false
	var cfg: Dictionary = sim.wave_config(n)
	if sim.active_waves.is_empty():
		if sim.expedition_active():
			sim.battle_context["started"] = true
		sim._baseline = sim._snapshot()
		sim._baseline["wave"] = n
	var entry: Dictionary = {
		"wave": n,
		"spawned": 0,
		"total": int(cfg["count"]),
		"timer": 0.0,
		"cfg": cfg,
		"plan": _build_spawn_plan(sim, cfg),
	}
	if sim.adaptive():
		if sim.shaman_due==0 and sim.memory.reactions.state.lock<=0:
			sim.memory.prepare(sim,entry)
		else:
			sim.memory.notice=""
			sim.memory.announcing=false
	if not sim.expedition_active():
		var r = sim.memory.reactions
		r.launch(sim,entry)
		r.prepare_tithe(sim,entry)
		if not sim.memory.announcing and not r.state.collecting: r.shell(sim,entry)
	sim.active_waves.append(entry)
	sim.wave = maxi(sim.wave, n + 1)
	sim.phase = "active"
	sim.wave_launched.emit(n)
	return true

## Launch the wave the preparation timer was counting down to.
static func auto_start(sim) -> bool:
	if not has_prep(sim):
		return false
	return start_wave(sim)

static func _build_spawn_plan(sim, cfg: Dictionary) -> Array:
	if cfg.has("plan"): return cfg.plan.duplicate()
	var count: int = int(cfg["count"])
	var healers: int = int(cfg.get("healers", 0))
	var specials: Dictionary = cfg.get("specials", {})
	var special_total: int = 0
	for k in specials:
		special_total += int(specials[k])
	var normal_count: int = maxi(0, count - healers - special_total)
	var plan: Array = []
	for i in range(normal_count):
		plan.append("normal")
	for k in specials:
		for i in range(int(specials[k])):
			plan.append(String(k))
	for i in range(healers):
		plan.append("healer")
	return plan

## The preview of the wave waiting in the slot (endless: no "of N").
## In the campaign the internal pointer CAMPAIGN_WAVES+1 means the LAST wave is
## still in flight — there is no next wave to forecast, so the strip reports the
## finale instead of promising a 51st wave the game would refuse forever.
static func wave_preview(sim) -> String:
	if sim.phase == "loss":
		return "Поражение. Игдрасиль пал."
	if sim.phase == "win":
		return "Победа!"
	var n: int = next_wave(sim)
	if n < 1:
		return "Волна —"
	if sim.mode == sim.MODE_CAMPAIGN and n > sim.CAMPAIGN_WAVES:
		return "Финал: идёт последняя волна %d — после зачистки победа." % sim.CAMPAIGN_WAVES
	if sim.expedition_active() and n > sim.ExpeditionRules.wave_limit(sim.battle_context):
		return "Финал поля: идёт волна %d — после зачистки победа." % sim.ExpeditionRules.wave_limit(sim.battle_context)
	return sim.WaveGen.preview(n, sim.Maps.resolve(sim.map_id), sim.Chaos.NAMES, sim.mode, sim.wave_config(n))

static func set_speed(sim, value: int) -> void:
	if (value == 1 or value == 2) and sim.speed != value:
		sim.speed = value
		sim.revision += 1

## The preparation countdown: when it reaches zero the wave waiting in the slot
## starts AUTOMATICALLY (its bonus tier is gone, but the run keeps going). The
## timer never advances on an empty queue, and a manual start re-arms it.
static func _tick_prep(sim, dt: float) -> void:
	if sim.auto_waves and sim.prep_running and sim._queue.is_empty() and sim.active_waves.is_empty() and can_start(sim):
		sim.prep_timer = maxf(0.0, sim.prep_timer - dt)
		if sim.prep_timer <= 0.0:
			start_wave(sim)
		return
	if not sim.prep_running or sim._queue.is_empty():
		return
	sim.prep_timer = maxf(0.0, sim.prep_timer - dt)
	if sim.prep_timer > 0.0:
		return
	auto_start(sim)

# ---------------------------------------------------------------- internals

static func _fresh_id(sim) -> int:
	var i: int = sim._next_id
	sim._next_id += 1
	return i

## Wave-end resolution. In ENDLESS mode a wave is over when its spawner is
## exhausted and none of ITS enemies remain; other waves may still run. In CAMPAIGN
## mode clearing `CAMPAIGN_WAVES` waves sets `phase = "win"` (sprint §2.2).
static func _check_wave_end(sim) -> void:
	if sim.active_waves.is_empty():
		return
	var per_wave: Dictionary = {}
	var cores = []
	var support = {}
	for e in sim.enemies:
		var w: int = int(e.get("wave", -1))
		per_wave[w] = 1
		if e.has("shell"):
			cores.append(e)
		elif sim.active_waves.size()>1:
			support[w] = true
		# A single body may be keeping several spawners alive.
		for contributor in e.get("merge_waves",[]):
			per_wave[contributor] = 1
	if not cores.is_empty():
		for entry in sim.active_waves:
			if entry.spawned<entry.total: support[entry.wave] = true
		for core in cores: sim.Confluence.shed(core,support)
	if per_wave.is_empty() and sim.active_waves.all(func(w): return w.spawned>=w.total):
		sim._fx.harvest_remaining(sim)
	var kept: Array = []
	var cleared := []
	var finished: int = 0
	for entry in sim.active_waves:
		var n: int = int(entry["wave"])
		if int(entry["spawned"]) < int(entry["total"]) or int(per_wave.get(n, 0)) > 0:
			kept.append(entry)
		else:
			finished += 1
			cleared.append(n)
			if not sim.expedition_active(): sim.memory.reactions.finish(sim,entry)
			if int(entry["total"]) > 0:
				sim.material += completion_income(sim,n)
	if finished == 0:
		return

	sim.active_waves = kept
	if kept.is_empty():
		sim._fx._trans_timer.clear()
		sim._fx._trans_total=0
		sim._fx._collect_total=0
		sim._fx._recipe_awarded=0
		_clear_wave_state(sim)
	sim.prep_timer = _prep_time(sim)
	sim.prep_running = true
	sim.wave = maxi(sim.wave, sim._last_started + 1)
	sim.best_wave = maxi(sim.best_wave, cleared.max())
	sim.revision += 1
	if not sim.expedition_active():
		sim.memory.hunting = kept.any(func(entry): return entry.has("hunt"))
		if kept.is_empty(): sim.memory.world.clear_battle(sim)
		for n in cleared: sim.memory.resolve(sim,n)
	# Campaign victory: the finite goal has been reached and the board is clear.
	if sim.mode == sim.MODE_CAMPAIGN and sim._last_started >= sim.CAMPAIGN_WAVES and sim.active_waves.is_empty():
		sim.phase = "win"
		sim.revision += 1
	# Expedition victory is likewise a terminal CLEAR, never a wave-counter check.
	elif sim.expedition_active() and sim.integrity > 0 and sim._last_started >= sim.ExpeditionRules.wave_limit(sim.battle_context) and sim.active_waves.is_empty():
		sim.phase = "win"
		sim.revision += 1


## Route campaigns reward clearing a challenge more than a routine wave.
## Legacy straight-map runs and separate modes keep their existing budgets.
static func completion_income(sim, n: int) -> int:
	if sim.mode != sim.MODE_CAMPAIGN or sim.map_id == "origin":
		return sim.WAVE_STIPEND
	if n % 5 == 0:
		return sim.WAVE_STIPEND
	return 10 if n <= 10 else 6
