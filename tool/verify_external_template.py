#!/usr/bin/env python3
"""Exercise the real published Git consumer, outside the engine checkout."""
import argparse
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
import zlib

import yaml

ROOT = Path(__file__).resolve().parents[1]
REPO = 'https://github.com/arashrasoulzadeh/zarvan.git'
TEMPLATES = ('default_game', 'topdown_game', 'strategy_game', 'idle_game')


def png_fixture(path):
    def chunk(kind, payload):
        return struct.pack('>I', len(payload)) + kind + payload + struct.pack('>I', zlib.crc32(kind + payload))
    width = height = 32
    pixels = bytes((20, 40, 60)) * width
    data = b''.join(b'\0' + pixels for _ in range(height))
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0)) +
                     chunk(b'IDAT', zlib.compress(data, level=0)) + chunk(b'IEND', b''))
    return pixels * height


def verify_lock(project, expected):
    if (project/'pubspec_overrides.yaml').exists():
        raise RuntimeError('External project must not have local overrides')
    lock = yaml.safe_load((project/'pubspec.lock').read_text())
    packages = {name: data for name, data in lock['packages'].items()
                if name.startswith('zarvan_')}
    if not {'zarvan_core', 'zarvan_flutter', 'zarvan_tools'}.issubset(packages):
        raise RuntimeError('Missing engine Git dependencies')
    for name, data in packages.items():
        desc = data['description']
        if data['source'] != 'git' or desc.get('url') != REPO or desc.get('ref') != 'main' or desc.get('resolved-ref') != expected:
            raise RuntimeError(f'{name}: unexpected Git resolution {data}')
    return packages


def verify(template, output):
    output.mkdir(parents=True, exist_ok=True)
    evidence = {'template': template, 'checkout': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()}
    # All published internal refs currently use main. A moving main must not
    # produce a mixed-revision success; report the actual published SHA.
    expected = subprocess.check_output(['git', 'ls-remote', REPO, 'refs/heads/main'], text=True).split()[0]
    evidence['published_main'] = expected
    (output/'revision.json').write_text(json.dumps(evidence, indent=2))
    def run(args, cwd, name):
        with (output/(name+'.log')).open('wb') as log:
            result = subprocess.run(args, cwd=cwd, stdout=log, stderr=subprocess.STDOUT)
        if result.returncode:
            print((output/(name+'.log')).read_text(errors='replace')[-12000:])
            raise RuntimeError(f'{name} failed: {result.returncode}')
    with tempfile.TemporaryDirectory(prefix='zarvan-consumer-') as tmp:
        work = Path(tmp)
        tools = ROOT/'packages/zarvan_tools'
        bundle = work/'cli'
        (bundle/'bin').mkdir(parents=True)
        executable = bundle/'bin/zarvan'
        run(['dart', 'pub', 'get'], tools, 'cli-pub')
        run(['dart', 'compile', 'exe', 'bin/zarvan.dart', '-o', str(executable)], tools, 'cli-compile')
        shutil.copytree(tools/'templates', bundle/'templates')
        run([str(executable), 'create', 'consumer_game', '--template', template,
             '--engine-repo', REPO, '--ref', 'main', '--output-dir', str(work)], work, 'create')
        project = work/'consumer_game'
        verify_lock(project, expected)
        # Exercise ref rewriting as well as a real network-backed pub upgrade.
        # An intentionally stale ref is never resolved; the upgrade must replace it.
        pubspec = project/'pubspec.yaml'
        original = pubspec.read_text()
        changed, count = re.subn(r'(?m)^(\s+ref:\s*)main\s*$', r'\g<1>stale-consumer-ref', original)
        if count == 0:
            raise RuntimeError('No engine references to upgrade')
        pubspec.write_text(changed)
        run([str(executable), 'upgrade', '--ref', 'main'], project, 'upgrade')
        if 'stale-consumer-ref' in pubspec.read_text():
            raise RuntimeError('Upgrade did not replace every generated engine ref')
        evidence['dependencies'] = verify_lock(project, expected)
        (output/'revision.json').write_text(json.dumps(evidence, indent=2))
        shutil.copy2(project/'pubspec.lock', output/'pubspec.lock')
        probe = project/'assets/images/coverage_probe.png'
        expected_pixels = png_fixture(probe)
        run(['flutter', 'analyze', '--fatal-infos'], project, 'analyze')
        run(['flutter', 'test', '--reporter', 'expanded'], project, 'test')
        run(['flutter', 'build', 'web', '--release'], project, 'web-build')
        packed = project/'build/web/assets/assets/images/coverage_probe.png'
        payload = packed.read_bytes()
        if payload[:4] != b'RIFF' or payload[8:12] != b'WEBP' or len(payload) >= probe.stat().st_size:
            raise RuntimeError('Build-time transformer did not emit smaller lossless WebP')
        decoded = work/'decoded.ppm'
        run(['dwebp', str(packed), '-ppm', '-o', str(decoded)], work, 'asset-decode')
        if not decoded.read_bytes().endswith(expected_pixels):
            raise RuntimeError('Transformed image pixels changed')
        print(f'{template}: external Git consumer, tests, web build and WebP verified at {expected}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('template', choices=TEMPLATES)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    verify(args.template, args.output.resolve())
