---
title: "zarvan_eye"
description: "Pure Dart client for the Eye analytics collector with batching, durable offline queueing, installation identity, PII redaction, and game lifecycle helpers."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">PURE DART · SERVICE PACKAGE · DEPENDS ON http ONLY</p>

# zarvan_eye

**Runtime:** pure Dart (no Flutter) · **Audience:** game makers, backend &amp; CLI developers · **Depends on:** `http` only

A Flutter-free Dart client for the [Eye analytics collector](https://github.com/arashrasoulzadeh/eye). Use it from a Flutter game, a headless simulation, a backend service, or a CLI tool. It handles launch sessions, anonymous installation identity, bounded batching, durable offline queues, PII key redaction, and foreground activity tracking.

</div>

## What's inside

| Export | Kind | What it does |
|---|---|---|
| `EyeClient` | Analytics client | `EyeClient.init`, `ensureSession`, `track`, `identify`, `login`, `logout`, `clearIdentity`, `flush`, and `close`, plus typed game helpers (`levelStarted`, `levelCompleted`, `levelFailed`, `purchase`, `adWatched`, `trackError`, `achievementUnlocked`, `quest`, `checkpointReached`, `currencyChanged`, `itemAcquired`, `tutorialStep`). |
| `EyeOptions` | Configuration | Sets `endpoint`, `apiKey`, `tenantId`, `maxBufferSize` (default `1000`), `batchSize` (default `20`), `flushInterval` (default `5s`), `metadata`, `maxPayloadBytes` (default `64 KiB`), `redactKeys`, `installationStore`, `queueStore`, and optional `httpClient`. |
| `EyeInstallationStore`, `EyeQueueStore` | Storage interfaces | Persistence contracts you back with `shared_preferences` or a local JSON file; `zarvan_eye` picks no storage dependency. |
| `MemoryEyeInstallationStore`, `MemoryEyeQueueStore` | In-memory stores | Non-persistent implementations for unit tests and short-lived processes. |
| `GameActivity` | Lifecycle tracker | Emits `game_focused`, `game_blurred`, `game_idle`, `game_resumed`, and periodic/final `game_time` events using `idleAfter` and `heartbeat` timers. |
| `EyeEvent`, `EyeRequestException` | Data &amp; error types | Serializable `/ingest` wire event (`toJson`/`fromJson`) and HTTP rejection exception. |

## Quick example

```dart
import 'package:zarvan_eye/zarvan_eye.dart';

Future<void> runWithAnalytics() async {
  final eye = await EyeClient.init(
    EyeOptions(
      endpoint: const String.fromEnvironment('EYE_ENDPOINT'),
      apiKey: const String.fromEnvironment('EYE_API_KEY'),
      tenantId: 'my-game',
      installationStore: MemoryEyeInstallationStore(), // swap for durable storage in production
      queueStore: MemoryEyeQueueStore(),
      metadata: const {'app_version': '1.0.0', 'platform': 'macos'},
      redactKeys: const {'email', 'token', 'password'},
    ),
  );

  final activity = GameActivity(eye);
  eye.levelStarted('forest_01');
  eye.currencyChanged('gold', 50, spent: false);
  eye.levelCompleted('forest_01', duration: const Duration(seconds: 42));

  // On shutdown:
  activity.close();
  await eye.flush();
  eye.close();
}
```

## Caveats and best practices

!!! warning "Keep one `EyeClient` per process and initialize once"
    Call `await EyeClient.init(...)` once at startup before creating scenes — do not create a new client per scene. `init` performs three tasks before returning: loads or creates a durable `anonymous_user_id`, establishes the launch session (`ensureSession`), and restores any events left in `EyeQueueStore`. Calling `track()` directly on `EyeClient(...)` before `ensureSession()` succeeds throws a `StateError`.

!!! note "Offline queueing and flush behavior"
    When `EyeQueueStore` is supplied, every `track()` call persists the bounded buffer (up to `maxBufferSize`, dropping the oldest event if full). If `flush()` fails due to a network or collector error, the in-flight batch is re-inserted at the front of the buffer and written back to `queueStore` for retry; malformed queued records are skipped on restore and concurrent `flush()` calls are coalesced.

!!! tip "PII redaction and payload bounds"
    Add sensitive field names to `EyeOptions.redactKeys` — matching keys (case-insensitive) in `payload` and `dims` are replaced with `'[REDACTED]'` before leaving the client. Payloads exceeding `maxPayloadBytes` throw an `ArgumentError` in `track()`. Use `login()` / `logout()` to attach or clear an authenticated `user_id` while preserving the installation-wide `anonymous_user_id`.

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git, the same way `zarvan create` wires generated projects:

```yaml
dependencies:
  zarvan_eye:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_eye
      ref: main
```

## Next steps

- Read [Analytics and error reporting](../concepts/analytics-and-errors.md) for engine-wide analytics and error reporting architecture.
- See how `zarvan_quiz` bridges session events with `QuizAnalyticsObserver` in [`zarvan_quiz`](zarvan_quiz.md).
- See [Source and README](../../packages/zarvan_eye/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_eye)), [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_eye/CHANGELOG.md), and [All packages](../packages.md).
