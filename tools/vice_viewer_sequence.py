"""Verify keypress return through two successive viewers in one disk include.

Real 1541/IEC inclusion, ROM GETIN, native presentation, and Scheme execution
run in VICE. The harness injects one distinct key at each presentation and
records control flow, bitmap mode, post-viewer Scheme output, and final value.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import time

from build_labels import read_labels
from vice_tests import (ROOT, STOP, STUB, CAPTURE, OUTPUT, OUTPUT_END,
                        capture_stub, initialize, quoted, run_vice, store, word)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT / 'build/myscheme.prg')
    parser.add_argument('--labels', type=Path, default=ROOT / 'build/myscheme.labels')
    parser.add_argument('--vice', type=Path,
                        default=ROOT.parent / 'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--c1541', type=Path,
                        default=ROOT.parent / 'GTK3VICE-3.10-win64/bin/c1541.exe')
    parser.add_argument('--snapshot-from', type=Path)
    parser.add_argument('--work-dir', type=Path, default=ROOT / 'build/vice-viewer-sequence')
    parser.add_argument('--json', type=Path, default=ROOT / 'build/viewer-sequence-results.json')
    parser.add_argument('--timeout', type=float, default=300)
    options = parser.parse_args()
    work = options.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    labels = read_labels(options.labels)
    program = options.prg.read_bytes()
    digest = hashlib.sha256(program).hexdigest()
    frozen = work / 'input.prg'
    frozen.write_bytes(program)
    (work / 'input.labels').write_bytes(options.labels.read_bytes())
    if options.snapshot_from:
        snapshot = options.snapshot_from.resolve() / 'initialized.vsf'
        stamp = snapshot.with_suffix('.sha256')
        if not snapshot.exists() or not stamp.exists() or stamp.read_text().strip() != digest:
            parser.error('snapshot is absent or does not match the PRG')
    else:
        snapshot = initialize(options.vice, frozen, labels, work, options.timeout)
    fixture = ROOT / 'tests/fixtures/viewer-sequence.scm'
    fixture_bytes = fixture.read_bytes()
    (work / 'viewer-sequence.scm').write_bytes(fixture_bytes)
    disk = work / 'viewer-sequence.d64'
    disk.unlink(missing_ok=True)
    creationflags = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
    for arguments in (['-format', 'viewers,01', 'd64', str(disk)],
                      ['-attach', str(disk), '-write', str(work / 'viewer-sequence.scm'), 'viewseq.scm,s']):
        result = subprocess.run([str(options.c1541), *arguments], capture_output=True,
                                text=True, creationflags=creationflags)
        if result.returncode:
            raise RuntimeError('c1541 failed: ' + result.stdout + result.stderr)
    source = b'(include "viewseq.scm")\0'
    source_file = work / 'source.prg'
    source_file.write_bytes(bytes(word(labels['TEST_BUFFER'])) + source)
    stub = [0xA9, labels['TEST_BUFFER'] & 255, 0x85, labels['src'],
            0xA9, labels['TEST_BUFFER'] >> 8, 0x85, labels['src'] + 1,
            0xA9, 0, 0x8D, *word(labels['interactive']),
            0x20, *word(labels['run_source']),
            0xAD, *word(labels['error_code']), 0xD0, 7,
            0xA9, 0, 0x85, labels['outmode'],
            0x20, *word(labels['pr_write']), 0x4C, *word(STOP)]
    for name in ('monitor.log', 'vice.log', 'first-vic.prg', 'second-vic.prg',
                 'error.prg', 'output.prg'):
        (work / name).unlink(missing_ok=True)
    commands = ['undump ' + quoted(snapshot), 'delete',
                'logname ' + quoted(work / 'monitor.log'), 'log on',
                'resourceset "Drive8TrueEmulation" "1"',
                'attach ' + quoted(disk) + ' 8',
                f'f ${OUTPUT:04x} ${OUTPUT_END:04x} 00',
                'load ' + quoted(source_file) + ' 0',
                store(CAPTURE, capture_stub()),
                store(labels['rom_putchar'], [0x4C, *word(CAPTURE)]),
                store(STUB, stub), 'r sp=$ff',
                f'break exec ${labels["gfx_show_wait"]:04x}',
                f'break exec ${STOP:04x}', f'g ${STUB:04x}', 'r',
                'save ' + quoted(work / 'first-vic.prg') + ' 0 $d011 $d018',
                '> $0277 $0d', '> $00c6 $01', 'g', 'r',
                'save ' + quoted(work / 'second-vic.prg') + ' 0 $d011 $d018',
                '> $0277 $20', '> $00c6 $01', 'g', 'r',
                'save ' + quoted(work / 'error.prg') +
                f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
                'save ' + quoted(work / 'output.prg') +
                f' 0 ${OUTPUT:04x} ${OUTPUT_END:04x}', 'quit']
    script = work / 'sequence.mon'
    script.write_text('\n'.join(commands) + '\n', encoding='ascii')
    started = time.monotonic()
    failure = None
    try:
        status = run_vice(options.vice, script, work / 'vice.log', options.timeout)
    except Exception as error:
        status = None
        failure = str(error)
    monitor = (work / 'monitor.log').read_text(errors='replace')
    pcs = [int(x, 16) for x in re.findall(r'^\.;([0-9a-f]{4})\s', monitor, re.M | re.I)]
    actual = ((work / 'output.prg').read_bytes()[2:].rstrip(b'\0').decode('latin1').replace('\r', '\n')
              if (work / 'output.prg').exists() else None)
    error_code = (work / 'error.prg').read_bytes()[2] if (work / 'error.prg').exists() else None
    bitmap = []
    for name in ('first-vic.prg', 'second-vic.prg'):
        bitmap.append((work / name).exists() and bool((work / name).read_bytes()[2] & 0x20))
    checks = [
        dict(name='both-viewers-reached-and-final-checkpoint',
             passed=pcs == [labels['gfx_show_wait'], labels['gfx_show_wait'], STOP]),
        dict(name='both-presentations-enabled-bitmap-mode', passed=all(bitmap)),
        dict(name='both-keys-resumed-included-Scheme',
             passed=actual == 'FIRST RETURNED\nSECOND RETURNED\n(#t #t 42)', actual=actual),
        dict(name='no-native-error', passed=status == 0 and error_code == 0, error=error_code),
    ]
    report = dict(program_sha256=digest,
                  fixture_sha256=hashlib.sha256(fixture_bytes).hexdigest(),
                  engine='VICE x64sc / native 6510 / ROM keyboard / true 1541 / 16 MiB REU',
                  passed=sum(bool(t['passed']) for t in checks), total=len(checks),
                  seconds=round(time.monotonic() - started, 3),
                  observed_program_counters=pcs, tests=checks)
    if failure:
        report['failure'] = failure
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))
    return 0 if report['passed'] == report['total'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
