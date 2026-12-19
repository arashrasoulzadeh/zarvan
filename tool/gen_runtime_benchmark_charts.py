#!/usr/bin/env python3
"""Combine a full local run and draw dependency-free runtime benchmark charts.

Usage:
  python3 tool/gen_runtime_benchmark_charts.py --input-dir=build/benchmarks/2026-12-19

The runner writes one JSON file per suite. This script creates a dated combined
JSON/CSV dataset plus SVG charts for the README and benchmark documentation.
"""

from __future__ import annotations

import argparse
import csv
import html
import json
import math
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
SUITE_FILES = {
    "ecs": "ecs_full_aot.json",
    "physics": "physics_full_aot.json",
    "memory": "memory_full_aot.json",
    "concurrency": "concurrency_full_aot.json",
    "rendering": "rendering_full.json",
    "gameplay": "gameplay_full.json",
}
COLORS = {"p0": "#81a8e3", "current": "#d8b46d", "median": "#81a8e3", "p95": "#d8b46d"}
BG = "#10151d"
GRID = "#303844"
INK = "#f2eee5"
MUTED = "#a6adba"


def load_reports(input_dir: Path) -> list[dict[str, Any]]:
    reports = []
    for suite, filename in SUITE_FILES.items():
        path = input_dir / filename
        if not path.is_file():
            raise SystemExit(f"Missing full benchmark output: {path}")
        report = json.loads(path.read_text(encoding="utf-8"))
        if report.get("suite") != suite or report.get("mode") != "full":
            raise SystemExit(f"Unexpected benchmark report in {path}")
        reports.append(report)
    return reports


def combine(reports: list[dict[str, Any]], date: str, data_dir: Path) -> dict[str, Any]:
    by_suite = {report["suite"]: report for report in reports}
    results = [row for report in reports for row in report.get("results", [])]
    latest = max(report["environment"]["timestampUtc"] for report in reports)
    primary = by_suite["ecs"]["environment"]
    combined = {
        "schemaVersion": 1,
        "suite": "all",
        "mode": "full",
        "environment": {**primary, "compilationMode": "mixed; see suiteEnvironments"},
        "benchmarkRun": {
            "capturedThroughUtc": latest,
            "suiteEnvironments": {name: report["environment"] for name, report in by_suite.items()},
            "note": "Pure-Dart suites are native AOT. Flutter rendering and gameplay harnesses run under flutter_test JIT; renderer/GPU frame time is not measured by those two suites.",
        },
        "suites": list(by_suite),
        "results": results,
    }
    data_dir.mkdir(parents=True, exist_ok=True)
    json_path = data_dir / f"zarvan_runtime_{date}.json"
    csv_path = data_dir / f"zarvan_runtime_{date}.csv"
    json_path.write_text(json.dumps(combined, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    with csv_path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(["id", "suite", "name", "entity_count", "unit", "median_ms", "p95_ms", "p99_ms", "sample_count", "ops_per_second", "compilation_mode"])
        for row in results:
            stats = row["stats"]
            mode = by_suite[row["suite"]]["environment"].get("compilationMode", "unknown")
            writer.writerow([row["id"], row["suite"], row["name"], row.get("entityCount", ""), row.get("unit", ""), stats["medianMs"], stats["p95Ms"], stats["p99Ms"], stats["count"], stats["opsPerSecond"], mode])
    print(f"wrote {json_path} and {csv_path} ({len(results)} cases; captured through {latest})")
    return combined


def svg_header(width: int, height: int, title: str, description: str) -> list[str]:
    return [
        f'<svg xmlns="http://www.w3.org/2000/svg" role="img" aria-labelledby="title desc" viewBox="0 0 {width} {height}" width="{width}" height="{height}">',
        f'<title id="title">{html.escape(title)}</title><desc id="desc">{html.escape(description)}</desc>',
        f'<rect width="{width}" height="{height}" rx="18" fill="{BG}"/>',
        '<style>text{font-family:Inter,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}.axis{fill:#a6adba;font-size:13px}.label{fill:#f2eee5;font-size:15px}.small{fill:#a6adba;font-size:12px}.title{fill:#f2eee5;font-size:22px;font-weight:700}.value{fill:#f2eee5;font-size:13px;font-weight:600}</style>',
    ]


def write_suite_chart(p0: dict, current: dict, image_dir: Path) -> dict[str, Any]:
    before = {row["id"]: row for row in p0["results"]}
    after = {row["id"]: row for row in current["results"]}
    suites = ("ecs", "physics", "concurrency")  # Keep the published 106-case CPU comparison definition.
    summary = []
    for suite in suites:
        common = set(rid for rid, row in before.items() if row["suite"] == suite) & set(rid for rid, row in after.items() if row["suite"] == suite)
        old_ms = sum(before[rid]["stats"]["medianUs"] for rid in common) / 1000
        new_ms = sum(after[rid]["stats"]["medianUs"] for rid in common) / 1000
        summary.append({"suite": suite, "cases": len(common), "p0_ms": old_ms, "current_ms": new_ms,
                        "reduction_pct": (1 - new_ms / old_ms) * 100, "speedup": old_ms / new_ms})
    total_cases = sum(row["cases"] for row in summary)
    if total_cases != 106:
        raise SystemExit(f"Expected 106 shared CPU cases for P0 comparison, found {total_cases}")
    total_old = sum(row["p0_ms"] for row in summary)
    total_new = sum(row["current_ms"] for row in summary)
    summary.append({"suite": "total", "cases": total_cases, "p0_ms": total_old, "current_ms": total_new,
                    "reduction_pct": (1 - total_new / total_old) * 100, "speedup": total_old / total_new})

    width, height = 1040, 420
    x0, plot_w = 285, 690
    max_ms = 650
    parts = svg_header(width, height, "ZARVAN CPU benchmarks: P0 baseline vs fresh run",
                       "Sum of median times by suite across 106 shared cases. Lower is better. P0 was captured December 14, 2026; the fresh run was captured December 19, 2026 on the same Apple M1 Pro.")
    parts += ['<text x="40" y="42" class="title">P0 baseline vs fresh runtime capture</text>',
              '<text x="40" y="66" class="small">Sum of case medians · same Apple M1 Pro · 106 shared CPU cases · lower is better</text>']
    parts += [f'<rect x="690" y="84" width="13" height="13" rx="3" fill="{COLORS["p0"]}"/><text x="710" y="95" class="small">P0 · 14 Dec</text>',
              f'<rect x="825" y="84" width="13" height="13" rx="3" fill="{COLORS["current"]}"/><text x="845" y="95" class="small">Fresh · 19 Dec</text>']
    for tick in range(0, 651, 100):
        x = x0 + plot_w * tick / max_ms
        parts.append(f'<line x1="{x:.1f}" y1="112" x2="{x:.1f}" y2="330" stroke="{GRID}" stroke-width="1"/>')
        parts.append(f'<text x="{x:.1f}" y="352" text-anchor="middle" class="axis">{tick}</text>')
    for i, row in enumerate(summary[:-1]):
        y = 138 + i * 70
        label = {"ecs": "ECS & world", "physics": "Physics", "concurrency": "Concurrency"}[row["suite"]]
        parts.append(f'<text x="40" y="{y+4}" class="label">{html.escape(label)}</text><text x="40" y="{y+23}" class="small">{row["cases"]} matched cases · {row["speedup"]:.2f}×</text>')
        for key, color, dy in (("p0_ms", COLORS["p0"], -15), ("current_ms", COLORS["current"], 10)):
            val = row[key]
            bar_w = plot_w * val / max_ms
            parts.append(f'<rect x="{x0}" y="{y+dy}" width="{bar_w:.1f}" height="17" rx="5" fill="{color}"/>')
            parts.append(f'<text x="{x0+bar_w+8:.1f}" y="{y+dy+13}" class="value">{val:.1f} ms</text>')
    total = summary[-1]
    parts.append(f'<text x="40" y="374" class="label">All three suites · {total_cases} cases</text>')
    parts.append(f'<text x="680" y="374" class="value">{total_old:.1f} → {total_new:.1f} ms · {total["reduction_pct"]:.1f}% lower · {total["speedup"]:.2f}×</text>')
    parts.append('<text x="40" y="401" class="small">The sum is an aggregate over separate tests, not one game frame or a cross-engine score.</text>')
    parts.append('</svg>')
    image_dir.mkdir(parents=True, exist_ok=True)
    (image_dir / "runtime-suite-comparison.svg").write_text("\n".join(parts) + "\n", encoding="utf-8")
    return {"suiteComparisons": summary}


def write_workload_chart(current: dict, image_dir: Path) -> None:
    selected = [
        ("gameplay.platformer.enemies100", "Platformer · 100 enemies"),
        ("gameplay.platformer.enemies500", "Platformer · 500 enemies"),
        ("gameplay.topdown.n1000", "Top-down · 1k entities"),
        ("gameplay.topdown.n5000", "Top-down · 5k entities"),
        ("gameplay.strategy_rts.units160", "RTS · 160 units"),
        ("gameplay.idle.1000_generators", "Idle · 1k generators"),
        ("gameplay.factory.parts1000", "Factory · 1k parts"),
        ("gameplay.agent_sim.agents2000", "Agent simulation · 2k"),
        ("render.sprites.batched.n10000", "Sprites · 10k · CPU paint"),
        ("render.camera_culling.5k_90pct_offscreen", "Camera culling · 5k · CPU paint"),
        ("render.tilemap.128x128.cached", "TileMap cache · 128² · CPU paint"),
        ("render.particles.50_emitters", "Particles · 50 emitters · CPU paint"),
        ("render.lighting.8lights.shadows", "Lighting · 8 lights + shadows · CPU paint"),
        ("render.ui.overlays.50hud_50text", "UI · 50 bars + 50 labels · CPU paint"),
    ]
    results = {row["id"]: row for row in current["results"]}
    rows = [(rid, label, results[rid]) for rid, label in selected if rid in results]
    max_ms = max(row[2]["stats"]["p95Ms"] for row in rows) * 1.15
    width, height = 1240, 170 + 44 * len(rows)
    x0, plot_w = 390, 750
    parts = svg_header(width, height, "Fresh ZARVAN workload timings",
                       "Median and p95 milliseconds for selected gameplay simulation and rendering CPU-paint workloads measured December 19, 2026 on Apple M1 Pro. Rendering is Flutter test canvas CPU time, not GPU raster time.")
    parts += ['<text x="38" y="42" class="title">Fresh workload timings</text>',
              '<text x="38" y="66" class="small">Median and p95 in milliseconds per named benchmark operation · 19 Dec 2026 · Apple M1 Pro</text>',
              f'<rect x="850" y="82" width="13" height="13" rx="3" fill="{COLORS["median"]}"/><text x="870" y="93" class="small">Median</text>',
              f'<rect x="950" y="82" width="13" height="13" rx="3" fill="{COLORS["p95"]}"/><text x="970" y="93" class="small">P95</text>']
    for tick in range(0, math.ceil(max_ms) + 1, 1):
        x = x0 + plot_w * tick / max_ms
        parts.append(f'<line x1="{x:.1f}" y1="112" x2="{x:.1f}" y2="{height-32}" stroke="{GRID}"/>')
        parts.append(f'<text x="{x:.1f}" y="{height-12}" text-anchor="middle" class="axis">{tick:g} ms</text>')
    for i, (rid, label, row) in enumerate(rows):
        y = 126 + i * 44
        if i in (8,):
            parts.append(f'<line x1="35" y1="{y-4}" x2="1205" y2="{y-4}" stroke="{GRID}" stroke-width="2"/>')
        parts.append(f'<text x="38" y="{y+13}" class="label">{html.escape(label)}</text>')
        for key, color, dy in (("medianMs", COLORS["median"], -8), ("p95Ms", COLORS["p95"], 8)):
            val = row["stats"][key]
            bar_w = plot_w * val / max_ms
            parts.append(f'<rect x="{x0}" y="{y+dy}" width="{max(1.0,bar_w):.1f}" height="11" rx="4" fill="{color}"/>')
            parts.append(f'<text x="{x0+bar_w+7:.1f}" y="{y+dy+10}" class="small">{val:.3f}</text>')
    parts += [f'<text x="38" y="{height-10}" class="small">Per-test units differ (tick, cycle, paint); do not treat these rows as a cross-workload ranking. Paint numbers exclude GPU rasterization.</text>', '</svg>']
    (image_dir / "runtime-workload-snapshot.svg").write_text("\n".join(parts) + "\n", encoding="utf-8")


def write_scaling_chart(current: dict, image_dir: Path) -> None:
    rows = {row["id"]: row for row in current["results"]}
    ecs_x = [1000, 10000, 50000, 100000, 1000000]
    ecs_series = [
        ("Dense Position query", "ecs.query1.dense.n{}", "#81a8e3"),
        ("50% Position + Velocity query", "ecs.query2.mixed50.n{}", "#d8b46d"),
    ]
    phys_x = [100, 1000, 5000, 10000]
    phys_ids = "physics.collision.dense.n{}"
    width, height = 1120, 520
    parts = svg_header(width, height, "ZARVAN simulation scaling",
                       "Median AOT time per invocation versus workload size: ECS query passes from 1,000 to 1,000,000 entities and dense movement plus collision from 100 to 10,000 entities.")
    parts += ['<text x="40" y="42" class="title">Simulation scaling · fresh AOT capture</text>',
              '<text x="40" y="66" class="small">Median time per invocation · Apple M1 Pro · workload sizes are on a log x-axis</text>']
    panels = [(50, "ECS query · ms/pass", ecs_x, 5.0), (585, "Dense movement + collision · ms/tick", phys_x, 3.5)]
    for left, title, sizes, ymax in panels:
        top, plot_h, plot_w, left_pad = 132, 285, 440, 68
        x0, y0 = left + left_pad, top + plot_h
        parts.append(f'<text x="{left}" y="105" class="label">{title}</text>')
        for tick in range(0, int(ymax) + 1):
            y = y0 - plot_h * tick / ymax
            parts.append(f'<line x1="{x0}" y1="{y:.1f}" x2="{x0+plot_w}" y2="{y:.1f}" stroke="{GRID}"/>')
            parts.append(f'<text x="{x0-12}" y="{y+4:.1f}" text-anchor="end" class="axis">{tick}</text>')
        log_min, log_max = math.log10(min(sizes)), math.log10(max(sizes))
        def x_pos(n: int) -> float:
            return x0 + plot_w * (math.log10(n) - log_min) / (log_max - log_min)
        for n in sizes:
            x = x_pos(n)
            parts.append(f'<line x1="{x:.1f}" y1="{top}" x2="{x:.1f}" y2="{y0}" stroke="{GRID}" stroke-dasharray="3 5"/>')
            size_label = "1M" if n == 1_000_000 else (f"{n//1000}k" if n >= 1000 else str(n))
            parts.append(f'<text x="{x:.1f}" y="{y0+22}" text-anchor="middle" class="axis">{size_label}</text>')
        series_list = ecs_series if left < 500 else [("Dense collision", phys_ids, "#82c99a")]
        for label, pattern, color in series_list:
            points = []
            actual = []
            for n in sizes:
                rid = pattern.format(n)
                row = rows.get(rid)
                if row is None:
                    continue
                val = row["stats"]["medianMs"]
                points.append((x_pos(n), y0 - plot_h * val / ymax))
                actual.append((n, val))
            if not points:
                continue
            coords = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
            parts.append(f'<polyline points="{coords}" fill="none" stroke="{color}" stroke-width="3"/>')
            for (x, y), (n, val) in zip(points, actual):
                parts.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="5" fill="{color}"/>')
                parts.append(f'<text x="{x:.1f}" y="{y-10:.1f}" text-anchor="middle" class="small">{val:.3f}</text>')
            parts.append(f'<line x1="{left+12}" y1="{top+24+(0 if label.startswith("Dense Position") else 20)}" x2="{left+32}" y2="{top+24+(0 if label.startswith("Dense Position") else 20)}" stroke="{color}" stroke-width="3"/><text x="{left+40}" y="{top+28+(0 if label.startswith("Dense Position") else 20)}" class="small">{html.escape(label)}</text>')
    parts += ['<text x="40" y="474" class="small">Each panel is one benchmark family. Values are measured medians; the chart does not compare unlike operations.</text>', '</svg>']
    (image_dir / "runtime-scaling.svg").write_text("\n".join(parts) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-dir", type=Path, required=True)
    parser.add_argument("--date", required=True, help="Capture date, YYYY-MM-DD")
    parser.add_argument("--data-dir", type=Path, default=ROOT / "docs/data")
    parser.add_argument("--image-dir", type=Path, default=ROOT / "docs/img")
    args = parser.parse_args()
    reports = load_reports(args.input_dir)
    current = combine(reports, args.date, args.data_dir)
    p0_path = args.data_dir / "p0_baseline_aot.json"
    if not p0_path.is_file():
        raise SystemExit(f"Missing P0 baseline: {p0_path}")
    p0 = json.loads(p0_path.read_text(encoding="utf-8"))
    summary = write_suite_chart(p0, current, args.image_dir)
    write_workload_chart(current, args.image_dir)
    write_scaling_chart(current, args.image_dir)
    total = summary["suiteComparisons"][-1]
    print(f"106-case CPU comparison: P0 {total['p0_ms']:.3f} ms → fresh {total['current_ms']:.3f} ms; {total['reduction_pct']:.1f}% lower ({total['speedup']:.2f}×).")
    print(f"Wrote runtime-suite-comparison.svg, runtime-workload-snapshot.svg, runtime-scaling.svg to {args.image_dir}")


if __name__ == "__main__":
    main()
