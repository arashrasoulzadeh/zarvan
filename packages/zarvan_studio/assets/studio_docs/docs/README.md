---
template: home.html
hide:
  - toc
---

<section class="zv-landing" markdown>

<div class="zv-landing__hero" markdown>
<div class="zv-landing__copy" markdown>
<p class="zv-kicker">ZARVAN · DART · 2D · AGENT-NATIVE</p>

# Where worlds begin.

Build deterministic 2D games with a pure-Dart simulation and physics package, a Flutter rendering shell, desktop Studio, and 115+ validated operations for both humans and AI agents.

<div class="zv-landing__actions" markdown>
[:material-arrow-right: **Get started**](getting-started.md){ .md-button .md-button--primary }
[:material-play-circle-outline: **Live showcase**](showcase.md){ .md-button }
[:material-robot-outline: **Agent hub**](agents.md){ .md-button }
</div>
</div>
<div class="zv-landing__showcase" markdown>
<img src="img/studio-level-editor.png" alt="ZARVAN Studio level editor" loading="eager">
<div class="zv-showcase__caption"><strong>Simulation first.</strong><span>Visual Studio, 9 packages, pure-Dart core.</span></div>
</div>
</div>

<div class="zv-landing__proof" markdown>
<span>Pure Dart core</span><span>9 modular packages</span><span>115+ MCP · REST · CLI ops</span><span>Fixed-timestep ECS</span><span>Android · iOS · Web · Desktop</span>
</div>

<div class="zv-landing__section-head" markdown>
<p class="zv-kicker">Choose your track</p>
## Documentation built around how you work.
</div>

<div class="zv-landing__principles" markdown>
<div markdown><span class="zv-number">01 / GAME MAKERS</span>
### Create & author visually
Scaffold games with `zarvan create`, build levels and dialogue graphs in [ZARVAN Studio](desktop-apps.md), edit JSON snapshots, and pack `.zarvanasset` bundles.

[Guide for game makers →](guides/for-users.md)
</div>
<div markdown><span class="zv-number">02 / DART DEVELOPERS</span>
### Deterministic pure-Dart ECS
Write fixed-timestep systems, seeded randomness, and headless tests in `zarvan_core`; use `zarvan_physics` for generic movement and collision, `zarvan_rendering` for drawing, and `zarvan_flutter` for lifecycle and platform services on mobile, web, and desktop.

[Guide for developers →](guides/for-developers.md)
</div>
<div markdown><span class="zv-number">03 / AI AGENTS</span>
### Observe, validate, act, replay
Query live schemas over MCP, REST, JSON-RPC, or CLI; preview diffs before file writes; or drive entities through `WorldView` and `Behavior`.

[Open the Agent hub →](agents.md)
</div>
</div>

<div class="zv-landing__split" markdown>
<div markdown>
<p class="zv-kicker">The first five minutes</p>
## From world to inspectable snapshot.
Create entities, advance the simulation with a fixed step, and serialize the world (including RNG state) to plain JSON. The same core runs headlessly in CI, on a server, or inside Flutter.

[:octicons-arrow-right-24: Read the architecture](concepts/architecture.md) · [:octicons-arrow-right-24: Browse 9 packages](packages.md)
</div>
<div class="zv-code-card" markdown>
```dart
final game = GameBuilder.create(width: 320, height: 240, fixedStep: 1 / 60);
game.spawn([Position(10, 10), Velocity(60, 0)]);
game.update(1 / 60);

final state = game.world.toJson();
```
<span>One tick. One inspectable JSON snapshot.</span>
</div>
</div>

<div class="zv-landing__cta" markdown>
<div markdown><p class="zv-kicker">Keep exploring</p>## Jump straight into code, demos, or Persian docs.</div>
<div class="zv-landing__links" markdown>
[:material-rocket-launch: **Start building**](getting-started.md){ .md-button .md-button--primary }
[:material-school-outline: **9 Tutorials**](tutorials/README.md){ .md-button }
[:material-code-tags: **Examples**](examples/README.md){ .md-button }
[:material-speedometer: **Benchmarks**](benchmarks.md){ .md-button }
[:material-translate: **فارسی**](fa/index.md){ .md-button }
</div>
</div>
</section>
