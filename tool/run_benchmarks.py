#!/usr/bin/env python3
"""Unified ZARVAN P0 Benchmark Runner, Aggregator, and Baseline Comparator.

Examples:
  python3 tool/run_benchmarks.py --mode=smoke
  python3 tool/run_benchmarks.py --mode=full --aot --out-dir=build/benchmarks
  python3 tool/run_benchmarks.py --mode=smoke --compare=docs/data/p0_baseline_jit.json --threshold=20
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent

SUITES = {
    "ecs": {
        "kind": "dart",
        "pkg": "packages/zarvan_core",
        "entry": "benchmark/ecs_suite_benchmark.dart",
    },
    "physics": {
        "kind": "dart",
        "pkg": "packages/zarvan_physics",
        "entry": "benchmark/physics_suite_benchmark.dart",
    },
    "memory": {
        "kind": "dart",
        "pkg": "packages/zarvan_core",
        "entry": "benchmark/memory_analysis_benchmark.dart",
    },
    "concurrency": {
        "kind": "dart",
        "pkg": "packages/zarvan_core",
        "entry": "benchmark/concurrency_benchmark.dart",
    },
    "rendering": {
        "kind": "flutter_test",
        "pkg": "packages/zarvan_flutter",
        "entry": "benchmark/rendering_stress_benchmark_test.dart",
    },
    "gameplay": {
        "kind": "flutter_test",
        "pkg": "packages/zarvan_gameplay",
        "entry": "benchmark/gameplay_workloads_benchmark_test.dart",
    },
}


def run_cmd(cmd: list[str], cwd: Path, env: dict[str, str] | None = None) -> None:
    print(f"[bench] running: {' '.join(cmd)} (cwd={cwd.relative_to(REPO_ROOT)})", flush=True)
    proc = subprocess.run(cmd, cwd=str(cwd), env=env)
    if proc.returncode != 0:
        raise RuntimeError(f"Command failed with exit code {proc.returncode}: {' '.join(cmd)}")


def run_suite(
    name: str,
    mode: str,
    out_dir: Path,
    aot: bool,
    seed: int,
) -> dict[str, Any]:
    spec = SUITES[name]
    pkg_dir = REPO_ROOT / spec["pkg"]
    json_path = out_dir / f"{name}_{mode}{'_aot' if aot and spec['kind'] == 'dart' else ''}.json"
    csv_path = out_dir / f"{name}_{mode}{'_aot' if aot and spec['kind'] == 'dart' else ''}.csv"
    md_path = out_dir / f"{name}_{mode}{'_aot' if aot and spec['kind'] == 'dart' else ''}.md"

    if spec["kind"] == "dart":
        if aot:
            with tempfile.TemporaryDirectory(prefix=f"zarvan_bench_{name}_") as tmp:
                exe = Path(tmp) / f"{name}_bench"
                run_cmd(["dart", "compile", "exe", spec["entry"], "-o", str(exe)], cwd=pkg_dir)
                run_cmd(
                    [
                        str(exe),
                        f"--mode={mode}",
                        f"--seed={seed}",
                        f"--json={json_path}",
                        f"--csv={csv_path}",
                        f"--md={md_path}",
                    ],
                    cwd=pkg_dir,
                )
        else:
            run_cmd(
                [
                    "dart",
                    "run",
                    spec["entry"],
                    f"--mode={mode}",
                    f"--seed={seed}",
                    f"--json={json_path}",
                    f"--csv={csv_path}",
                    f"--md={md_path}",
                ],
                cwd=pkg_dir,
            )
    elif spec["kind"] == "flutter_test":
        env = dict(os.environ)
        env["ZARVAN_BENCH_MODE"] = mode
        env["ZARVAN_BENCH_JSON_OUT"] = str(json_path)
        run_cmd(
            ["flutter", "test", "--no-pub", spec["entry"], "--reporter", "expanded"],
            cwd=pkg_dir,
            env=env,
        )
    else:
        raise ValueError(f"Unknown suite kind: {spec['kind']}")

    if not json_path.exists():
        raise RuntimeError(f"Expected benchmark JSON output not found: {json_path}")
    return json.loads(json_path.read_text(encoding="utf-8"))


def write_combined_outputs(reports: list[dict[str, Any]], out_dir: Path, mode: str, aot: bool) -> dict[str, Any]:
    combined_results = []
    for rep in reports:
        combined_results.extend(rep.get("results", []))
    env = reports[0]["environment"] if reports else {}
    combined = {
        "schemaVersion": 1,
        "suite": "all",
        "mode": mode,
        "environment": env,
        "suites": [r["suite"] for r in reports],
        "results": combined_results,
    }
    suffix = f"{mode}{'_aot' if aot else ''}"
    json_out = out_dir / f"combined_{suffix}.json"
    csv_out = out_dir / f"combined_{suffix}.csv"
    md_out = out_dir / f"combined_{suffix}.md"

    json_out.write_text(json.dumps(combined, indent=2) + "\n", encoding="utf-8")

    with csv_out.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.writer(fh)
        writer.writerow([
            "id", "suite", "name", "entity_count", "unit", "init_ms",
            "mean_ms", "median_ms", "min_ms", "max_ms", "p95_ms", "p99_ms",
            "stddev_ms", "ops_per_sec", "highest_fps",
        ])
        for r in combined_results:
            s = r["stats"]
            writer.writerow([
                r["id"], r["suite"], r["name"], r.get("entityCount", ""),
                r.get("unit", ""), r.get("initMs", 0),
                s["meanMs"], s["medianMs"], s["minUs"] / 1000.0, s["maxUs"] / 1000.0,
                s["p95Ms"], s["p99Ms"], s["stdDevUs"] / 1000.0,
                s["opsPerSecond"], r.get("highestPassingFps", ""),
            ])

    lines = [
        f"# ZARVAN Combined Benchmark Summary ({mode}{' · AOT' if aot else ''})",
        "",
        "| Suite | Benchmark | Entities | Median (ms) | P95 (ms) | P99 (ms) | Ops/s | Budget |",
        "|---|---|---:|---:|---:|---:|---:|---|",
    ]
    for r in combined_results:
        s = r["stats"]
        fps = r.get("highestPassingFps")
        budget = "—" if fps is None else ("<30 FPS" if fps == 0 else f"{fps} FPS")
        lines.append(
            f"| {r['suite']} | {r['name']} | {r.get('entityCount', '—')} | "
            f"{s['medianMs']:.3f} | {s['p95Ms']:.3f} | {s['p99Ms']:.3f} | "
            f"{s['opsPerSecond']:.1f} | {budget} |"
        )
    md_out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"[bench] wrote {json_out}, {csv_out}, {md_out}", flush=True)
    return combined


def compare_baseline(
    baseline_path: Path,
    current: dict[str, Any],
    threshold_pct: float,
    noise_floor_us: float,
) -> bool:
    baseline = json.loads(baseline_path.read_text(encoding="utf-8"))
    base_by_id = {r["id"]: r for r in baseline.get("results", [])}
    regressions = []
    print(f"\n## Baseline Comparison vs {baseline_path} (threshold=+{threshold_pct:.1f}%, noise={noise_floor_us:.0f}us)")
    print("| Benchmark | Baseline Med (ms) | Current Med (ms) | Delta | Status |")
    print("|---|---:|---:|---:|---|")
    for r in current.get("results", []):
        b = base_by_id.get(r["id"])
        if b is None:
            print(f"| {r['name']} | — | {r['stats']['medianMs']:.3f} | — | added |")
            continue
        b_us = b["stats"]["medianUs"]
        c_us = r["stats"]["medianUs"]
        diff_us = c_us - b_us
        pct = (diff_us / b_us * 100.0) if b_us > 0 else 0.0
        status = "ok"
        if abs(diff_us) >= noise_floor_us:
            if pct >= threshold_pct:
                status = "REGRESSED"
                regressions.append((r["id"], pct))
            elif pct <= -threshold_pct:
                status = "improved"
        print(f"| {r['name']} | {b_us/1000:.3f} | {c_us/1000:.3f} | {pct:+.1f}% | {status} |")
    if regressions:
        print(f"\n[bench] ERROR: {len(regressions)} regression(s) exceeded +{threshold_pct:.1f}%:", file=sys.stderr)
        for rid, pct in regressions:
            print(f"  - {rid}: {pct:+.1f}%", file=sys.stderr)
        return False
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="ZARVAN unified P0 benchmark runner")
    parser.add_argument("--mode", choices=["smoke", "full"], default="smoke")
    parser.add_argument("--suites", default="all", help="Comma-separated list of suites or 'all'")
    parser.add_argument("--aot", action="store_true", help="Compile pure-Dart suites to native AOT")
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--out-dir", default="build/benchmarks")
    parser.add_argument("--compare", help="Optional baseline JSON file to compare against")
    parser.add_argument("--threshold", type=float, default=20.0, help="Regression threshold percent")
    parser.add_argument("--noise-floor-us", type=float, default=50.0)
    parser.add_argument("--fail-on-regression", action="store_true")
    args = parser.parse_args()

    selected = list(SUITES.keys()) if args.suites == "all" else [s.strip() for s in args.suites.split(",") if s.strip()]
    for s in selected:
        if s not in SUITES:
            print(f"Unknown suite '{s}'. Available: {', '.join(SUITES)}", file=sys.stderr)
            return 2

    out_dir = (REPO_ROOT / args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    reports = [run_suite(s, args.mode, out_dir, args.aot, args.seed) for s in selected]
    combined = write_combined_outputs(reports, out_dir, args.mode, args.aot)

    if args.compare:
        ok = compare_baseline(Path(args.compare), combined, args.threshold, args.noise_floor_us)
        if not ok and args.fail_on_regression:
            return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
