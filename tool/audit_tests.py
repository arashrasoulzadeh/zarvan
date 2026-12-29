#!/usr/bin/env python3
"""Summarize Dart/Flutter JSON reporter events, including skipped tests."""
import argparse
import json
from pathlib import Path
import sys


def summarize(path):
    suites, tests, completed, done = {}, {}, {}, None
    errors = []
    test_errors = {}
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
        if done is not None:
            errors.append(f'line {number}: reporter event after done: {kind}')
        if kind == 'suite':
            suite = event['suite']
            suites[suite['id']] = suite
        elif kind == 'testStart':
            test = event['test']
            if test['id'] in tests:
                errors.append(f'line {number}: duplicate testStart {test["id"]}')
            tests[test['id']] = test
        elif kind == 'error':
            test_errors.setdefault(event.get('testID'), []).append({
                'error': event.get('error'),
                'stack_trace': event.get('stackTrace'),
            })
        elif kind == 'testDone':
            ident = event['testID']
            if ident not in tests:
                errors.append(f'line {number}: testDone without testStart {ident}')
            if ident in completed:
                errors.append(f'line {number}: duplicate testDone {ident}')
            completed[ident] = event
        elif kind == 'done':
            done = event
    missing = sorted(tests.keys() - completed.keys())
    if missing:
        errors.append(f'tests without testDone: {missing}')
    counts = {'passed': 0, 'failed': 0, 'skipped': 0}
    skips, failures = [], []
    for ident, event in completed.items():
        if ident not in tests:
            continue
        if event.get('result') not in ('success', 'failure', 'error'):
            errors.append(f'test {ident}: invalid result {event.get("result")!r}')
        if event.get('hidden'):
            continue
        test = tests[ident]
        suite = suites.get(test.get('suiteID'), {})
        entry = {'path': test.get('url') or suite.get('path'),
                 'name': test['name'], 'platform': suite.get('platform'),
                 'line': test.get('line'), 'metadata': test.get('metadata')}
        if event.get('skipped'):
            counts['skipped'] += 1
            metadata = test.get('metadata') or {}
            reason = metadata.get('skipReason')
            entry['skip_reason'] = reason if isinstance(reason, str) and reason.strip() else None
            skips.append(entry)
        elif event.get('result') == 'success':
            counts['passed'] += 1
        else:
            counts['failed'] += 1
            entry['errors'] = test_errors.get(ident, [])
            failures.append(entry)
    if done is not None and not isinstance(done.get('success'), bool):
        errors.append('done.success must be a boolean')
    if done is not None and done.get('success') is True and any(
            event.get('result') in ('failure', 'error') and not event.get('skipped')
            for event in completed.values()):
        errors.append('done reports success despite failed tests')
    return {'report': str(path), 'complete': done is not None and not errors,
            'success': bool(done and done.get('success') is True and not errors),
            'counts': counts, 'skips': skips, 'failures': failures,
            'integrity_errors': errors,
            'unexplained_skips': [entry for entry in skips if entry['skip_reason'] is None]}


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
        for error in report['integrity_errors']:
            print(f'  integrity error: {error}')
        for failure in report['failures']:
            print(f'  failed: {failure["path"]}: {failure["name"]}')
            for detail in failure['errors']:
                if detail['error']:
                    print(f'    {detail["error"]}')
                if detail['stack_trace']:
                    print(detail['stack_trace'])
        for skip in report['unexplained_skips']:
            print(f'  skip without reason: {skip["path"]}: {skip["name"]}')
    if not reports or any(not r['complete'] or not r['success'] or not r['counts']['passed'] for r in reports):
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
