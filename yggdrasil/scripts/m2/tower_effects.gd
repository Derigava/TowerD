extends "res://scripts/m2/tower_effects_base.gd"

const EffectsRuntime := preload("res://scripts/m2/effects_runtime.gd")
const EffectsAttack := preload("res://scripts/m2/effects_attack.gd")

# Stable entry points for scenes, callbacks and tests.

# EffectsRuntime
func reset() -> void: EffectsRuntime.reset(self)
func tick(s, dt: float) -> void: EffectsRuntime.tick(self, s, dt)
func _tick_zones(s, dt: float) -> void: EffectsRuntime._tick_zones(self, s, dt)
func harvest_remaining(s) -> void: EffectsRuntime.harvest_remaining(self, s)
func _tick_mines(s, dt: float) -> void: EffectsRuntime._tick_mines(self, s, dt)
func _tick_status(s, dt: float) -> void: EffectsRuntime._tick_status(self, s, dt)
func _tick_transmute(s, dt: float) -> void: EffectsRuntime._tick_transmute(self, s, dt)
func _add_zone(pos: Vector2, radius: float, dps: float, life: float, cell: Vector2i, recipe: bool = false, rooted: bool = false) -> void: EffectsRuntime._add_zone(self, pos, radius, dps, life, cell, recipe, rooted)

# EffectsAttack
func attack(s, cell: Vector2i, targets: Array, dt: float) -> void: EffectsAttack.attack(self, s, cell, targets, dt)
func _attack_rocket(s, cell: Vector2i, targets: Array, dmg: float) -> void: EffectsAttack._attack_rocket(self, s, cell, targets, dmg)
func _attack_fire(s, cell: Vector2i, targets: Array) -> void: EffectsAttack._attack_fire(self, s, cell, targets)
func _attack_roots(s, cell: Vector2i, _targets: Array) -> void: EffectsAttack._attack_roots(self, s, cell, _targets)
func _attack_seeds(s, cell: Vector2i, _targets: Array) -> void: EffectsAttack._attack_seeds(self, s, cell, _targets)
func _dmg_mult_for(s, cell: Vector2i) -> float: return EffectsAttack._dmg_mult_for(self, s, cell)
func _dmg_for(s, cell: Vector2i, base: float) -> float: return EffectsAttack._dmg_for(self, s, cell, base)
func _dmg_scale(s, cell: Vector2i) -> float: return EffectsAttack._dmg_scale(self, s, cell)
func _effect_level(s, cell: Vector2i, stat: String) -> int: return EffectsAttack._effect_level(self, s, cell, stat)
func _radius_for(s, cell: Vector2i, base: float) -> float: return EffectsAttack._radius_for(self, s, cell, base)
func on_hit(s, cell: Vector2i, e: Dictionary, amount: float) -> void: EffectsAttack.on_hit(self, s, cell, e, amount)
func _near_electric(s, cell: Vector2i) -> bool: return EffectsAttack._near_electric(self, s, cell)
func _claim(cell: Vector2i, e: Dictionary, poison: bool) -> bool: return EffectsAttack._claim(self, cell, e, poison)
func _link_transfer(s, cell: Vector2i, source: Dictionary, amount: float) -> void: EffectsAttack._link_transfer(self, s, cell, source, amount)
func rate(s, cell: Vector2i) -> float: return EffectsAttack.rate(self, s, cell)
func bonus_reward(s, e: Dictionary) -> int: return EffectsAttack.bonus_reward(self, s, e)
func _recipe_active_cell(s, cell: Vector2i) -> bool: return EffectsAttack._recipe_active_cell(self, s, cell)
func _resonance_active(s, cell: Vector2i) -> bool: return EffectsAttack._resonance_active(self, s, cell)
func _emit(s, from: Vector2, to: Vector2, kind: String, radius: float = 0.0) -> void: EffectsAttack._emit(self, s, from, to, kind, radius)
func _nearest_path_cell(s, cell: Vector2i) -> Vector2i: return EffectsAttack._nearest_path_cell(self, s, cell)
