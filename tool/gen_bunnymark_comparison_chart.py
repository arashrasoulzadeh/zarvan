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
device = {
    str(r["entityCount"]): r["stats"]
    for r in (device_run or {}).get("results", [])
}


def update_table(path: Path, *, persian: bool = False) -> None:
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
update_table(ROOT / "README.md")
update_table(ROOT / "docs/benchmarks.md")
update_table(ROOT / "docs/fa/benchmarks.md", persian=True)
print(f"Wrote {OUTPUT.relative_to(ROOT)}")
