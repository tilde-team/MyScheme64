"""Run independent cases in deterministic round-robin VICE shards and merge.

An optional cancelled sequential report can contribute its completed prefix.
Selection uses only original indices/completion, never whether a case passed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from vice_tests import ROOT


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> int:
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--prg',type=Path,required=True)
    p.add_argument('--labels',type=Path,required=True)
    p.add_argument('--suite',type=Path,required=True)
    p.add_argument('--snapshot-from',type=Path,required=True)
    p.add_argument('--prefix-report',type=Path)
    p.add_argument('--parts',type=int,default=6)
    p.add_argument('--work-dir',type=Path,required=True)
    p.add_argument('--json',type=Path,required=True)
    p.add_argument('--timeout',type=float,default=3600)
    a=p.parse_args()
    if not 1<=a.parts<=16:p.error('parts must be 1..16')
    program_hash=sha(a.prg.read_bytes())
    if (a.snapshot_from/'initialized.sha256').read_text().strip()!=program_hash:
        p.error('snapshot hash does not match PRG')
    suite_data=a.suite.read_bytes();suite_hash=sha(suite_data)
    cases=json.loads(suite_data.decode('utf-8-sig'))
    if len({x['name'] for x in cases})!=len(cases):p.error('case names must be unique')
    work=a.work_dir.resolve();work.mkdir(parents=True,exist_ok=True)
    program=work/'input.prg';program.write_bytes(a.prg.read_bytes())
    labels=work/'input.labels';labels.write_bytes(a.labels.read_bytes())
    suite=work/a.suite.name;suite.write_bytes(suite_data)
    count=0;rows={};evidence=[];prefix_seconds=0
    if a.prefix_report:
        prefix_data=a.prefix_report.read_bytes();prefix=json.loads(prefix_data)
        count=prefix['executed_prefix_cases']
        if not 0<=count<=len(cases):p.error('invalid completed prefix length')
        if prefix['program_sha256']!=program_hash:p.error('prefix PRG hash differs')
        if list(prefix['suite_sha256'].values())!=[suite_hash]:p.error('prefix suite hash differs')
        for i,row in enumerate(prefix['tests'][:count]):
            if row['name']!=cases[i]['name'] or 'actual' not in row or 'error' not in row:
                p.error('prefix includes an unexecuted or reordered case')
            rows[i]=row
        prefix_seconds=prefix['seconds']
        evidence.append({'path':str(a.prefix_report.resolve()),'sha256':sha(prefix_data),
                         'selected_indices':list(range(count))})
    assignments=[list(range(count+i,len(cases),a.parts)) for i in range(a.parts)]
    processes=[];streams=[];jobs=[];started=time.monotonic()
    try:
        for number,indices in enumerate(assignments,1):
            if not indices:continue
            d=work/f'part-{number}';d.mkdir(exist_ok=True)
            for filename in ('initialized.vsf','initialized.sha256'):
                shutil.copyfile(a.snapshot_from/filename,d/filename)
            report=d/'results.json';report.unlink(missing_ok=True)
            selector='^(?:'+'|'.join(re.escape(cases[i]['name']) for i in indices)+')$'
            command=[sys.executable,'-S',str(ROOT/'tools/vice_tests.py'),
                     '--prg',str(program),'--labels',str(labels),'--tests',str(suite),
                     '--case',selector,'--work-dir',str(d),'--json',str(report),
                     '--timeout',str(a.timeout)]
            log=(d/'runner.log').open('w',encoding='utf-8');streams.append(log)
            processes.append(subprocess.Popen(command,cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,
                creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0)))
            jobs.append((indices,d,report))
            print(f'Launched shard{number}: {len(indices)} cases after prefix{count}',flush=True)
        notice=0
        while any(x.poll() is None for x in processes):
            time.sleep(.5)
            now=time.monotonic()
            if now-notice>=15:
                print('Shard progress: '+', '.join(str(len(list(d.glob('???-output.prg'))))+'/'+str(len(i)) for i,d,_ in jobs),flush=True)
                notice=now
    finally:
        for stream in streams:stream.close()
    for indices,d,path in jobs:
        if not path.exists():raise RuntimeError('Missing shard report: '+str(d/'runner.log'))
        data=path.read_bytes();report=json.loads(data)
        if report['program_sha256']!=program_hash:raise RuntimeError('Shard PRG differs')
        if list(report['suite_sha256'].values())!=[suite_hash]:raise RuntimeError('Shard suite differs')
        if [r['name'] for r in report['tests']]!=[cases[i]['name'] for i in indices]:
            raise RuntimeError('Shard selection/order differs')
        for i,row in zip(indices,report['tests']):
            if i in rows:raise RuntimeError('Duplicate case index')
            rows[i]=row
        evidence.append({'path':str(path),'sha256':sha(data),'selected_indices':indices})
    if sorted(rows)!=list(range(len(cases))):raise RuntimeError('Case coverage is incomplete')
    tests=[rows[i] for i in range(len(cases))]
    source_name=str(a.suite.resolve().relative_to(ROOT))
    result={'passed':sum(t['passed'] for t in tests),'total':len(tests),
            'program_sha256':program_hash,'suite_sha256':{source_name:suite_hash},
            'case_selector':None,'engine':'VICE x64sc / native 6510 / 16 MiB REU / deterministic shards',
            'seconds':round(prefix_seconds+time.monotonic()-started,3),
            'timing_note':'Sum of completed-prefix duration and parallel-shard duration; orchestration gap excluded.',
            'source_reports':evidence,'tests':tests}
    a.json.parent.mkdir(parents=True,exist_ok=True)
    a.json.write_text(json.dumps(result,indent=2)+'\n')
    print(f'{result["passed"]}/{result["total"]} cases passed; '+str(a.json))
    return 0 if result['passed']==result['total'] else 1


if __name__=='__main__':raise SystemExit(main())
