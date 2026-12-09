"""Render a Scheme gallery on the real emulated VIC and capture its display.

The source must present one frame with graphics-show!. All chart computation
and drawing execute in the assembled C64 program, without a host renderer.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
import time

from build_labels import read_labels
from vice_tests import initialize, quoted, run_vice, store, word

ROOT = Path(__file__).resolve().parents[1]
STOP = 0xCF50
STUB = 0xCF00


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT / 'build/myscheme.prg')
    parser.add_argument('--labels', type=Path, default=ROOT / 'build/myscheme.labels')
    parser.add_argument('--vice', type=Path,
                        default=ROOT.parent / 'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--snapshot', type=Path,
                        help='Matching initialized.vsf; its SHA-256 stamp is checked')
    parser.add_argument('--source', type=Path, default=ROOT / 'examples/plot-gallery.scm')
    parser.add_argument('--work-dir', type=Path, default=ROOT / 'build/vice-plot-gallery')
    parser.add_argument('--json', type=Path, default=ROOT / 'build/plot-gallery-results.json')
    parser.add_argument('--timeout', type=float, default=3600)
    options = parser.parse_args()
    work = options.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    program = options.prg.read_bytes()
    digest = hashlib.sha256(program).hexdigest()
    labels = read_labels(options.labels)
    wrapped = program[14:17] == b'MS2'
    if not wrapped and int.from_bytes(program[:2], 'little') + len(program) - 2 != labels['program_end']:
        parser.error('PRG and labels do not match')
    for name in ('gfx_show_wait', 'run_source', 'src', 'interactive', 'error_code'):
        if name not in labels:
            parser.error('build lacks required native graphics label: ' + name)
    source = options.source.read_bytes()
    if len(source) > 4095 or b'\0' in source:
        parser.error('gallery source must fit 4095 bytes and contain no raw NUL')
    try:
        source.decode('ascii')
    except UnicodeDecodeError:
        parser.error('use ASCII source and Scheme escapes for other characters')
    frozen = work / ('program-' + digest[:16] + '.prg')
    frozen.write_bytes(program)
    frozen.with_suffix('.labels').write_text(
        '\n'.join(f'{name} = ${value:x}' for name, value in sorted(labels.items())) + '\n',
        encoding='ascii')
    (work / 'input.scm').write_bytes(source)
    if options.snapshot:
        snapshot = options.snapshot.resolve()
        stamp = snapshot.with_suffix('.sha256')
        if not snapshot.exists() or not stamp.exists() or stamp.read_text().strip() != digest:
            parser.error('snapshot is missing or its executable SHA-256 does not match')
    else:
        snapshot = initialize(options.vice.resolve(), frozen, labels, work, options.timeout)
    for name in ('monitor.log', 'vice.log', 'gallery.png', 'error.prg', 'display-vic.prg'):
        (work / name).unlink(missing_ok=True)
    source_file = work / 'source.prg'
    source_file.write_bytes(bytes((0, 240)) + source + b'\0')
    stub = [0x78, 0xD8, 0xA9, 0x35, 0x85, 1,
            0xA9, 0, 0x85, labels['src'], 0xA9, 0xF0, 0x85, labels['src'] + 1,
            0xA9, 0, 0x8D, *word(labels['interactive']),
            0x20, *word(labels['run_source']), 0x4C, *word(STOP)]
    commands = [
        'logname ' + quoted(work / 'monitor.log'), 'log on',
        'undump ' + quoted(snapshot), 'delete',
        'load ' + quoted(source_file) + ' 0', store(STUB, stub), 'r sp=$ff',
        f'break exec ${labels["gfx_show_wait"]:04x}', f'break exec ${STOP:04x}',
        # Let the VIC finish several frames after switching display mode.
        'ignore 1 10', f'g ${STUB:04x}', 'r',
        'save ' + quoted(work / 'display-vic.prg') + ' 0 $d011 $d018',
        'screenshot ' + quoted(work / 'gallery.png') + ' 2', 'disable 1',
        '> $0277 $0d', '> $00c6 $01', 'g', 'r',
        'save ' + quoted(work / 'error.prg') +
        f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}', 'quit',
    ]
    script = work / 'gallery.mon'
    script.write_text('\n'.join(commands) + '\n', encoding='ascii')
    started = time.monotonic()
    launch_error = None
    status = None
    try:
        status = run_vice(options.vice.resolve(), script, work / 'vice.log', options.timeout)
    except Exception as error:
        launch_error = str(error)
    monitor = (work / 'monitor.log').read_text(errors='replace') if (work / 'monitor.log').exists() else ''
    pcs = [int(x, 16) for x in re.findall(r'^\.;([0-9a-f]{4})\s', monitor, re.M | re.I)]
    error_code = (work / 'error.prg').read_bytes()[2] if (work / 'error.prg').exists() else None
    vic = (work / 'display-vic.prg').read_bytes()[2:] if (work / 'display-vic.prg').exists() else b''
    checks = {
        'native_bitmap_presentation_reached': bool(pcs) and pcs[0] == labels['gfx_show_wait'],
        'VIC_bitmap_mode_enabled': bool(vic) and bool(vic[0] & 0x20),
        'screenshot_saved': (work / 'gallery.png').exists(),
        'keyboard_Return_resumes_Scheme': len(pcs) == 2 and pcs[-1] == STOP,
        'no_native_error': error_code == 0,
    }
    report = {
        'program_sha256': digest, 'source_sha256': hashlib.sha256(source).hexdigest(),
        'engine': 'VICE x64sc / native 6510 plotting / actual VIC display / 16 MiB REU',
        'passed': int(status == 0 and all(checks.values())), 'total': 1,
        'checks': checks, 'error': error_code, 'exit_code': status,
        'seconds': round(time.monotonic() - started, 3),
        'observed_program_counters': pcs, 'screenshot': str(work / 'gallery.png'),
        'source': str(options.source.resolve()), 'snapshot': str(snapshot),
    }
    if launch_error:
        report['failure'] = launch_error
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    for name, passed in checks.items():
        print(('PASS ' if passed else 'FAIL ') + name)
    print(f'Program SHA-256: {digest}')
    print(f'Report: {options.json.resolve()}')
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    sys.exit(main())
