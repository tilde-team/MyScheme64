"""Verify the PRG's BASIC SYS loader and full startup in native VICE.

Autostart PRG mode 1 injects the complete file and asks BASIC to RUN it.
The monitor observes the loader entry and first keyboard request; it never
jumps directly to native code or replaces any ROM input/output routine.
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
from vice_tests import quoted

ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT / 'build/myscheme.prg')
    parser.add_argument('--labels', type=Path, default=ROOT / 'build/myscheme.labels')
    parser.add_argument('--vice', type=Path,
                        default=ROOT.parent / 'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--work-dir', type=Path, default=ROOT / 'build/vice-loader')
    parser.add_argument('--json', type=Path, default=ROOT / 'build/vice-loader-results.json')
    parser.add_argument('--timeout', type=float, default=360)
    options = parser.parse_args()
    work = options.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    program_bytes = options.prg.read_bytes()
    digest = hashlib.sha256(program_bytes).hexdigest()
    labels = read_labels(options.labels)
    loaded_end = int.from_bytes(program_bytes[:2], 'little') + len(program_bytes) - 2
    wrapped = program_bytes[14:17] == b'MS2'
    if loaded_end != labels['program_end'] and not wrapped:
        parser.error('PRG and labels do not match; rebuild before checking the loader')
    frozen = work / ('program-' + digest[:16] + '.prg')
    frozen.write_bytes(program_bytes)
    frozen.with_suffix('.labels').write_text(
        '\n'.join(f'{name} = ${value:x}' for name, value in sorted(labels.items())) + '\n',
        encoding='ascii')
    for name in ('monitor.log', 'vice.log', 'entry-stack.prg', 'error.prg',
                 'screen.prg', 'screen.png'):
        (work / name).unlink(missing_ok=True)
    commands = [
        'logname ' + quoted(work / 'monitor.log'), 'log on',
        f'break exec ${labels["start"]:04x}',
        f'break exec ${labels["getchar"]:04x}',
        'g', 'r', 'm $0801 $0815',
        'save ' + quoted(work / 'entry-stack.prg') + ' 0 $0100 $01ff',
        # Retain both breakpoints: an unexpected second entry fails the check.
        'g', 'r',
        'save ' + quoted(work / 'error.prg') +
        f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
        'save ' + quoted(work / 'screen.prg') + ' 0 $0400 $07e7',
        'screenshot ' + quoted(work / 'screen.png') + ' 2', 'quit',
    ]
    if wrapped:
        # One entry executes the loader; its final jump enters the native
        # program at the same SYS address after decompression.
        offset = commands.index('save ' + quoted(work / 'error.prg') +
                                f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}')
        commands[offset:offset] = ['g', 'r']
    script = work / 'loader.mon'
    script.write_text('\n'.join(commands) + '\n', encoding='ascii')
    args = [str(options.vice.resolve()), '-default', '-console', '-warp',
            '-sounddev', 'dummy', '-reu', '-reusize', '16384',
            '-autostartprgmode', '1', '-autostart', str(frozen),
            '-initbreak', 'ready', '-logfile', str(work / 'vice.log'),
            '-moncommands', str(script), '-limitcycles', '2000000000']
    startup = None
    if os.name == 'nt':
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = subprocess.SW_HIDE
    started = time.monotonic()
    process = subprocess.Popen(args, cwd=ROOT, startupinfo=startup,
                               creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
    try:
        while process.poll() is None:
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                elapsed = time.monotonic() - started
                print(f'VICE BASIC loader running ({elapsed:.0f}s)', flush=True)
                if elapsed > options.timeout:
                    raise TimeoutError(f'VICE loader exceeded {options.timeout:g}s; see {work}')
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()

    monitor = (work / 'monitor.log').read_text(errors='replace')
    registers = []
    for match in re.finditer(r'^\.;([0-9a-fA-F]{4})\s+(.*)$', monitor, re.M):
        fields = match.group(2).split()
        registers.append({'pc': int(match.group(1), 16), 'sp': int(fields[3], 16),
                          'banking': int(fields[5], 16), 'cycles': int(fields[-1])})
    entry = next((r for r in registers if r['pc'] == labels['start']), None)
    keyboard = next((r for r in registers if r['pc'] == labels['getchar']), None)
    entry_count = len(re.findall(r'^#1 \(Stop on\s+exec ', monitor, re.M))
    keyboard_count = len(re.findall(r'^#2 \(Stop on\s+exec ', monitor, re.M))
    stack = (work / 'entry-stack.prg').read_bytes()[2:] if entry else b''
    sys_return = int.from_bytes(stack[entry['sp'] + 1:entry['sp'] + 3], 'little') if entry else None
    error = (work / 'error.prg').read_bytes()[2] if (work / 'error.prg').exists() else None
    screen = (work / 'screen.prg').read_bytes()[2:] if (work / 'screen.prg').exists() else b''
    screen_text = ''.join(chr((c & 63) + 64) if (c & 63) < 32 else chr(c & 127)
                          for c in screen)
    checks = {
        'loader_native_entry_via_BASIC_SYS': entry_count == (2 if wrapped else 1) and sys_return == 0xE146,
        'full_boot_reaches_first_keyboard_request': keyboard_count == 1 and keyboard is not None,
        'ROM_banking_on_entry': entry is not None and entry['banking'] == 0x37,
        'runtime_banking_on_first_input': keyboard is not None and keyboard['banking'] == 0x35,
        'no_native_error': error == 0,
        'ROM_banner_and_prompt': 'MYSCHEME64' in screen_text.upper() and '>' in screen_text,
        'screenshot_saved': (work / 'screen.png').exists(),
    }
    report = {'program_sha256': digest,
              'engine': 'VICE x64sc / actual BASIC autostart PRG mode 1 / 16 MiB REU',
              'passed': int(process.returncode == 0 and all(checks.values())), 'total': 1,
              'checks': checks, 'exit_code': process.returncode,
              'seconds': round(time.monotonic() - started, 3),
              'observed_entry_count': entry_count, 'observed_keyboard_count': keyboard_count,
              'entry': entry, 'first_input': keyboard, 'basic_sys_return_address': sys_return,
              'error_code': error, 'screen_text': screen_text, 'work_directory': str(work)}
    if entry and keyboard:
        report['native_boot_cycles'] = keyboard['cycles'] - entry['cycles']
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print('\n'.join(screen_text[i:i + 40].rstrip() for i in range(0, len(screen_text), 40)))
    for name, passed in checks.items():
        print(('PASS ' if passed else 'FAIL ') + name)
    print(f'Program SHA-256: {digest}')
    print(f'Report: {options.json.resolve()}')
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    sys.exit(main())
