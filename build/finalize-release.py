"""Collect only passing, matching-build evidence into the MyScheme release."""
from pathlib import Path
import hashlib
import json
import shutil

root = Path(__file__).resolve().parents[1]
release = root.parent / 'MyScheme'
digest = hashlib.sha256((root/'build/myscheme.prg').read_bytes()).hexdigest()
expected = '1a56fa76167a2f504828233508168dfe8fde48a760ee216141c682b3d075db3e'
assert digest == expected
for path in ('myscheme.prg', 'build/myscheme.prg', 'build/disk-roundtrip.prg'):
    assert hashlib.sha256((release/path).read_bytes()).hexdigest() == digest, path

reports = [
    ('classic-final-results.json', 345),
    ('control-final-results.json', 270),
    ('macros-libraries-final-results.json', 102),
    ('chibi-final-results.json', 702),
    ('reader-native-results.json', 23),
    ('gc-direct/worklist-results.json', 3),
    ('repl-boundary-results.json', 7),
    ('disk-includes-final-results.json', 13),
    ('disk-raw-final-results.json', 3),
    ('vice-loader-results.json', 1),
    ('vice-smoke-results.json', 1),
]
records = []
for relative, total in reports:
    path = root/'build'/relative
    report = json.loads(path.read_text(encoding='utf-8-sig'))
    assert report['program_sha256'] == digest, relative + ': stale binary'
    assert report['passed'] == report['total'] == total, relative + ': failed/incomplete'
    for row in report.get('tests', []):
        assert row['passed'], relative + ': ' + row['name']
    suites = report.get('suite_sha256', {})
    if isinstance(suites, dict):
        for name, suite_digest in suites.items():
            source = root/Path(name.replace('\\', '/'))
            packaged = release/source.relative_to(root)
            assert hashlib.sha256(source.read_bytes()).hexdigest() == suite_digest, name
            assert source.read_bytes() == packaged.read_bytes(), name + ': stale packaged suite'
    target = release/'build'/relative
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(path, target)
    records.append(dict(report='build/'+relative, passed=total, total=total,
                        engine=report['engine'], report_sha256=hashlib.sha256(path.read_bytes()).hexdigest()))

classic = json.loads((root/'build/classic-final-results.json').read_text())
stressed = [r for r in classic['tests'] if r['suite']=='gc.json' and
            r['name']!='last-result-survives-trailing-datum-comments']
assert len(stressed) == 3 and all(r['garbage_collections'] > 0 for r in stressed)

for name in ('vice-screen.png', 'vice-screen.prg', 'vice-monitor.log',
             'vice-smoke.log', 'vice-smoke.mon'):
    shutil.copy2(root/'build'/name, release/'build'/name)
shutil.copytree(root/'build/vice-loader', release/'build/vice-loader', dirs_exist_ok=True)

source_files = [p for p in root.iterdir() if p.is_file() and
                p.suffix in ('.asm', '.inc', '.scm', '.ps1', '.md')]
for folder in ('docs', 'tests', 'tools'):
    source_files += [p for p in (root/folder).rglob('*') if p.is_file() and
                     '__pycache__' not in p.parts and p.suffix != '.pyc']
for source in source_files:
    target = release/source.relative_to(root)
    assert target.read_bytes() == source.read_bytes(), str(target) + ': source mismatch'
assert (release/'tests/vendor/chibi/COPYING').is_file()

validation = dict(program_sha256=digest, program_bytes=(release/'myscheme.prg').stat().st_size,
                  compiler='64tass 1.60.3243', target='6510 C64 with 16 MiB REU',
                  authored_scheme_cases=717, independent_profile_groups=702,
                  independent_profile_assertion_sites=718, reports=records,
                  rebuild_in_MyScheme_matches_tested_binary=True,
                  disk_roundtrip_matches_tested_binary=True,
                  notes=['Tests do not constitute formal certification.',
                         'See docs/CONFORMANCE.md for numeric, character, storage and device limits.'])
for base in (root, release):
    (base/'build/release-validation.json').write_text(json.dumps(validation, indent=2)+'\n')
manifest = {str(p.relative_to(release)).replace('\\','/'):hashlib.sha256(p.read_bytes()).hexdigest()
            for p in release.rglob('*') if p.is_file() and p.name!='SHA256SUMS.json' and
            '__pycache__' not in p.parts}
(release/'SHA256SUMS.json').write_text(json.dumps(manifest, indent=2, sort_keys=True)+'\n')
print(json.dumps(dict(program_sha256=digest, authored=717, independent=702,
                      matching_reports=len(records), packaged_files=len(manifest),
                      release=str(release)), indent=2))
