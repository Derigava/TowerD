# M3 performance — stress scenario (150 enemies / 25 towers)

Scope: `tests/m3_stress_test.gd`, this document. Implements the M3 task «Нагрузка»
(`docs/m3.md`): a separate **headless** scenario with 150 concurrent enemies and 25
functioning towers on a fixed step, reporting per-tick time (p50/p95/max), bounded
effects and a deterministic trace.

The scenario drives the **real simulation** (`scripts/sim.gd` + `scripts/m2/*`) — no
stand-in, no mock. `sim.gd` and `hud.gd` are not modified. The scenario seeds the sim
directly and **never reads or writes a real save** (no `FileAccess`/`user://` at all).

Run:

```
./Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m3_stress_test.gd
```

## What is measured, and what is not

- **Measured**: wall time of a single `sim.step(dt)` call at a fixed `dt = 1/60 s`,
  with 150 enemies present and 25 towers active. This is pure simulation cost.
- **Not measured / not claimed**:
  - **Physical-Android performance is NOT derived from this.** These are
    desktop-headless numbers; an APK on a phone will differ (different CPU, thermals,
    GC, no desktop JIT warm-up shape). No Android claim is made here.
  - Render/HUD cost, vsync, frame pacing and the engine's own per-frame overhead are
    outside the measurement — only `sim.step` is timed.
  - **No pass/fail timing threshold is asserted.** A wall-time number is environment
    dependent (CPU load, turbo/thermal state, background processes) and a hard
    threshold would be a false gate. Timing is reported as context only; the test's
    pass/fail is on structure (population, bounds, determinism), never on speed.

## Method

- Fixed step `1/60 s`; **60 warm-up ticks** (excluded from statistics) then **600
  measured ticks** (N = 600 samples) for the stress case, and the same for the
  reference case.
- Per-tick time = `Time.get_ticks_usec()` around `sim.step(dt)`; percentiles from the
  sorted sample array (p50 = median, p95 = 95th percentile, `max` = worst tick).
- The sim contains **no RNG** (verified: no `rand*`/`RandomNumberGenerator` in
  `scripts/`) — so the whole scenario is deterministic by construction and its trace
  is reproducible.

## Context (this measurement)

| field | value |
|---|---|
| OS | Windows |
| CPU | AMD Ryzen AI 9 365 w/ Radeon 880M (20 logical cores) |
| Godot | 4.7.2-stable (official), headless |
| step | 1/60 s (0.016667) |
| warm-up / measured | 60 / 600 ticks |

## Scenario

- **150 concurrent enemies**, ids 1..150, seeded across path progress `[0, 8]` and held
  at **exactly 150 for the entire measured window** (the test asserts min == max == 150).
  Enemy kinds are count-preserving only — `normal`, `healer`, `parasite`, `conductor`,
  `agitator` — so the "150 concurrent" figure is a hard invariant, not a coincidence
  (`merge`/`split`/`incubator` are deliberately excluded because they add or remove
  bodies). Enemy health is deliberately large (`1e6`) so towers deal real damage every
  tick but cannot delete bodies mid-window; the sim's single-target towers focus the
  front-line enemy, so a small finite HP would silently shrink the population and
  falsify the load. Speed is held low enough (`0.28` progress/s, ×1.4 agitator boost
  cap) that no enemy reaches the end of the 15-cell route and leaks within the window —
  the test asserts integrity stays at max and no leak occurs.
- **25 functioning towers**, the full M1+M2 roster mixed across rows 2 and 4 (both
  adjacent to the path in row 3):

  ```
  turret turret laser cold tentacles electric poison rocket fire curse
  slow haste roots seeds electric laser rocket tentacles curse fire
  cold turret collector transmute turret
  ```

  plus a `poison` modifier attached to the `tentacles` host. Towers are proven
  *functioning* two ways: M1 attackers via emitted shot records; M2 attackers via a
  consumed attack cooldown (`_cd[cell]` set on activation — M2 attackers legitimately
  do not emit shot records); `fire`/`roots` via planted damage zones; `seeds` via
  planted mines; the `slow` aura via enemies carrying `slow > 0`; `transmute` via
  material growth; `haste` via a neighbour's `rate() > 1`; `collector` via its
  kill-aura paying material for an in-zone kill.

## Results

Representative run (headless, N = 600):

| case | p50 | p95 | max | mean |
|---|---|---|---|---|
| **stress: 150 enemies / 25 towers** | **10 449 µs** | **20 588 µs** | **29 407 µs** | 11 861 µs |
| M2-scale reference: 12 enemies / 25 towers | 522 µs | 859 µs | 1 117 µs | 570 µs |

Run-to-run range over five consecutive runs on the same machine (shows the noise
that justifies not setting a threshold):

- stress p50 10 415–10 631 µs, p95 20 588–22 468 µs, max 28 228–29 407 µs.
- reference p50 495–538 µs, p95 773–859 µs, max 922–1 130 µs.

For orientation only: at this desktop-headless load the **worst stress ticks (p95 ≈
21 ms, max ≈ 29 ms) exceed the 16.7 ms budget of a 60 Hz frame**, i.e. a 150-enemy /
25-tower tick would drop below 60 fps in *this* headless simulation loop on this CPU.
The steady median (~10.4 ms) stays inside the frame. This is stated as an observation,
not a gate — see "What is not measured".

## M2 comparison

Where appropriate: `docs/m3.md` keeps M2's balance, and the M2 prototype peaks at **12
concurrent enemies** on its hardest wave (`WAVES[9].count == 12`). The reference row
above runs the *identical* tick machinery (same towers, same `dt`, same warm-up/sample
counts) with only the population dropped to 12, so it isolates the cost of the added
load. Caveat: M2 used a different tower layout, so this is a scaling reference on this
harness, not a re-measurement of M2 itself.

## Invariants verified (what the test actually asserts)

- **Population held**: min == max == 150 over all measured ticks; sample count == 600.
- **No leak / still running**: integrity untouched, phase stays `active`.
- **25 towers built and functioning** (see "Scenario" for the per-tower evidence).
- **Bounded effects** (peaks observed in parentheses):
  - zones ≤ 16 (`MAX_ZONES`, peak 8),
  - mines ≤ 8 (`MAX_MINES`, peak 1),
  - hit-throttle pool ≤ 512 (`MAX_HIT_STAMPS`, peak 512 → the pool fills and clears, i.e. the cap is exercised),
  - shot staging ≤ `towers × (floor(SHOT_TTL/dt)+2)` (peak 165),
  - status pools within caps for every enemy: poison ≤ `POISON_MAX`, slow ≤ `SLOW_MAX`, frost ≤ 8, charge ≤ 6, curse ≤ 6,
  - material never negative (economy auras are wave-capped).
- **Deterministic trace**: two independent runs of the same scenario produce
  bit-identical state fingerprints at every 60-tick checkpoint; a different population
  produces a different fingerprint (hash is meaningful, not constant).

## Caveats carried from `docs/m3.md`

- Baseline is **desktop headless**, not a physical Android device.
- This scenario does not touch real saves.
- Sim and HUD were not modified. Any defect found in `sim.gd`'s restore path belongs to
  the save workstream, not here.
