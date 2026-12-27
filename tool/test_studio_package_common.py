"""Exercise the shared Studio packager without invoking Flutter or building installers."""
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


HELPER = Path(__file__).resolve().parents[1] / 'packages/zarvan_studio/tool/package_common.sh'


class TestStudioPackageCommon(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.cwd = Path(tmp.name).resolve()
        self.env = os.environ.copy()
        self.env.pop('FLUTTER_ARGS', None)
        self.env['TMPDIR'] = tmp.name

    def run_helper(self, script, **env):
        return subprocess.run(['bash', '-euo', 'pipefail', '-c',
                               'source "$1"; ' + script, 'test', str(HELPER)],
                              cwd=self.cwd, env={**self.env, **env}, text=True,
                              capture_output=True)

    def test_architecture_aliases_and_unsupported_architecture(self):
        for arch, expected in (('x86_64', 'x64 x86_64'), ('AMD64', 'x64 x86_64'),
                               ('aarch64', 'arm64 aarch64'), ('ARM64', 'arm64 aarch64')):
            with self.subTest(arch=arch):
                result = self.run_helper('uname() { echo "$ARCH"; }; package_arch; echo "$product_arch $image_arch"', ARCH=arch)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.strip(), expected)
        result = self.run_helper('uname() { echo mips; }; package_arch')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Unsupported desktop architecture: mips', result.stderr)

    def test_positional_arguments_preserve_spaces_and_take_precedence(self):
        result = self.run_helper('package_flutter_args --no-pub "--dart-define=foo=hello world"; printf "%s\\n" "${cli_args[@]}"', FLUTTER_ARGS='ignored')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ['--no-pub', '--flutter-arg=--dart-define=foo=hello world'])

    def test_legacy_arguments_parse_quotes_and_remove_temporary_file(self):
        result = self.run_helper('package_flutter_args; printf "%s\\n" "${cli_args[@]}"', FLUTTER_ARGS='--no-pub "--dart-define=foo=hello world"')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ['--no-pub', '--flutter-arg=--dart-define=foo=hello world'])
        self.assertEqual(list(self.cwd.iterdir()), [])
        result = self.run_helper('package_flutter_args', FLUTTER_ARGS='"unterminated')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Invalid quoted FLUTTER_ARGS', result.stderr)
        self.assertEqual(list(self.cwd.iterdir()), [])

    def test_package_version_and_invalid_version_fail_before_creating_output(self):
        manifest = self.cwd / 'pubspec.yaml'
        manifest.write_text('version: 1.2.3-beta+4\n')
        result = self.run_helper('package_init "output dir"; printf "%s\\n" "$version" "$out"')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ['1.2.3-beta', str(self.cwd / 'output dir')])
        manifest.write_text('version: bogus\n')
        result = self.run_helper('package_init invalid-output')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Invalid or missing pubspec version', result.stderr)
        self.assertFalse((self.cwd / 'invalid-output').exists())

    def test_checksum_matches_known_bytes(self):
        payload = b'fixture\x00bytes'
        (self.cwd / 'file name').write_bytes(payload)
        result = self.run_helper('package_checksum "file name"')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), hashlib.sha256(payload).hexdigest())
