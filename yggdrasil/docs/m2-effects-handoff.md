# M2 effects handoff — integrator wiring notes

Scope of this handoff: `scripts/m2/tower_catalog.gd`, `scripts/m2/tower_effects.gd`,
`tests/m2_effects_test.gd`. Effects were verified stand-alone (self-contained harness,
no `sim.gd`). Portal *motion* is NOT here — it is owned by `board_rules.gd` + `sim.gd`.

Run the suite:
`./Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m2_effects_test.gd`

## tower_catalog.gd (data only)

- `TYPES` — the 12 NEW ids only: `rocket, link, curse, fire, cold, electric, portal, haste,
  roots, seeds, collector, transmute` → `{name, cost, range, description}` (Russian).
- `ATTACKERS` — new attackers: `rocket, curse, fire, cold, electric, roots, seeds`.
- `MODIFIERS` — new modifiers: `link, curse, cold`.
- `FACTIONS` — `String -> Array`, six factions × 3 = all 18 ids.
  Use `faction_ids(faction)->Array[String]` when a typed array is needed.
- `ATTACK` — `id -> {kind, damage, cooldown}` for the new attackers.
- Baseline consts: `MAX_LEVEL`, `MOD_CAP`, `SPLASH_RADIUS`, `RECIPE_ID`,
  `RECIPE_MEMBERS`, `RECIPE_LEVEL`.

Merge with the M1 roster in `sim.gd` (`TYPES`, `ATTACKERS`, `MODIFIERS`) to expose the
full 18-tower set to the HUD. Keep M1 entries as-is.

## tower_effects.gd (instance per sim)

Create one instance (`var effects := preload("res://scripts/m2/tower_effects.gd").new()`),
call `reset()` in `sim.reset()` and at each wave start (bounds are per-wave). `s` is passed
unannotated to avoid preload cycles.

Hooks to install:

| Hook | When | Notes |
|---|---|---|
| `reset()` | `sim.reset()`, wave start | clears zones/mines/economic counters |
| `tick(s, dt)` | each active `step` | fire/roots zones, mines, curse DoT, status decay, transmute income |
| `attack(s, cell, targets, dt)` | on cooldown, for the new attacker ids only | `targets` = nearest-to-root in range (sim picks). M1 attackers keep existing logic |
| `on_hit(s, cell, e, amount)` | after ANY attacker lands a hit (incl. M1) | applies/consumes frostbite, electric charge, curse, link transfer. Keep sim's poison here too |
| `rate(s, cell)` | when computing cooldown | multiply cooldown by `1.0 / rate(...)`; returns ≥1, capped |
| `bonus_reward(s, e)` | on enemy death | add returned int on top of base reward; capped |

`s` must expose: `towers`, `enemies`, `material`, `path`, `enemy_pos(progress)`,
`_center(cell)`, `_damage(e, amount)`, `_has_mod(cell, id)`, `recipe_cells(leader)`,
`recipe_active(leader)`. All exist in `sim.gd` except `recipe_active`, which comes from
`board_rules`; `_attack_roots` guards with `has_method` so a missing method degrades to a
non-recipe zone.

### Ability semantics

- **rocket** — splash hit within `SPLASH_RADIUS` of the primary target.
- **fire** — spawns a `LIFE_FIRE`-second zone at the target's route position, `DPS_FIRE`.
- **roots** — base ability (GDD §5.5): spawns a plain `LIFE_ROOTS`-second damage zone
  centred on the tower, `DPS_ROOTS`. No recipe tagging here — the recipe lives on Seeds.
- **seeds** — places a mine on the nearest path cell within reach; triggered on pass,
  `MINE_BLAST`; expires after `MINE_LIFE`. Each mine remembers its planting cell so a
  trigger can consult `recipe_active(seedcell)` (see recipe below).
- **cold** — deals damage and applies a frostbite mark (`FROST_BONUS`, cap `FROST_MAX`);
  the next hit from ANY attacker consumes it for bonus damage. **Never touches `slow`.**
- **electric** — deals damage and charges the target (`CHARGE_STEP`, cap `CHARGE_CAP`);
  a later hit from any attacker discharges it. **Aura (GDD §5.3):** a compatible attacker
  whose SOURCE cell lies within `ELECTRIC_AURA` (2.8) of any electric tower also charges
  its target on hit (`CHARGE_STEP`, capped). The electric tower charges via its own direct
  hit; the aura is skipped for `id == "electric"` to avoid double-charging. §6.1 case C is
  pinned consistently as "the aura reaches the attacker's source cell".
- **curse** — weak self DoT (`CURSE_DPS`) applied as a status on the target; as a modifier
  it adds the same curse to the host's hits.
- **link** (modifier) — transfers `LINK_RATIO` of the hit to up to `LINK_TARGETS` nearest
  other enemies. Direct damage only, no `on_hit` re-entry → no damage→link→damage loop.
- **haste** (aura) — `rate()` returns `1 + max haste within HASTE_RADIUS`, capped at
  `1 + HASTE_MAX`.
- **collector** (aura) — `bonus_reward` grants `COLLECTOR_BONUS` for a death in range,
  capped at `COLLECTOR_WAVE_CAP`.
- **transmute** (passive) — produces `TRANSMUTE_AMOUNT` every `TRANSMUTE_INTERVAL`,
  capped at `TRANSMUTE_WAVE_CAP` per wave.
- **portal** — not implemented here.

### Recipe «Корни-сборщики» (§6.2)

`board_rules.gd` validates `seeds + roots + collector`, all level III, adjacency-connected
(`recipe_cells(leader)` → 3 cells; `recipe_active(leader)` → bool). **The leader is the
SEEDS cell** — the recipe changes the Seeds ability ("seeds grow roots that extract limited
material"). Effects consume only `recipe_active(seedcell)`:

- When a `seeds` mine is triggered, effects calls `recipe_active(mine.cell)`. If active, it
  additionally spawns a roots damage zone (`RADIUS_ROOTS`, `DPS_ROOTS`, `LIFE_ROOTS`) at the
  struck point — *alongside* the vanilla `MINE_BLAST`. The zone tags enemies it damages with
  `e["rc"]` and `e["rc_cell"] = seedcell`.
- `bonus_reward` grants the capped `RECIPE_BONUS` (≤ `RECIPE_WAVE_CAP`/wave) **only if
  `recipe_active(e["rc_cell"])` still holds at award time**, then clears both keys.
  Deactivating the recipe (sell/detach a member) therefore pays **no ghost bonus**, and a
  missing `recipe_active` method degrades safely to "no recipe".

### Pulse/beam rate (§4.4, §6.1)

`on_hit` may be called every frame by a beam (e.g. the M1 laser, `kind == "beam"`, dealt as
`dps * dt`). Flat status *additions* (charge, frost, curse, and the electric aura) are
therefore throttled at source/target: at most one application per
`ON_HIT_MIN_INTERVAL` (0.15 s of effect time, advanced by `tick`) per `(source cell, enemy)`.
Status *consumption* (frostbite/charge discharge) and the `link` transfer are left as-is:
consumption is bounded by the capped status pool, and `link` is a proportion of the hit so it
stays bounded per frame. This keeps per-frame hits from stacking uncapped bonuses.

### Bounds (GDD §4.4 — no infinite loops, no uncapped growth)

`zones ≤ MAX_ZONES` (oldest dropped), `mines ≤ MAX_MINES`, statuses capped
(`CURSE_MAX`, `FROST_MAX`, `CHARGE_CAP`), every zone/mine has a TTL, economic caps per wave.
The on_hit throttle table is bounded (`MAX_HIT_STAMPS`, cleared on `reset`). Call `reset()`
at wave boundaries so mines/zones/counters/throttle state do not leak across waves.

### Poison & haste integration expectations

- **Poison (M1, owned by `sim.gd`).** Poison stays in `sim` (`_apply_poison`, decay in
  `_update_enemies`). Effects must NOT re-apply or duplicate it, and the integrator must call
  `on_hit(s, cell, e, amount)` **alongside** the existing poison path — not instead of it.
  Effects only touch `frost`/`charge`/`curse` and `link`, never `poison` or `slow`.
- **Haste (M2 aura).** The integrator multiplies a tower's cooldown by `1.0 / rate(s, cell)`
  when scheduling its next shot; `rate` returns ≥ 1 and caps the bonus at `1 + HASTE_MAX`.
  Haste is a scheduling multiplier only — it must not be applied inside `on_hit`, and it does
  not interact with the on_hit throttle (which counts effect time, not shots).

## sim.gd additions the integrator still owns

- `recipe_cells(leader)->Array[Vector2i]`, `recipe_active(leader)->bool`,
  `toggle_recipe(leader)->bool`, `build_error(...)`, `portal_preview(...)`, `s.FACTIONS`
  (faction name → 3 ids) — per `docs/m2.md`.
- Add the new ids to `TYPES`/`ATTACKERS`/`MODIFIERS` in `sim.gd` and route `attack`/`on_hit`/
  `rate`/`bonus_reward`/`tick` to the effects instance for those ids (portal stays in sim).
- Keep the M1 poison path intact; `on_hit` must run alongside it.
