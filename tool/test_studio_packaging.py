"""Isolated packaging regressions; no SDK or real app build is needed."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / 'packages/zarvan_studio/tool'


@unittest.skipUnless(os.name == 'posix' and shutil.which('zip') and shutil.which('unzip'), 'requires POSIX zip tools')
class PackagingTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        self.studio = self.root / 'zarvan_studio'
        self.tools = self.studio / 'tool'
        self.tools.mkdir(parents=True)
        for source in TOOLS.glob('*.sh'):
            shutil.copy2(source, self.tools / source.name)
        (self.studio / 'pubspec.yaml').write_text('version: 1.2.3-beta.1+7\n')
        self.cli = self.root / 'zarvan_tools'
        self.template = self.cli / 'templates/default_game/pubspec.yaml.tmpl'
        self.template.parent.mkdir(parents=True)
        self.template.write_text('name: fixture\n')
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.tmp = self.root / 'tmp'
        self.tmp.mkdir()
        self.env = dict(os.environ, PATH=str(self.bin)+os.pathsep+os.environ['PATH'],
                        TMPDIR=str(self.tmp), DART_BIN=str(self.bin/'dart'))
        for key in ('APP_DIR','APP_BUNDLE','SKIP_FLUTTER_BUILD','FLUTTER_ARGS','WIX_SOURCE','REQUIRE_APPIMAGE'):
            self.env.pop(key, None)
        self.exe('dart', '#!/usr/bin/env python3\n'+
                 'import os, sys, pathlib, json\n'
                 'a=sys.argv[1:]\n'
                 'if a[:2]==["compile","exe"]:\n'
                 ' if os.getenv("FAIL_COMPILE"): sys.exit(7)\n'
                 ' p=pathlib.Path(a[a.index("-o")+1]); p.write_text("#!/bin/sh\\nexit 0\\n"); p.chmod(0o755)\n'
                 'elif a[:1]==["run"]:\n'
                 ' pathlib.Path(os.environ["CAPTURE"]).write_text(json.dumps(a))\n')
        self.env['CAPTURE'] = str(self.root / 'argv.json')

    def exe(self, name, content):
        path = self.bin / name
        path.write_text(content)
        path.chmod(0o755)

    def invoke(self, script, *args, **env):
        return subprocess.run(['bash', str(self.tools/script), *map(str,args)],
                              cwd=self.root, env=dict(self.env, **env),
                              capture_output=True, text=True)

    def ok(self, result):
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)

    def test_windows_default_relative_outputs_and_checksums(self):
        app = self.root/'Release'
        app.mkdir()
        (app/'zarvan_studio.exe').write_text('fixture')
        for args, out in [((), self.studio/'build/dist'),
                          (('custom dist',),self.studio/'custom dist')]:
            self.ok(self.invoke('package_windows.sh',*args,SKIP_FLUTTER_BUILD='1',APP_DIR=str(app)))
            archive=out/'EngineStudio-1.2.3-beta.1-windows.zip'
            self.assertTrue(archive.is_file())
            with zipfile.ZipFile(archive) as z:
                self.assertEqual(z.namelist(), ['zarvan_studio.exe'])
            self.ok(self.invoke('verify_archive.sh',archive))
            checksum=Path(str(archive)+'.sha256')
            checksum.write_text('0'*64)
            self.assertNotEqual(self.invoke('verify_archive.sh',archive).returncode,0)
        self.assertEqual(list(app.iterdir()),[app/'zarvan_studio.exe'])

    def test_version_and_requested_msi_fail(self):
        app=self.root/'Release';app.mkdir()
        (app/'zarvan_studio.exe').touch()
        kwargs=dict(SKIP_FLUTTER_BUILD='1',APP_DIR=str(app))
        for value in ('version: nonsense\n','name: missing\n'):
            (self.studio/'pubspec.yaml').write_text(value)
            self.assertNotEqual(self.invoke('package_windows.sh',**kwargs).returncode,0)
        (self.studio/'pubspec.yaml').write_text('version: 1.2.3\n')
        self.assertNotEqual(self.invoke('package_windows.sh',WIX_SOURCE='missing.wxs',**kwargs).returncode,0)

    def test_missing_release_tools_fail_without_fallback(self):
        app = self.root / 'Release'
        app.mkdir()
        (app / 'zarvan_studio.exe').write_text('fixture')
        restricted = self.root / 'restricted'
        restricted.mkdir()
        for name in ('bash', 'dirname', 'sed', 'head', 'cut', 'mkdir', 'rm', 'awk', 'cat', 'sha256sum', 'shasum', 'tar', 'basename', 'gzip'):
            source = shutil.which(name)
            if source:
                (restricted / name).symlink_to(source)
        kwargs = dict(SKIP_FLUTTER_BUILD='1', APP_DIR=str(app), PATH=str(restricted))
        result = self.invoke('package_windows.sh', 'without-zip', **kwargs)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('zip is required', result.stderr)
        self.assertFalse(list((self.studio/'without-zip').glob('*.tar.gz')))
        (restricted/'zip').symlink_to(shutil.which('zip'))
        wix = self.studio / 'fixture.wxs'
        wix.write_text('<Wix/>')
        result = self.invoke('package_windows.sh', 'without-wix', WIX_SOURCE=str(wix), **kwargs)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Requested MSI requires candle and light', result.stderr)
        self.assertFalse(list((self.studio/'without-wix').glob('*.msi')))
        appdir = self.root / 'EngineStudio.AppDir'
        appdir.mkdir()
        (appdir/'AppRun').write_text('fixture')
        result = self.invoke('package_linux.sh', 'without-appimage',
                             SKIP_FLUTTER_BUILD='1', APP_DIR=str(appdir),
                             PATH=str(restricted), REQUIRE_APPIMAGE='1')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('appimagetool is required', result.stderr)
        self.assertTrue((appdir/'AppRun').is_file())

    def test_bundle_failure_preserves_previous_and_custom_name(self):
        bundle=self.root/'bundle with spaces'
        (bundle/'bin').mkdir(parents=True)
        (bundle/'templates').mkdir()
        old=bundle/'bin/custom';old.write_text('old')
        old_template=bundle/'templates/old';old_template.write_text('old')
        result=self.invoke('bundle_zarvan_cli.sh',bundle,'custom',FAIL_COMPILE='1')
        self.assertNotEqual(result.returncode,0)
        self.assertEqual(old.read_text(),'old')
        self.assertEqual(old_template.read_text(),'old')
        self.ok(self.invoke('bundle_zarvan_cli.sh',bundle,'custom'))
        self.assertTrue(os.access(old,os.X_OK))
        self.assertTrue((bundle/'templates/default_game/pubspec.yaml.tmpl').is_file())
        self.template.unlink()
        self.assertNotEqual(self.invoke('bundle_zarvan_cli.sh',bundle,'custom').returncode,0)
        self.assertTrue((bundle/'templates/default_game/pubspec.yaml.tmpl').is_file())

    @unittest.skipUnless(sys.platform.startswith('linux'),'Linux fixture')
    def test_linux_cleanup_selection_icon_and_exact_argv(self):
        self.exe('uname','#!/bin/sh\necho x86_64\n')
        products=self.studio/'build/linux/x64/release/bundle'
        products.mkdir(parents=True)
        for name in ('aaa-other','zarvan_studio'):
            executable=products/name
            executable.write_text('#!/bin/sh\nexit 0\n')
            executable.chmod(0o755)
        icon=Path('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png')
        target=self.studio/icon;target.parent.mkdir(parents=True)
        shutil.copy2(ROOT/'packages/zarvan_studio'/icon,target)
        # Controlled fake AppImage tool tests the interface, not the native format.
        self.exe('appimagetool','#!/bin/sh\ncp "$1/engine-studio.png" "$2"\n')
        expected=['--dart-define=NAME=two words','--dart-define=QUOTE="yes"','','--no-pub']
        for argv, extras in [(expected,{}),([],{'FLUTTER_ARGS':'\'--dart-define=NAME=two words\' \'--dart-define=QUOTE="yes"\' "" --no-pub'})]:
            self.ok(self.invoke('package_linux.sh','dist','--',*argv,**extras))
            actual=json.loads(Path(self.env['CAPTURE']).read_text())
            self.assertEqual(actual[-4:], ['--flutter-arg='+a if a!='--no-pub' else a for a in expected])
            self.assertEqual(list(self.tmp.iterdir()),[])
            archive=self.studio/'dist/EngineStudio-1.2.3-beta.1.AppDir.tar.gz'
            import tarfile
            with tarfile.open(archive) as tar:
                launcher=tar.extractfile('EngineStudio.AppDir/AppRun').read()
                self.assertIn(b'/usr/bin/zarvan_studio',launcher)
                self.assertTrue(tar.extractfile('EngineStudio.AppDir/engine-studio.png').read().startswith(b'\x89PNG\r\n\x1a\n'))
        self.assertNotEqual(self.invoke('package_linux.sh','dist',FAIL_COMPILE='1').returncode,0)
        self.assertEqual(list(self.tmp.iterdir()),[])
        self.exe('uname','#!/bin/sh\necho unsupported\n')
        self.assertNotEqual(self.invoke('package_linux.sh','dist').returncode,0)

    def test_macos_selects_named_product(self):
        products=self.studio/'build/macos/Build/Products/Release'
        for name in ('AAA-stale.app','zarvan_studio.app'):
            (products/name/'Contents/Resources').mkdir(parents=True)
        self.exe('diskutil','#!/bin/sh\nexit 1\n')
        self.exe('hdiutil', '#!/usr/bin/env python3\nimport pathlib,sys\n'
                 'a=sys.argv[1:]; p=pathlib.Path(a[a.index("-srcfolder")+1]);\n'
                 'assert (p/"zarvan_studio.app").is_dir() and not (p/"AAA-stale.app").exists()\n'
                 'pathlib.Path(a[-1]).write_text("fixture")\n')
        self.ok(self.invoke('package_macos.sh','dist'))
        self.assertTrue((self.studio/'dist/EngineStudio-1.2.3-beta.1.dmg').is_file())
