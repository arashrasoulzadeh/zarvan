from pathlib import Path
import shlex
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]


class StudioMakefileTest(unittest.TestCase):
    def test_build_and_run_use_the_studio_package_and_selected_platform(self):
        for platform in ('macos', 'linux', 'windows'):
            for target, args in [('build', ['build']), ('run', ['run', '-d'])]:
                with self.subTest(platform=platform, target=target):
                    result = subprocess.run(
                        ['make', '-n', target,
                         f'STUDIO_PLATFORM={platform}', 'FLUTTER=custom flutter'],
                        cwd=ROOT,
                        check=True,
                        capture_output=True,
                        text=True,
                    )
                    self.assertEqual(shlex.split(result.stdout), [
                        'cd', 'packages/zarvan_studio', '&&', 'custom flutter',
                        *args, platform,
                    ])
