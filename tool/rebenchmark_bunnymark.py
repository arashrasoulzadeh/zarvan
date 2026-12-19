#!/usr/bin/env python3
"""Run the official-scene Bunnymark locally, optionally on a phone."""

from __future__ import annotations

import json
import os
import signal
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "packages/zarvan_flutter"
DATA_PATH = ROOT / "docs/data/zarvan_godot_bunnymark.json"
DOC_PATHS = [
    ROOT / "README.md",
    ROOT / "docs/benchmarks.md",
    ROOT / "docs/fa/benchmarks.md",
]
FLUTTER = os.environ.get("FLUTTER", "flutter")
SITE_PYTHON = ROOT / "venv/bin/python"
START_MARKER = "<<<ZARVAN_BUNNYMARK_DEVICE_JSON_START>>>"
END_MARKER = "<<<ZARVAN_BUNNYMARK_DEVICE_JSON_END>>>"
CHUNK_PREFIX = "ZARVAN_BUNNYMARK_CHUNK:"


def run(
    command: list[str],
    *,
    cwd: Path = ROOT,
    env: dict[str, str] | None = None,
    show_output: bool = True,
) -> str:
    print(f"\n$ {' '.join(command)}", flush=True)
    completed = subprocess.run(
        command,
        cwd=cwd,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    if show_output:
        print(completed.stdout, end="", flush=True)
    if completed.returncode:
        raise RuntimeError(f"Command failed ({completed.returncode}): {' '.join(command)}")
    return completed.stdout


def ask_yes_no(prompt: str, *, default: bool = False) -> bool:
    suffix = "[Y/n]" if default else "[y/N]"
    while True:
        answer = input(f"{prompt} {suffix} ").strip().lower()
        if not answer:
            return default
        if answer in {"y", "yes", "آره", "بله"}:
            return True
        if answer in {"n", "no", "نه", "خیر"}:
            return False
        print("Please answer y or n.")


def choose_mobile_device() -> dict[str, Any] | None:
    output = run([FLUTTER, "devices", "--machine"], show_output=False)
    try:
        devices = json.loads(output)
    except json.JSONDecodeError as error:
        raise RuntimeError("Flutter did not return valid JSON from `flutter devices --machine`.") from error
    mobile = [
        device
        for device in devices
        if str(device.get("targetPlatform", "")).startswith(("android", "ios"))
        and device.get("isSupported", True)
    ]
    if not mobile:
        print("No connected Android/iOS phone or simulator was found.")
        return None

    print("\nAvailable Flutter mobile devices:")
    for index, device in enumerate(mobile, start=1):
        kind = "emulator/simulator" if device.get("emulator") else "device"
        print(f"  {index}. {device.get('name', 'Unknown')} — {device.get('targetPlatform', 'mobile')} ({kind})")
        print(f"     id: {device.get('id')}")
    while True:
        answer = input(f"Select phone [1-{len(mobile)}]: ").strip()
        if answer.isdigit() and 1 <= int(answer) <= len(mobile):
            return mobile[int(answer) - 1]
        print("Enter one of the listed numbers.")


def run_desktop_benchmark() -> dict[str, Any]:
    fd, temp_name = tempfile.mkstemp(prefix="zarvan-bunnymark-", suffix=".json")
    os.close(fd)
    temp_path = Path(temp_name)
    try:
        env = os.environ.copy()
        env["ZARVAN_BUNNYMARK_JSON_OUT"] = str(temp_path)
        run(
            [FLUTTER, "test", "--no-pub", "benchmark/bunnymark_benchmark_test.dart", "--reporter", "expanded"],
            cwd=PACKAGE,
            env=env,
        )
        if not temp_path.exists():
            raise RuntimeError("Desktop benchmark completed without writing its JSON report.")
        return json.loads(temp_path.read_text(encoding="utf-8"))
    finally:
        temp_path.unlink(missing_ok=True)


def run_device_benchmark(device: dict[str, Any]) -> dict[str, Any]:
    device_id = str(device["id"])
    device_name = str(device.get("name", device_id))
    with tempfile.TemporaryDirectory(prefix="zarvan-bunnymark-host-") as temp_dir:
        host = Path(temp_dir) / "app"
        run(
            [
                FLUTTER,
                "create",
                "--no-pub",
                "--platforms=android,ios",
                "--project-name=zarvan_bunnymark_host",
                "--org=ir.zarvan",
                str(host),
            ]
        )
        flutter_path = json.dumps(str(PACKAGE))
        (host / "pubspec.yaml").write_text(
            "name: zarvan_bunnymark_host\n"
            "publish_to: none\n"
            "environment:\n"
            '  sdk: ">=3.10.0 <4.0.0"\n'
            '  flutter: ">=3.38.1"\n'
            "dependencies:\n"
            "  flutter:\n"
            "    sdk: flutter\n"
            "  zarvan_flutter:\n"
            f"    path: {flutter_path}\n"
            "flutter:\n"
            "  uses-material-design: true\n",
            encoding="utf-8",
        )
        overrides = ["dependency_overrides:"]
        for package in ("zarvan_core", "zarvan_physics", "zarvan_rendering"):
            overrides.extend(
                [
                    f"  {package}:",
                    f"    path: {json.dumps(str(ROOT / 'packages' / package))}",
                ]
            )
        (host / "pubspec_overrides.yaml").write_text(
            "\n".join(overrides) + "\n", encoding="utf-8"
        )
        (host / "lib/main.dart").write_text(
            (PACKAGE / "benchmark/bunnymark_device_benchmark.dart").read_text(
                encoding="utf-8"
            ),
            encoding="utf-8",
        )
        pub_env = os.environ.copy()
        pub_env.setdefault("PUB_HOSTED_URL", "https://pub.flutter-io.cn")
        run([FLUTTER, "pub", "get"], cwd=host, env=pub_env)
        command = [
            FLUTTER,
            "run",
            "--profile",
            "--no-pub",
            "-d",
            device_id,
            f"--dart-define=ZARVAN_BENCH_DEVICE_NAME={device_name}",
            "-t",
            "lib/main.dart",
        ]
        sprite_render_scale = os.environ.get("ZARVAN_BENCH_SPRITE_RENDER_SCALE")
        if sprite_render_scale:
            command.insert(
                command.index("-t"),
                f"--dart-define=ZARVAN_BENCH_SPRITE_RENDER_SCALE={sprite_render_scale}",
            )
        if os.environ.get("ZARVAN_BENCH_AUTO_SPRITE_LOD", "").lower() in {"1", "true", "yes"}:
            command.insert(
                command.index("-t"),
                "--dart-define=ZARVAN_BENCH_AUTO_SPRITE_LOD=true",
            )
        lod_limit = os.environ.get("ZARVAN_BENCH_SPRITE_LOD_MAX_DIMENSION_PX")
        if lod_limit:
            command.insert(
                command.index("-t"),
                f"--dart-define=ZARVAN_BENCH_SPRITE_LOD_MAX_DIMENSION_PX={lod_limit}",
            )
        print(f"\n$ {' '.join(command)}", flush=True)
        process = subprocess.Popen(
            command,
            cwd=host,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
        )
        chunks: list[str] = []
        started = False
        complete = False
        try:
            assert process.stdout is not None
            for line in process.stdout:
                print(line, end="", flush=True)
                if START_MARKER in line:
                    started = True
                    chunks.clear()
                elif CHUNK_PREFIX in line and started:
                    chunks.append(line.split(CHUNK_PREFIX, 1)[1].strip())
                elif END_MARKER in line and started:
                    complete = True
                    break
            if complete and process.poll() is None:
                process.send_signal(signal.SIGINT)
            try:
                process.wait(timeout=12)
            except subprocess.TimeoutExpired:
                process.terminate()
                process.wait(timeout=5)
            if not complete:
                raise RuntimeError("The phone run ended without a complete Bunnymark JSON report.")
            report = json.loads("".join(chunks))
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=5)

    report["deviceName"] = device_name
    report["deviceId"] = device_id
    report["targetPlatform"] = device.get("targetPlatform")
    report["emulator"] = bool(device.get("emulator", False))
    return report


def update_dataset(desktop: dict[str, Any], device_report: dict[str, Any] | None) -> None:
    previous = json.loads(DATA_PATH.read_text(encoding="utf-8")) if DATA_PATH.exists() else {}
    if previous.get("publicComparison"):
        desktop["publicComparison"] = previous["publicComparison"]
    if previous.get("sameDeviceComparison"):
        desktop["sameDeviceComparison"] = previous["sameDeviceComparison"]
    if device_report is not None:
        desktop["deviceRuns"] = {
            "deviceName": device_report.get("deviceName"),
            "deviceId": device_report.get("deviceId"),
            "targetPlatform": device_report.get("targetPlatform"),
            "emulator": device_report.get("emulator", False),
            "capturedAtUtc": device_report.get("environment", {}).get("timestampUtc"),
            "environment": device_report.get("environment", {}),
            "results": device_report.get("results", []),
        }
    elif previous.get("deviceRuns"):
        # Preserve the last phone capture and its timestamp if this run is desktop-only.
        desktop["deviceRuns"] = previous["deviceRuns"]
    DATA_PATH.write_text(json.dumps(desktop, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def print_results(data: dict[str, Any]) -> None:
    device = data.get("deviceRuns")
    print("\nUpdated Bunnymark results (milliseconds):")
    if device:
        print(f"Phone: {device.get('deviceName')} · captured {device.get('capturedAtUtc', 'date unavailable')}")
    print("| Sprites | Desktop mean / median / P95 CPU paint | Phone median / P95 GPU raster |")
    print("|---:|---:|---:|")
    device_results = {item.get("entityCount"): item for item in device.get("results", [])} if device else {}
    for result in data.get("results", []):
        count = result.get("entityCount", "—")
        stats = result["stats"]
        mobile = device_results.get(count)
        if mobile:
            mobile_stats = mobile["stats"]
            phone_values = f"{mobile_stats['medianMs']:.3f} / {mobile_stats['p95Ms']:.3f}"
        else:
            phone_values = "—"
        print(f"| {count:,} | {stats['meanMs']:.3f} / {stats['medianMs']:.3f} / {stats['p95Ms']:.3f} | {phone_values} |")
    print(f"\nUpdated files: {DATA_PATH.relative_to(ROOT)}, docs/img/bunnymark-engine-comparison.svg, README and English/Persian docs.")


def push_update() -> bool:
    managed = {
        "docs/data/zarvan_godot_bunnymark.json",
        "docs/img/bunnymark-engine-comparison.svg",
        "README.md",
        "docs/benchmarks.md",
        "docs/fa/benchmarks.md",
    }
    staged = subprocess.run(
        ["git", "diff", "--cached", "--name-only"],
        cwd=ROOT,
        check=True,
        text=True,
        stdout=subprocess.PIPE,
    ).stdout.splitlines()
    unrelated = sorted(set(staged) - managed)
    if unrelated:
        raise RuntimeError(
            "Unrelated files are already staged; unstage or commit them before pushing benchmark data: "
            + ", ".join(unrelated)
        )
    branch = run(["git", "branch", "--show-current"]).strip()
    if not branch:
        raise RuntimeError("Cannot push benchmark data while HEAD is detached.")
    files = sorted(managed)
    run(["git", "add", "--", *files])
    changed = subprocess.run(["git", "diff", "--cached", "--quiet", "--", *files], cwd=ROOT)
    if changed.returncode == 0:
        print("There are no new benchmark data changes to commit.")
        return False
    if changed.returncode != 1:
        raise RuntimeError("Could not inspect staged benchmark changes.")
    run(["git", "commit", "-m", "Update Bunnymark benchmark results"])
    run(["git", "push", "origin", branch])
    return True


def main() -> int:
    if not sys.stdin.isatty():
        raise RuntimeError("`make rebenchmark` is interactive; run it in a terminal.")
    run_device = ask_yes_no("Run the Bunnymark on a connected phone too?")
    device = choose_mobile_device() if run_device else None
    if run_device and device is None and not ask_yes_no("Continue with the desktop benchmark only?"):
        print("Cancelled; no benchmark data was changed.")
        return 0

    desktop = run_desktop_benchmark()
    device_report = run_device_benchmark(device) if device is not None else None
    update_dataset(desktop, device_report)
    python = str(SITE_PYTHON if SITE_PYTHON.exists() else Path(sys.executable))
    run([python, "tool/gen_bunnymark_comparison_chart.py"])
    run([python, "tool/build_site.py", "--strict", "--check"])
    latest = json.loads(DATA_PATH.read_text(encoding="utf-8"))
    print_results(latest)
    if ask_yes_no("Commit and push this benchmark data update to the current branch?"):
        if push_update():
            print("Benchmark data update pushed.")
    else:
        print("Benchmark data is updated locally and was not committed or pushed.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (KeyboardInterrupt, EOFError):
        print("\nCancelled.", file=sys.stderr)
        raise SystemExit(130)
    except Exception as error:  # noqa: BLE001 - command-line runner reports actionable errors.
        print(f"rebenchmark failed: {error}", file=sys.stderr)
        raise SystemExit(1)
