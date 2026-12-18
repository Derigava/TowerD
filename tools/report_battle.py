#!/usr/bin/env python3
"""Разбор сырых кадров стенда «Пять залпов» (docs/planning/optimization-150fps.md).

Использование:
  tools/report_battle.py raw1.json raw2.json raw3.json [--baseline base.json]
      [--out-md docs/planning/optimization-results.md] [--out-json summary.json]
      [--runs-expected 3] [--allow-selftest]

Код возврата 0 — все условия приёмки выполнены, 1 — нет, 2 — ошибка входа.
"""
from __future__ import annotations

import argparse
import datetime as _dt
import json
import math
import sys
from fractions import Fraction
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Tuple


def _fraction(value: Any) -> Fraction:
    if isinstance(value, Fraction):
        return value
    if isinstance(value, int):
        return Fraction(value)
    if isinstance(value, float):
        if not math.isfinite(value):
            return Fraction(0)
        return Fraction(str(value))
    return Fraction(str(value))


def _fps(intervals_us: List[int]) -> Fraction:
    total = sum(intervals_us)
    if total <= 0:
        return Fraction(0)
    return Fraction(len(intervals_us) * 1_000_000, total)


def _percentile_us(sorted_us: List[int], numerator: int, denominator: int) -> int:
    """Элемент с номером ceil(p * N) при нумерации от единицы."""
    n = len(sorted_us)
    if n == 0:
        return 0
    rank = (numerator * n + denominator - 1) // denominator  # 1-based ceil
    rank = max(1, min(n, rank))
    return sorted_us[rank - 1]


def _ms(us: float) -> str:
    return f"{us / 1000.0:.3f}"


def _load(path: Path) -> Dict[str, Any]:
    with path.open("r", encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise ValueError(f"{path}: ожидался JSON-объект")
    return data


def _max_draw(data: Dict[str, Any]) -> int:
    return max((int(f.get("draws", 0)) for f in data.get("frames", [])), default=0)


def _max_buf(data: Dict[str, Any]) -> Tuple[int, int]:
    frames = data.get("frames", [])
    if not frames:
        return (0, 0)
    f = frames[0]
    return (int(f.get("bw", 0)), int(f.get("bh", 0)))


def _recipe_codes(data: Dict[str, Any]) -> List[str]:
    exp = data.get("load_expectation", {})
    recipes = exp.get("recipes", [])
    return [str(r.get("code", "")) for r in recipes]


def _frame_recipes(frame: Dict[str, Any]) -> List[str]:
    raw = str(frame.get("recipes", ""))
    if not raw:
        return []
    return [x for x in raw.split(",") if x]


def _analyze_run(path: Path, data: Dict[str, Any], allow_selftest: bool) -> Dict[str, Any]:
    problems: List[str] = []
    notes: List[str] = []
    if not data.get("valid", False):
        reasons = data.get("invalid_reasons") or ["valid=false"]
        problems.append("стенд пометил запуск недействительным: " + "; ".join(str(x) for x in reasons[:8]))

    env = data.get("environment", {})
    if env.get("display_server") == "headless":
        problems.append("запуск был headless")
    if not env.get("window_visible", False) or int(env.get("window_mode", 0)) == 4:
        problems.append("окно скрыто или свёрнуто")
    if env.get("window_size") != [1920, 1080]:
        problems.append(f"размер окна {env.get('window_size')} != 1920x1080")
    if env.get("render_buffer") != [1920, 1080]:
        problems.append(f"буфер рендера {env.get('render_buffer')} != 1920x1080")
    if env.get("ui_viewport") != [1152.0, 648.0]:
        problems.append(f"область интерфейса {env.get('ui_viewport')} != 1152x648")
    if not env.get("vsync_disabled", False):
        problems.append("VSync не отключён")
    if int(env.get("max_fps", -1)) != 0:
        problems.append("активен ограничитель FPS")
    if bool(env.get("low_processor_usage_mode", False)):
        problems.append("включён режим энергосбережения")
    settings = data.get("settings", {})
    if int(settings.get("effects_level", -1)) != 2 or not settings.get("shot_effects", False) or settings.get("reduced_effects", True):
        problems.append("включён не полный режим графики/эффектов")
    if settings.get("view_zoom") != 1.0 or settings.get("view_pan") != [0.0, 0.0]:
        problems.append("камера не в штатном положении (zoom/pan)")
    if env.get("audio_driver") == "Dummy":
        notes.append("звуковой драйвер Dummy (в профиле запуска нет звукового устройства)")
    if float(settings.get("audio_master", 0.0)) <= 0.0:
        problems.append("звук выключен настройкой громкости")

    acc = data.get("acceptance", {}) or {}
    budget_fps = _fraction(acc.get("budget_fps", 150))
    p95_limit_us = _fraction(acc.get("p95_ms", 1000.0 / 150.0)) * 1000
    p99_limit_us = _fraction(acc.get("p99_ms", 10.0)) * 1000
    long_limit_us = _fraction(acc.get("long_frame_ms", 16.67)) * 1000
    expected_windows = int(acc.get("windows", 20))
    window_ticks = int(acc.get("window_ticks", 90))
    warmup_required = _fraction(acc.get("warmup_seconds", 15.0))

    warmup = data.get("warmup", {}) or {}
    if not allow_selftest:
        if _fraction(warmup.get("seconds", 0)) < warmup_required:
            problems.append(f"прогрев {warmup.get('seconds')} с < {float(warmup_required):g} с")
        if int(warmup.get("cycles_ok", 0)) != int(warmup.get("cycles", 0)) or int(warmup.get("cycles", 0)) <= 0:
            problems.append("прогрев прошёл не на полной нагрузке")

    frames: List[Dict[str, Any]] = data.get("frames", []) or []
    if not frames:
        problems.append("нет зачётных кадров")

    # ---- проверка нагрузки на каждом кадре --------------------------------
    expected_enemies = int(data.get("load_expectation", {}).get("enemies", 0))
    expected_codes = sorted(_recipe_codes(data))
    min_alive = min_visible = None
    min_recipes = None
    load_bad = 0
    load_examples: List[str] = []
    for f in frames:
        alive = int(f.get("alive", -1))
        visible = int(f.get("visible", -1))
        min_alive = alive if min_alive is None else min(min_alive, alive)
        min_visible = visible if min_visible is None else min(min_visible, visible)
        codes = sorted(_frame_recipes(f))
        min_recipes = len(codes) if min_recipes is None else min(min_recipes, len(codes))
        if alive != expected_enemies or visible != expected_enemies or codes != expected_codes:
            load_bad += 1
            if len(load_examples) < 4:
                load_examples.append(
                    f"окно {f.get('w')} кадр {f.get('n')}: живых {alive}, видимых {visible}, "
                    f"рецепты [{','.join(codes)}], шагов {f.get('steps')}"
                )
    if load_bad:
        problems.append(f"нарушение нагрузки на {load_bad} кадр(ах): " + "; ".join(load_examples))

    # ---- окна / интервалы --------------------------------------------------
    by_window: Dict[int, List[Dict[str, Any]]] = {}
    for f in frames:
        w = int(f.get("w", -1))
        by_window.setdefault(w, []).append(f)
    for w in by_window:
        by_window[w].sort(key=lambda x: int(x.get("n", 0)))
    windows_meta = {int(w.get("index", -1)): w for w in (data.get("windows", []) or [])}
    all_intervals: List[int] = []
    window_stats: List[Dict[str, Any]] = []
    for idx in range(expected_windows):
        wframes = by_window.get(idx, [])
        wmeta = windows_meta.get(idx)
        if wmeta is None:
            problems.append(f"нет данных окна {idx + 1}")
            continue
        for issue in wmeta.get("issues", []) or []:
            if str(issue) not in problems:
                problems.append(str(issue))
        if not wframes:
            problems.append(f"окно {idx + 1} без кадров")
            continue
        intervals = [int(f.get("us", 0)) for f in wframes]
        if any(x <= 0 for x in intervals):
            problems.append(f"окно {idx + 1}: некорректный интервал кадра")
        ticks = int(wmeta.get("ticks", 0))
        if ticks < window_ticks:
            problems.append(f"окно {idx + 1}: тактов {ticks} < {window_ticks}")
        if ticks > window_ticks + 2:
            problems.append(f"окно {idx + 1}: тактов {ticks} (допуск границы кадра превышен)")
        wall = float(wmeta.get("wall_seconds", 0.0))
        if abs(wall - window_ticks / 60.0) > 0.08:
            problems.append(f"окно {idx + 1}: длительность {wall:.3f} с вместо {window_ticks / 60.0:.3f} с")
        fps = _fps(intervals)
        if fps < budget_fps:
            problems.append(
                f"окно {idx + 1} ({idx + 1}/{expected_windows}): {float(fps):.2f} FPS < {float(budget_fps):g}"
            )
        window_stats.append(
            {
                "window": idx,
                "frames": len(intervals),
                "fps": float(fps),
                "wall_seconds": wall,
                "ticks": ticks,
                "max_us": max(intervals),
            }
        )
        all_intervals.extend(intervals)
    extra_windows = sorted(set(by_window) - set(range(expected_windows)))
    if extra_windows:
        problems.append(f"лишние окна в сырых кадрах: {extra_windows[:5]}")

    n = len(all_intervals)
    if n == 0:
        metrics = {
            "frames": 0,
            "fps": 0.0,
            "p50_ms": 0.0,
            "p95_ms": 0.0,
            "p99_ms": 0.0,
            "max_ms": 0.0,
            "long_frames": 0,
            "over_budget_share": 0.0,
            "worst_window_fps": 0.0,
            "windows": window_stats,
            "min_alive": min_alive or 0,
            "min_visible": min_visible or 0,
            "min_recipes": min_recipes or 0,
            "load_violations": load_bad,
        }
        long_frames: List[Dict[str, Any]] = []
    else:
        sorted_us = sorted(all_intervals)
        p50 = _percentile_us(sorted_us, 50, 100)
        p95 = _percentile_us(sorted_us, 95, 100)
        p99 = _percentile_us(sorted_us, 99, 100)
        maximum = sorted_us[-1]
        fps = _fps(all_intervals)
        if fps < budget_fps:
            problems.append(f"общий FPS {float(fps):.2f} < {float(budget_fps):g}")
        if _fraction(p95) > p95_limit_us:
            problems.append(f"p95 {_ms(p95)} мс > {float(p95_limit_us)/1000:.3f} мс")
        if _fraction(p99) > p99_limit_us:
            problems.append(f"p99 {_ms(p99)} мс > {float(p99_limit_us)/1000:.3f} мс")
        over_budget = sum(1 for u in sorted_us if _fraction(u) > p95_limit_us)
        worst_window = min((w["fps"] for w in window_stats), default=0.0)
        long_frames = []
        for f in frames:
            if _fraction(int(f.get("us", 0))) > long_limit_us:
                long_frames.append(
                    {
                        "window": int(f.get("w", -1)) + 1,
                        "frame": int(f.get("n", -1)),
                        "tick": int(f.get("tick", -1)),
                        "steps": int(f.get("steps", 0)),
                        "us": int(f.get("us", 0)),
                        "alive": int(f.get("alive", 0)),
                        "recipes": str(f.get("recipes", "")),
                        "zones": int(f.get("zones", 0)),
                        "shots": int(f.get("shots", 0)),
                        "effects": int(f.get("effects", 0)),
                        "draws": int(f.get("draws", 0)),
                    }
                )
        metrics = {
            "frames": n,
            "fps": float(fps),
            "p50_ms": p50 / 1000.0,
            "p95_ms": p95 / 1000.0,
            "p99_ms": p99 / 1000.0,
            "max_ms": maximum / 1000.0,
            "long_frames": len(long_frames),
            "over_budget_share": over_budget / n,
            "worst_window_fps": worst_window,
            "windows": window_stats,
            "min_alive": min_alive if min_alive is not None else 0,
            "min_visible": min_visible if min_visible is not None else 0,
            "min_recipes": min_recipes if min_recipes is not None else 0,
            "load_violations": load_bad,
        }

    # ---- контрольные суммы боя --------------------------------------------
    ck = data.get("checksums", {}) or {}
    start_list = ck.get("start", []) or []
    end_list = ck.get("end", []) or []
    start_hash = start_list[0] if start_list else ""
    end_hash = end_list[0] if end_list else ""
    if not ck.get("start_consistent", False) or len(set(start_list)) != 1 or not start_hash:
        problems.append("начальная контрольная сумма боя нестабильна между окнами")
    if not ck.get("end_consistent", False) or len(set(end_list)) != 1 or not end_hash:
        problems.append("конечная контрольная сумма боя нестабильна между окнами")
    probe = data.get("battle_probe", {}) or {}
    if probe:
        if int(probe.get("enemies_after", 0)) != expected_enemies:
            problems.append(f"в конце залпа живых {probe.get('enemies_after')} != {expected_enemies}")
        if float(probe.get("damage", 0.0)) <= 0.0:
            problems.append("за окно не нанесён урон")
        if int(probe.get("moved_enemies", 0)) <= 0:
            problems.append("враги не двигались")
        if int(probe.get("status_count_after", 0)) <= 0:
            problems.append("состояния на врагах не изменились")
    if data.get("fault"):
        problems.append(f"диагностическая поломка: {data.get('fault')}")

    return {
        "path": str(path),
        "run": int(data.get("run", 0)),
        "revision": str(data.get("revision", "")),
        "valid": bool(data.get("valid", False)),
        "scenario_sha256": data.get("scenario_sha256", ""),
        "metrics": metrics,
        "long_frames": long_frames if n else [],
        "checksums": {"start": start_hash, "end": end_hash},
        "battle_probe": probe,
        "environment": env,
        "settings": settings,
        "problems": problems,
        "notes": notes,
        "max_draws": _max_draw(data),
        "buffer": list(_max_buf(data)),
        "ok": len(problems) == 0,
    }


def _write_markdown(
    runs: List[Dict[str, Any]],
    baseline: Optional[Dict[str, Any]],
    summary: Dict[str, Any],
) -> str:
    lines: List[str] = []
    lines.append("# Иггдрасиль. Результаты стенда «Пять залпов»")
    lines.append("")
    lines.append(f"Отчёт сформирован: {summary['generated_utc']}.")
    lines.append("")
    lines.append("Сценарий: `fork`, бесконечный режим, ×1, 40 противников (20 на ветвь: "
                 "16 обычных, 2 регенератора, 2 проводника), пять независимых групп "
                 "`RG`, `FIY`, `SDP`, `TC`, `BB`, эпохи «Пепельный век» и «Вечная мерзлота».")
    lines.append("")
    if runs:
        env = runs[0]["environment"]
        lines.append("## Окружение")
        lines.append("")
        lines.append("| Параметр | Значение |")
        lines.append("| --- | --- |")
        lines.append(f"| Godot | {env.get('godot', '')} |")
        lines.append(f"| ОС | {env.get('os', '')} {env.get('os_version', '')} |")
        lines.append(f"| Процессор | {env.get('processor', '')} ({env.get('cores', '')} потоков) |")
        lines.append(f"| Видеокарта | {env.get('gpu', '')} · {env.get('gpu_api', '')} |")
        lines.append(f"| Драйвер звука | {env.get('audio_driver', '')} |")
        lines.append(f"| Дисплей | {env.get('display_server', '')}, {env.get('screen_size', '')}, "
                     f"{env.get('screen_refresh_hz', '')} Гц |")
        lines.append(f"| Окно / буфер | {env.get('window_size', '')} / {env.get('render_buffer', '')} |")
        lines.append(f"| Интерфейс | {env.get('ui_viewport', '')} (canvas_items, stretch={env.get('stretch_mode', '')}) |")
        lines.append(f"| VSync / лимит | {env.get('vsync_mode', '')} / max_fps={env.get('max_fps', '')} |")
        lines.append(f"| Сценарий SHA-256 | `{runs[0].get('scenario_sha256', '')}` |")
        lines.append("")

    lines.append("## Итог по условиям приёмки")
    lines.append("")
    lines.append("| Ревизия и запуск | Враги / комбо, минимум | FPS | Худший залп, FPS | p95, мс | p99, мс | Кадры > 16,67 мс | Бой совпал | Решение |")
    lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    checksum_ref = runs[0]["checksums"] if runs else {"start": "", "end": ""}
    for r in runs:
        m = r["metrics"]
        label = (r["revision"] or "—") + f", {r['run']}"
        match = (r["checksums"]["start"] == checksum_ref["start"]
                 and r["checksums"]["end"] == checksum_ref["end"])
        decision = "Принято" if r["ok"] else "Отклонено: " + "; ".join(r["problems"][:2])
        lines.append(
            f"| {label} | {m['min_alive']} / {m['min_recipes']} | {m['fps']:.2f} | "
            f"{m['worst_window_fps']:.2f} | {m['p95_ms']:.3f} | {m['p99_ms']:.3f} | "
            f"{m['long_frames']} | {'да' if match else 'нет'} | {decision} |"
        )
    lines.append("")
    lines.append(f"**Общее решение: {'ПРИНЯТО' if summary['passed'] else 'НЕ ПРИНЯТО'}.**")
    if summary.get("reasons"):
        lines.append("")
        lines.append("Причины:")
        for reason in summary["reasons"]:
            lines.append(f"- {reason}")
    lines.append("")

    lines.append("## Подробности по запускам")
    lines.append("")
    for r in runs:
        m = r["metrics"]
        lines.append(f"### {r['revision'] or '—'}, запуск {r['run']} — "
                     f"{'принят' if r['ok'] else 'отклонён'}")
        lines.append("")
        lines.append(f"- Кадров: {m['frames']}, FPS: {m['fps']:.2f}, "
                     f"p50/p95/p99: {m['p50_ms']:.3f}/{m['p95_ms']:.3f}/{m['p99_ms']:.3f} мс, "
                     f"максимум: {m['max_ms']:.3f} мс, максимум вызовов отрисовки: {r['max_draws']}.")
        lines.append(f"- Худший залп: {m['worst_window_fps']:.2f} FPS; доля кадров выше бюджета: "
                     f"{m['over_budget_share'] * 100:.2f}%.")
        lines.append(f"- Минимум нагрузки: живых {m['min_alive']}, видимых {m['min_visible']}, "
                     f"рецептов {m['min_recipes']}; нарушений нагрузки: {m['load_violations']}.")
        lines.append(f"- Контрольные суммы боя: начало `{r['checksums']['start']}`, "
                     f"конец `{r['checksums']['end']}`.")
        probe = r.get("battle_probe", {})
        if probe:
            lines.append(
                f"- Проба боя за 90 тактов: урон {probe.get('damage', 0):.1f}, "
                f"сдвинулось врагов {probe.get('moved_enemies', 0)}, "
                f"состояний {probe.get('status_count_after', 0)}, "
                f"ступень симуляции {probe.get('sim_step_avg_us', 0):.1f} мкс/такт."
            )
        for note in r.get("notes", []):
            lines.append(f"- Примечание: {note}")
        if r["metrics"]["windows"]:
            lines.append("- Залпы, FPS: " + ", ".join(
                f"{w['window'] + 1}:{w['fps']:.1f}" for w in r["metrics"]["windows"]
            ) + ".")
        if r["problems"]:
            lines.append("- Нарушения:")
            for p in r["problems"]:
                lines.append(f"  - {p}")
        lines.append("")

    lines.append("## Кадры дольше 16,67 мс")
    lines.append("")
    any_long = False
    for r in runs:
        if not r["long_frames"]:
            continue
        any_long = True
        lines.append(f"### {r['revision'] or '—'}, запуск {r['run']} ({len(r['long_frames'])} кадров)")
        lines.append("")
        lines.append("| Окно | Кадр | Такт | Шагов | мс | Живых | Рецепты | Зоны | Снаряды | Эффекты | Draw calls |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
        for lf in r["long_frames"][:400]:
            lines.append(
                f"| {lf['window']} | {lf['frame']} | {lf['tick']} | {lf['steps']} | "
                f"{lf['us'] / 1000.0:.3f} | {lf['alive']} | {lf['recipes']} | "
                f"{lf['zones']} | {lf['shots']} | {lf['effects']} | {lf['draws']} |"
            )
        if len(r["long_frames"]) > 400:
            lines.append("")
            lines.append(f"… ещё {len(r['long_frames']) - 400} кадров (полный список в JSON).")
        lines.append("")
    if not any_long:
        lines.append("Таких кадров нет.")
        lines.append("")

    if baseline is not None:
        lines.append("## Сравнение с исходной ревизией")
        lines.append("")
        bm = baseline["metrics"]
        lines.append("| Ревизия | FPS | Худший залп, FPS | p95, мс | p99, мс | Кадры > 16,67 мс |")
        lines.append("| --- | --- | --- | --- | --- | --- |")
        lines.append(
            f"| Исходная ({baseline.get('revision') or '—'}) | {bm['fps']:.2f} | "
            f"{bm['worst_window_fps']:.2f} | {bm['p95_ms']:.3f} | {bm['p99_ms']:.3f} | {bm['long_frames']} |"
        )
        if runs:
            cm = runs[0]["metrics"]
            lines.append(
                f"| Текущая ({runs[0]['revision'] or '—'}) | {cm['fps']:.2f} | "
                f"{cm['worst_window_fps']:.2f} | {cm['p95_ms']:.3f} | {cm['p99_ms']:.3f} | {cm['long_frames']} |"
            )
            lines.append("")
            lines.append(
                f"Прирост FPS: {cm['fps'] - bm['fps']:+.2f}; "
                f"изменение p95: {cm['p95_ms'] - bm['p95_ms']:+.3f} мс. "
                f"Бой совпал: {'да' if baseline['checksums'] == runs[0]['checksums'] else 'нет'}."
            )
        lines.append("")

    return "\n".join(lines) + "\n"


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Разбор сырых результатов стенда «Пять залпов»")
    parser.add_argument("runs", nargs="+", type=Path, help="сырые JSON запусков")
    parser.add_argument("--baseline", type=Path, default=None, help="сырой JSON исходной ревизии")
    parser.add_argument("--out-md", type=Path, default=None, help="записать отчёт Markdown")
    parser.add_argument("--out-json", type=Path, default=None, help="записать машинную сводку JSON")
    parser.add_argument("--runs-expected", type=int, default=3, help="сколько независимых запусков требуется")
    parser.add_argument("--allow-selftest", action="store_true",
                        help="не требовать прогрев/число запусков (для проверки стенда)")
    args = parser.parse_args(argv)

    try:
        loaded = [_load(p) for p in args.runs]
        baseline_data = _load(args.baseline) if args.baseline else None
    except Exception as exc:  # noqa: BLE001
        print(f"report_battle: {exc}", file=sys.stderr)
        return 2

    allow = args.allow_selftest
    runs = [_analyze_run(p, d, allow) for p, d in zip(args.runs, loaded)]

    global_reasons: List[str] = []
    if not allow and len(runs) != args.runs_expected:
        global_reasons.append(f"запусков {len(runs)}, требуется {args.runs_expected} независимых")
    hashes = {r["scenario_sha256"] for r in runs}
    if len(hashes) > 1:
        global_reasons.append("запуски выполнены на разных сценариях (SHA-256 не совпадает)")
    start_hashes = {r["checksums"]["start"] for r in runs}
    end_hashes = {r["checksums"]["end"] for r in runs}
    if len(start_hashes) > 1 or len(end_hashes) > 1:
        global_reasons.append("контрольные суммы боя различаются между запусками (недетерминизм)")

    baseline_out: Optional[Dict[str, Any]] = None
    baseline_check: Dict[str, Any] = {}
    if baseline_data is not None:
        b = _analyze_run(args.baseline, baseline_data, True)
        baseline_out = b
        match = b["checksums"] == (runs[0]["checksums"] if runs else {"start": "", "end": ""})
        baseline_check = {
            "revision": b["revision"],
            "fps": b["metrics"]["fps"],
            "p95_ms": b["metrics"]["p95_ms"],
            "p99_ms": b["metrics"]["p99_ms"],
            "worst_window_fps": b["metrics"]["worst_window_fps"],
            "battle_matches": match,
        }
        if not match:
            global_reasons.append("бой текущей ревизии не совпал с исходной (контрольные суммы)")

    for r in runs:
        if not r["ok"]:
            for p in r["problems"]:
                if p not in global_reasons:
                    global_reasons.append(f"запуск {r['run']}: {p}")

    passed = not global_reasons and all(r["ok"] for r in runs)
    generated = _dt.datetime.now(_dt.timezone.utc).replace(microsecond=0).isoformat()
    summary = {
        "schema": "yggdrasil-battle-report-v1",
        "generated_utc": generated,
        "passed": passed,
        "reasons": global_reasons,
        "runs": [
            {
                "path": r["path"],
                "run": r["run"],
                "revision": r["revision"],
                "ok": r["ok"],
                "problems": r["problems"],
                "metrics": r["metrics"],
                "checksums": r["checksums"],
                "scenario_sha256": r["scenario_sha256"],
                "long_frames": len(r["long_frames"]),
                "max_draws": r["max_draws"],
            }
            for r in runs
        ],
        "baseline": baseline_check or None,
    }

    markdown = _write_markdown(runs, baseline_out, summary)
    if args.out_md is not None:
        args.out_md.parent.mkdir(parents=True, exist_ok=True)
        args.out_md.write_text(markdown, encoding="utf-8")
    if args.out_json is not None:
        args.out_json.parent.mkdir(parents=True, exist_ok=True)
        args.out_json.write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Краткий итог в stdout.
    for r in runs:
        m = r["metrics"]
        print(
            f"{r['revision'] or '—'} run {r['run']}: {m['fps']:.2f} FPS, "
            f"худший залп {m['worst_window_fps']:.2f}, p95 {m['p95_ms']:.3f} мс, "
            f"p99 {m['p99_ms']:.3f} мс, >16.67мс {m['long_frames']}, "
            f"{'OK' if r['ok'] else 'FAIL'}"
        )
    if baseline_check:
        print(
            f"baseline {baseline_check['revision'] or '—'}: {baseline_check['fps']:.2f} FPS, "
            f"p95 {baseline_check['p95_ms']:.3f} мс, бой совпал: "
            f"{'да' if baseline_check['battle_matches'] else 'нет'}"
        )
    print("DECISION:", "PASS" if passed else "FAIL")
    for reason in global_reasons:
        print("  -", reason)
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
