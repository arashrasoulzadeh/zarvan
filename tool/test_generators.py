import copy
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

import gen_postfx_charts as charts

ROOT = Path(__file__).resolve().parents[1]
DIGITS = ROOT / 'packages/zarvan_flutter/tool/gen_digits.py'


class GeneratorsTest(unittest.TestCase):
    def test_chart_validation_and_xml(self):
        data = json.loads((ROOT / 'docs/data/postfx-benchmark.json').read_text())
        invalid = copy.deepcopy(data)
        invalid['snapshot_cost']['extra_ms'].pop()
        with self.assertRaises(ValueError):
            charts.validate(invalid)
        invalid = copy.deepcopy(data)
        invalid['before_pixel_cap']['avg'][0] = float('nan')
        with self.assertRaises(ValueError):
            charts.validate(invalid)
        data['presets'][0] = 'A & <B>'
        data['before_pixel_cap']['avg'][0] = 100
        data['snapshot_cost']['megapixels'][0] = 20
        charts.validate(data)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / 'docs/img').mkdir(parents=True)
            with patch.object(charts, 'root', root), patch.object(charts, 'd', data):
                charts.frame_time_chart()
                charts.cost_chart()
                charts.device_chart()
                outputs = list((root / 'docs/img').glob('*.svg'))
                self.assertEqual(len(outputs), 3)
                for output in outputs:
                    ET.parse(output)
                before = [p.read_bytes() for p in outputs]
                charts.frame_time_chart()
                charts.cost_chart()
                charts.device_chart()
                self.assertEqual(before, [p.read_bytes() for p in outputs])

    def test_digit_cli_rejects_bad_inputs(self):
        for args in ([], ['missing.ttf', 'xx'], ['missing.ttf', 'en']):
            result = subprocess.run([sys.executable, str(DIGITS), *args],
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(result.stdout)
            self.assertNotIn('Traceback', result.stderr)

    def test_digit_fonts(self):
        from fontTools.fontBuilder import FontBuilder
        from fontTools.pens.ttGlyphPen import TTGlyphPen
        def font(path, base, mode):
            names = ['.notdef'] + [f'd{i}' for i in range(10)]
            builder = FontBuilder(1000, isTTF=True)
            builder.setupGlyphOrder(names)
            builder.setupCharacterMap({base+i: f'd{i}' for i in range(9 if mode == 'missing' else 10)})
            glyphs = {}
            for name in names:
                pen = TTGlyphPen(None)
                if name != '.notdef' and not (mode == 'empty' and name == 'd0'):
                    pen.moveTo((0, 0))
                    pen.lineTo((500, 0))
                    pen.lineTo((500, 600 if mode != 'flat' else 0))
                    pen.closePath()
                glyphs[name] = pen.glyph()
            builder.setupGlyf(glyphs)
            builder.setupHorizontalMetrics({n:(600,0) for n in names})
            builder.setupHorizontalHeader(ascent=800, descent=-200)
            builder.setupNameTable({'familyName':'Fixture','styleName':'Regular'})
            builder.setupOS2()
            builder.setupPost()
            builder.save(path)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/'digits.ttf'
            for lang, base in [('en',0x30),('fa',0x6f0)]:
                for mode in ('valid','missing','empty','flat'):
                    with self.subTest(lang=lang,mode=mode):
                        font(path,base,mode)
                        cmd = [sys.executable,str(DIGITS),str(path),lang]
                        result = subprocess.run(cmd,capture_output=True,text=True)
                        if mode == 'valid':
                            self.assertEqual(result.returncode,0,result.stderr)
                            self.assertIn('digitSd'+lang.capitalize(),result.stdout)
                            self.assertEqual(result.stdout,subprocess.check_output(cmd,text=True))
                        else:
                            self.assertNotEqual(result.returncode,0)
                            self.assertFalse(result.stdout)
