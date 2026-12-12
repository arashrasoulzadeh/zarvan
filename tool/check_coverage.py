#!/usr/bin/env python3
"""Require complete line coverage and detect omitted production sources."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys


def declarations_only(source):
    # Export barrels have no executable lines. The sole abstract System
    # interface is recognized by its exact declaration, not a filename waiver.
    text = re.sub(r'/\*.*?\*/|//[^\n]*', '', source, flags=re.S)
    text = re.sub(r'(?m)^\s*(?:import|export|library|part)\b[^;]*;', '', text)
    text = re.sub(
        r'abstract\s+class\s+System\s*\{\s*String\s+get\s+name\s*;'
        r'\s*void\s+update\(World\s+world,\s*double\s+dt\);\s*\}', '', text)
    return not text.strip()


def production_sources(package):
    return sorted(path.resolve() for directory in ('lib', 'bin')
                  for path in (package / directory).rglob('*.dart'))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_manifest(package):
    return {str(p.relative_to(package)): digest(p) for p in production_sources(package)}


def read_report(package, reports):
    lines = {}
    for report in reports:
        source = None
        counts = {}
        totals = {}
        completed = 0

        def invalid(message):
            raise ValueError(f'{report}: {message}')

        for record in report.read_text(encoding='utf-8').splitlines():
            if record.startswith('SF:'):
                if source is not None:
                    invalid('missing end_of_record')
                if not record[3:].strip():
                    invalid('empty source name')
                path = Path(record[3:])
                source = (path if path.is_absolute() else package / path).resolve()
                if not source.is_file():
                    invalid(f'unknown source {source}')
                size = len(source.read_text(encoding='utf-8').splitlines())
                counts, totals = {}, {}
            elif record.startswith('DA:'):
                if source is None:
                    invalid('line count without source')
                parts = record[3:].split(',')
                if len(parts) not in (2, 3) or not all(re.fullmatch(r'[0-9]+', x) for x in parts[:2]):
                    invalid('invalid DA line or hit count')
                number, count = map(int, parts[:2])
                if not 1 <= number <= size or number in counts:
                    invalid(f'duplicate or out-of-range DA line {number} in {source}')
                counts[number] = count
            elif record.startswith(('LF:', 'LH:')):
                key, value = record.split(':', 1)
                if source is None or key in totals or not re.fullmatch(r'[0-9]+', value):
                    invalid(f'invalid {key}')
                totals[key] = int(value)
            elif record == 'end_of_record':
                if source is None:
                    invalid('end_of_record without source')
                expected = {'LF': len(counts), 'LH': sum(v > 0 for v in counts.values())}
                if totals != expected:
                    invalid(f'inconsistent or missing LF/LH totals for {source}: {totals} != {expected}')
                merged = lines.setdefault(source, {})
                for number, count in counts.items():
                    merged[number] = merged.get(number, 0) + count
                source = None
                completed += 1
            elif record and not record.startswith(('TN:', 'FN:', 'FNDA:', 'FNF:', 'FNH:', 'BRDA:', 'BRF:', 'BRH:', 'VER:')):
                invalid(f'unrecognized LCOV record {record[:80]}')
        if source is not None:
            invalid('missing end_of_record')
        if not completed:
            invalid('empty report')
    return lines


def coverage_manifest(package, reports):
    lines = read_report(package, reports)
    return {
        'sources': source_manifest(package),
        'reports': {str(p.resolve()): digest(p) for p in reports},
        'instrumented_lines': {
            str(p.relative_to(package)): sorted(counts)
            for p, counts in lines.items() if p.is_relative_to(package)
        },
    }


def verify_manifest(package, reports, manifest):
    if coverage_manifest(package, reports) != manifest:
        raise ValueError('Coverage report or source changed since collection; recollect coverage')


def check(package, reports):
    lines = read_report(package, reports)
    errors = []
    production = production_sources(package)
    hit = total = 0
    for source in production:
        relative = source.relative_to(package)
        content = source.read_text()
        if re.search(r'coverage:ignore', content):
            errors.append(f'{relative}: coverage exclusion is not allowed')
        counts = lines.get(source, {})
        if not counts and not declarations_only(content):
            errors.append(f'{relative}: missing executable source in coverage report')
        total += len(counts)
        hit += sum(count > 0 for count in counts.values())
        missed = [str(number) for number, count in sorted(counts.items()) if count == 0]
        if missed:
            errors.append(f'{relative}: uncovered lines {", ".join(missed)}')
    if not total:
        errors.append('No executable lines reported')
    percentage = 100 * hit / total if total else 0
    print(f'{package.name}: {hit}/{total} lines ({percentage:.2f}%)')
    for error in errors:
        print(f'  {error}', file=sys.stderr)
    return not errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package', type=Path)
    parser.add_argument('reports', type=Path, nargs='*',
                        help='LCOV reports to merge; defaults to PACKAGE/coverage/lcov.info')
    parser.add_argument('--snapshot-sources', type=Path, help='Save source hashes before collecting')
    parser.add_argument('--seal', type=Path, help='Save collector output identity after checking pre-collection sources')
    parser.add_argument('--source-snapshot', type=Path)
    parser.add_argument('--manifest', type=Path, help='Verify collected report identity before checking coverage')
    args = parser.parse_args()
    package = args.package.resolve()
    reports = args.reports or [package / 'coverage/lcov.info']
    try:
        if args.snapshot_sources:
            args.snapshot_sources.write_text(json.dumps(source_manifest(package), indent=2))
            return 0
        if args.seal:
            if not args.source_snapshot:
                raise ValueError('--seal requires --source-snapshot')
            if json.loads(args.source_snapshot.read_text()) != source_manifest(package):
                raise ValueError('Sources changed during coverage collection')
            args.seal.write_text(json.dumps(coverage_manifest(package, reports), indent=2))
            return 0
        if not args.manifest:
            raise ValueError('A collection manifest is required; run tool/coverage.sh')
        verify_manifest(package, reports, json.loads(args.manifest.read_text()))
        return 0 if check(package, reports) else 1
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
