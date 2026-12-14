# M6 Audio System — Implementation Summary

## Overview

Created a complete, standalone sound architecture for Yggdrasil (Godot 4.7.2, GDScript). All audio resources are procedurally generated — no external dependencies, no licensing concerns.

## Files Created

| File | Purpose |
|------|---------|
| `assets/audio/*.wav` (25 files) | Synthesised 16-bit PCM 22050 Hz mono WAV resources |
| `scripts/audio/sfx_gen.gd` | Godot tool script for WAV generation (headless `-s`) |
| `scripts/audio/sfx_gen.py` | Python fallback generator (also works standalone) |
| `scripts/audio/audio_engine.gd` | AudioEngine autoload — bus management, pool, play() API |
| `tests/m6_audio_test.gd` | 39-test verification suite (all passing) |

## Files Modified

| File | Change |
|------|--------|
| `project.godot` | Added `[autoload]` section with `AudioEngine="*res://scripts/audio/audio_engine.gd"` |

## Sound List (25 sounds, 4 priority tiers)

### CRITICAL (priority 4 — steals any lower-priority voice)
`enemy_death` `wave_clear` `victory` `defeat` `danger`

### HIGH (priority 3)
`tower_build` `tower_upgrade` `recipe_activate` `portal_teleport` `wave_start`

### NORMAL (priority 2)
`turret_shoot` `laser` `rocket_explode` `poison` `electric_charge` `frost` `curse` `root_burst` `hit_generic` `link_connect`

### LOW (priority 1)
`ui_click` `ui_hover` `ui_error` `tower_select` `tower_sell`

## Bus Layout

| Index | Bus Name | Purpose |
|-------|----------|---------|
| 0 | Master | Global output (always exists) |
| 1 | Music | Background music (future) |
| 2 | SFX | Battle/effect sounds |
| 3 | UI | Interface clicks, tower actions |

## Public API

```gdscript
# Play a sound by registered name (no-op if unknown/on-cooldown)
AudioEngine.play("turret_shoot")

# Linear volume 0.0–1.0 per bus
AudioEngine.set_bus_volume_linear("SFX", 0.8)
AudioEngine.get_bus_volume_linear("Music")  # → float

# Direct dB volume
AudioEngine.set_bus_volume_db("Master", -6.0)
AudioEngine.get_bus_volume_db("Master")  # → float

# Mute
AudioEngine.set_bus_mute("Master", true)
AudioEngine.is_bus_mute("SFX")  # → bool

# Bus names
AudioEngine.bus_names()  # → PackedStringArray(["Master","Music","SFX","UI"])

# Check sound registration
AudioEngine.has_sound("victory")  # → bool

# Apply settings from SettingsStore (reads "audio" section)
AudioEngine.apply_settings(settings_store_instance)

# Test helpers
AudioEngine.reset_cooldowns()
AudioEngine.get_pool_size()      # → int (default 8)
AudioEngine.get_playing_count()  # → int (total playing voices)
```

## Architecture Details

- **Pool**: 8 `AudioStreamPlayer` child nodes, all on "SFX" bus by default (switched per-sound: UI sounds → "UI" bus, SFX sounds → "SFX" bus)
- **Priority stealing**: When all 8 voices are busy, a CRITICAL/HIGH sound steals the lowest-priority active voice; LOW-priority sounds are rejected when pool is full of higher-priority sounds
- **Cooldown**: Per-sound minimum interval (40–200 ms depending on priority) prevents spam
- **Resource loading**: Tries `ResourceLoader.load()` first (for editor/exported game), falls back to raw WAV parsing via `FileAccess` → `AudioStreamWAV` (for headless/CI)
- **SettingsStore integration**: `apply_settings(store)` reads `audio.master`, `audio.sfx`, `audio.music` from the existing `scripts/ui/settings_store.gd` SPEC; idempotent, no crash when store is null

## How to Run Tests

```bash
cd C:\Users\user\Documents\Project\td
.\Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m6_audio_test.gd
```

Expected: `RESULT: ALL 39 TESTS PASSED` + exit code 0.

## How to Regenerate Audio Files

```bash
# Option A: Python (primary — works without Godot sandbox)
python scripts/audio/sfx_gen.py

# Option B: Godot headless
.\Godot_v4.7.2-stable_win64_console.exe --headless --path . -s scripts/audio/sfx_gen.gd
```

Both are idempotent and produce identical output.

## How to Connect HUD

1. HUD script calls `AudioEngine.play("ui_click")` on button press, `AudioEngine.play("ui_hover")` on hover, `AudioEngine.play("ui_error")` on invalid action
2. Game controller calls `AudioEngine.play("turret_shoot")` etc. on combat events
3. Settings screen reads/writes volumes via `AudioEngine.apply_settings(store)` — the engine writes back via `store.set_key()` integration (future)
4. Volume sliders call `AudioEngine.set_bus_volume_linear("SFX", slider_value)`
5. No other files need modification — the engine is a self-contained autoload