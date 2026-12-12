import contextlib
import io
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import build_api_docs as api


class ApiDocsTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for package in api.PACKAGES:
            (self.root / 'packages' / package).mkdir(parents=True)

    def index(self, package, *, generated=False, content='docs'):
        base = (self.root / 'packages' / package / 'doc' / 'api'
                if generated else self.root / 'site' / 'api' / package)
        base.mkdir(parents=True, exist_ok=True)
        path = base / 'index.html'
        path.write_text(content)
        return path

    def run_main(self, args):
        with contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()):
            return api.main(args, root=self.root)

    def test_build_uses_correct_sdk_and_copies_fresh_indexes(self):
        def run(command, *, cwd, **kwargs):
            if command == ['dart', 'doc', '.']:
                self.index(cwd.name, generated=True)
                return subprocess.CompletedProcess(command, 0, 'Found 0 warnings and 0 errors.\n')
            self.assertTrue(kwargs['check'])

        self.index('zarvan_core', generated=True, content='stale')
        self.index('zarvan_core', content='stale')
        with patch.object(api.subprocess, 'run', side_effect=run) as command:
            self.assertEqual(self.run_main(['zarvan_core', 'zarvan_studio']), 0)
        self.assertEqual([call.args[0] for call in command.call_args_list], [
            ['dart', 'pub', 'get'], ['dart', 'doc', '.'],
            ['flutter', 'pub', 'get'], ['dart', 'doc', '.'],
        ])
        for package in ('zarvan_core', 'zarvan_studio'):
            self.assertEqual((self.root / 'site' / 'api' / package / 'index.html').read_text(), 'docs')

    def test_dependency_or_dartdoc_failure_blocks_publication(self):
        for failing in ('pub', 'doc'):
            with self.subTest(failing=failing):
                self.index('zarvan_gameplay', content='stale')
                def run(command, *, cwd, **kwargs):
                    if command[1] == failing:
                        if failing == 'doc':
                            return subprocess.CompletedProcess(command, 17, 'dartdoc failed\n')
                        raise subprocess.CalledProcessError(1, command)
                with patch.object(api.subprocess, 'run', side_effect=run):
                    self.assertEqual(self.run_main(['zarvan_gameplay']), 1)
                self.assertFalse((self.root / 'site/api/zarvan_gameplay/index.html').exists())

    def test_success_without_new_index_fails(self):
        self.index('zarvan_studio', generated=True, content='stale')
        with patch.object(api.subprocess, 'run', return_value=subprocess.CompletedProcess([], 0, '')):
            self.assertEqual(self.run_main(['zarvan_studio']), 1)

    def test_warning_diagnostics_block_publication_even_on_zero_exit(self):
        for diagnostic in ('  warning: unresolved doc reference [MissingType]',
                           'Found 1 warning and 0 errors.',
                           'Found 2 warnings and 0 errors.'):
            with self.subTest(diagnostic=diagnostic):
                def run(command, *, cwd, **kwargs):
                    if command[1] == 'doc':
                        self.index(cwd.name, generated=True)
                        return subprocess.CompletedProcess(command, 0, diagnostic + '\n')
                output = io.StringIO()
                errors = io.StringIO()
                with patch.object(api.subprocess, 'run', side_effect=run):
                    with contextlib.redirect_stdout(output), contextlib.redirect_stderr(errors):
                        self.assertEqual(api.main(['zarvan_core'], root=self.root), 1)
                self.assertIn(diagnostic, output.getvalue())
                self.assertIn('Dartdoc warnings', errors.getvalue())
                self.assertFalse((self.root / 'site/api/zarvan_core/index.html').exists())

    def test_dartdoc_failure_preserves_diagnostics_and_status(self):
        result = subprocess.CompletedProcess(['dart', 'doc', '.'], 17, 'failure detail\n')
        output = io.StringIO()
        with patch.object(api.subprocess, 'run', return_value=result):
            with contextlib.redirect_stdout(output):
                with self.assertRaises(subprocess.CalledProcessError) as error:
                    api.run_dartdoc(self.root)
        self.assertEqual(error.exception.returncode, 17)
        self.assertIn('failure detail', output.getvalue())

    def test_verify_requires_all_nine_nonempty_indexes(self):
        for package in api.PACKAGES[:-1]:
            self.index(package)
        self.assertEqual(self.run_main(['--verify']), 1)
        self.index(api.PACKAGES[-1], content='')
        self.assertEqual(self.run_main(['--verify']), 1)
        self.index(api.PACKAGES[-1])
        self.assertEqual(self.run_main(['--verify']), 0)


def real_dartdoc_regression():
    # Use an isolated package, not an intentionally broken tracked Dart file.
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        package = root / 'packages' / 'zarvan_core'
        library = package / 'lib' / 'zarvan_core.dart'
        library.parent.mkdir(parents=True)
        (package / 'pubspec.yaml').write_text(
            "name: zarvan_core\nversion: 0.0.1\nenvironment:\n  sdk: '>=3.0.0 <4.0.0'\n"
        )
        library.write_text('/// A valid example.\nclass Example {}\n')
        if api.main(['zarvan_core'], root=root) != 0:
            raise AssertionError('Clean Dartdoc fixture failed')
        library.write_text('/// A reference to [DefinitelyMissingDocSymbol].\nclass Example {}\n')
        diagnostics = io.StringIO()
        with contextlib.redirect_stdout(diagnostics), contextlib.redirect_stderr(diagnostics):
            status = api.main(['zarvan_core'], root=root)
        print(diagnostics.getvalue(), end='')
        if (status == 0 or 'DefinitelyMissingDocSymbol' not in diagnostics.getvalue()
                or 'Dartdoc warnings' not in diagnostics.getvalue()
                or (root / 'site/api/zarvan_core/index.html').exists()):
            raise AssertionError('Unresolved reference was not rejected by the warning gate')


if __name__ == '__main__':
    if sys.argv[1:] == ['--real-dartdoc']:
        real_dartdoc_regression()
    else:
        unittest.main()
