#!/usr/bin/env python3
"""Inventory tracked source/test/benchmark/scripts and preserve tool diagnostics."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
CONDITIONAL = re.compile(r'\b(?:skip|retry|testOn)\s*:|@(?:Skip|TestOn|Retry)\b|\bPlatform\.is\w+|\bkIsWeb\b|ENGINE_TEST_')


def classify(path):
    parts = path.split('/')
    suffix = Path(path).suffix
    if path.startswith('packages/') and len(parts) > 3:
        if parts[2] == 'lib' and suffix == '.dart':
            return 'source'
        if parts[2] in ('test', 'test_support', 'integration_test') and suffix == '.dart':
            return 'test'
        if parts[2] == 'benchmark':
            return 'benchmark'
        if parts[2] in ('tool', 'bin') and suffix in ('.dart','.py','.sh','.js','.cjs'):
            return 'script'
        if parts[2] in ('linux','macos','windows','android','ios') and suffix in ('.sh','.cmake','.gradle','.kts','.cc','.cpp','.h','.swift','.kt','.m','.mm'):
            return 'native'
        if '/assets/studio_docs/docs/javascripts/' in path and suffix == '.js':
            return 'script'
    if path.startswith('showcase_web/lib/') and suffix == '.dart':
        return 'source'
    if path == 'Makefile' or path.startswith('.githooks/') or (path.startswith('tool/') and suffix in ('.py','.sh','.js','.cjs')):
        return 'script'
    if path.startswith('.github/workflows/') and suffix in ('.yml','.yaml'):
        return 'workflow'
    return None


def inventory(root):
    paths = subprocess.check_output(['git','ls-files','-z'], cwd=root).decode().split('\0')
    records = []
    for path in sorted(filter(None, paths)):
        kind = classify(path)
        if not kind:
            continue
        data = (root/path).read_bytes()
        lines = data.decode('utf-8', errors='replace').splitlines()
        records.append({'path':path, 'kind':kind, 'lines':len(lines),
                        'sha256':hashlib.sha256(data).hexdigest(),
                        'conditional_candidates':[
                            {'line':i,'text':line.strip()[:500]} for i,line in enumerate(lines,1)
                            if kind in ('test','script','workflow') and CONDITIONAL.search(line)]})
    return records


def check_scripts(root, records):
    result = []
    for entry in records:
        if entry['kind'] not in ('script','native'):
            continue
        path = entry['path']
        suffix = Path(path).suffix
        commands = []
        if suffix == '.sh' or path == '.githooks/pre-push':
            commands = [['bash','-n',path], ['shellcheck','--external-sources','--source-path=SCRIPTDIR','--severity=warning',path]]
        elif suffix in ('.js','.cjs'):
            commands = [['node','--check',path]]
        elif suffix == '.py':
            # Compile without writing pyc files into the repository.
            commands = [[sys.executable,'-c','import pathlib,sys; p=pathlib.Path(sys.argv[1]); compile(p.read_bytes(), str(p), "exec")',path]]
        for command in commands:
            process = subprocess.run(command, cwd=root, capture_output=True, text=True)
            result.append({'path':path,'command':command,'status':process.returncode,
                           'stdout':process.stdout,'stderr':process.stderr})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--check-scripts', action='store_true')
    args = parser.parse_args()
    records = inventory(ROOT)
    revision = subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()
    result = {'revision':revision, 'files':records}
    if args.check_scripts:
        result['checks'] = check_scripts(ROOT, records)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2), encoding='utf-8')
    counts = {}
    for entry in records:
        kind = entry['kind']
        counts[kind] = counts.get(kind,0)+1
    print(counts)
    failed = [check for check in result.get('checks',[]) if check['status']]
    for check in failed:
        print(check['path'], check['command'][0], check['status'], check['stdout'], check['stderr'])
    return int(bool(failed))


if __name__ == '__main__':
    sys.exit(main())
