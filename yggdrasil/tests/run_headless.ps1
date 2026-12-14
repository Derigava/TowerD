# Windows runner for the headless suites (mirror of tests/run_headless.sh).
# Run from any directory:  pwsh -File tests/run_headless.ps1  [suite ...]
# Set GODOT to override the engine executable. Extra suites can be passed on the
# command line; with no arguments every suite in $ALL runs in order.
param([string[]]$Suite)
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$godot = if ($env:GODOT) { $env:GODOT } else { ".\Godot_v4.7.2-stable_win64_console.exe" }
$ALL = @(
  "sim", "boot", "m1_compat", "m1_1_auto_link", "m1_1_integration", "m1_1_upgrade",
  "m2_board", "m2_chaos", "m2_effects", "m2_hud", "m2_integration",
  "m3_save", "m3_hud", "m3_stress", "m4_hud", "m5_acceptance",
  "hotfix_gameplay", "hotfix_hud", "upgrade_hud", "portal_status",
  "m6_combat", "m6_audio", "m6_l10n", "m6_qa", "m6_mode", "m6_record", "m6_menu", "m6_onboarding", "m6_vfx", "m6_assets",
  "expedition_model", "expedition_bag", "expedition_sim", "expedition_supplies", "expedition_mirror", "expedition_game", "expedition_ui", "expedition_route"
)
$list = if ($Suite.Count -gt 0) { $Suite } else { $ALL }
# Suites that exist today; the m6_* names are added as they land, so a partial
# tree still runs everything that is present.
$list = $list | Where-Object { Test-Path (Join-Path "tests" ($_ + "_test.gd")) }
$log = Join-Path (Get-Location) "tests_headless.log"
if (Test-Path $log) { Remove-Item $log }
$bad = @()
foreach ($s in $list) {
  Write-Host ""
  Write-Host "=== $s ==="
  # run_once: capture into a UTF-8 file (the engine console is noisy on stderr,
  # and a Windows sandbox may block piped stdio of a child process).
  $tmp = Join-Path $env:TEMP "ygg_headless_$s.txt"
  $out = ""
  for ($try = 0; $try -lt 2; $try++) {
    & cmd /c "`"$godot`" --headless --path . --script tests/${s}_test.gd > `"$tmp`" 2>&1"
    $code = $LASTEXITCODE
    $out = (Get-Content -Raw $tmp) -replace "^\uFEFF", ""
    $out = $out -replace "Godot Engine v[^\r\n]*\r?\n", ""
    $out = ($out -split "\r?\n" | Where-Object { $_ -notmatch "root certificate store|at: get_system_ca_certificates|^\s*$" }) -join "`n"
    # A concurrent engine run can leave a half-written script cache; retry once.
    if ($out -notmatch "Nonexistent function 'new' in base 'GDScript'") { break }
    Write-Host "  (script cache race detected, retrying $s)"
  }
  Write-Host $out.Trim()
  Add-Content -Path $log -Value "=== $s (exit $code) ===`n$out"
  # A suite reports "PASS: …" when it has no counters, and "N passed, 0 failed"
  # when it does; only a NON-zero failed count or a script/parse error is a real
  # failure (the bare word "failed" also appears inside passing messages).
  $failedCount = -1
  if ($out -match "(\d+)\s+failed") { $failedCount = [int]$Matches[1] }
  if ($code -ne 0) { $bad += "$s (exit $code)" }
  elseif ($out -match "SCRIPT ERROR:|Parse Error") { $bad += "$s (script error)" }
  elseif ($failedCount -gt 0) { $bad += "$s ($failedCount failed)" }
  elseif ($failedCount -lt 0 -and $out -notmatch "PASS:") { $bad += "$s (no verdict)" }
}
Write-Host ""
if ($bad.Count -gt 0) {
  Write-Host ("HEADLESS FAILED: " + ($bad -join ", "))
  exit 1
}
Write-Host "HEADLESS OK: $($list.Count) suites"
exit 0
