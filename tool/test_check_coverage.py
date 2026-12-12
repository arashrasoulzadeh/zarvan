import contextlib
import io
import json
import subprocess
from pathlib import Path
import tempfile
import unittest

from check_coverage import check, coverage_manifest, verify_manifest, read_report, verify_vm_metadata


class CoverageGateTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.package = Path(self.temp.name).resolve()
        (self.package / 'lib').mkdir()
        (self.package / 'lib/value.dart').write_text('int value() => 1;\n')
        self.report = self.package / 'lcov.info'

    def result(self, reports=None):
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            return check(self.package, reports or [self.report])

    def test_uncovered_line_fails(self):
        self.report.write_text('SF:lib/value.dart\nDA:1,0\nLF:1\nLH:0\nend_of_record\n')
        self.assertFalse(self.result())

    def test_missing_file_and_exclusion_fail_even_when_report_is_full(self):
        self.report.write_text('SF:lib/value.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n')
        self.assertTrue(self.result())
        source = self.package / 'lib/missing.dart'
        source.write_text('int other() => 2;\n')
        self.assertFalse(self.result())
        source.unlink()
        (self.package / 'lib/value.dart').write_text('// coverage:ignore-file\nint value() => 1;')
        self.assertFalse(self.result())

    def test_reports_merge_relative_and_absolute_source_names(self):
        (self.package / 'lib/value.dart').write_text('int value() => 1;\nint other() => 2;\n')
        self.report.write_text('SF:lib/value.dart\nDA:1,0\nDA:2,1\nLF:2\nLH:1\nend_of_record\n')
        extra = self.package / 'extra.info'
        extra.write_text(f'SF:{self.package}/lib/value.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n')
        self.assertTrue(self.result([self.report, extra]))

    def test_invalid_records_fail_closed(self):
        for body in (
            'DA:0,1\nLF:1\nLH:1\nend_of_record\n',
            'DA:-1,1\nLF:1\nLH:1\nend_of_record\n',
            'DA:2,1\nLF:1\nLH:1\nend_of_record\n',
            'DA:1,-1\nLF:1\nLH:1\nend_of_record\n',
            'DA:1,1\nDA:1,1\nLF:2\nLH:2\nend_of_record\n',
            'DA:1,1\nLF:1\nLH:1\n',
            'DA:1,1\nLF:2\nLH:1\nend_of_record\n',
            'DA:1,1\nLF:1\nLH:0\nend_of_record\n',
            'DA:1,1\nend_of_record\n',
            'DA:1,1\nLF:1\nLH:1\nSF:lib/value.dart\nend_of_record\n',
        ):
            with self.subTest(body=body):
                self.report.write_text('SF:lib/value.dart\n' + body)
                with self.assertRaises(ValueError):
                    read_report(self.package, [self.report])

    def test_collection_manifest_rejects_stale_sources_and_omitted_lines(self):
        source = self.package / 'lib/value.dart'
        source.write_text('int value() => 1;\nint other() => 2;\n')
        original = 'SF:lib/value.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n'
        self.report.write_text(original)
        manifest = coverage_manifest(self.package, [self.report])
        verify_manifest(self.package, [self.report], manifest)
        self.report.write_text('SF:lib/value.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n')
        with self.assertRaisesRegex(ValueError, 'changed since collection'):
            verify_manifest(self.package, [self.report], manifest)
        self.report.write_text(original)
        source.write_text('int value() => 3;\nint other() => 2;\n')
        with self.assertRaisesRegex(ValueError, 'changed since collection'):
            verify_manifest(self.package, [self.report], manifest)

    def test_raw_vm_metadata_detects_omitted_line_even_with_consistent_totals(self):
        (self.package / 'lib/value.dart').write_text('int value() => 1;\nint other() => 2;\n')
        raw = self.package / 'raw'
        raw.mkdir()
        (raw/'fixture.vm.json').write_text(json.dumps({'coverage': [
            {'source':f'package:{self.package.name}/value.dart','hits':[1,1,2,0]}
        ]}))
        self.report.write_text('SF:lib/value.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n')
        verify_vm_metadata(self.package, [self.report], raw)
        self.report.write_text('SF:lib/value.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n')
        with self.assertRaisesRegex(ValueError, 'differs from raw VM'):
            verify_vm_metadata(self.package, [self.report], raw)

    def test_coverage_package_allowlist(self):
        script = Path(__file__).resolve().with_name('coverage.sh')
        result = subprocess.run(['bash', str(script), '--list'], capture_output=True, text=True, check=True)
        self.assertEqual(set(result.stdout.split()), {
            'zarvan_core','zarvan_physics','zarvan_tools','zarvan_analytics',
            'zarvan_rendering','zarvan_flutter','zarvan_gameplay','zarvan_ads','zarvan_studio',
        })
        result = subprocess.run(['bash', str(script), 'zarvan_core', 'invalid'], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn('Unknown package', result.stderr)

    def test_export_only_file_needs_no_executable_lines(self):
        self.report.write_text('SF:lib/value.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n')
        (self.package / 'lib/api.dart').write_text("// public API\nexport 'value.dart';\n")
        self.assertTrue(self.result())


if __name__ == '__main__':
    unittest.main()
