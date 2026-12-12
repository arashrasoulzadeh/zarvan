#!/usr/bin/env python3
"""Draws docs/img/postfx-*.svg from docs/data/postfx-benchmark.json (no dependencies).

    python3 tool/gen_postfx_charts.py
"""
import json, pathlib, math
from xml.sax.saxutils import escape
import xml.etree.ElementTree as ET

root = pathlib.Path(__file__).resolve().parent.parent
d = None

def validate(data):
    def series(labels, *values):
        if not isinstance(labels, list) or not labels or any(not isinstance(v, list) or len(v) != len(labels) for v in values):
            raise ValueError('Benchmark series must be nonempty and have matching lengths')
        for v in values:
            if any(type(x) not in (int, float) or not math.isfinite(x) or x < 0 for x in v):
                raise ValueError('Benchmark values must be finite nonnegative numbers')
    series(data['presets'], data['before_pixel_cap']['avg'], data['after_pixel_cap']['avg'])
    device = data['device_android']
    series(device['presets'], device['avg'], device['fps'])
    snapshot = data['snapshot_cost']
    series(snapshot['megapixels'], snapshot['megapixels'], snapshot['extra_ms'])
    if any(not isinstance(x, str) for x in data['presets'] + device['presets']):
        raise ValueError('Preset labels must be strings')

def write_svg(name, lines):
    text = '\n'.join(lines)
    ET.fromstring(text)
    (root / 'docs/img' / name).write_text(text, encoding='utf-8')
TEXT, GRID, OLD, NEW = '#9aa3b2', '#4a5160', '#526b91', '#c8a66a'

def frame_time_chart():
    names = d['presets']; a = d['before_pixel_cap']['avg']; b = d['after_pixel_cap']['avg']
    W, row, left, top = 760, 44, 190, 56
    H = top + row * len(names) + 40
    upper = max(40, math.ceil(max(a + b) / 10) * 10)
    scale = (W - left - 70) / upper
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" font-family="system-ui,sans-serif" font-size="13">',
         f'<text x="{left}" y="22" fill="{TEXT}" font-size="15" font-weight="600">Frame time by preset (ms, lower is better)</text>']
    for k, c, t in ((0, OLD, 'before: snapshot at 5.2 MP'), (1, NEW, 'after: capped to 1.6 MP')):
        o.append(f'<rect x="{left + k * 230}" y="32" width="12" height="12" fill="{c}"/><text x="{left + k * 230 + 18}" y="43" fill="{TEXT}">{t}</text>')
    for ms in range(0, upper + 1, max(10, math.ceil(upper / 40) * 10)):
        x = left + ms * scale
        o.append(f'<line x1="{x}" y1="{top}" x2="{x}" y2="{H - 30}" stroke="{GRID}" stroke-width="1" stroke-dasharray="3 4"/>'
                 f'<text x="{x}" y="{H - 12}" fill="{TEXT}" text-anchor="middle">{ms}</text>')
    for i, n in enumerate(names):
        y = top + i * row
        o.append(f'<text x="{left - 10}" y="{y + 22}" fill="{TEXT}" text-anchor="end">{escape(n)}</text>')
        for k, (v, c) in enumerate(((a[i], OLD), (b[i], NEW))):
            yy = y + 6 + k * 15
            o.append(f'<rect x="{left}" y="{yy}" width="{max(v * scale, 1):.1f}" height="12" rx="2" fill="{c}"/>'
                     f'<text x="{left + v * scale + 6:.1f}" y="{yy + 10}" fill="{TEXT}" font-size="11">{v:g}</text>')
    o.append('</svg>')
    write_svg('postfx-frame-time.svg', o)

def cost_chart():
    mp = d['snapshot_cost']['megapixels']; ms = d['snapshot_cost']['extra_ms']
    W, H, l, t, r, b = 620, 300, 60, 50, 30, 50
    max_mp = max(6, math.ceil(max(mp)))
    max_ms = max(36, math.ceil(max(ms) / 12) * 12)
    sx = (W - l - r) / max_mp; sy = (H - t - b) / max_ms
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" font-family="system-ui,sans-serif" font-size="13">',
         f'<text x="{l}" y="24" fill="{TEXT}" font-size="15" font-weight="600">What the snapshot costs: extra ms per frame against pixels</text>']
    for v in range(0, max_ms + 1, max(12, math.ceil(max_ms / 36) * 12)):
        y = H - b - v * sy
        o.append(f'<line x1="{l}" y1="{y}" x2="{W - r}" y2="{y}" stroke="{GRID}" stroke-dasharray="3 4"/><text x="{l - 8}" y="{y + 4}" fill="{TEXT}" text-anchor="end">{v}</text>')
    for v in range(0, max_mp + 1, max(1, math.ceil(max_mp / 6))):
        x = l + v * sx
        o.append(f'<text x="{x}" y="{H - b + 20}" fill="{TEXT}" text-anchor="middle">{v}</text>')
    o.append(f'<text x="{(l + W - r) / 2}" y="{H - 8}" fill="{TEXT}" text-anchor="middle">snapshot megapixels</text>')
    pts = [(l + m * sx, H - b - v * sy) for m, v in zip(mp, ms)]
    o.append(f'<polyline points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in pts)}" fill="none" stroke="{NEW}" stroke-width="2"/>')
    for (x, y), m, v in zip(pts, mp, ms):
        o.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="5" fill="{NEW}"/><text x="{x + 8:.1f}" y="{y - 8:.1f}" fill="{TEXT}">{m} MP: +{v} ms</text>')
    o.append('</svg>')
    write_svg('postfx-cost-vs-pixels.svg', o)

def device_chart():
    dv = d['device_android']; names = dv['presets']; a = dv['avg']
    W, row, left, top = 760, 36, 190, 56
    H = top + row * len(names) + 40
    scale = (W - left - 80) / max(30, math.ceil(max(a) / 10) * 10)
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" font-family="system-ui,sans-serif" font-size="13">',
         f'<text x="{left}" y="22" fill="{TEXT}" font-size="15" font-weight="600">On a phone: frame time by preset (ms, lower is better)</text>',
         f'<text x="{left}" y="42" fill="{TEXT}" font-size="12">Samsung SM-S731B, 120 Hz, profile build. Dashed lines: 120 fps and 60 fps budgets.</text>']
    for ms, lab in ((8.33, '120 fps'), (16.67, '60 fps')):
        x = left + ms * scale
        o.append(f'<line x1="{x:.1f}" y1="{top - 6}" x2="{x:.1f}" y2="{H - 30}" stroke="{OLD}" stroke-width="1.5" stroke-dasharray="5 4"/>'
                 f'<text x="{x:.1f}" y="{H - 12}" fill="{OLD}" text-anchor="middle" font-size="11">{lab}</text>')
    for i, n in enumerate(names):
        y = top + i * row; v = a[i]
        col = NEW if v <= 16.67 else '#c46a5a'
        o.append(f'<text x="{left - 10}" y="{y + 17}" fill="{TEXT}" text-anchor="end">{escape(n)}</text>'
                 f'<rect x="{left}" y="{y + 4}" width="{max(v * scale, 1):.1f}" height="18" rx="2" fill="{col}"/>'
                 f'<text x="{left + v * scale + 6:.1f}" y="{y + 18}" fill="{TEXT}" font-size="11">{v:g} ms ({dv["fps"][i]:g} fps)</text>')
    o.append('</svg>')
    write_svg('postfx-phone-frame-time.svg', o)

def main():
    global d
    with (root / 'docs/data/postfx-benchmark.json').open(encoding='utf-8') as stream:
        d = json.load(stream)
    validate(d)
    frame_time_chart(); cost_chart(); device_chart()
    print('wrote the post-fx charts')

if __name__ == '__main__':
    main()
