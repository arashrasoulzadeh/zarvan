#!/usr/bin/env python3
"""Build required package API docs and reject incomplete Pages output."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
PACKAGES = (
    'zarvan_core', 'zarvan_physics', 'zarvan_rendering', 'zarvan_flutter',
    'zarvan_gameplay', 'zarvan_tools', 'zarvan_studio', 'zarvan_ads',
    'zarvan_analytics',
)
FLUTTER_PACKAGES = {
    'zarvan_rendering', 'zarvan_flutter', 'zarvan_gameplay', 'zarvan_studio',
    'zarvan_ads',
}


def require_index(directory):
    index = directory / 'index.html'
    if not index.is_file() or index.stat().st_size == 0:
        raise RuntimeError(f'Missing or empty API index: {index}')


def run_dartdoc(directory):
    command = ['dart', 'doc', '.']
    result = subprocess.run(
        command, cwd=directory, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True, errors='replace',
    )
    print(result.stdout, end='', flush=True)
    result.check_returncode()
    # Both supported SDKs print warning lines and a final diagnostic count.
    if (re.search(r'(?im)^\s*warning:', result.stdout)
            or re.search(r'(?i)\bFound\s+[1-9]\d*\s+warnings?\b', result.stdout)):
        raise RuntimeError(f'Dartdoc warnings in {directory.name}')


def build_package(root, package):
    directory = root / 'packages' / package
    generated = directory / 'doc' / 'api'
    destination = root / 'site' / 'api' / package
    for old in (generated, destination):
        if old.exists():
            shutil.rmtree(old)
    sdk = 'flutter' if package in FLUTTER_PACKAGES else 'dart'
    subprocess.run([sdk, 'pub', 'get'], cwd=directory, check=True)
    run_dartdoc(directory)
    require_index(generated)
    shutil.copytree(generated, destination)
    require_index(destination)


def verify(root):
    for package in PACKAGES:
        require_index(root / 'site' / 'api' / package)


def main(argv=None, *, root=ROOT):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('packages', nargs='*')
    parser.add_argument('--verify', action='store_true')
    args = parser.parse_args(argv)
    if args.verify:
        if args.packages:
            parser.error('--verify does not accept package names')
    elif not args.packages or any(p not in PACKAGES for p in args.packages):
        parser.error('specify one or more known packages: ' + ', '.join(PACKAGES))
    try:
        if args.verify:
            verify(root)
        else:
            for package in args.packages:
                print(f'Building API documentation for {package}', flush=True)
                build_package(root, package)
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
