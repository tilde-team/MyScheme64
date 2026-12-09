"""Run every standard authored suite in four native VICE groups.

Inputs are frozen before launch. The merged report preserves each suite hash,
case result, and source group report, and restores the standard suite order.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

from build_labels import read_labels
from vice_tests import ROOT, initialize

ORDER = ('base-more','conformance-audit','control','core','data','derived','gc',
         'libraries','macros','numeric-read','ports','r7rs-required','reader',
         'reu','runtime','syntax')
GROUPS = (
    ('base-more','conformance-audit','control','numeric-read'),
    ('core','reader','runtime','syntax','r7rs-required'),
    ('data','ports','reu','gc'),
    ('macros','derived','libraries'),
)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg',type=Path,default=ROOT/'build/myscheme.prg')
    parser.add_argument('--labels',type=Path,default=ROOT/'build/myscheme.labels')
    parser.add_argument('--vice',type=Path,default=ROOT.parent/'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--snapshot-from',type=Path)
    parser.add_argument('--work-dir',type=Path,default=ROOT/'build/vice-regression-groups')
    parser.add_argument('--json',type=Path,default=ROOT/'build/authored-results.json')
    parser.add_argument('--timeout',type=float,default=3600)
    options = parser.parse_args()
    assert sorted(x for group in GROUPS for x in group)==sorted(ORDER)
    work = options.work_dir.resolve()
    work.mkdir(parents=True,exist_ok=True)
    frozen_program = work/'input.prg'
    program = options.prg.read_bytes()
    program_hash = digest(program)
    frozen_program.write_bytes(program)
    frozen_labels = work/'input.labels'
    frozen_labels.write_bytes(options.labels.read_bytes())
    if options.snapshot_from:
        snapshot_dir = options.snapshot_from.resolve()
        stamp = snapshot_dir/'initialized.sha256'
        if not stamp.exists() or stamp.read_text().strip()!=program_hash:
            parser.error('snapshot does not match frozen PRG')
    else:
        snapshot_dir = work/'initialization'
        snapshot_dir.mkdir(exist_ok=True)
        initialize(options.vice,frozen_program,read_labels(frozen_labels),
                   snapshot_dir,options.timeout)
    if not (snapshot_dir/'initialized.vsf').exists():
        parser.error('initialized snapshot is absent')
    suites_dir = work/'suites'
    suites_dir.mkdir(exist_ok=True)
    suite_bytes = {}
    expected = {}
    for name in ORDER:
        data = (ROOT/'tests'/(name+'.json')).read_bytes()
        suite_bytes[name] = data
        expected[name] = json.loads(data.decode('utf-8-sig'))
        (suites_dir/(name+'.json')).write_bytes(data)
    processes = []
    streams = []
    reports = []
    group_dirs = []
    started = time.monotonic()
    try:
        for i,group in enumerate(GROUPS,1):
            directory = work/f'group-{i}'
            directory.mkdir(exist_ok=True)
            for filename in ('initialized.vsf','initialized.sha256'):
                shutil.copyfile(snapshot_dir/filename,directory/filename)
            group_dirs.append(directory)
            report = directory/'results.json'
            report.unlink(missing_ok=True)
            reports.append(report)
            command = [sys.executable,'-S',str(ROOT/'tools/vice_tests.py'),
                       '--prg',str(frozen_program),'--labels',str(frozen_labels),
                       '--vice',str(options.vice),'--work-dir',str(directory),
                       '--json',str(report),'--timeout',str(options.timeout)]
            for name in group:
                command.extend(('--tests',str(suites_dir/(name+'.json'))))
            output = (directory/'runner.log').open('w',encoding='utf-8')
            streams.append(output)
            processes.append(subprocess.Popen(command,cwd=ROOT,stdout=output,
                stderr=subprocess.STDOUT,
                creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0)))
            total = sum(len(expected[name]) for name in group)
            print(f'Launched group{i}: {total} cases ({", ".join(group)})',flush=True)
        last_notice = 0.0
        while any(process.poll() is None for process in processes):
            time.sleep(0.5)
            now = time.monotonic()
            if now-last_notice>=15:
                counts = [len(list(directory.glob('???-output.prg'))) for directory in group_dirs]
                print('VICE groups: '+', '.join(f'{i+1}={n}' for i,n in enumerate(counts)),flush=True)
                last_notice = now
    finally:
        for stream in streams:
            stream.close()
    rows_by_suite = {}
    group_evidence = []
    for group,path in zip(GROUPS,reports):
        if not path.exists():
            raise RuntimeError('missing group report; inspect '+str(path.parent/'runner.log'))
        report_data = path.read_bytes()
        report = json.loads(report_data)
        if report['program_sha256']!=program_hash:
            raise RuntimeError('group used a different PRG: '+str(path))
        expected_hashes = sorted(digest(suite_bytes[name]) for name in group)
        if sorted(report['suite_sha256'].values())!=expected_hashes:
            raise RuntimeError('group used different test inputs: '+str(path))
        for name in group:
            rows = [row for row in report['tests'] if row['suite']==name+'.json']
            if [row['name'] for row in rows]!=[case['name'] for case in expected[name]]:
                raise RuntimeError('missing or reordered case provenance: '+name)
            rows_by_suite[name] = rows
        group_evidence.append({'path':str(path),'sha256':digest(report_data),
                               'passed':report['passed'],'total':report['total'],
                               'seconds':report['seconds']})
    results = [row for name in ORDER for row in rows_by_suite[name]]
    canonical = {'passed':sum(row['passed'] for row in results),'total':len(results),
                 'program_sha256':program_hash,
                 'suite_sha256':{'tests/'+name+'.json':digest(suite_bytes[name]) for name in ORDER},
                 'case_selector':None,
                 'engine':'VICE x64sc / native 6510 / 16 MiB REU / four parallel groups',
                 'seconds':round(time.monotonic()-started,3),
                 'group_reports':group_evidence,'tests':results}
    options.json.parent.mkdir(parents=True,exist_ok=True)
    options.json.write_text(json.dumps(canonical,indent=2)+'\n',encoding='utf-8')
    print(f'{canonical["passed"]}/{canonical["total"]} standard cases passed; '+str(options.json))
    return 0 if canonical['passed']==canonical['total'] else 1


if __name__=='__main__':
    raise SystemExit(main())
