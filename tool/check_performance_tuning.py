#!/usr/bin/env python3
"""Compare local zone, agent export and CPU rendering timings with host results."""

import argparse
import json
import os
import statistics
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def case_key(case):
    return tuple(sorted(case.items()))


def regressions(reference, current, metrics, threshold, floor):
    """Compare process medians, ignoring changes below the absolute noise floor."""
    failures = []
    for key, baseline_runs in reference.items():
        if key not in current:
            failures.append((key, "missing case"))
            continue
        for metric in metrics:
            baseline = statistics.median(run[metric] for run in baseline_runs)
            measured = statistics.median(run[metric] for run in current[key])
            if measured - baseline >= floor and measured > baseline * (1 + threshold / 100):
                failures.append((key, f"{metric}: {baseline:.3f} -> {measured:.3f}"))
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", choices=["all", "zones", "agents", "rendering"], default="all")
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--threshold", type=float, default=30)
    parser.add_argument("--fail-on-regression", action="store_true")
    args = parser.parse_args()
    if args.runs < 1 or args.threshold < 0:
        parser.error("runs must be positive and threshold must be nonnegative")
    tuning = json.loads((ROOT / "docs/data/performance_tuning.json").read_text())
    observations = json.loads((ROOT / "docs/data/observation_profiles.json").read_text())
    zone_data = json.loads((ROOT / "docs/data/level_zones_aot.json").read_text())
    agent_reference = {case_key(row["case"]): row["after"] for row in tuning["agentExports"]}
    for run in observations["agentRuns"]:
        for row in run:
            if row["mode"] not in ("adaptive", "projection"):
                continue
            key = case_key({field: row[field] for field in (
                "entities", "dirtyPercent", "intervalTicks", "mode", "observations")})
            agent_reference.setdefault(key, []).append(row)
    suites = {
        "zones": (
            "packages/zarvan_physics", "benchmark/level_zones_benchmark.dart",
            {case_key({k: row[k] for k in ("system", "bodies", "zones", "clustered")}):
             [{metric: value for metric, value in zip(("medianMs", "p95Ms"), values)}
              for values in zip(row["after"]["medianMs"], row["after"]["p95Ms"])]
             for row in zone_data["results"]},
            ("medianMs", "p95Ms"), 0.5,
        ),
        "agents": (
            "packages/zarvan_core", "benchmark/agent_export_benchmark.dart",
            agent_reference,
            ("medianUs", "p95Us", "p99Us"), 500.0,
        ),
    }
    failures = []
    with tempfile.TemporaryDirectory(prefix="zarvan-perf-") as tmp:
        for name, (package, entry, reference, metrics, floor) in suites.items():
            if args.suite not in ("all", name):
                continue
            exe = str(Path(tmp) / name)
            subprocess.run(["dart", "compile", "exe", entry, "-o", exe],
                           cwd=ROOT / package, check=True)
            current = {}
            for _ in range(args.runs):
                rows = json.loads(subprocess.check_output([exe], text=True))["results"]
                for row in rows:
                    fields = ("system", "bodies", "zones", "clustered") if name == "zones" else (
                        "entities", "dirtyPercent", "intervalTicks", "mode", "observations")
                    key = case_key({field: row[field] for field in fields})
                    current.setdefault(key, []).append(row)
            found = regressions(reference, current, metrics, args.threshold, floor)
            print(f"{name}: {len(current)} cases, {len(found)} warnings")
            for key, detail in found:
                print(f"  {dict(key)} {detail}")
            failures.extend(found)
        if args.suite in ("all", "rendering"):
            reference = {}
            for run in tuning["renderingCpu"]["runs"]["after"]:
                for row in run:
                    reference.setdefault(case_key({"id": row["id"]}), []).append(row)
            current = {}
            for i in range(args.runs):
                output = Path(tmp) / f"render-{i}.json"
                env = os.environ.copy()
                env.update(ZARVAN_BENCH_JSON_OUT=str(output), ZARVAN_BENCH_MODE="full")
                subprocess.run(
                    ["flutter", "test", "--no-pub",
                     "benchmark/rendering_stress_benchmark_test.dart",
                     "--plain-name", "mirrored sprites"],
                    cwd=ROOT / "packages/zarvan_flutter", env=env, check=True,
                )
                for row in json.loads(output.read_text())["results"]:
                    current.setdefault(case_key({"id": row["id"]}), []).append(row["stats"])
            found = regressions(reference, current, ("medianMs", "p95Ms", "p99Ms"),
                                args.threshold, 0.5)
            print(f"rendering CPU: {len(current)} cases, {len(found)} warnings")
            for key, detail in found:
                print(f"  {dict(key)} {detail}")
            failures.extend(found)
    print("Host timings vary. Compare on the same machine before enforcing a gate.")
    return int(bool(failures) and args.fail_on_regression)


if __name__ == "__main__":
    raise SystemExit(main())
