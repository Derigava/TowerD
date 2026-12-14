# M5 performance & integrity gates (final MVP)

Scope: `tests/m3_stress_test.gd` (unchanged workload), `scripts/sim.gd`,
`tests/m5_acceptance_test.gd`, this document. Implements the M5 task
(`docs/finish-roadmap.md`, «M5 — производительность, целостность и приёмка»):
reduce the p95 of the measured hot path **without changing combat outcomes or
determinism**, and add the integrity/acceptance gates for the final build.

This is the same **desktop-headless**, no-save scenario as `docs/m3-performance.md`
(real sim, fixed `dt = 1/60 s`, 60 warm-up + 600 measured ticks, 150 enemies / 25
towers). Only `scripts/sim.gd` changed between the two columns. **No pass/fail
timing threshold is asserted** — a wall-time number is environment dependent; the
tests' pass/fail is structural (population, bounds, determinism), never on speed.

Run:

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m3_stress_test.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m5_acceptance_test.gd
```

## What was optimised (and why it is safe)

`sim.enemy_pos(progress)` — the route position of an enemy — is a **pure function
of `progress`**: the route `path` is fixed after `reset()` and never mutates while
the sim runs. In one tick many towers, damage zones and mines query the *same*
enemy slot, so the identical `floor`/`lerp` result was being recomputed dozens of
times per enemy per tick (≈ 25 towers × 150 enemies, plus every zone/mine pass).

The change memoises the result by `progress` for the duration of one `step()` and
clears the cache at the start of the next step (`var _ep_cache`, cleared in
`step()` and `reset()`). Because the function is pure, the cached value is
**bit-identical** to a fresh computation — this only removes redundant arithmetic,
it cannot change a position, a hit, a death or a reward. The one-tick lifetime
also keeps the memo bounded (no cross-tick staleness, no memory growth).

No balance constant, spawn plan, effect cap, shot lifetime or ordering changed.

## Before / after (same machine, same workload)

Representative back-to-back runs on this host (N = 600 fixed steps, 150 enemies /
25 towers); ranges are two consecutive runs.

| case | p50 | p95 | max | mean |
|---|---|---|---|---|
| **before** (M3 `sim.gd`) | 10 366–10 541 µs | **19 259–19 948 µs** | 24 014–29 709 µs | 11 566–11 636 µs |
| **after** (M5 `sim.gd`) | 7 369–7 450 µs | **16 052–16 345 µs** | 22 404–22 795 µs | 8 834–8 872 µs |
| change | ≈ −30 % | ≈ −18 % | ≈ −15 % | ≈ −24 % |

Context / method are identical to `docs/m3-performance.md`: Windows, AMD Ryzen AI
9 365 w/ Radeon 880M (20 logical cores), Godot 4.7.2-stable official headless,
`dt = 1/60 s`, window 60 warm-up + 600 measured.

## Outcomes are provably unchanged

The stress test's own invariant peaks are **identical** before and after:

```
effect peaks: shots=165 zones=8 mines=1 hit_stamps=512 min_enemy_hp=999390.1 material_growth_measured=3
```

Same shot count, same zone/mine/stamp peaks, the front-line enemy's HP reduced to
the same value and the same economy growth → the combat outcomes of the measured
window did not move. `tests/m3_stress_test.gd` still reports **64 passed, 0
failed**, including its determinism assertions (bit-identical trace across two
runs; a different population still produces a different fingerprint), and the full
existing suite (`sim_test`, `m2_*`, `m3_save_test`, `m4_hud_test`) is green.

## M5 integrity & acceptance gates (`tests/m5_acceptance_test.gd`)

100 assertions, all passing. Covered:

- **Malformed restore leaves state unchanged.** A live sim (towers + 90 steps into
  wave 1) is fingerprinted, then `restore()` is called with 19 malformed fixtures —
  wrong-typed scalars (`wave`/`material`/`integrity`/`speed` as string / bool /
  `Vector2` / `Vector2i` / Array / Dictionary), malformed tower fields (`x`/`y`/
  `level`/`host_x` as Dictionary/Array, `id` as Dictionary), an unknown save
  `version`, a missing required key, a non-array `towers`, and out-of-range
  `wave`. Each is **rejected** (`restore == false`, non-empty `last_error`) and the
  sim state fingerprint and revision are **exactly unchanged** — no half-restore.
  This is RED→GREEN against the pre-M5 `sim.gd`: the same test produced **35
  failures** on the original script (a `material: Vector2` even wiped live state to
  a fresh `reset()` before returning false).
- **Old-save compatibility (M1 → M4).** The real M1 on-disk shape (no M2 fields)
  restores wave/economy/speed/level and both host links; an M2/M3/M4 shape with
  `version:1`, `speed`, host links and a pinned recipe restores and re-activates
  the recipe; an old M2 leader-only recipe save re-derives the recipe. The
  compatibility fixtures are byte-identical to the ones the M1/M2 suites use.
- **Fixed-clock acceptance — ×1 vs ×2.** 120 frames at `speed 1` and 60 frames at
  `speed 2` produce a **bit-identical** state: ×2 only runs *more* fixed steps, it
  never scales `dt`. ×2 also advances further than ×1 over the same frame count.
- **Pause / resume.** A sim paused for 90 frames takes **zero** steps (fingerprint
  frozen), and after resume its timeline matches an unpaused reference with the
  same total step count — pause is a no-op on the timeline.
- **Real 10-wave victory.** The genuine "real budget" build from the M2 integration
  suite (no injected currency) still clears all ten waves → `phase == "win"` with
  integrity remaining, i.e. the optimisation preserved actual playthrough.
- **Trace determinism.** Two independent runs of the same fixed-step scenario are
  bit-for-bit identical at every 60-tick checkpoint.

## Caveats

- Baseline is **desktop headless**, not a physical Android device. **No Android FPS
  is inferred from these numbers** (different CPU, thermals, GC, JIT shape).
- Both scenarios touch **no real save** (`m5_acceptance_test.gd` builds state in
  memory only; the M1/M4 fixtures are in-file dictionaries).
- Sim/HUD rendering cost, vsync and frame pacing are outside the measurement — only
  `sim.step(dt)` is timed.
