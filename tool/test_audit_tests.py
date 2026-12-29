import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from audit_tests import summarize


class TestAudit(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.report = Path(self.tmp.name) / 'test.jsonl'

    def write(self, *events):
        self.report.write_text('\n'.join(map(json.dumps, events)))
        return summarize(self.report)

    def start(self, ident=1, **fields):
        return {'type': 'testStart', 'test': {'id': ident, 'suiteID': 0,
                                              'name': 'example', **fields}}

    def finish(self, ident=1, **fields):
        return {'type': 'testDone', 'testID': ident, 'skipped': False,
                'hidden': False, 'result': 'success', **fields}

    def done(self, success=True):
        return {'type': 'done', 'success': success}

    def test_skip_path_and_incomplete_report(self):
        events = [
            {'type': 'suite', 'suite': {'id': 0, 'path': 'test/example_test.dart', 'platform': 'vm'}},
            self.start(1, name='skip me', metadata={'skip': True, 'skipReason': 'needs device'}),
            self.finish(1, skipped=True),
            self.start(2, name='normal'),
            self.finish(2),
        ]
        self.assertFalse(self.write(*events)['complete'])
        result = self.write(*events, self.done())
        self.assertTrue(result['complete'])
        self.assertEqual(result['counts'], {'passed': 1, 'failed': 0, 'skipped': 1})
        self.assertEqual(result['skips'][0]['path'], 'test/example_test.dart')
        self.assertEqual(result['skips'][0]['metadata']['skipReason'], 'needs device')
        self.assertEqual(result['skips'][0]['skip_reason'], 'needs device')
        self.assertEqual(result['unexplained_skips'], [])

    def test_success_cannot_hide_unfinished_test(self):
        result = self.write(self.start(), self.finish(), self.start(2), self.done())
        self.assertFalse(result['complete'])
        self.assertFalse(result['success'])
        self.assertIn('tests without testDone: [2]', result['integrity_errors'])

    def test_orphan_and_duplicate_events_rejected(self):
        for events in (
            (self.finish(), self.done()),
            (self.start(), self.start(), self.finish(), self.done()),
            (self.start(), self.finish(), self.finish(), self.done()),
            (self.start(), self.finish(), self.done(), self.done()),
        ):
            with self.subTest(events=events):
                result = self.write(*events)
                self.assertFalse(result['success'])
                self.assertTrue(result['integrity_errors'])

    def test_success_cannot_contradict_failed_test(self):
        for hidden in (False, True):
            with self.subTest(hidden=hidden):
                result = self.write(self.start(), self.finish(result='error', hidden=hidden), self.done())
                self.assertFalse(result['success'])
                self.assertIn('done reports success despite failed tests', result['integrity_errors'])

    def test_invalid_result_or_done_flag_rejected(self):
        for result, success in (('unknown', True), ('success', 'true')):
            with self.subTest(result=result, success=success):
                self.assertFalse(self.write(self.start(), self.finish(result=result), self.done(success))['success'])

    def test_missing_skip_reason_reported_without_inventing_reason(self):
        result = self.write(self.start(), self.finish(skipped=True), self.done())
        self.assertEqual(len(result['unexplained_skips']), 1)
        self.assertIsNone(result['unexplained_skips'][0]['skip_reason'])

    def test_hidden_success_does_not_count_as_executed_test(self):
        result = self.write(self.start(), self.finish(hidden=True), self.done())
        self.assertEqual(result['counts']['passed'], 0)
        self.assertTrue(result['success'])

    def test_cli_rejects_all_skipped_and_accepts_real_pass(self):
        command = [sys.executable, str(Path(__file__).with_name('audit_tests.py')),
                   self.tmp.name, '--output', str(Path(self.tmp.name) / 'audit.json')]
        self.write(self.start(), self.finish(skipped=True), self.done())
        self.assertEqual(subprocess.run(command, capture_output=True).returncode, 1)
        self.write(self.start(), self.finish(), self.done())
        self.assertEqual(subprocess.run(command, capture_output=True).returncode, 0)

    def test_cli_rejects_contradictory_success(self):
        self.write(self.start(), self.finish(), self.start(2), self.done())
        output = Path(self.tmp.name) / 'audit.json'
        result = subprocess.run([sys.executable, str(Path(__file__).with_name('audit_tests.py')),
                                 self.tmp.name, '--output', str(output)], capture_output=True)
        self.assertEqual(result.returncode, 1)
        self.assertTrue(json.loads(output.read_text())[0]['integrity_errors'])

    def test_failure_diagnostics_are_preserved_and_printed(self):
        self.write(
            {'type': 'suite', 'suite': {'id': 0, 'path': 'test/studio_test.dart'}},
            self.start(1, name='editor fails to recover'),
            {'type': 'error', 'testID': 1, 'error': 'Expected a live connection',
             'stackTrace': 'test/studio_test.dart 42:5'},
            self.finish(1, result='failure'),
            self.done(False),
        )
        output = Path(self.tmp.name) / 'audit.json'
        result = subprocess.run(
            [sys.executable, str(Path(__file__).with_name('audit_tests.py')),
             self.tmp.name, '--output', str(output)],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn('test/studio_test.dart: editor fails to recover', result.stdout)
        self.assertIn('Expected a live connection', result.stdout)
        self.assertIn('test/studio_test.dart 42:5', result.stdout)
        failure = json.loads(output.read_text())[0]['failures'][0]
        self.assertEqual(failure['errors'][0]['error'], 'Expected a live connection')
