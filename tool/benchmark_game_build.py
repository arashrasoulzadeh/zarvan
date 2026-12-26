#!/usr/bin/env python3
"""Measure a real game build in a disposable copy. Requires a working ZARVAN CLI."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", required=True, type=Path)
    parser.add_argument("--cli", default="zarvan")
    parser.add_argument("--target", default="web")
    parser.add_argument("--offline", action="store_true")
    parser.add_argument("--change-file", help="Relative Dart file to change in the copy")
    args = parser.parse_args()
    source = args.project.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="zarvan-game-bench-") as temp:
        project = Path(temp) / "game"
        shutil.copytree(source, project, symlinks=True, ignore=shutil.ignore_patterns(
            ".git", ".dart_tool", ".zarvan", "build", ".studio", "ephemeral", ".symlinks",
            ".flutter-plugins", ".flutter-plugins-dependencies"))
        for path in project.rglob("*"):
            if path.is_symlink():
                raise SystemExit(f"Benchmark does not support symbolic links: {path}")
        overrides = project / "pubspec_overrides.yaml"
        if overrides.exists():
            def absolute_path(match):
                value = match.group(2).strip().strip("\"'")
                path = Path(value)
                if not path.is_absolute():
                    path = (source / path).resolve()
                return match.group(1) + json.dumps(str(path))
            text = re.sub(r"^(\s*path:\s*)([^\n]+)$", absolute_path,
                          overrides.read_text(), flags=re.MULTILINE)
            overrides.write_text(text)
        phases = ["cold", "unchanged"]
        if args.change_file:
            changed = (project / args.change_file).resolve(strict=True)
            if not changed.is_relative_to(project) or changed.suffix != ".dart":
                raise SystemExit("--change-file must be a Dart file inside the project")
            phases.append("source-changed")
        results = []
        for phase in phases:
            if phase == "source-changed":
                with changed.open("a", encoding="utf-8") as file:
                    file.write("\n")
            command = [args.cli, "build", args.target, "--project-dir", str(project),
                       "--release", "--json"]
            if args.offline:
                command.append("--offline")
            started = time.monotonic()
            result = subprocess.run(command, capture_output=True, text=True)
            elapsed = round((time.monotonic() - started) * 1000)
            try:
                events = [json.loads(line) for line in result.stdout.splitlines() if line.strip()]
            except ValueError:
                events = []
            terminal = next((event for event in reversed(events)
                             if event.get("kind") in ("pipelineSucceeded", "pipelineFailed")), {})
            steps = {event["stepId"]: {
                        "kind": event["kind"], "durationMs": event.get("durationMs"),
                        "cacheStatus": event.get("cacheStatus")}
                     for event in events if event.get("stepId") and event.get("kind")
                     in ("stepSucceeded", "stepFailed", "stepCacheHit", "stepBlocked")}
            results.append({"phase": phase, "wallMs": elapsed,
                            "exitCode": result.returncode,
                            "status": terminal.get("kind", "unknown"), "steps": steps})
            if result.returncode:
                print(json.dumps({"version": 1, "results": results}))
                raise SystemExit(result.returncode)
        print(json.dumps({"version": 1, "results": results}))


if __name__ == "__main__":
    main()
