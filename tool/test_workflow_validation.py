"""Regression checks for the GitHub Actions validation configuration."""
from pathlib import Path
import re
import subprocess
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[1]


def workflow(name):
    return yaml.safe_load(
        (ROOT / '.github' / 'workflows' / (name + '.yml')).read_text()
    )


class WorkflowValidationTest(unittest.TestCase):
    def test_flutter_minimum_lane_matches_manifest(self):
        manifest = yaml.safe_load(
            (ROOT / 'packages/zarvan_flutter/pubspec.yaml').read_text()
        )
        minimum = re.fullmatch(r'>=(\d+\.\d+\.\d+)', manifest['environment']['flutter'])
        self.assertIsNotNone(minimum)
        lanes = workflow('full_validation')['jobs']['package']['strategy']['matrix']['include']
        lane = [item for item in lanes
                if item['package'] == 'zarvan_flutter' and item['lane'] == 'minimum']
        self.assertEqual(len(lane), 1)
        self.assertEqual(lane[0]['sdk'], minimum.group(1))

    def test_full_validation_preserves_pipeline_failures(self):
        shell = workflow('full_validation')['defaults']['run']['shell']
        self.assertEqual(shell, 'bash')
        # GitHub's explicit bash shell uses -e -o pipefail.
        result = subprocess.run([shell, '--noprofile', '--norc', '-e', '-o',
                                 'pipefail', '-c', 'false | cat'],
                                capture_output=True)
        self.assertNotEqual(result.returncode, 0)

    def test_flutter_checks_do_not_depend_on_previous_tests(self):
        steps = workflow('zarvan_flutter')['jobs']['test']['steps']
        self.assertTrue(any(step.get('id') == 'dependencies'
                            and step.get('run') == 'flutter pub get' for step in steps))
        checks = [step for step in steps if step.get('run', '').startswith('flutter test')]
        self.assertEqual(len(checks), 3)
        for step in checks:
            with self.subTest(command=step['run']):
                self.assertEqual(step['if'],
                                 "${{ !cancelled() && steps.dependencies.outcome == 'success' }}")
                self.assertFalse(step.get('continue-on-error', False))
