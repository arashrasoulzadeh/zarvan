from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class GitHooksTest(unittest.TestCase):
    def test_install_refuses_existing_path_and_restores(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            subprocess.run(['git', 'init', '-q', tmp], check=True)
            (root / '.githooks').mkdir()
            (root / '.githooks/pre-push').touch()
            def git(*args):
                return subprocess.check_output(['git', *args], cwd=root, text=True).strip()
            def install(*args):
                return subprocess.run(['bash', str(ROOT / 'tool/install_hooks.sh'), *args],
                                      cwd=root, capture_output=True, text=True)
            git('config', 'core.hooksPath', 'other-hooks')
            self.assertNotEqual(install().returncode, 0)
            self.assertEqual(git('config', 'core.hooksPath'), 'other-hooks')
            self.assertEqual(install('--replace').returncode, 0)
            self.assertEqual(install().returncode, 0)
            self.assertEqual(git('config', 'core.hooksPath'), '.githooks')
            self.assertEqual(install('--restore', 'other-hooks').returncode, 0)
            self.assertEqual(git('config', 'core.hooksPath'), 'other-hooks')

    def test_non_head_push_checks_history(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def git(*args):
                return subprocess.check_output(['git', *args], cwd=root, text=True).strip()
            git('init', '-q')
            git('config', 'user.email', 'test@example.test')
            git('config', 'user.name', 'Test')
            (root / 'readme').write_text('base')
            git('add', '.')
            git('commit', '-qm', 'base')
            base = git('rev-parse', 'HEAD')
            git('checkout', '-qb', 'feature')
            schema = root / 'packages/zarvan_core/lib/src/schemas/test.dart'
            schema.parent.mkdir(parents=True)
            schema.write_text('schema')
            git('add', '.')
            git('commit', '-qm', 'schema')
            (root / 'readme').write_text('last')
            git('commit', '-qam', 'last')
            tip = git('rev-parse', 'HEAD')
            git('checkout', '--detach', base)
            # Fake Python makes the hook observable without actual site dependencies.
            python = root / '.venv/bin/python'
            python.parent.mkdir(parents=True)
            python.write_text('#!/bin/sh\nexit 0\n')
            python.chmod(0o755)
            for remote in (base, '0' * 40):
                result = subprocess.run(
                    ['bash', str(ROOT / '.githooks/pre-push'), 'origin', 'unused'],
                    input=f'refs/heads/feature {tip} refs/heads/feature {remote}\n',
                    cwd=root, text=True, capture_output=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn('Schema or API code changed', result.stdout)
                self.assertIn('Website check passed', result.stdout)

    def test_site_and_schema_trigger_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def git(*args):
                return subprocess.check_output(['git', *args], cwd=root, text=True).strip()
            git('init', '-q')
            git('config', 'user.email', 'test@example.test')
            git('config', 'user.name', 'Test')
            (root/'base').write_text('base')
            git('add', '.')
            git('commit', '-qm', 'base')
            python = root/'.venv/bin/python'
            python.parent.mkdir(parents=True)
            python.write_text('#!/bin/sh\nexit 0\n')
            python.chmod(0o755)
            for path, site, schema in [
                ('packages/zarvan_core/lib/src/schemas/fixture.dart', True, True),
                ('packages/zarvan_core/lib/schemas.dart', True, True),
                ('packages/zarvan_tools/lib/src/api/fixture.dart', True, True),
                ('packages/zarvan_tools/lib/api.dart', True, True),
                ('showcase_web/lib/main.dart', True, False),
                ('tool/site_requirements.txt', True, False),
                ('packages/zarvan_flutter/lib/ordinary.dart', True, False),
                ('packages/zarvan_flutter/test/ordinary_test.dart', False, False),
            ]:
                with self.subTest(path=path):
                    base = git('rev-parse', 'HEAD')
                    file = root/path
                    file.parent.mkdir(parents=True, exist_ok=True)
                    file.write_text('change')
                    git('add', path)
                    git('commit', '-qm', path)
                    tip = git('rev-parse', 'HEAD')
                    result = subprocess.run(
                        ['bash', str(ROOT/'.githooks/pre-push'), 'origin', 'unused'],
                        input=f'refs/heads/feature {tip} refs/heads/feature {base}\n',
                        cwd=root, text=True, capture_output=True)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual('Website check passed' in result.stdout, site)
                    self.assertEqual('Schema or API code changed' in result.stdout, schema)
