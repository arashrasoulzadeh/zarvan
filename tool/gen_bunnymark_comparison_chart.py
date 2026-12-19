#!/usr/bin/env python3
"""Generate the official Godot / ZARVAN Bunnymark comparison SVG."""

import json
import math
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "docs/data/zarvan_godot_bunnymark.json"
OUTPUT = ROOT / "docs/img/bunnymark-engine-comparison.svg"

data = json.loads(DATA.read_text())
godot = data["publicComparison"]["godotBenchmarks"]
zarvan = {str(r["entityCount"]): r["stats"] for r in data["results"]}
device_run = data.get("deviceRuns")
same_device = data.get("sameDeviceComparison")
device = {
    str(r["entityCount"]): r["stats"]
    for r in (device_run or {}).get("results", [])
}
godot_device = {
    str(r["spriteCount"]): r
    for r in (same_device or {}).get("godot", {}).get("results", [])
}


def update_table(path: Path, *, persian: bool = False) -> None:
    if same_device:
        if persian:
            headers = [
                "تعداد اسپرایت",
                "Godot · زمان CPU رندر · میانه / P95 (ms)",
                "زروان · زمان CPU رسم · میانه / P95 (ms)",
                "Godot · زمان GPU رندر · میانه / P95 (ms)",
                "زروان · زمان GPU رستر · میانه / P95 (ms)",
            ]
        else:
            device_name = same_device.get("deviceName", "phone")
            capture_date = str(same_device.get("capturedAtUtc", ""))[:10]
            suffix = f" · {device_name} · {capture_date}"
            headers = [
                "Sprite count",
                f"Godot CPU render · median / P95 (ms){suffix}",
                f"ZARVAN CPU paint · median / P95 (ms){suffix}",
                f"Godot GPU render · median / P95 (ms){suffix}",
                f"ZARVAN GPU raster · median / P95 (ms){suffix}",
            ]
        rows = [
            "<!-- BUNNYMARK_RESULTS_START -->",
            "| " + " | ".join(headers) + " |",
            "|" + "|".join(["---:"] + ["---"] * (len(headers) - 1)) + "|",
        ]
        for result in data["results"]:
            count = str(result["entityCount"])
            godot_result = godot_device.get(count)
            phone_result = device_run and next(
                (
                    item
                    for item in device_run.get("results", [])
                    if str(item.get("entityCount")) == count
                ),
                None,
            )
            values = [f"{int(count):,}"]
            for stats in (
                (godot_result or {}).get("renderCpu"),
                {
                    "medianMs": (phone_result or {}).get("extraMetrics", {}).get(
                        "cpuPaintMedianMs"
                    ),
                    "p95Ms": (phone_result or {}).get("extraMetrics", {}).get(
                        "cpuPaintP95Ms"
                    ),
                },
                (godot_result or {}).get("renderGpu"),
                (phone_result or {}).get("stats"),
            ):
                if stats and stats.get("medianMs") is not None and stats.get("p95Ms") is not None:
                    values.append(f"{stats['medianMs']:.3f} / {stats['p95Ms']:.3f}")
                else:
                    values.append("not run" if not persian else "اجرا نشده")
            rows.append("| " + " | ".join(values) + " |")
        rows.append("<!-- BUNNYMARK_RESULTS_END -->")
        content = path.read_text(encoding="utf-8")
        pattern = r"<!-- BUNNYMARK_RESULTS_START -->.*?<!-- BUNNYMARK_RESULTS_END -->"
        updated, count = re.subn(
            pattern, "\n".join(rows), content, count=1, flags=re.DOTALL
        )
        if count != 1:
            raise RuntimeError(f"Benchmark table markers were not found exactly once in {path}.")
        path.write_text(updated, encoding="utf-8")
        return

    if persian:
        headers = [
            "تعداد اسپرایت",
            "CPU رندر Godot · AMD / Intel / NVIDIA (ms)",
            "CPU رسم زروان دسکتاپ · میانگین / میانه / P95 (ms)",
        ]
        missing = "اجرا نشده"
    else:
        headers = [
            "Sprite count",
            "Godot render CPU · AMD / Intel / NVIDIA (ms)",
            "ZARVAN desktop CPU paint · mean / median / P95 (ms)",
        ]
        missing = "not run"
    if device_run:
        name = device_run.get("deviceName", "phone")
        date = str(device_run.get("capturedAtUtc", ""))[:10]
        headers.append(f"Phone GPU raster · median / P95 (ms) · {name} · {date}")
    rows = ["<!-- BUNNYMARK_RESULTS_START -->", "| " + " | ".join(headers) + " |", "|" + "|".join(["---:"] + ["---"] * (len(headers) - 1)) + "|"]
    for result in data["results"]:
        count = str(result["entityCount"])
        counts = godot[count]
        upstream = " / ".join(f"{counts[key]['renderCpuMs']:.3f}" for key in ("amd", "intel", "nvidia"))
        desktop_stats = result["stats"]
        desktop = " / ".join(
            f"{desktop_stats[key]:.3f}" for key in ("meanMs", "medianMs", "p95Ms")
        )
        row = [f"{int(count):,}", upstream, desktop]
        if device_run:
            device_stats = device.get(count)
            phone = (
                f"{device_stats['medianMs']:.3f} / {device_stats['p95Ms']:.3f}"
                if device_stats
                else missing
            )
            row.append(phone)
        rows.append("| " + " | ".join(row) + " |")
    rows.append("<!-- BUNNYMARK_RESULTS_END -->")
    content = path.read_text(encoding="utf-8")
    pattern = r"<!-- BUNNYMARK_RESULTS_START -->.*?<!-- BUNNYMARK_RESULTS_END -->"
    updated, count = re.subn(pattern, "\n".join(rows), content, count=1, flags=re.DOTALL)
    if count != 1:
        raise RuntimeError(f"Benchmark table markers were not found exactly once in {path}.")
    path.write_text(updated, encoding="utf-8")

width, height = 820, 390
left, right, top, bottom = 70, 28, 62, 70
plot_width, plot_height = width - left - right, height - top - bottom
all_plot_values = [
    value
    for count in ("5000", "10000", "20000")
    for value in (
        godot[count]["amd"]["renderCpuMs"],
        godot[count]["intel"]["renderCpuMs"],
        zarvan[count]["medianMs"],
        zarvan[count]["p95Ms"],
    )
]
max_ms = max(8.0, math.ceil(max(all_plot_values) / 2) * 2)
colors = ["#3976c5", "#65a4e8", "#df8b32", "#e8bb78"]
labels = ["Godot AMD", "Godot Intel", "ZARVAN median", "ZARVAN P95"]
parts = [
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
    '<rect width="100%" height="100%" fill="#fff"/>',
    '<style>text{font-family:Arial,sans-serif;fill:#253247}.title{font-size:19px;font-weight:700}.small{font-size:12px}.axis{font-size:11px}</style>',
    '<text x="70" y="27" class="title">Official Bunnymark 2D · render CPU / CPU paint (ms per frame)</text>',
    '<text x="70" y="47" class="axis">Godot dedicated server vs ZARVAN local Flutter test; different hardware and renderers</text>',
]

for tick in range(0, int(max_ms) + 1, 2):
    y = top + plot_height * (1 - tick / max_ms)
    parts.append(f'<line x1="{left}" y1="{y:.1f}" x2="{width-right}" y2="{y:.1f}" stroke="#d8dee8"/>')
    parts.append(f'<text x="{left-12}" y="{y+4:.1f}" text-anchor="end" class="axis">{tick}</text>')

groups = ["5000", "10000", "20000"]
group_width = plot_width / len(groups)
bar_width, gap = 25, 8
for group_index, count in enumerate(groups):
    group_x = left + group_index * group_width
    values = [
        godot[count]["amd"]["renderCpuMs"],
        godot[count]["intel"]["renderCpuMs"],
        zarvan[count]["medianMs"],
        zarvan[count]["p95Ms"],
    ]
    row_width = 4 * bar_width + 3 * gap
    start_x = group_x + (group_width - row_width) / 2
    for i, value in enumerate(values):
        x = start_x + i * (bar_width + gap)
        bar_height = plot_height * value / max_ms
        y = top + plot_height - bar_height
        parts.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{bar_width}" height="{bar_height:.1f}" rx="3" fill="{colors[i]}"/>')
        parts.append(f'<text x="{x + bar_width/2:.1f}" y="{y-5:.1f}" text-anchor="middle" class="axis">{value:.2f}</text>')
    parts.append(f'<text x="{group_x+group_width/2:.1f}" y="{top+plot_height+24}" text-anchor="middle" class="small">{count} sprites</text>')

legend_y = height - 23
legend_x = left
for i, label in enumerate(labels):
    x = legend_x + i * 184
    parts.append(f'<rect x="{x}" y="{legend_y-11}" width="12" height="12" rx="2" fill="{colors[i]}"/>')
    parts.append(f'<text x="{x+18}" y="{legend_y}" class="small">{label}</text>')
parts.extend([
    '</svg>',
])
OUTPUT.write_text("\n".join(parts) + "\n")

if same_device:
    width, height = 1000, 440
    panel_top, panel_height = 92, 250
    groups = ["5000", "10000", "20000"]
    paired_device_results = {}
    for count in groups:
        phone = next(
            item
            for item in device_run["results"]
            if str(item["entityCount"]) == count
        )
        godot_result = godot_device[count]
        paired_device_results[count] = {
            "cpu": (
                godot_result["renderCpu"],
                {
                    "medianMs": phone["extraMetrics"]["cpuPaintMedianMs"],
                    "p95Ms": phone["extraMetrics"]["cpuPaintP95Ms"],
                },
            ),
            "gpu": (godot_result["renderGpu"], phone["stats"]),
        }

    panel_specs = [
        ("CPU render / paint", "cpu", 48),
        ("GPU render / raster", "gpu", 530),
    ]
    direct_parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
        '<rect width="100%" height="100%" fill="#fff"/>',
        '<style>text{font-family:Arial,sans-serif;fill:#253247}.title{font-size:19px;font-weight:700}.panel{font-size:15px;font-weight:700}.small{font-size:11px}.axis{font-size:10px}</style>',
        '<text x="48" y="29" class="title">Bunnymark · same SM S731B · median bars with P95 whiskers (ms)</text>',
        '<text x="48" y="51" class="small">Godot 4.5.1 Mobile/Vulkan · ZARVAN Flutter profile/Impeller Vulkan · same 5-second scene workload</text>',
    ]
    engine_colors = ["#3976c5", "#df8b32"]
    for panel_title, metric, panel_left in panel_specs:
        panel_width = 420
        plot_left = panel_left + 36
        plot_right = panel_left + panel_width
        plot_width = plot_right - plot_left
        values = [
            value
            for count in groups
            for engine_stats in paired_device_results[count][metric]
            for value in (engine_stats["medianMs"], engine_stats["p95Ms"])
        ]
        max_ms = max(1.0, math.ceil(max(values) / 2) * 2)
        direct_parts.append(
            f'<text x="{plot_left}" y="78" class="panel">{panel_title}</text>'
        )
        tick_step = max(1, math.ceil(max_ms / 4))
        ticks = list(range(0, int(max_ms) + 1, tick_step))
        if ticks[-1] != max_ms:
            ticks.append(int(max_ms))
        for tick in ticks:
            y = panel_top + panel_height * (1 - tick / max_ms)
            direct_parts.append(
                f'<line x1="{plot_left}" y1="{y:.1f}" x2="{plot_right}" y2="{y:.1f}" stroke="#d8dee8"/>'
            )
            direct_parts.append(
                f'<text x="{plot_left-8}" y="{y+4:.1f}" text-anchor="end" class="axis">{tick}</text>'
            )
        group_width = plot_width / len(groups)
        bar_width = 32
        for group_index, count in enumerate(groups):
            center = plot_left + group_width * (group_index + 0.5)
            stats_pair = paired_device_results[count][metric]
            for engine_index, stats in enumerate(stats_pair):
                x = center + (engine_index - 0.5) * 62 - bar_width / 2
                median_y = panel_top + panel_height * (
                    1 - stats["medianMs"] / max_ms
                )
                p95_y = panel_top + panel_height * (1 - stats["p95Ms"] / max_ms)
                bottom_y = panel_top + panel_height
                direct_parts.append(
                    f'<rect x="{x:.1f}" y="{median_y:.1f}" width="{bar_width}" height="{bottom_y-median_y:.1f}" rx="3" fill="{engine_colors[engine_index]}"/>'
                )
                whisker_x = x + bar_width / 2
                direct_parts.append(
                    f'<line x1="{whisker_x:.1f}" y1="{median_y:.1f}" x2="{whisker_x:.1f}" y2="{p95_y:.1f}" stroke="#253247" stroke-width="1.5"/>'
                )
                direct_parts.append(
                    f'<line x1="{whisker_x-5:.1f}" y1="{p95_y:.1f}" x2="{whisker_x+5:.1f}" y2="{p95_y:.1f}" stroke="#253247" stroke-width="1.5"/>'
                )
                direct_parts.append(
                    f'<text x="{whisker_x:.1f}" y="{median_y-6:.1f}" text-anchor="middle" class="axis">{stats["medianMs"]:.2f}</text>'
                )
            direct_parts.append(
                f'<text x="{center:.1f}" y="{panel_top+panel_height+22}" text-anchor="middle" class="small">{int(count):,}</text>'
            )
    legend_y = height - 33
    for index, label in enumerate(("Godot", "ZARVAN")):
        x = 420 + index * 110
        direct_parts.append(
            f'<rect x="{x}" y="{legend_y-10}" width="12" height="12" rx="2" fill="{engine_colors[index]}"/>'
        )
        direct_parts.append(
            f'<text x="{x+18}" y="{legend_y}" class="small">{label}</text>'
        )
    direct_parts.append(
        f'<line x1="650" y1="{legend_y-4}" x2="650" y2="{legend_y+4}" stroke="#253247" stroke-width="1.5"/>'
    )
    direct_parts.append(
        f'<line x1="645" y1="{legend_y-4}" x2="655" y2="{legend_y-4}" stroke="#253247" stroke-width="1.5"/>'
    )
    direct_parts.append(
        f'<text x="662" y="{legend_y}" class="small">P95</text>'
    )
    direct_parts.append("</svg>")
    OUTPUT.write_text("\n".join(direct_parts) + "\n")

update_table(ROOT / "README.md")
update_table(ROOT / "docs/benchmarks.md")
update_table(ROOT / "docs/fa/benchmarks.md", persian=True)
print(f"Wrote {OUTPUT.relative_to(ROOT)}")
