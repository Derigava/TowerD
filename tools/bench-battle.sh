#!/usr/bin/env bash
# Сборка Linux-стенда «Пять залпов» и три последовательных запуска.
# Требования и методика: docs/planning/optimization-150fps.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SCENARIO="$ROOT/yggdrasil/tests/perf/five_combos.json"
OUT_DIR="$ROOT/dist/bench"
RUNS=3
LABEL="${BENCH_REVISION:-$(git rev-parse --short HEAD 2>/dev/null || echo local)}"
BASELINE=""
NO_EXPORT=0
SELF_TEST=0
ALLOW_PARALLEL=0
USER_EXTRA=()

usage() {
    cat <<'USAGE'
Использование: tools/bench-battle.sh [опции]
  --out-dir=DIR       каталог результатов (по умолчанию dist/bench)
  --runs=N            число последовательных запусков (по умолчанию 3)
  --label=NAME        метка ревизии в отчёте (по умолчанию git HEAD)
  --baseline=FILE     сырой JSON исходной ревизии для сравнения
  --scenario=FILE     сценарий (по умолчанию tests/perf/five_combos.json)
  --no-export         не пересобирать LinuxBench, использовать готовый бинарь
  --self-test         проверить, что стенд отклоняет заданные поломки
  --allow-parallel    не отказывать при наличии других процессов Godot
  --                  дополнительные аргументы пользователя стенду
USAGE
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --out-dir=*) OUT_DIR="${1#*=}" ;;
        --out-dir) shift; OUT_DIR="${1:-}" ;;
        --runs=*) RUNS="${1#*=}" ;;
        --runs) shift; RUNS="${1:-}" ;;
        --label=*) LABEL="${1#*=}" ;;
        --label) shift; LABEL="${1:-}" ;;
        --baseline=*) BASELINE="${1#*=}" ;;
        --baseline) shift; BASELINE="${1:-}" ;;
        --scenario=*) SCENARIO="${1#*=}" ;;
        --scenario) shift; SCENARIO="${1:-}" ;;
        --no-export) NO_EXPORT=1 ;;
        --self-test) SELF_TEST=1 ;;
        --allow-parallel) ALLOW_PARALLEL=1 ;;
        --help|-h) usage; exit 0 ;;
        --) shift; USER_EXTRA+=("$@"); break ;;
        *) echo "bench-battle: неизвестный аргумент $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

mkdir -p "$OUT_DIR"
BIN="$OUT_DIR/YggdrasilBench.x86_64"
SCENARIO_ABS="$(python3 - <<PY
import os
print(os.path.abspath("$SCENARIO"))
PY
)"
[[ -f "$SCENARIO_ABS" ]] || { echo "bench-battle: нет сценария $SCENARIO_ABS" >&2; exit 2; }
command -v python3 >/dev/null || { echo "bench-battle: нужен python3" >&2; exit 2; }

# ---- проверка окружения ----------------------------------------------------
if [[ -z "${DISPLAY:-}" ]]; then
    echo "bench-battle: DISPLAY не задан; нужен реальный графический сеанс" >&2
    exit 2
fi
if ! command -v xdpyinfo >/dev/null 2>&1 && ! command -v xrandr >/dev/null 2>&1; then
    echo "bench-battle: нужен xdpyinfo или xrandr для проверки дисплея" >&2
    exit 2
fi
if command -v xdpyinfo >/dev/null 2>&1; then
    xdpyinfo -display "$DISPLAY" >/dev/null 2>&1 || {
        echo "bench-battle: дисплей $DISPLAY недоступен" >&2; exit 2; }
fi
if [[ "$SELF_TEST" -eq 0 && "$ALLOW_PARALLEL" -eq 0 ]]; then
    others="$(pgrep -af 'YggdrasilBench\.x86_64|Yggdrasil\.x86_64|Godot_v4\.8' 2>/dev/null | grep -v "$$" || true)"
    if [[ -n "$others" ]]; then
        echo "bench-battle: обнаружены параллельные процессы Godot/игры:" >&2
        echo "$others" >&2
        echo "Остановите их или передайте --allow-parallel." >&2
        exit 2
    fi
fi
TEMPLATE="$ROOT/tools/.cache/templates/linux_release.x86_64"
if [[ "$NO_EXPORT" -eq 0 ]]; then
    [[ -f "$TEMPLATE" ]] || { echo "bench-battle: нет шаблона экспорта $TEMPLATE" >&2; exit 2; }
    [[ -x "$TEMPLATE" ]] || chmod +x "$TEMPLATE" 2>/dev/null || true
fi

GODOT_VERSION="$("$ROOT/tools/godot.sh" --version 2>/dev/null | head -n1 || true)"
GPU="$(nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>/dev/null | head -n1 || true)"
if [[ -z "$GPU" ]] && command -v glxinfo >/dev/null 2>&1; then
    GPU="$(glxinfo -B 2>/dev/null | grep -E 'OpenGL renderer|OpenGL version' | tr '\n' ' ' || true)"
fi
CPU="$(lscpu 2>/dev/null | awk -F: '/Model name/{gsub(/^[ \t]+/,"",$2); print $2; exit}' || true)"
CORES="$(nproc 2>/dev/null || true)"
KERNEL="$(uname -srm 2>/dev/null || true)"
DISTRO="$( (grep -E '^PRETTY_NAME=' /etc/os-release 2>/dev/null || true) | cut -d= -f2- | tr -d '"' )"
REFRESH="$(xrandr --current 2>/dev/null | awk '/ connected/{dev=$1} /\*/{if(dev!=""){print dev" "$2" "$3; exit}}' || true)"
ROOT_REFRESH="$(xrandr --current 2>/dev/null | awk '/ connected/{dev=$1} /\*/{if(dev!=""){print $1; exit}}' || true)"
SCENARIO_SHA="$(sha256sum "$SCENARIO_ABS" | awk '{print $1}')"
GIT_STATUS="$(git status --porcelain 2>/dev/null | head -n 5 | tr '\n' ';' || true)"
GIT_HEAD="$(git rev-parse HEAD 2>/dev/null || echo unknown)"

python3 - "$OUT_DIR/meta.json" <<PY
import json, sys, datetime, platform, os
meta = {
    "generated_utc": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat(),
    "label": "$LABEL",
    "git_head": "$GIT_HEAD",
    "git_status_dirty_head": "$GIT_STATUS",
    "godot_version": "$GODOT_VERSION",
    "os": "$DISTRO",
    "kernel": "$KERNEL",
    "cpu": "$CPU",
    "cores": "$CORES",
    "gpu": "$GPU",
    "display": os.environ.get("DISPLAY", ""),
    "xrandr_connected_refresh": "$ROOT_REFRESH",
    "scenario": "$SCENARIO_ABS",
    "scenario_sha256": "$SCENARIO_SHA",
    "runs_requested": int("$RUNS"),
    "self_test": bool(int("$SELF_TEST")),
    "note": "VSync and FPS limiter disabled on the stand; X11 display driver; temp profile/saves per run.",
}
open(sys.argv[1], "w", encoding="utf-8").write(json.dumps(meta, ensure_ascii=False, indent=2) + "\n")
PY

echo "bench-battle: $LABEL · $GODOT_VERSION · $CPU · $GPU"
echo "bench-battle: дисплей $DISPLAY ($REFRESH); вывод в $OUT_DIR"

# ---- сборка стенда ---------------------------------------------------------
if [[ "$NO_EXPORT" -eq 0 ]]; then
    TMP_PROFILE="$(mktemp -d "${TMPDIR:-/tmp}/ygg-bench-export.XXXXXX")"
    trap 'rm -rf "$TMP_PROFILE"' EXIT
    echo "bench-battle: импорт и экспорт LinuxBench..."
    XDG_DATA_HOME="$TMP_PROFILE" XDG_CONFIG_HOME="$TMP_PROFILE/config" \
        "$ROOT/tools/godot.sh" --headless --path "$ROOT/yggdrasil" --import \
        >"$OUT_DIR/export-import.log" 2>&1
    if grep -Eq 'ERROR:|SCRIPT ERROR:' "$OUT_DIR/export-import.log"; then
        echo "bench-battle: ошибка импорта, см. $OUT_DIR/export-import.log" >&2
        exit 2
    fi
    XDG_DATA_HOME="$TMP_PROFILE" XDG_CONFIG_HOME="$TMP_PROFILE/config" \
        "$ROOT/tools/godot.sh" --headless --path "$ROOT/yggdrasil" \
        --export-release "LinuxBench" "$BIN" \
        >"$OUT_DIR/export.log" 2>&1
    if grep -Eq 'ERROR:|SCRIPT ERROR:' "$OUT_DIR/export.log"; then
        echo "bench-battle: ошибка экспорта, см. $OUT_DIR/export.log" >&2
        exit 2
    fi
    rm -rf "$TMP_PROFILE"
    trap - EXIT
fi
[[ -x "$BIN" ]] || { echo "bench-battle: нет исполняемого файла $BIN" >&2; exit 2; }

run_bench_once() {
    local run_index="$1" out_file="$2" log_file="$3"
    shift 3
    local profile
    profile="$(mktemp -d "${TMPDIR:-/tmp}/ygg-bench-profile.${run_index}.XXXXXX")"
    local rc=0
    env -u WAYLAND_DISPLAY \
        DISPLAY="${DISPLAY:-:0}" \
        XDG_DATA_HOME="$profile" \
        XDG_CONFIG_HOME="$profile/config" \
        __GL_SYNC_TO_VBLANK=0 \
        vblank_mode=0 \
        timeout 300 "$BIN" \
            --windowed --resolution 1920x1080 --position 0,0 \
            --display-driver x11 --disable-vsync \
            -- --battle-benchmark \
               --scenario="$SCENARIO_ABS" \
               --out="$out_file" \
               --run="$run_index" \
               --revision="$LABEL" \
               "$@" >"$log_file" 2>&1 || rc=$?
    rm -rf "$profile"
    return "$rc"
}

if [[ "$SELF_TEST" -eq 1 ]]; then
    echo "bench-battle: самопроверка отклонения поломок..."
    ST_FAIL=0
    ST_DIR="$OUT_DIR/selftest"
    mkdir -p "$ST_DIR"
    expect_invalid() {
        local fault="$1" erc eout elog reasons
        eout="$ST_DIR/${fault}.json"
        elog="$ST_DIR/${fault}.log"
        set +e
        run_bench_once 1 "$eout" "$elog" --selftest --warmup-seconds=0 --windows=1 --window-ticks=20 --fault="$fault"
        erc=$?
        set -e
        reasons="$(python3 - "$eout" <<'PY' 2>/dev/null || true
import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8"))
    print(" | ".join(d.get("invalid_reasons",[])[:6]))
except Exception:
    pass
PY
)"
        echo "  fault=$fault rc=$erc invalid=$reasons"
        if [[ "$erc" -eq 0 || -z "$reasons" ]]; then
            echo "  FAIL: стенд не отклонил $fault" >&2
            ST_FAIL=1
        fi
    }
    expect_invalid disabled_recipe
    expect_invalid enemy_39
    expect_invalid hide_board

    # Задержки: стенд остаётся валидным по методике, но отчёт обязан отклонить
    # частоту/пороги плавности.
    dout="$ST_DIR/delays.json"
    dlog="$ST_DIR/delays.log"
    set +e
    run_bench_once 1 "$dout" "$dlog" --selftest --warmup-seconds=0 --windows=1 --window-ticks=90 --fault=delays
    drc=$?
    set -e
    echo "  fault=delays bench_rc=$drc"
    if [[ "$drc" -ne 0 ]]; then
        echo "  FAIL: задержки не должны нарушать методическую валидность стенда" >&2
        ST_FAIL=1
    fi
    set +e
    report_out="$(python3 "$ROOT/tools/report_battle.py" "$dout" --allow-selftest --runs-expected 1 2>&1)"
    rrc=$?
    set -e
    echo "$report_out" | sed 's/^/    /'
    if [[ "$rrc" -eq 0 ]]; then
        echo "  FAIL: отчёт принял серию искусственных задержек" >&2
        ST_FAIL=1
    fi
    # Эталонная нагрузка без поломок должна быть валидной на коротком окне.
    okout="$ST_DIR/ok.json"
    oklog="$ST_DIR/ok.log"
    set +e
    run_bench_once 1 "$okout" "$oklog" --selftest --warmup-seconds=0 --windows=1 --window-ticks=20
    okrc=$?
    set -e
    echo "  fault=none bench_rc=$okrc"
    if [[ "$okrc" -ne 0 ]]; then
        echo "  FAIL: исправный короткий прогон отклонён" >&2
        ST_FAIL=1
    fi
    if [[ "$ST_FAIL" -eq 0 ]]; then
        echo "bench-battle: SELF-TEST PASS"
        exit 0
    else
        echo "bench-battle: SELF-TEST FAIL" >&2
        exit 1
    fi
fi

# ---- основные последовательные запуски ------------------------------------
RAW_FILES=()
for ((i = 1; i <= RUNS; i++)); do
    out="$OUT_DIR/${LABEL}_run${i}.json"
    log="$OUT_DIR/${LABEL}_run${i}.log"
    echo "bench-battle: запуск $i/$RUNS..."
    set +e
    run_bench_once "$i" "$out" "$log" "${USER_EXTRA[@]+"${USER_EXTRA[@]}"}"
    rc=$?
    set -e
    if [[ "$rc" -ne 0 ]]; then
        echo "bench-battle: запуск $i завершился с кодом $rc (см. $log и $out)" >&2
        tail -n 20 "$log" >&2 || true
        exit "$rc"
    fi
    RAW_FILES+=("$out")
done

report_args=("${RAW_FILES[@]}" --out-md "$OUT_DIR/report.md" --out-json "$OUT_DIR/summary.json")
if [[ -n "$BASELINE" ]]; then
    report_args+=(--baseline "$BASELINE")
fi
set +e
python3 "$ROOT/tools/report_battle.py" "${report_args[@]}"
rc=$?
set -e
exit "$rc"
