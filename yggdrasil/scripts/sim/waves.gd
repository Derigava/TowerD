extends RefCounted
# generated module: waves.gd

static func _clear_wave_state(_simr) -> void:
	_simr.lasers.clear()
	_simr.volley.clear()
	for tower in _simr.towers.values():
		for key in ["skill_cd","flash","salvo","delay","satellites","spin","aim","skill_rev","learned","burst_count","rack_time","rack_cap"]:
			tower.erase(key)
		tower.erase("combo_cd")
		tower.erase("last_combo")
		tower.erase("stone")
		tower.erase("combo_lead")
	_simr.roots_left = 0.0
	_simr.roots_spent = false
	_simr._spawned = 0
	_simr._spawn_total = 0
	_simr._spawn_timer = 0.0
	_simr._spawn_plan = []
	_simr._wave_cfg = {}
	_simr._cd = {}
	_simr._ramp = {}

static func _reset_portals(_simr) -> void:
	_simr._portals = []
	_simr._portal_rev = -1
	_simr._preview_cache = {}


# ---------------------------------------------------------------- wave control
## The configuration of wave `n` for the ACTIVE map (unbounded; n >= 1).
## The mode is routed through: a campaign run gets the finite campaign curve on
## waves 11..50, an endless run keeps the endless ramp. ONE entry point for both
## the battle and the forecast, so the HUD can never show a different wave.
static func wave_config(_simr, n: int) -> Dictionary:
	return _simr.WaveGen.wave_config(n, _simr.Maps.resolve(_simr.map_id), _simr.mode)


## Backwards-compatible random access into the endless progression.
static func wave_cfg(_simr, n: int) -> Dictionary:
	return _simr.wave_config(n if n >= 1 else _simr.wave)


## The wave the player can launch RIGHT NOW (-1 when the board is not ready).
## `wave` always points at this wave: it is the head of the queue when a wave is
## waiting in the slot, otherwise the next wave after the newest active one.
static func next_wave(_simr) -> int:
	if _simr.phase == "win" or _simr.phase == "loss":
		return -1
	if not _simr._queue.is_empty():
		return int(_simr._queue[0])
	if _simr.active_waves.is_empty():
		return _simr.wave
	return maxi(_simr.wave, _simr._last_started + 1)

static func queued_count(_simr) -> int:
	return _simr._queue.size()


## True when the slot already holds a queued wave with a preparation countdown.
static func has_prep(_simr) -> bool:
	return _simr.prep_running and not _simr._queue.is_empty() and _simr.phase != "win" and _simr.phase != "loss"

static func can_start(_simr) -> bool:
	return _simr.phase != "win" and _simr.phase != "loss" and _simr.active_count() < _simr.MAX_ACTIVE_WAVES \
		and _simr._launchable(_simr.next_wave()) and (not _simr.expedition_active() or _simr.active_waves.is_empty())

static func max_active_waves(_simr) -> int:
	return _simr.MAX_ACTIVE_WAVES


## True while at least one started wave still has enemies on the map.
static func waves_in_flight(_simr) -> bool:
	return not _simr.active_waves.is_empty()

static func active_count(_simr) -> int:
	return _simr.active_waves.size()


## The wave numbers currently in flight (for the HUD and for tests).
static func active_wave_numbers(_simr) -> Array:
	var out: Array = []
	for w in _simr.active_waves:
		out.append(int(w["wave"]))
	return out


## The launch button's caption payload: wave number, material bonus, tier.
static func start_label(_simr) -> Dictionary:
	return {
		"wave": _simr.next_wave(),
		"bonus": _simr.early_start_bonus(),
		"while_active": _simr.waves_in_flight(),
		"enabled": _simr.can_start(),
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
static func start_wave(_simr) -> bool:
	_simr.last_error = ""
	if _simr.phase == "win" or _simr.phase == "loss":
		_simr.last_error = "Игра завершена"
		return false
	if _simr._start_rev == _simr.revision:
		_simr.last_error = "Волна уже запущена"
		return false
	if _simr.expedition_active() and not _simr.active_waves.is_empty():
		_simr.last_error = "В экспедиции волны не перекрываются"
		return false
	var bonus: int = _simr.early_start_bonus()
	var pending: Array = _simr._queue.duplicate()
	_simr._queue.clear()
	if pending.is_empty():
		pending.append(_simr.wave)
	var launched: Array = []
	var i: int = 0
	for n in pending:
		if not _simr._launch_wave(int(n), false):
			# Budget exhausted: keep the rest queued for the next press — but only
			# the waves this mode can still launch, so a refused start never leaves
			# an unlaunchable wave stuck in the slot.
			var rest: Array = []
			for m in pending.slice(i):
				if _simr._launchable(int(m)):
					rest.append(int(m))
			_simr._queue = rest
			break
		launched.append(int(n))
		i += 1
	if launched.is_empty():
		return false
	_simr._start_rev = _simr.revision + 1
	_simr.material += maxi(0, bonus)
	_simr._after_start()
	return true


## Material a start RIGHT NOW would pay (0 when no wave is available).
static func early_start_bonus(_simr) -> int:
	if _simr.phase == "win" or _simr.phase == "loss" or _simr.expedition_active():
		return 0
	# A pending spawn alone is not a risk: enemies must already be on the board.
	if _simr.enemies.is_empty() or not _simr.waves_in_flight() or _simr.active_waves.size() >= _simr.MAX_ACTIVE_WAVES:
		return 0
	return _simr.OVERLAP_BONUS


## Add `n` waves to the queue (each start consumes exactly one).
## The queue is bounded by what the mode can actually launch: a campaign never
## queues a wave above `CAMPAIGN_WAVES`, so a wave the game would refuse forever
## can never get stuck in the slot (endless keeps its hard limit only).
static func queue_waves(_simr, n: int) -> int:
	if _simr.expedition_active():
		return 0 # Overlapping waves are closed until Tear/Ashes are proven safe.
	var added: int = 0
	for i in range(maxi(0, n)):
		if not _simr._launchable(_simr.wave):
			break
		_simr._queue.append(_simr.wave)
		_simr.wave += 1
		added += 1
	if added > 0:
		_simr.revision += 1
	return added


## True when the current mode can ever launch wave `n` (the single wave ceiling
## shared by the queue, start_wave and start_specific: endless is unbounded up
## to WAVE_HARD_LIMIT, a campaign stops after CAMPAIGN_WAVES).
static func _launchable(_simr, n: int) -> bool:
	return n >= 1 and n <= _simr.WAVE_HARD_LIMIT and (_simr.mode != _simr.MODE_CAMPAIGN or n <= _simr.CAMPAIGN_WAVES) \
		and (not _simr.expedition_active() or n <= _simr.ExpeditionRules.wave_limit(_simr.battle_context))


## Start the wave `n` directly (advanced UI / tests). Independent of the queue.
static func start_specific(_simr, n: int) -> bool:
	if n < 1:
		_simr.last_error = "Нет доступной волны"
		return false
	_simr.last_error = ""
	if _simr.phase == "win" or _simr.phase == "loss":
		_simr.last_error = "Игра завершена"
		return false
	if _simr._start_rev == _simr.revision:
		_simr.last_error = "Волна уже запущена"
		return false
	if _simr.expedition_active() and (not _simr.active_waves.is_empty() or n != _simr.next_wave()):
		_simr.last_error = "В экспедиции доступна только следующая волна"
		return false
	if not _simr._launch_wave(n, false):
		return false
	_simr._start_rev = _simr.revision + 1
	_simr._after_start()
	return true


## Common tail of every start: queue re-arm, timers, revision.
static func _after_start(_simr) -> void:
	_simr._last_started = int(_simr.active_waves[-1]["wave"])
	_simr.phase = "active"
	if _simr.expedition_active():
		_simr.auto_waves = _simr.ExpeditionRules.forced_auto_waves(_simr.battle_context)
	# Re-arm the preparation countdown for whichever wave is next in the slot.
	_simr.prep_timer = _simr._prep_time()
	_simr.prep_running = true
	_simr.revision += 1

static func _prep_time(_simr) -> float:
	return maxf(2.0, _simr.PREP_TIME * float(_simr._map_tuning.get("timer", 1.0)))


## Create the runtime state of one wave: own spawner, own budget, own plan.
static func _launch_wave(_simr, n: int, _auto: bool) -> bool:
	if not _simr._launchable(n):
		_simr.last_error = "Нет доступной волны"
		return false
	if _simr.active_waves.size() >= _simr.MAX_ACTIVE_WAVES or (_simr.expedition_active() and not _simr.active_waves.is_empty()):
		_simr.last_error = "Слишком много одновременных волн"
		return false
	var cfg: Dictionary = _simr.wave_config(n)
	if _simr.active_waves.is_empty():
		if _simr.expedition_active():
			_simr.battle_context["started"] = true
		_simr._baseline = _simr._snapshot()
		_simr._baseline["wave"] = n
	var entry: Dictionary = {
		"wave": n,
		"spawned": 0,
		"total": int(cfg["count"]),
		"timer": 0.0,
		"cfg": cfg,
		"plan": _simr._build_spawn_plan(cfg),
	}
	if _simr.adaptive():
		_simr.memory.prepare(entry)
		_simr.memory.launched(_simr.enemies,_simr.active_waves.size()+1)
	_simr.active_waves.append(entry)
	_simr.wave = maxi(_simr.wave, n + 1)
	_simr.phase = "active"
	_simr.wave_launched.emit(n)
	return true


## Launch the wave the preparation timer was counting down to.
static func auto_start(_simr) -> bool:
	if not _simr.has_prep():
		return false
	return _simr.start_wave()

static func _build_spawn_plan(_simr, cfg: Dictionary) -> Array:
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
static func wave_preview(_simr) -> String:
	if _simr.phase == "loss":
		return "Поражение. Игдрасиль пал."
	if _simr.phase == "win":
		return "Победа!"
	var n: int = _simr.next_wave()
	if n < 1:
		return "Волна —"
	if _simr.mode == _simr.MODE_CAMPAIGN and n > _simr.CAMPAIGN_WAVES:
		return "Финал: идёт последняя волна %d — после зачистки победа." % _simr.CAMPAIGN_WAVES
	if _simr.expedition_active() and n > _simr.ExpeditionRules.wave_limit(_simr.battle_context):
		return "Финал поля: идёт волна %d — после зачистки победа." % _simr.ExpeditionRules.wave_limit(_simr.battle_context)
	return _simr.WaveGen.preview(n, _simr.Maps.resolve(_simr.map_id), _simr.Chaos.NAMES, _simr.mode)

static func set_speed(_simr, value: int) -> void:
	if (value == 1 or value == 2) and _simr.speed != value:
		_simr.speed = value
		_simr.revision += 1


## The preparation countdown: when it reaches zero the wave waiting in the slot
## starts AUTOMATICALLY (its bonus tier is gone, but the run keeps going). The
## timer never advances on an empty queue, and a manual start re-arms it.
static func _tick_prep(_simr, dt: float) -> void:
	if _simr.auto_waves and _simr.prep_running and _simr._queue.is_empty() and _simr.active_waves.is_empty() and _simr.can_start():
		_simr.prep_timer = maxf(0.0, _simr.prep_timer - dt)
		if _simr.prep_timer <= 0.0:
			_simr.start_wave()
		return
	if not _simr.prep_running or _simr._queue.is_empty():
		return
	_simr.prep_timer = maxf(0.0, _simr.prep_timer - dt)
	if _simr.prep_timer > 0.0:
		return
	_simr.auto_start()


# ---------------------------------------------------------------- internals
## Round-robin over the active waves so several spawners share the ticks fairly
## (deterministic: the waves are always visited in start order).
static func _update_spawns(_simr, dt: float) -> void:
	_simr.Spawn.update_spawns(_simr, dt)

static func _spawn_enemy(_simr, entry: Dictionary, index: int, cfg: Dictionary) -> void:
	_simr.Spawn.spawn_enemy(_simr, entry, index, cfg)


## Fork maps: every enemy picks one arm from the SAME entrance and rejoins the
## SAME merge tail, so a fork never creates a second spawn or destination.
## Routes are immutable, but their lifetime is tracked independently. A split
## releases the parent immediately, and siblings may die many ticks apart.
static func _register_child_route(_simr, parent: Dictionary, child: Dictionary) -> void:
	_simr.Spawn.register_child_route(_simr, parent, child)

static func _fresh_id(_simr) -> int:
	var i: int = _simr._next_id
	_simr._next_id += 1
	return i

## Wave-end resolution. In ENDLESS mode a wave is over when its spawner is
## exhausted and none of ITS enemies remain; other waves may still run. In CAMPAIGN
## mode clearing `CAMPAIGN_WAVES` waves sets `phase = "win"` (sprint §2.2).
static func _check_wave_end(_simr) -> void:
	if _simr.active_waves.is_empty():
		return
	var per_wave: Dictionary = {}
	var cores = []
	var support = {}
	for e in _simr.enemies:
		var w: int = int(e.get("wave", -1))
		per_wave[w] = 1
		if e.has("shell"):
			cores.append(e)
		elif _simr.active_waves.size()>1:
			support[w] = true
		# A single body may be keeping several spawners alive.
		for contributor in e.get("merge_waves",[]):
			per_wave[contributor] = 1
	if not cores.is_empty():
		for entry in _simr.active_waves:
			if entry.spawned<entry.total: support[entry.wave] = true
		for core in cores: _simr.Confluence.shed(core,support)
	var kept: Array = []
	var finished: int = 0
	for entry in _simr.active_waves:
		var n: int = int(entry["wave"])
		if int(entry["spawned"]) < int(entry["total"]) or int(per_wave.get(n, 0)) > 0:
			kept.append(entry)
		else:
			finished += 1
			if int(entry["total"]) > 0:
				_simr.material += _simr.WAVE_STIPEND
	if finished == 0:
		return

	_simr.active_waves = kept
	if _simr.active_waves.is_empty():
		_simr._fx.harvest_remaining(_simr)
		_simr._clear_wave_state()
	_simr.prep_timer = _simr._prep_time()
	_simr.prep_running = true
	_simr.wave = maxi(_simr.wave, _simr._last_started + 1)
	_simr.best_wave = maxi(_simr.best_wave, _simr._last_started)
	_simr.revision += 1
	if _simr.adaptive():
		_simr.memory.finished(_simr.active_waves)
		_simr.memory.resolve(_simr)
	# Campaign victory: the finite goal has been reached and the board is clear.
	if _simr.mode == _simr.MODE_CAMPAIGN and _simr._last_started >= _simr.CAMPAIGN_WAVES and _simr.active_waves.is_empty():
		_simr.phase = "win"
		_simr.revision += 1
	# Expedition victory is likewise a terminal CLEAR, never a wave-counter check.
	elif _simr.expedition_active() and _simr.integrity > 0 and _simr._last_started >= _simr.ExpeditionRules.wave_limit(_simr.battle_context) and _simr.active_waves.is_empty():
		_simr.phase = "win"
		_simr.revision += 1

