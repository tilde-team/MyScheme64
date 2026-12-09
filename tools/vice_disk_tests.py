"""Run real 1541 disk inclusion checks against a frozen native Scheme image.

Only CHROUT is captured. File bytes go through the emulated drive, serial bus,
C64 KERNAL, native file ports, reader, and Scheme include/library expansion.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time

from build_labels import read_labels
from vice_tests import (ROOT, STUB, STOP, CAPTURE, OUTPUT, OUTPUT_END,
                        capture_stub, initialize, quoted, run_vice, store, word)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT/'build/myscheme.prg')
    parser.add_argument('--labels', type=Path, default=ROOT/'build/myscheme.labels')
    parser.add_argument('--tests', type=Path, default=ROOT/'tests/disk-includes.json')
    parser.add_argument('--vice', type=Path, default=ROOT.parent/'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--c1541', type=Path, default=ROOT.parent/'GTK3VICE-3.10-win64/bin/c1541.exe')
    parser.add_argument('--work-dir', type=Path, default=ROOT/'build/vice-disk-includes')
    parser.add_argument('--snapshot-from', type=Path)
    parser.add_argument('--json', type=Path, default=ROOT/'build/disk-include-results.json')
    parser.add_argument('--timeout', type=float, default=300)
    args = parser.parse_args()
    work = args.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    labels = read_labels(args.labels)
    program = args.prg.read_bytes()
    digest = hashlib.sha256(program).hexdigest()
    if int.from_bytes(program[:2], 'little') + len(program)-2 != labels['program_end'] and program[14:17] != b'MS2':
        parser.error('PRG and labels are from different builds')
    frozen = work/('program-'+digest[:16]+'.prg')
    frozen.write_bytes(program)
    (work/('program-'+digest[:16]+'.labels')).write_text(
        '\n'.join(f'{name} = ${value:x}' for name, value in sorted(labels.items()))+'\n')
    suite_bytes = args.tests.read_bytes()
    cases = json.loads(suite_bytes.decode('utf-8'))
    (work/'frozen-cases.json').write_bytes(suite_bytes)
    if args.snapshot_from:
        stamp = args.snapshot_from/'initialized.sha256'
        if not stamp.exists() or stamp.read_text().strip() != digest:
            parser.error('requested snapshot does not match frozen program')
        snapshot = (args.snapshot_from/'initialized.vsf').resolve()
        if not snapshot.exists(): parser.error('requested snapshot is absent')
    else:
        snapshot = initialize(args.vice, frozen, labels, work, args.timeout)

    fixtures = {}
    for case in cases:
        for name, relative in case.get('files', {}).items():
            contents = (ROOT/relative).read_bytes()
            if name in fixtures and fixtures[name] != contents:
                parser.error('conflicting contents for disk filename '+name)
            fixtures[name] = contents
    disk = work/'includes.d64'
    disk.unlink(missing_ok=True)
    creationflags = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
    def c1541(*options):
        result = subprocess.run([str(args.c1541), *map(str, options)], capture_output=True,
                                text=True, creationflags=creationflags)
        if result.returncode:
            raise RuntimeError('c1541 failed: '+result.stdout+result.stderr)
    c1541('-format', 'SCHEME,01', 'd64', disk)
    for i, (name, contents) in enumerate(fixtures.items()):
        host = work/f'fixture-{i:02d}.seq'
        host.write_bytes(contents)
        # c1541 maps host lower-case ASCII to unshifted PETSCII A..Z.
        # Passing host upper-case instead creates shifted bytes $c1..$da.
        c1541('-attach', disk, '-write', host, name.lower()+',s')
    c1541('-attach', disk, '-list')

    commands = ['logname '+quoted(work/'cases-monitor.log'), 'log on',
                f'break exec ${STOP:04x}']
    outputs, errors = [], []
    for i, case in enumerate(cases):
        source = case['source'].encode('ascii')+b'\0'
        if len(source)>4096: parser.error('source exceeds 4095-byte input buffer')
        source_file = work/f'{i:03d}-source.prg'
        source_file.write_bytes(bytes(word(labels['TEST_BUFFER']))+source)
        output = work/f'{i:03d}-output.prg'
        error = work/f'{i:03d}-error.prg'
        output.unlink(missing_ok=True)
        error.unlink(missing_ok=True)
        outputs.append(output)
        errors.append(error)
        stub = [0xA9, labels['TEST_BUFFER'] & 255, 0x85, labels['src'],
                0xA9, labels['TEST_BUFFER'] >> 8, 0x85, labels['src']+1,
                0xA9, 0, 0x8D, *word(labels['interactive']),
                0x20, *word(labels['run_source']),
                0xAD, *word(labels['error_code']), 0xD0, 7,
                0xA9, 0, 0x85, labels['outmode'],
                0x20, *word(labels['pr_write']), 0x4C, *word(STOP)]
        commands.extend(['undump '+quoted(snapshot),
                         'resourceset "Drive8TrueEmulation" "1"',
                         'attach '+quoted(disk)+' 8',
                         f'f ${OUTPUT:04x} ${OUTPUT_END:04x} 00',
                         'load '+quoted(source_file)+' 0',
                         store(CAPTURE, capture_stub()),
                         store(labels.get('rom_putchar', labels['putchar']), [0x4C, *word(CAPTURE)]),
                         store(STUB, stub), 'r sp=$ff', f'g ${STUB:04x}',
                         'save '+quoted(error)+f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
                         'save '+quoted(output)+f' 0 ${OUTPUT:04x} ${OUTPUT_END:04x}'])
    commands.append('quit')
    script = work/'cases.mon'
    script.write_text('\n'.join(commands)+'\n', encoding='ascii')
    started = time.monotonic()
    launch_error = None
    try:
        run_vice(args.vice, script, work/'cases-vice.log', args.timeout, outputs)
    except Exception as error:
        launch_error = str(error)
    results = []
    for case, output, error in zip(cases, outputs, errors):
        row = {'name':case['name'], 'passed':False}
        if not output.exists() or not error.exists():
            row['failure'] = launch_error or 'VICE did not reach result checkpoint'
        else:
            code = error.read_bytes()[2]
            actual = output.read_bytes()[2:].rstrip(b'\0').decode('latin1').replace('\r','\n')
            row.update(actual=actual, error=code)
            row['passed'] = bool(code) if case.get('error') else code==0 and actual==case['expect']
        results.append(row)
        print(('PASS ' if row['passed'] else 'FAIL ')+case['name']+': '+str(row), flush=True)
    report = {'passed':sum(x['passed'] for x in results), 'total':len(results),
              'program_sha256':digest, 'suite_sha256':hashlib.sha256(suite_bytes).hexdigest(),
              'fixture_sha256':{name:hashlib.sha256(data).hexdigest() for name,data in fixtures.items()},
              'disk_sha256':hashlib.sha256(disk.read_bytes()).hexdigest(),
              'engine':'VICE x64sc / native 6510 / 16 MiB REU / true 1541-II emulation',
              'seconds':round(time.monotonic()-started,3), 'tests':results}
    args.json.parent.mkdir(parents=True, exist_ok=True)
    args.json.write_text(json.dumps(report,indent=2)+'\n')
    print(f'{report["passed"]}/{len(results)} passed with real disk I/O')
    return 0 if report['passed']==len(results) else 1


if __name__ == '__main__':
    raise SystemExit(main())
