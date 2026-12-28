#!/usr/bin/env python3
"""Generate cohesive, high-contrast SVG benchmark charts from docs/data/*.json.

Every chart uses a dark-slate rounded card so it renders cleanly on both light
and dark backgrounds (GitHub README, MkDocs site, Studio docs), and includes an
explicit directional pill badge ("↓ Lower is better" or "↑ Higher tier is better").

Usage:
  python3 tool/gen_polished_benchmark_charts.py
"""

from __future__ import annotations

import html
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "docs" / "data"
IMG_DIR = ROOT / "docs" / "img"

# Unified dark-slate design tokens
BG = "#0b1220"
BORDER = "#1e293b"
TRACK = "#162032"
GRID = "#233044"
INK = "#f8fafc"
TEXT = "#cbd5e1"
MUTED = "#94a3b8"

FONT_SANS = 'Inter,-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif'
FONT_MONO = '"JetBrains Mono","SF Mono",ui-monospace,SFMono-Regular,Menlo,monospace'


def svg_open(width: int, height: int, title: str, desc: str) -> list[str]:
    return [
        f'<svg xmlns="http://www.w3.org/2000/svg" role="img" aria-labelledby="title desc" '
        f'viewBox="0 0 {width} {height}" width="{width}" height="{height}">',
        f'  <title id="title">{html.escape(title)}</title>',
        f'  <desc id="desc">{html.escape(desc)}</desc>',
        f'  <rect x="0.75" y="0.75" width="{width - 1.5}" height="{height - 1.5}" rx="16" fill="{BG}" stroke="{BORDER}" stroke-width="1.5"/>',
        f'  <style>'
        f'.title{{font-family:{FONT_SANS};fill:{INK};font-size:19px;font-weight:700;letter-spacing:-0.01em}}'
        f'.subtitle{{font-family:{FONT_SANS};fill:{MUTED};font-size:12px}}'
        f'.label{{font-family:{FONT_SANS};fill:{TEXT};font-size:12.5px;font-weight:500}}'
        f'.sublabel{{font-family:{FONT_SANS};fill:{MUTED};font-size:10.5px}}'
        f'.mono{{font-family:{FONT_MONO};fill:{INK};font-size:11.5px;font-weight:600}}'
        f'.axis{{font-family:{FONT_MONO};fill:{MUTED};font-size:10.5px}}'
        f'.badge{{font-family:{FONT_SANS};font-size:11px;font-weight:700}}'
        f'.panel{{font-family:{FONT_SANS};fill:{INK};font-size:14px;font-weight:700}}'
        f'.footer{{font-family:{FONT_SANS};fill:{MUTED};font-size:10.5px}}'
        f'  </style>',
    ]


def pill_badge(x_right: float, y: float, label: str, fg: str, bg: str, border: str) -> str:
    width = max(124, len(label) * 6.8 + 24)
    x = x_right - width
    return (
        f'  <rect x="{x:.1f}" y="{y:.1f}" width="{width:.1f}" height="24" rx="12" '
        f'fill="{bg}" stroke="{border}" stroke-width="1"/>\n'
        f'  <text x="{x + width / 2:.1f}" y="{y + 15.8:.1f}" text-anchor="middle" '
        f'class="badge" fill="{fg}">{html.escape(label)}</text>'
    )


def build_gpu_grades_svg() -> None:
    raw = json.loads((DATA_DIR / "android_sm_s731b_2026-12-28.json").read_text(encoding="utf-8"))
    rd = [r for r in raw["results"] if r.get("suite") == "rendering_device"]
    counts = {144: 0, 120: 0, 60: 0, 30: 0, 0: 0}
    for r in rd:
        gc = int(r["extraMetrics"]["gradeCode"])
        counts[gc] = counts.get(gc, 0) + 1
    total = len(rd)
    width, height = 820, 390
    tiers = [
        ("144 FPS Lock", "P95 ≤ 6.9 ms · 0 jank", counts[144], "#22c55e", "#15803d"),
        ("120 FPS Lock", "P95 ≤ 8.3 ms · 0 jank", counts[120], "#38bdf8", "#0284c7"),
        ("60 FPS Lock", "P95 ≤ 16.7 ms · 0 jank", counts[60], "#eab308", "#a16207"),
        ("Over 60 Jank", "P95 > 16.7 ms or jank", counts[30], "#f97316", "#c2410c"),
        ("Critical Drop", "Severe frame drop", counts[0], "#ef4444", "#b91c1c"),
    ]
    lines = svg_open(
        width,
        height,
        f"ZARVAN Android GPU Grades ({total} Render Scenes)",
        f"Distribution of {total} fullscreen render scenes across FPS lock tiers on Samsung SM S731B. Higher count in the top green/blue tiers is better.",
    )
    lines.append(f'  <text x="28" y="38" class="title">Android GPU Grades — {total} Render Scenes</text>')
    lines.append('  <text x="28" y="58" class="subtitle">Samsung SM S731B · Exynos 2400e · Impeller Vulkan · 384×832 · P95 + 0 jank + dRSS &lt; 25 MB</text>')
    lines.append(pill_badge(width - 28, 22, "↑ More in green = better", "#4ade80", "#052e16", "#166534"))

    # Stacked overview bar
    stack_x, stack_y, stack_w, stack_h = 28, 80, width - 56, 18
    lines.append(f'  <rect x="{stack_x}" y="{stack_y}" width="{stack_w}" height="{stack_h}" rx="9" fill="{TRACK}"/>')
    lines.append(f'  <clipPath id="stackClip"><rect x="{stack_x}" y="{stack_y}" width="{stack_w}" height="{stack_h}" rx="9"/></clipPath>')
    lines.append('  <g clip-path="url(#stackClip)">')
    cursor = float(stack_x)
    for _, _, count, color, _ in tiers:
        seg = stack_w * count / total
        lines.append(f'    <rect x="{cursor:.1f}" y="{stack_y}" width="{seg:.1f}" height="{stack_h}" fill="{color}"/>')
        cursor += seg
    lines.append('  </g>')

    # Individual tier bars
    bar_x, bar_w = 240, 440
    scale_max = max(1, max(count for _, _, count, _, _ in tiers))
    for i, (name, budget, count, color, _) in enumerate(tiers):
        y = 126 + i * 44
        pct = 100.0 * count / total
        w = max(6.0, bar_w * count / scale_max)
        lines.append(f'  <circle cx="36" cy="{y + 11}" r="5" fill="{color}"/>')
        lines.append(f'  <text x="50" y="{y + 8}" class="label">{html.escape(name)}</text>')
        lines.append(f'  <text x="50" y="{y + 23}" class="sublabel">{html.escape(budget)}</text>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{bar_w}" height="22" rx="6" fill="{TRACK}"/>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{w:.1f}" height="22" rx="6" fill="{color}"/>')
        lines.append(f'  <text x="{bar_x + bar_w + 14}" y="{y + 15.5}" class="mono">{count:2d} / {total}</text>')
        lines.append(f'  <text x="{width - 28}" y="{y + 15.5}" text-anchor="end" class="axis">{pct:4.1f}%</text>')

    ge60 = counts[144] + counts[120] + counts[60]
    ge120 = counts[144] + counts[120]
    lines.append(f'  <line x1="28" y1="354" x2="{width - 28}" y2="354" stroke="{GRID}" stroke-width="1"/>')
    lines.append(f'  <text x="28" y="373" class="footer">{ge60 * 100.0 / total:.1f}% ({ge60} / {total}) lock at ≥ 60 FPS with zero jank · {ge120 * 100.0 / total:.1f}% ({ge120} / {total}) lock at ≥ 120 FPS · {counts[0]} critical drop.</text>')
    lines.append("</svg>")
    (IMG_DIR / "runtime-suite-comparison.svg").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_gpu_workload_svg() -> None:
    raw = json.loads((DATA_DIR / "android_sm_s731b_2026-12-28.json").read_text(encoding="utf-8"))
    by_id = {r["id"]: r for r in raw["results"]}
    selected = [
        ("mobile.render.parallax.5_layers", "Parallax · 5 layers", "#22c55e"),
        ("mobile.render.tilemap.128x128.cached", "TileMap cache · 128×128", "#22c55e"),
        ("mobile.render.sprites.batched.n10000", "Batched sprites · 10k", "#22c55e"),
        ("mobile.stress.tilemap_cache_zoom.512x512", "TileMap zoom · 512×512", "#22c55e"),
        ("algo.render.frame_pacing_soak.180f", "Frame pacing soak · 180f", "#22c55e"),
        ("unity2d.sprite_animation.10k_animated", "Sprite animation · 10k", "#22c55e"),
        ("unity2d.lighting_night_city.128_lights", "Night city · 128 lights", "#22c55e"),
        ("unity2d.ribbon_bullet_trails.2500_x16", "Ribbon trails · 2,500×16", "#38bdf8"),
        ("unity2d.rts_army.20k_units_selection", "RTS army · 20k units", "#38bdf8"),
        ("unity2d.platformer.huge_level_1024", "Platformer · 1M tile map", "#eab308"),
        ("unity2d.grand_finale.all_systems_60k", "Grand finale · 60k all", "#f97316"),
        ("unity2d.sprites_250k_static", "Sprites stress · 250k static", "#f97316"),
    ]
    width, height = 880, 148 + len(selected) * 34 + 34
    bar_x, bar_w, max_ms = 265, 460, 16.7
    top_grid, bot_grid = 104, 104 + len(selected) * 34

    lines = svg_open(
        width,
        height,
        "GPU Raster Time — Median and P95 (ms)",
        "On-device GPU raster median and P95 frame times in milliseconds across 12 representative render scenes on Samsung SM S731B. Lower is better.",
    )
    lines.append('  <text x="28" y="38" class="title">GPU Raster Time — Median &amp; P95 (ms)</text>')
    lines.append('  <text x="28" y="58" class="subtitle">Samsung SM S731B · Impeller Vulkan · 28 Dec 2026 · Dashed lines show 144 / 120 / 60 FPS budgets</text>')
    lines.append(pill_badge(width - 28, 22, "↓ Lower is better", "#38bdf8", "#082f49", "#0369a1"))

    # Legend
    lines.append('  <rect x="28" y="76" width="12" height="10" rx="3" fill="#38bdf8"/>')
    lines.append('  <text x="46" y="85" class="sublabel">Median GPU time</text>')
    lines.append('  <rect x="160" y="76" width="12" height="10" rx="3" fill="#38bdf8" opacity="0.35"/>')
    lines.append('  <text x="178" y="85" class="sublabel">P95 tail time</text>')
    lines.append('  <circle cx="275" cy="81" r="4" fill="#22c55e"/><text x="284" y="85" class="sublabel">144 FPS</text>')
    lines.append('  <circle cx="345" cy="81" r="4" fill="#38bdf8"/><text x="354" y="85" class="sublabel">120 FPS</text>')
    lines.append('  <circle cx="415" cy="81" r="4" fill="#eab308"/><text x="424" y="85" class="sublabel">60 FPS</text>')
    lines.append('  <circle cx="480" cy="81" r="4" fill="#f97316"/><text x="489" y="85" class="sublabel">Over 60 / Extreme</text>')

    # Grid ticks
    for tick in (0, 2, 4, 6, 8, 10, 12, 14, 16):
        x = bar_x + bar_w * tick / max_ms
        lines.append(f'  <line x1="{x:.1f}" y1="{top_grid}" x2="{x:.1f}" y2="{bot_grid}" stroke="{GRID}" stroke-width="1"/>')
        lines.append(f'  <text x="{x:.1f}" y="{bot_grid + 16}" text-anchor="middle" class="axis">{tick}</text>')

    # FPS budget guide lines
    for ms, lbl, color in ((6.94, "144", "#22c55e"), (8.33, "120", "#38bdf8"), (16.67, "60", "#eab308")):
        x = bar_x + bar_w * ms / max_ms
        lines.append(f'  <line x1="{x:.1f}" y1="{top_grid - 4}" x2="{x:.1f}" y2="{bot_grid}" stroke="{color}" stroke-width="1.2" stroke-dasharray="4 4" opacity="0.8"/>')
        lines.append(f'  <text x="{x:.1f}" y="{top_grid - 8}" text-anchor="middle" class="sublabel" fill="{color}">{lbl}</text>')

    for i, (rid, label, color) in enumerate(selected):
        ex = by_id[rid]["extraMetrics"]
        med = float(ex["gpuRasterMedianMs"])
        p95 = float(ex["gpuRasterP95Ms"])
        y = top_grid + 8 + i * 34
        med_w = max(2.0, min(bar_w, bar_w * med / max_ms))
        p95_w = max(2.0, min(bar_w, bar_w * p95 / max_ms))
        lines.append(f'  <circle cx="34" cy="{y + 9}" r="4" fill="{color}"/>')
        lines.append(f'  <text x="46" y="{y + 13}" class="label">{html.escape(label)}</text>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{bar_w}" height="18" rx="4" fill="{TRACK}"/>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{p95_w:.1f}" height="18" rx="4" fill="{color}" opacity="0.33"/>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{med_w:.1f}" height="18" rx="4" fill="{color}"/>')
        lines.append(f'  <text x="{width - 28}" y="{y + 13}" text-anchor="end" class="mono">{med:.2f} / {p95:.2f} ms</text>')

    lines.append(f'  <text x="28" y="{height - 14}" class="footer">Values shown as Median / P95 ms. Lower bars indicate more headroom within the 16.7 ms (60 FPS) and 6.9 ms (144 FPS) frame budgets.</text>')
    lines.append("</svg>")
    (IMG_DIR / "runtime-workload-snapshot.svg").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_cpu_physics_svg() -> None:
    raw = json.loads((DATA_DIR / "android_sm_s731b_2026-12-28.json").read_text(encoding="utf-8"))
    by_id = {r["id"]: r for r in raw["results"]}
    rows = [
        ("mobile.ecs.world_view.entities_with.10k", "WorldView query · 10k", "ecs"),
        ("mobile.physics.raycast_entities.hash.n10k", "Hash raycast · 50 rays / 10k", "physics"),
        ("algo.pathfinding.maze_astar.128x128_worst", "A* spiral maze · 128×128", "physics"),
        ("mobile.physics.raycast_tilemap.128x128", "TileMap raycast · 200 rays", "physics"),
        ("mobile.physics.find_near.hash.n10k", "Spatial findNear · 20q / 10k", "physics"),
        ("mobile.physics.pathfinding.find_path.128x128", "Grid pathfinding · 128×128", "physics"),
        ("algo.physics.rigid_stack.500_4iter", "Rigid stack · 500 bodies (4 it)", "physics"),
        ("mobile.ecs.query3.100k", "3-component query · 100k", "ecs"),
        ("mobile.stress.ecs_query_churn.200k_sparse", "Query churn · 200k sparse", "ecs"),
        ("mobile.ecs.fixed_step.n100000", "FixedStepper · 100k entities", "ecs"),
        ("algo.ecs.structural_churn.20k", "Structural churn · 20k", "ecs"),
        ("mobile.physics.rigid_body_2d.500", "RigidBodyWorld2D · 500 bodies", "physics"),
    ]
    colors = {"ecs": "#a78bfa", "physics": "#2dd4bf"}
    width, height = 880, 148 + len(rows) * 34 + 34
    bar_x, bar_w, max_ms = 275, 445, 5.5
    top_grid, bot_grid = 104, 104 + len(rows) * 34

    lines = svg_open(
        width,
        height,
        "Fastest 12 On-Device CPU & Physics Benchmarks (ms)",
        "Median and P95 times in milliseconds for the fastest 12 CPU, ECS, and physics benchmarks on Samsung SM S731B. Lower is better.",
    )
    lines.append('  <text x="28" y="38" class="title">Fastest 12 On-Device CPU &amp; Physics Benchmarks</text>')
    lines.append('  <text x="28" y="58" class="subtitle">Samsung SM S731B · Dart AOT (Profile) · 27 Dec 2026 · Sorted by median time</text>')
    lines.append(pill_badge(width - 28, 22, "↓ Lower is better", "#38bdf8", "#082f49", "#0369a1"))

    lines.append('  <rect x="28" y="76" width="12" height="10" rx="3" fill="#a78bfa"/><text x="46" y="85" class="sublabel">ECS (median)</text>')
    lines.append('  <rect x="135" y="76" width="12" height="10" rx="3" fill="#2dd4bf"/><text x="153" y="85" class="sublabel">Physics / Navigation (median)</text>')
    lines.append('  <rect x="332" y="76" width="12" height="10" rx="3" fill="#94a3b8" opacity="0.38"/><text x="350" y="85" class="sublabel">P95 tail</text>')

    for tick in (0, 1, 2, 3, 4, 5):
        x = bar_x + bar_w * tick / max_ms
        lines.append(f'  <line x1="{x:.1f}" y1="{top_grid}" x2="{x:.1f}" y2="{bot_grid}" stroke="{GRID}" stroke-width="1"/>')
        lines.append(f'  <text x="{x:.1f}" y="{bot_grid + 16}" text-anchor="middle" class="axis">{tick} ms</text>')

    for i, (rid, label, group) in enumerate(rows):
        row = by_id[rid]
        med = float(row["stats"]["medianMs"])
        p95 = float(row["stats"]["p95Ms"])
        color = colors[group]
        y = top_grid + 8 + i * 34
        med_w = max(3.0, min(bar_w, bar_w * med / max_ms))
        p95_w = max(3.0, min(bar_w, bar_w * p95 / max_ms))
        lines.append(f'  <circle cx="34" cy="{y + 9}" r="4" fill="{color}"/>')
        lines.append(f'  <text x="46" y="{y + 13}" class="label">{html.escape(label)}</text>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{bar_w}" height="18" rx="4" fill="{TRACK}"/>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{p95_w:.1f}" height="18" rx="4" fill="{color}" opacity="0.30"/>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{med_w:.1f}" height="18" rx="4" fill="{color}"/>')
        lines.append(f'  <text x="{width - 28}" y="{y + 13}" text-anchor="end" class="mono">{med:.3f} / {p95:.3f}</text>')

    lines.append(f'  <text x="28" y="{height - 14}" class="footer">Values shown as Median / P95 ms per operation. Units differ by test (pass, tick, path, query batch) — compare against each row\'s frame budget.</text>')
    lines.append("</svg>")
    (IMG_DIR / "runtime-scaling.svg").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_bunnymark_svg() -> None:
    data = json.loads((DATA_DIR / "zarvan_godot_bunnymark.json").read_text(encoding="utf-8"))
    godot_rows = {r["entityCount"] if "entityCount" in r else r["spriteCount"]: r for r in data["sameDeviceComparison"]["godot"]["results"]}
    zarvan_rows = {r["entityCount"]: r for r in data["deviceRuns"]["results"]}
    counts = [5000, 10000, 20000]

    width, height = 980, 470
    godot_color = "#60a5fa"
    zarvan_color = "#f59e0b"
    whisker_color = "#e2e8f0"

    lines = svg_open(
        width,
        height,
        "Bunnymark Comparison: Godot 4.5.1 vs ZARVAN (Same Phone)",
        "Median CPU and GPU frame timings with P95 whiskers for Godot 4.5.1 Mobile/Vulkan and ZARVAN Profile AOT/Impeller on Samsung SM S731B. Lower is better.",
    )
    lines.append('  <text x="32" y="38" class="title">Bunnymark: Godot 4.5.1 vs ZARVAN (Same Phone)</text>')
    lines.append('  <text x="32" y="58" class="subtitle">Samsung SM S731B · Vulkan · 30 warm-up frames · 5 s capture · Solid bar = Median · T-bar = P95</text>')
    lines.append(pill_badge(width - 32, 22, "↓ Lower is better", "#38bdf8", "#082f49", "#0369a1"))

    panels = [
        (
            64,
            "CPU render / paint (ms)",
            6.5,
            [0, 2, 4, 6],
            lambda n: (godot_rows[n]["renderCpu"]["medianMs"], godot_rows[n]["renderCpu"]["p95Ms"]),
            lambda n: (zarvan_rows[n]["extraMetrics"]["cpuPaintMedianMs"], zarvan_rows[n]["extraMetrics"]["cpuPaintP95Ms"]),
        ),
        (
            548,
            "GPU render / raster (ms)",
            15.0,
            [0, 4, 8, 12, 14],
            lambda n: (godot_rows[n]["renderGpu"]["medianMs"], godot_rows[n]["renderGpu"]["p95Ms"]),
            lambda n: (zarvan_rows[n]["extraMetrics"]["gpuRasterMedianMs"], zarvan_rows[n]["extraMetrics"]["gpuRasterP95Ms"]),
        ),
    ]
    plot_w, plot_top, plot_bot = 384, 114, 368
    plot_h = plot_bot - plot_top

    for left, heading, ymax, ticks, get_g, get_z in panels:
        lines.append(f'  <text x="{left}" y="96" class="panel">{html.escape(heading)}</text>')
        for t in ticks:
            y = plot_bot - plot_h * t / ymax
            lines.append(f'  <line x1="{left}" y1="{y:.1f}" x2="{left + plot_w}" y2="{y:.1f}" stroke="{GRID}" stroke-width="1"/>')
            lines.append(f'  <text x="{left - 10}" y="{y + 3.5:.1f}" text-anchor="end" class="axis">{t}</text>')

        group_w = plot_w / len(counts)
        for i, n in enumerate(counts):
            cx = left + group_w * (i + 0.5)
            g_med, g_p95 = get_g(n)
            z_med, z_p95 = get_z(n)
            bar_w = 34
            gap = 12
            bars = [
                (cx - bar_w - gap / 2, g_med, g_p95, godot_color),
                (cx + gap / 2, z_med, z_p95, zarvan_color),
            ]
            for bx, med, p95, color in bars:
                bh = max(2.0, plot_h * med / ymax)
                by = plot_bot - bh
                wy = max(plot_top, plot_bot - plot_h * p95 / ymax)
                lines.append(f'  <rect x="{bx:.1f}" y="{by:.1f}" width="{bar_w}" height="{bh:.1f}" rx="4" fill="{color}"/>')
                lines.append(f'  <line x1="{bx + bar_w / 2:.1f}" y1="{by:.1f}" x2="{bx + bar_w / 2:.1f}" y2="{wy:.1f}" stroke="{whisker_color}" stroke-width="1.6"/>')
                lines.append(f'  <line x1="{bx + bar_w / 2 - 6:.1f}" y1="{wy:.1f}" x2="{bx + bar_w / 2 + 6:.1f}" y2="{wy:.1f}" stroke="{whisker_color}" stroke-width="1.6"/>')
                # Label cleanly above the P95 whisker so nothing overlaps
                lines.append(f'  <text x="{bx + bar_w / 2:.1f}" y="{wy - 7:.1f}" text-anchor="middle" class="axis" fill="{INK}">{med:.2f}</text>')
            lines.append(f'  <text x="{cx:.1f}" y="{plot_bot + 22}" text-anchor="middle" class="label">{n:,} sprites</text>')

    # Legend centered at bottom
    leg_y = 414
    lines.append(f'  <rect x="255" y="{leg_y - 10}" width="13" height="13" rx="3" fill="{godot_color}"/>')
    lines.append(f'  <text x="275" y="{leg_y + 1}" class="label">Godot 4.5.1 (Mobile / Vulkan)</text>')
    lines.append(f'  <rect x="495" y="{leg_y - 10}" width="13" height="13" rx="3" fill="{zarvan_color}"/>')
    lines.append(f'  <text x="515" y="{leg_y + 1}" class="label">ZARVAN (Profile AOT / Impeller)</text>')
    lines.append(f'  <line x1="748" y1="{leg_y - 8}" x2="748" y2="{leg_y + 4}" stroke="{whisker_color}" stroke-width="1.8"/>')
    lines.append(f'  <line x1="742" y1="{leg_y - 8}" x2="754" y2="{leg_y - 8}" stroke="{whisker_color}" stroke-width="1.8"/>')
    lines.append(f'  <text x="762" y="{leg_y + 1}" class="label">P95</text>')
    lines.append(f'  <text x="32" y="{height - 16}" class="footer">Labels above whiskers show median ms. Read CPU and GPU panels separately: Godot RenderingServer timers and Flutter FrameTiming cover slightly different scopes.</text>')
    lines.append("</svg>")
    (IMG_DIR / "bunnymark-engine-comparison.svg").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_postfx_web_svg() -> None:
    data = json.loads((DATA_DIR / "postfx-benchmark.json").read_text(encoding="utf-8"))
    presets = data["presets"]
    before = data["before_pixel_cap"]["avg"]
    after = data["after_pixel_cap"]["avg"]

    width, height = 820, 128 + len(presets) * 42 + 34
    bar_x, bar_w, max_ms = 210, 480, 40.0
    top_grid, bot_grid = 104, 104 + len(presets) * 42

    lines = svg_open(
        width,
        height,
        "Post-Processing Frame Time on Web (ms)",
        "Web CanvasKit post-processing frame time before and after capping snapshots at 1.6 MP. Lower is better.",
    )
    lines.append('  <text x="28" y="38" class="title">Post-FX Frame Time — Web (ms/frame)</text>')
    lines.append('  <text x="28" y="58" class="subtitle">Apple M1 Pro · Chrome CanvasKit · 400 sprites · Before (5.2 MP) vs After (1.6 MP cap)</text>')
    lines.append(pill_badge(width - 28, 22, "↓ Lower is better", "#38bdf8", "#082f49", "#0369a1"))

    lines.append('  <rect x="28" y="76" width="12" height="10" rx="3" fill="#64748b"/><text x="46" y="85" class="sublabel">Before: 5.2 MP snapshot</text>')
    lines.append('  <rect x="200" y="76" width="12" height="10" rx="3" fill="#f59e0b"/><text x="218" y="85" class="sublabel">After: capped 1.6 MP (default)</text>')

    for tick in (0, 10, 20, 30, 40):
        x = bar_x + bar_w * tick / max_ms
        lines.append(f'  <line x1="{x:.1f}" y1="{top_grid}" x2="{x:.1f}" y2="{bot_grid}" stroke="{GRID}" stroke-width="1"/>')
        lines.append(f'  <text x="{x:.1f}" y="{bot_grid + 16}" text-anchor="middle" class="axis">{tick} ms</text>')

    x60 = bar_x + bar_w * 16.67 / max_ms
    lines.append(f'  <line x1="{x60:.1f}" y1="{top_grid - 4}" x2="{x60:.1f}" y2="{bot_grid}" stroke="#22c55e" stroke-width="1.2" stroke-dasharray="4 4"/>')
    lines.append(f'  <text x="{x60:.1f}" y="{top_grid - 8}" text-anchor="middle" class="sublabel" fill="#22c55e">60 FPS (16.7)</text>')

    for i, name in enumerate(presets):
        y = top_grid + 6 + i * 42
        b_val, a_val = float(before[i]), float(after[i])
        bw = max(2.0, bar_w * b_val / max_ms)
        aw = max(2.0, bar_w * a_val / max_ms)
        lines.append(f'  <text x="196" y="{y + 18}" text-anchor="end" class="label">{html.escape(name)}</text>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{bw:.1f}" height="12" rx="3" fill="#64748b"/>')
        lines.append(f'  <text x="{bar_x + bw + 8:.1f}" y="{y + 10}" class="axis">{b_val:.2f} ms</text>')
        lines.append(f'  <rect x="{bar_x}" y="{y + 15}" width="{aw:.1f}" height="12" rx="3" fill="#f59e0b"/>')
        lines.append(f'  <text x="{bar_x + aw + 8:.1f}" y="{y + 25}" class="axis" fill="{INK}">{a_val:.2f} ms</text>')

    lines.append(f'  <text x="28" y="{height - 14}" class="footer">Capping snapshot resolution at 1.6 MP cuts heavy shader frame time by ~60–65% on high-DPI web displays.</text>')
    lines.append("</svg>")
    (IMG_DIR / "postfx-frame-time.svg").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_postfx_phone_svg() -> None:
    data = json.loads((DATA_DIR / "postfx-benchmark.json").read_text(encoding="utf-8"))
    dev = data["device_android"]
    presets = dev["presets"]
    avgs = dev["avg"]
    fps_list = dev["fps"]

    width, height = 820, 128 + len(presets) * 34 + 34
    bar_x, bar_w, max_ms = 210, 460, 28.0
    top_grid, bot_grid = 104, 104 + len(presets) * 34

    lines = svg_open(
        width,
        height,
        "Post-Processing Frame Time on Android Phone (ms)",
        "Native Impeller post-processing frame time per preset on Samsung SM S731B with 120 FPS and 60 FPS budgets. Lower is better.",
    )
    lines.append('  <text x="28" y="38" class="title">Post-FX Frame Time — Android Phone (ms)</text>')
    lines.append('  <text x="28" y="58" class="subtitle">Samsung SM S731B · 120 Hz · Profile AOT (Impeller) · 400 sprites · Cool battery baseline</text>')
    lines.append(pill_badge(width - 28, 22, "↓ Lower is better", "#38bdf8", "#082f49", "#0369a1"))

    lines.append('  <circle cx="34" cy="81" r="4" fill="#22c55e"/><text x="44" y="85" class="sublabel">≤ 8.3 ms (120 FPS)</text>')
    lines.append('  <circle cx="170" cy="81" r="4" fill="#eab308"/><text x="180" y="85" class="sublabel">≤ 16.7 ms (60 FPS)</text>')
    lines.append('  <circle cx="310" cy="81" r="4" fill="#ef4444"/><text x="320" y="85" class="sublabel">&gt; 16.7 ms (drops below 60)</text>')

    for tick in (0, 5, 10, 15, 20, 25):
        x = bar_x + bar_w * tick / max_ms
        lines.append(f'  <line x1="{x:.1f}" y1="{top_grid}" x2="{x:.1f}" y2="{bot_grid}" stroke="{GRID}" stroke-width="1"/>')
        lines.append(f'  <text x="{x:.1f}" y="{bot_grid + 16}" text-anchor="middle" class="axis">{tick}</text>')

    for ms, lbl, color in ((8.33, "120 FPS", "#22c55e"), (16.67, "60 FPS", "#eab308")):
        x = bar_x + bar_w * ms / max_ms
        lines.append(f'  <line x1="{x:.1f}" y1="{top_grid - 4}" x2="{x:.1f}" y2="{bot_grid}" stroke="{color}" stroke-width="1.2" stroke-dasharray="4 4"/>')
        lines.append(f'  <text x="{x:.1f}" y="{top_grid - 8}" text-anchor="middle" class="sublabel" fill="{color}">{lbl}</text>')

    for i, name in enumerate(presets):
        val = float(avgs[i])
        fps = float(fps_list[i])
        color = "#22c55e" if val <= 8.33 else ("#eab308" if val <= 16.67 else "#ef4444")
        y = top_grid + 8 + i * 34
        bw = max(3.0, bar_w * val / max_ms)
        lines.append(f'  <text x="196" y="{y + 13}" text-anchor="end" class="label">{html.escape(name)}</text>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{bar_w}" height="18" rx="4" fill="{TRACK}"/>')
        lines.append(f'  <rect x="{bar_x}" y="{y}" width="{bw:.1f}" height="18" rx="4" fill="{color}"/>')
        lines.append(f'  <text x="{width - 28}" y="{y + 13}" text-anchor="end" class="mono">{val:.2f} ms ({fps:.0f} fps)</text>')

    lines.append(f'  <text x="28" y="{height - 14}" class="footer">CRT at 0.5× scale keeps 120 FPS (5.58 ms). Full-resolution multi-pass shaders trade frame time for visual fidelity.</text>')
    lines.append("</svg>")
    (IMG_DIR / "postfx-phone-frame-time.svg").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_postfx_pixels_svg() -> None:
    data = json.loads((DATA_DIR / "postfx-benchmark.json").read_text(encoding="utf-8"))
    mps = data["snapshot_cost"]["megapixels"]
    extra = data["snapshot_cost"]["extra_ms"]

    width, height = 740, 340
    left, right, top, bot = 72, 680, 92, 268
    plot_w, plot_h = right - left, bot - top
    max_x, max_y = 6.0, 36.0

    lines = svg_open(
        width,
        height,
        "Post-Processing Snapshot Cost vs Megapixels",
        "Extra milliseconds per frame added above the no-effect baseline as snapshot resolution grows from 1.3 MP to 5.2 MP. Lower is better.",
    )
    lines.append('  <text x="28" y="38" class="title">Snapshot Cost vs Resolution (Megapixels)</text>')
    lines.append('  <text x="28" y="58" class="subtitle">Extra frame time (ms) above the 3.0 ms no-effect baseline · Scales nearly linearly with pixels</text>')
    lines.append(pill_badge(width - 28, 22, "↓ Lower is better", "#38bdf8", "#082f49", "#0369a1"))

    for tick in (0, 9, 18, 27, 36):
        y = bot - plot_h * tick / max_y
        lines.append(f'  <line x1="{left}" y1="{y:.1f}" x2="{right}" y2="{y:.1f}" stroke="{GRID}" stroke-width="1"/>')
        lines.append(f'  <text x="{left - 12}" y="{y + 4:.1f}" text-anchor="end" class="axis">{tick}</text>')
    for tick in range(0, 7):
        x = left + plot_w * tick / max_x
        lines.append(f'  <line x1="{x:.1f}" y1="{top}" x2="{x:.1f}" y2="{bot}" stroke="{GRID}" stroke-width="1" stroke-dasharray="3 5"/>')
        lines.append(f'  <text x="{x:.1f}" y="{bot + 20}" text-anchor="middle" class="axis">{tick} MP</text>')

    pts = [(left + plot_w * mx / max_x, bot - plot_h * ey / max_y, mx, ey) for mx, ey in zip(mps, extra)]
    area = f"M {pts[0][0]:.1f},{bot} " + " ".join(f"L {x:.1f},{y:.1f}" for x, y, _, _ in pts) + f" L {pts[-1][0]:.1f},{bot} Z"
    lines.append(f'  <path d="{area}" fill="#f59e0b" opacity="0.12"/>')
    poly = " ".join(f"{x:.1f},{y:.1f}" for x, y, _, _ in pts)
    lines.append(f'  <polyline points="{poly}" fill="none" stroke="#f59e0b" stroke-width="3" stroke-linejoin="round"/>')
    for x, y, mx, ey in pts:
        lines.append(f'  <circle cx="{x:.1f}" cy="{y:.1f}" r="6" fill="#0b1220" stroke="#f59e0b" stroke-width="3"/>')
        dx, dy, anchor = (0, -14, "middle") if mx < 5 else (-10, -14, "end")
        if abs(mx - 1.3) < 0.05:
            dx, dy, anchor = -8, -14, "start"
        elif abs(mx - 1.6) < 0.05:
            dx, dy, anchor = 10, 6, "start"
        lines.append(f'  <text x="{x + dx:.1f}" y="{y + dy:.1f}" text-anchor="{anchor}" class="mono">{mx:.1f} MP · +{ey:.1f} ms</text>')

    lines.append(f'  <text x="28" y="{height - 16}" class="footer">Capping the offscreen snapshot at 1.6 MP prevents 4K/Retina screens from paying a +32 ms GPU readback penalty.</text>')
    lines.append("</svg>")
    (IMG_DIR / "postfx-cost-vs-pixels.svg").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    IMG_DIR.mkdir(parents=True, exist_ok=True)
    build_gpu_grades_svg()
    build_gpu_workload_svg()
    build_cpu_physics_svg()
    build_bunnymark_svg()
    build_postfx_web_svg()
    build_postfx_phone_svg()
    build_postfx_pixels_svg()
    print("Regenerated 7 polished benchmark SVGs in", IMG_DIR)


if __name__ == "__main__":
    main()
