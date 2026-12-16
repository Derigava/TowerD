#!/usr/bin/env bash
# Run from any directory with the repo's portable Windows Godot, or set GODOT.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
godot=${GODOT:-../tools/godot.sh}
export XDG_DATA_HOME="$(mktemp -d "${TMPDIR:-/tmp}/ygg-tests.XXXXXX")"
suites=(formations reactive weather crossing chaos_memory living_combo laser_chain volley merge_mass palette_touch living_world evolution warden_stages battle_audio status_icons hold_sources world_motion sliding_portal bonds branches chronicle talent_traits journal compact typography talents combos attack_fx painted_fx world_theme actor_art grove_ui campaign_boundary portal_restore wardens roots roots_hud economy opening sim boot m1_compat m1_1_auto_link m1_1_integration m1_1_upgrade m2_board m2_chaos m2_effects m2_hud m2_integration m3_save m3_hud m3_stress m4_hud m5_acceptance hotfix_gameplay hotfix_hud upgrade_hud portal_status m6_combat m6_audio m6_l10n m6_qa m6_mode m6_record m6_menu m6_onboarding m6_vfx m6_assets expedition_model expedition_bag expedition_sim expedition_supplies expedition_mirror expedition_game expedition_ui expedition_route)
# Наборы, которые есть не в каждой рабочей копии: подключаем только при наличии
# файла tests/<имя>_test.gd, иначе прогон падал бы на отсутствующем скрипте.
for extra in link_hud link_value poison_link resale upgrade_preview upgrade_preview_hud child_wave root_bend map_picker map_flow fork_continuity status_bar battle_routes road_texture scenery_fit shop_icons; do
  if [[ -f "tests/${extra}_test.gd" ]]; then suites+=("$extra"); fi
done
for suite in "${suites[@]}"; do
  printf '\n=== %s ===\n' "$suite"
  run_once() { "$godot" --headless --path . --script "tests/${suite}_test.gd" 2>&1; }
  rc=0
  output=$(run_once) || rc=$?
  # A concurrent Godot run can leave a half-written script cache; the symptom is a
  # broken GDScript ("Nonexistent function 'new' in base 'GDScript'"). Retry once.
  if [[ "$output" == *"Nonexistent function 'new' in base 'GDScript'"* ]]; then
    printf '  (script cache race detected, retrying %s)\n' "$suite"
    rc=0
    output=$(run_once) || rc=$?
  fi
  printf '%s\n' "$output"
  if (( rc != 0 )); then exit "$rc"; fi
  if [[ "$output" == *'SCRIPT ERROR:'* || "$output" == *'ERROR:'* ]]; then
    exit 1
  fi
  if [[ "$output" == *'failed'* && "$output" != *'0 failed'* ]]; then
    exit 1
  fi
done

# S3 · кампания: кривая 11–50 и честный проход 50 волн.
# campaign_run ОБЯЗАН идти с --require-win: без флага прогон только измеряет и
# никогда не падает, поэтому забытый флаг = зелёный набор при непройденной кампании.
for s3 in campaign_curve campaign_run; do
  [[ -f "tests/${s3}_test.gd" ]] || continue
  printf '\n=== %s (S3) ===\n' "$s3"
  s3_args=()
  if [[ "$s3" == "campaign_run" ]]; then s3_args=(-- --require-win); fi
  rc=0
  output=$("$godot" --headless --path . --script "tests/${s3}_test.gd" "${s3_args[@]+"${s3_args[@]}"}" 2>&1) || rc=$?
  printf '%s\n' "$output"
  if (( rc != 0 )); then exit "$rc"; fi
  if [[ "$output" == *'SCRIPT ERROR:'* || "$output" == *'ERROR:'* ]]; then exit 1; fi
  if [[ "$output" == *'FAIL:'* ]]; then exit 1; fi
done
