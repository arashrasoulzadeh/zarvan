#!/usr/bin/env python3
"""Summarize Dart/Flutter JSON reporter events, including skipped tests."""
import argparse
import json
from pathlib import Path
import sys


def summarize(path):
    suites, tests, completed, done = {}, {}, {}, None
    for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        try:
            event = json.loads(line)
        except ValueError:
            # Flutter may print its dependency/build progress before reporter events.
            if line.lstrip().startswith('{'):
                raise ValueError(f'{path}:{number}: malformed JSON reporter event')
            continue
        if not isinstance(event, dict):
            continue
        kind = event.get('type')
        if kind == 'suite':
            suite = event['suite']
            suites[suite['id']] = suite
        elif kind == 'testStart':
            test = event['test']
            tests[test['id']] = test
        elif kind == 'testDone':
            completed[event['testID']] = event
        elif kind == 'done':
            done = event
    counts = {'passed': 0, 'failed': 0, 'skipped': 0}
    skips, failures = [], []
    for ident, event in completed.items():
        if event.get('hidden'):
            continue
        test = tests[ident]
        suite = suites.get(test.get('suiteID'), {})
        entry = {'path': test.get('url') or suite.get('path'),
                 'name': test['name'], 'platform': suite.get('platform'),
                 'line': test.get('line'), 'metadata': test.get('metadata')}
        if event.get('skipped'):
            counts['skipped'] += 1
            skips.append(entry)
        elif event.get('result') == 'success':
            counts['passed'] += 1
        else:
            counts['failed'] += 1
            failures.append(entry)
    return {'report': str(path), 'complete': done is not None,
            'success': bool(done and done.get('success')),
            'counts': counts, 'skips': skips, 'failures': failures}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    reports = [summarize(path) for path in sorted(args.directory.rglob('*.jsonl'))]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(reports, indent=2), encoding='utf-8')
    for report in reports:
        print(report['report'], report['counts'], 'complete:', report['complete'])
    if not reports or any(not r['complete'] or not r['success'] or not sum(r['counts'].values()) for r in reports):
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
