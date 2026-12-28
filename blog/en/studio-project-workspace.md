---
title: "A unified project workspace for ZARVAN games with or without levels"
description: "Browse Dart, JSON, images, audio, and config files together, trace dependency links, edit schema-checked JSON trees, and run entrypoints from ZARVAN Studio."
date: "2026-12-26"
---

# A unified project workspace for ZARVAN games with or without levels

Not every 2D game revolves around a tile-based level editor. Quiz games, idle games, puzzle loops, and card battlers live mostly in Dart code, JSON tables, audio banks, and configuration files. ZARVAN Studio's **Project workspace** is designed so those projects get the same structured tooling as platformers and RPGs.

## One project-wide view across every file type

Instead of jumping between a code IDE, a file manager, and separate JSON tools, the Project workspace lists Dart sources, JSON data, images, audio clips, and configuration files in a single searchable index. That matters as projects grow past a few dozen files: you can locate a stray sound effect or an outdated prefab table in seconds without knowing which folder originally owned it.

## Tracing real dependencies

The dependency view parses resolved Dart directives (`import`, `export`, `part`) and JSON file paths to build a navigable graph of how your project connects. Selecting any node highlights two things immediately:

- **Incoming links:** which files depend on this script, prefab, or asset.
- **Outgoing links:** what this file pulls in to run or render.

Because this view relies on static resolution, **dynamic runtime string paths and external pub packages are intentionally outside its scope**. It catches concrete dead files and risky renames cleanly without inventing false connections.

## Schema-checked JSON editing

Hand-editing deeply nested JSON files is an easy way to ship a typo that only fails at runtime. Studio provides a dedicated JSON tree editor with:

- Fast search across keys and values
- Full undo/redo history
- Bulk scalar replacement for quick balancing passes
- Validation against a local schema before saving

For game designers or coding agents editing balance tables, dialog scripts, or level metadata, schema checks catch missing keys and wrong value types immediately rather than during playtesting.

## Running Dart and Flutter entrypoints

The **Run** tab launches a chosen Dart or Flutter entrypoint directly inside Studio and streams stdout and stderr in place. Whether you are testing a pure-Dart headless simulation, running a CLI tool, or booting the full game app, output stays right beside the files you are editing.

For keyboard shortcuts, project templates, and platform notes, read the [Studio user guide](../../docs/studio/user-guide.md).

## Who benefits most

- **Code- and data-first games:** quiz, idle, puzzle, and card projects get full search, dependency tracking, and JSON schema validation without needing a tilemap level.
- **Mixed teams:** designers can adjust balance tables safely in the JSON tree editor while developers run Dart/Flutter entrypoints side by side.
