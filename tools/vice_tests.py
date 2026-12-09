"""Run assembled Scheme suites in real VICE with a snapshotted 16 MiB REU.

The test-only CHROUT replacement records the interpreter's logical ASCII
output. Scheme evaluation, reading, printing, heap access and REU DMA execute
the PRG's actual 6510 machine code in VICE. ROM keyboard tests remain the
responsibility of vice_smoke.py and the keyboard-facing test suite.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

from build_labels import read_labels

ROOT = Path(__file__).resolve().parents[1]
STOP = 0xCF50
STUB = 0xCF00
CAPTURE = 0xCF80
OUTPUT = 0xC100
OUTPUT_END = 0xC7FF


def quoted(path: Path) -> str:
    return '"' + str(path.resolve()).replace('\\', '/') + '"'


def word(value: int) -> list[int]:
    return [value & 255, value >> 8]


def store(address: int, data) -> str:
    return f'> ${address:04x} ' + ' '.join(f'${byte:02x}' for byte in data)


def run_vice(vice: Path, script: Path, log: Path, timeout: float, watch=None) -> int:
    args = [str(vice), '-default', '-console', '-warp', '-sounddev', 'dummy',
            '-reu', '-reusize', '16384', '-initbreak', 'ready',
            '-logfile', str(log), '-moncommands', str(script),
            '-limitcycles', '0']
    startupinfo = None
    if os.name == 'nt':
        startupinfo = subprocess.STARTUPINFO()
        startupinfo.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startupinfo.wShowWindow = subprocess.SW_HIDE
    process = subprocess.Popen(args, cwd=ROOT, startupinfo=startupinfo,
                               creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
    started = time.monotonic()
    last_update = started
    previous = -1
    try:
        while process.poll() is None:
            time.sleep(0.5)
            now = time.monotonic()
            if watch:
                completed = sum(path.exists() for path in watch)
                if completed != previous:
                    print(f'VICE completed {completed}/{len(watch)} cases', flush=True)
                    previous = completed
                    last_update = now
            if now - last_update >= 15:
                print(f'VICE running ({now-started:.0f}s); {log.name}', flush=True)
                last_update = now
            if now - started > timeout:
                process.kill()
                process.wait()
                raise TimeoutError(f'VICE exceeded {timeout:g}s; see {log}')
        return process.returncode
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()


def capture_stub() -> list[int]:
    # Preserve A/X/Y. Increment the absolute STA operand after each byte.
    temporary = CAPTURE + 32
    output_store = CAPTURE + 8
    return [0x8D, *word(temporary), 0x98, 0x48, 0xAD, *word(temporary),
            0x8D, *word(OUTPUT), 0xEE, *word(output_store + 1), 0xD0, 3,
            0xEE, *word(output_store + 2), 0x68, 0xA8,
            0xAD, *word(temporary), 0x60]


def initialize(vice: Path, program: Path, labels: dict, work: Path, timeout: float,
               trace: bool = False) -> Path:
    digest = hashlib.sha256(program.read_bytes()).hexdigest()
    snapshot = work / 'initialized.vsf'
    stamp = work / 'initialized.sha256'
    if snapshot.exists() and stamp.exists() and stamp.read_text().strip() == digest:
        print('Using matching initialized VICE/REU snapshot', flush=True)
        return snapshot
    status = work / 'init-status.prg'
    status.unlink(missing_ok=True)
    (work / 'init-monitor.log').unlink(missing_ok=True)
    wrapped = program.read_bytes()[14:17] == b'MS2'
    commands = [
        'logname ' + quoted(work / 'init-monitor.log'), 'log on',
        'load ' + quoted(program) + ' 0',
    ]
    if wrapped:
        commands.append(f'break exec ${labels["init_runtime_done"]:04x}')
    else:
        commands.extend([store(STUB, [0x78, 0xD8, 0xA9, 0x35, 0x85, 1, 0xA2, 0xFF, 0x9A,
                         0x20, *word(labels['init_runtime']), 0x4C, *word(STOP)]),
                         f'break exec ${STOP:04x}'])
    if trace:
        commands.extend([f'trace exec ${labels["run_next"]:04x}',
                         f'trace store ${labels["bs_position"]+1:04x}'])
    commands.extend([
        f'g ${labels["start"] if wrapped else STUB:04x}',
        'save ' + quoted(status) + f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
        'dump ' + quoted(snapshot), 'quit',
    ])
    script = work / 'initialize.mon'
    script.write_text('\n'.join(commands) + '\n', encoding='ascii')
    print('Initializing real 6510 Scheme and 16 MiB REU in VICE', flush=True)
    run_vice(vice, script, work / 'init-vice.log', timeout)
    if not status.exists():
        raise RuntimeError(f'VICE did not finish initialization; see {work / "init-vice.log"}')
    error = status.read_bytes()[2]
    if error:
        raise RuntimeError(f'init_runtime signaled error {error}; see {work / "init-monitor.log"}')
    if not snapshot.exists():
        raise RuntimeError('VICE did not create the initialized snapshot')
    stamp.write_text(digest + '\n', encoding='ascii')
    return snapshot


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT / 'build/myscheme.prg')
    parser.add_argument('--labels', type=Path, default=ROOT / 'build/myscheme.labels')
    parser.add_argument('--vice', type=Path, default=ROOT.parent / 'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--tests', action='append', type=Path)
    parser.add_argument('--case')
    parser.add_argument('--json', type=Path)
    parser.add_argument('--work-dir', type=Path, default=ROOT / 'build/vice-tests')
    parser.add_argument('--timeout', type=float, default=180)
    parser.add_argument('--trace-init', action='store_true')
    options = parser.parse_args()
    suites = options.tests or [ROOT / 'tests/core.json']
    cases = []
    suite_digests = {}
    for suite in suites:
        suite_bytes = suite.read_bytes()
        try:
            suite_name = str(suite.resolve().relative_to(ROOT))
        except ValueError:
            suite_name = str(suite.resolve())
        suite_digests[suite_name] = hashlib.sha256(suite_bytes).hexdigest()
        for case in json.loads(suite_bytes.decode('utf-8-sig')):
            if not options.case or re.search(options.case, case['name']):
                cases.append((suite.name, case))
    if not cases:
        parser.error('no matching test cases')
    if any(case.get('mode') == 'repl' for _, case in cases):
        parser.error('REPL cases need the ROM keyboard harness, not output capture')
    labels = read_labels(options.labels)
    program_bytes = options.prg.read_bytes()
    program_digest = hashlib.sha256(program_bytes).hexdigest()
    if 'program_end' in labels:
        loaded_end = int.from_bytes(program_bytes[:2], 'little') + len(program_bytes) - 2
        if loaded_end != labels['program_end'] and program_bytes[14:17] != b'MS2':
            parser.error('PRG/labels are from different builds; wait for assembly to finish')
    work = options.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    (work / 'cases-input.json').write_text(json.dumps(cases, indent=2) + '\n', encoding='utf-8')
    frozen_program = work / ('program-' + program_digest[:16] + '.prg')
    frozen_program.write_bytes(program_bytes)
    (work / ('program-' + program_digest[:16] + '.labels')).write_text(
        '\n'.join(f'{name} = ${value:x}' for name, value in sorted(labels.items())) + '\n',
        encoding='ascii')
    snapshot = initialize(options.vice, frozen_program, labels, work, options.timeout,
                          options.trace_init)
    (work / 'cases-monitor.log').unlink(missing_ok=True)
    commands = ['logname ' + quoted(work / 'cases-monitor.log'), 'log on',
                f'break exec ${STOP:04x}']
    outputs, errors, gc_files = [], [], []
    for i, (_, case) in enumerate(cases):
        source = case['source'].encode('ascii') + b'\0'
        if len(source) > 4096:
            parser.error(f'source for {case["name"]} exceeds the 4095-byte embedding buffer')
        source_file = work / f'{i:03d}-source.prg'
        source_file.write_bytes(bytes(word(labels['TEST_BUFFER'])) + source)
        output_file = work / f'{i:03d}-output.prg'
        error_file = work / f'{i:03d}-error.prg'
        gc_before = work / f'{i:03d}-gc-before.prg'
        gc_after = work / f'{i:03d}-gc-after.prg'
        output_file.unlink(missing_ok=True)
        error_file.unlink(missing_ok=True)
        gc_before.unlink(missing_ok=True)
        gc_after.unlink(missing_ok=True)
        outputs.append(output_file)
        errors.append(error_file)
        gc_files.append((gc_before, gc_after))
        stub = [0xA9, labels['TEST_BUFFER'] & 255, 0x85, labels['src'],
                0xA9, labels['TEST_BUFFER'] >> 8, 0x85, labels['src'] + 1,
                0xA9, 0, 0x8D, *word(labels['interactive']),
                0x20, *word(labels['run_source']),
                0xAD, *word(labels['error_code']), 0xD0, 7,
                0xA9, 0, 0x85, labels['outmode'],
                0x20, *word(labels['pr_write']),
                0x4C, *word(STOP)]
        commands.extend([
            'undump ' + quoted(snapshot),
            'save ' + quoted(gc_before) + f' 0 ${labels["gc_count"]:04x} ${labels["gc_count"]+1:04x}',
            f'f ${OUTPUT:04x} ${OUTPUT_END:04x} 00',
            'load ' + quoted(source_file) + ' 0',
            store(CAPTURE, capture_stub()),
            store(labels.get('rom_putchar', labels['putchar']), [0x4C, *word(CAPTURE)]),
            store(STUB, stub), 'r sp=$ff', f'g ${STUB:04x}',
            'save ' + quoted(gc_after) + f' 0 ${labels["gc_count"]:04x} ${labels["gc_count"]+1:04x}',
            'save ' + quoted(error_file) + f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
            'save ' + quoted(output_file) + f' 0 ${OUTPUT:04x} ${OUTPUT_END:04x}',
        ])
    commands.append('quit')
    script = work / 'cases.mon'
    script.write_text('\n'.join(commands) + '\n', encoding='ascii')
    started = time.monotonic()
    launch_error = None
    try:
        run_vice(options.vice, script, work / 'cases-vice.log', options.timeout, outputs)
    except Exception as error:
        launch_error = str(error)
    results = []
    for (suite, case), output, error_file, (gc_before, gc_after) in zip(cases, outputs, errors, gc_files):
        row = {'name': case['name'], 'suite': suite, 'passed': False}
        if not output.exists() or not error_file.exists():
            row['failure'] = launch_error or 'VICE did not reach this result checkpoint'
        else:
            error = error_file.read_bytes()[2]
            actual = output.read_bytes()[2:].rstrip(b'\0').decode('latin-1').replace('\r', '\n')
            row.update(actual=actual, error=error)
            if gc_before.exists() and gc_after.exists():
                before = int.from_bytes(gc_before.read_bytes()[2:4], 'little')
                after = int.from_bytes(gc_after.read_bytes()[2:4], 'little')
                row['garbage_collections'] = (after - before) & 65535
            if case.get('error'):
                row['passed'] = error != 0
            else:
                row['passed'] = error == 0 and actual == case['expect']
            if not row['passed']:
                row['failure'] = f'error={error}; expected {case.get("expect", "an error")!r}, got {actual!r}'
            elif case.get('require_gc') and row.get('garbage_collections', 0) == 0:
                row['passed'] = False
                row['failure'] = 'The stress case did not actually trigger garbage collection'
        results.append(row)
        print(('PASS ' if row['passed'] else 'FAIL ') + case['name'] +
              ('' if row['passed'] else ': ' + row['failure']), flush=True)
    passed = sum(row['passed'] for row in results)
    report = {'passed': passed, 'total': len(results),
              'program_sha256': program_digest,
              'suite_sha256': suite_digests,
              'case_selector': options.case,
              'engine': 'VICE x64sc / native 6510 / 16 MiB REU',
              'seconds': round(time.monotonic() - started, 3), 'tests': results}
    if options.json:
        options.json.parent.mkdir(parents=True, exist_ok=True)
        options.json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f'{passed}/{len(results)} passed under real VICE', flush=True)
    return 0 if passed == len(results) else 1


if __name__ == '__main__':
    sys.exit(main())
