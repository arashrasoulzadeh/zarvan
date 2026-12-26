---
title: "Scoped gameplay variables in ZARVAN Core"
description: "Declare typed variables, observe changes and inspect sandbox worlds through agent operations."
date: "2026-12-26"
---

# Scoped gameplay variables in ZARVAN Core

ZARVAN Core now provides a variable store for game, scene and entity values. Definitions carry types and defaults, with optional constraints and writer permissions. Hooks, listeners and triggers respond to changes in a defined order.

World snapshots can preserve values and entity template bindings. Persistent agent servers can inspect sandbox values with `variable.list` and `variable.read`, and preview or apply writes with `variable.preview` and `variable.write`.

The host currently manages game values across scene transitions. Studio editing and authored actions and conditions remain in the [PRD](../../docs/proposals/variable-store-prd.md). The [core guide](../../packages/zarvan_core/README.md#scoped-variable-store) shows how to use the store.
