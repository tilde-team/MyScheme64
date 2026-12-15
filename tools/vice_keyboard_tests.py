"""Check interactive PETSCII input through VICE's real C64 ROM line editor.

The ten-byte KERNAL keyboard buffer supplies the same PETSCII bytes as the
physical keyboard. Input, editing, Scheme evaluation, and initial display
use unmodified ROM I/O. Only a second serialization of the completed value
captures logical ASCII output, after the interactive submission has returned.
An embedding-source case verifies that the keyboard conversion stays local
to the REPL and does not rewrite source-file bytes.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import time

from build_labels import read_labels
from vice_tests import ROOT, initialize, quoted, run_vice, store, word

STUB = 0xCF00
STOP = 0xCF50
CAPTURE = 0xCF80
OUTPUT = 0xF000
OUTPUT_END = 0xF3FF

CASES = (
    ('shift-star-quasiquote-list', b'\xc0(1 2)\r', b'`(1 2)\0', '(1 2)'),
    ('shift-star-quasiquote-unquote', b'\xc0(1 ,2)\r', b'`(1 ,2)\0', '(1 2)'),
    ('nested-shift-star-quasiquote', b'\xc0(\xc0(1))\r', b'`(`(1))\0', '((quasiquote (1)))'),
    ('shift-star-in-string', b'"\xc0"\r', b'"`"\0', '"`"'),
    ('shift-star-character-literal', b'#\\\xc0\r', b'#\\`\0', '#\\`'),
    ('left-arrow-is-underscore', b"'\x5f\r", b"'_\0", '_'),
    ('commodore-at-is-underscore', b"'\xa4\r", b"'_\0", '_'),
    ('commodore-at-in-string', b'"\xa4"\r', b'"_"\0', '"_"'),
    ('commodore-at-character-literal', b'#\\\xa4\r', b'#\\_\0', '#\\_'),
    ('rom-alias-of-commodore-at', b"'\xe4\r", b"'_\0", '_'),
    ('unshifted-letter-case', b'"A"\r', b'"a"\0', '"a"'),
    ('shifted-letter-case', b'"\xc1"\r', b'"A"\0', '"A"'),
    ('delete-before-return', b'\xc01\x142\r', b'`2\0', '2'),
    ('rom-alias-of-ascii-grave', b'\x60(3)\r', b'`(3)\0', '(3)'),
)
RAW_SOURCES = (
    ('source-backquote-graphics-byte-is-preserved',
     b'(char->integer (string-ref "\xc0" 0))\0', '192'),
    ('source-underscore-graphics-byte-is-preserved',
     b'(char->integer (string-ref "\xa4" 0))\0', '164'),
)
CONSOLE_SOURCE = (b'(begin (display "_") (newline) (write-char #\\_) '
                  b'(newline) (write \'_) (newline) 42)\0')


def output_capture() -> list[int]:
    temporary = CAPTURE + 32
    output_operand = CAPTURE + 8
    return [0x8D, *word(temporary), 0x98, 0x48, 0xAD, *word(temporary),
            0x8D, *word(OUTPUT), 0xEE, *word(output_operand + 1), 0xD0, 3,
            0xEE, *word(output_operand + 2), 0x68, 0xA8,
            0xAD, *word(temporary), 0x60]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT / 'build/myscheme.prg')
    parser.add_argument('--labels', type=Path, default=ROOT / 'build/myscheme.labels')
    parser.add_argument('--vice', type=Path,
                        default=ROOT.parent / 'GTK3VICE-3.10-win64/bin/x64sc.exe')
    parser.add_argument('--snapshot-from', type=Path)
    parser.add_argument('--work-dir', type=Path, default=ROOT / 'build/vice-keyboard')
    parser.add_argument('--json', type=Path, default=ROOT / 'build/keyboard-results.json')
    parser.add_argument('--timeout', type=float, default=300)
    options = parser.parse_args()
    labels_bytes = options.labels.read_bytes()
    labels = read_labels(options.labels)
    program = options.prg.read_bytes()
    digest = hashlib.sha256(program).hexdigest()
    work = options.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    frozen = work / 'input.prg'
    frozen.write_bytes(program)
    (work / 'input.labels').write_bytes(labels_bytes)
    if options.snapshot_from:
        snapshot = options.snapshot_from.resolve() / 'initialized.vsf'
        stamp = snapshot.with_suffix('.sha256')
        if not snapshot.exists() or not stamp.exists() or stamp.read_text().strip() != digest:
            parser.error('initialized snapshot is absent or differs from the requested PRG')
    else:
        init_work = work / 'initialization'
        init_work.mkdir(exist_ok=True)
        snapshot = initialize(options.vice, frozen, labels, init_work, options.timeout)
    run = work / ('run-' + str(time.time_ns()))
    run.mkdir()
    commands = ['logname ' + quoted(run / 'monitor.log'), 'log on']
    cases = []
    for index, (name, keys, expected_input, expected) in enumerate(CASES):
        assert 0 < len(keys) <= 10, 'KERNAL keyboard buffer overflow'
        directory = run / name
        directory.mkdir()
        commands.extend([
            'undump ' + quoted(snapshot), 'delete',
            f'f ${labels["INPUT_BUFFER"]:04x} ${labels["INPUT_BUFFER"] + 255:04x} 00',
            f'break exec ${labels["getchar"]:04x}', f'g ${labels["repl"]:04x}',
            'delete', store(0x0277, keys), store(0x00C6, [len(keys)]),
            f'break exec ${labels["repl"]:04x}', 'g', 'delete',
            'save ' + quoted(directory / 'input.prg') +
            f' 0 ${labels["INPUT_BUFFER"]:04x} ${labels["INPUT_BUFFER"] + len(expected_input) - 1:04x}',
            'save ' + quoted(directory / 'screen.prg') + ' 0 $0400 $07e7',
            'save ' + quoted(directory / 'error.prg') +
            f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}',
        ])
        if index == 0:
            commands.append('screenshot ' + quoted(directory / 'screen.png') + ' 2')
        cases.append(dict(name=name, directory=directory, keys=keys,
                          expected_input=expected_input, expected=expected))
        append_capture(commands, directory, labels)

    for name, source, expected in RAW_SOURCES:
        directory = run / name
        directory.mkdir()
        source_file = directory / 'source.prg'
        source_file.write_bytes(bytes(word(labels['INPUT_BUFFER'])) + source)
        commands.extend(['undump ' + quoted(snapshot), 'delete',
                         'load ' + quoted(source_file) + ' 0'])
        append_capture(commands, directory, labels, source=True)
        cases.append(dict(name=name, directory=directory,
                          expected_input=None, expected=expected))

    # Exercise the public display/write-char/write procedures with real ROM
    # output, then capture a separate serialization of their final value.
    directory = run / 'console-underscore-glyphs'
    directory.mkdir()
    source_file = directory / 'source.prg'
    source_file.write_bytes(bytes(word(labels['INPUT_BUFFER'])) + CONSOLE_SOURCE)
    stub = [0xA9, labels['INPUT_BUFFER'] & 255, 0x85, labels['src'],
            0xA9, labels['INPUT_BUFFER'] >> 8, 0x85, labels['src'] + 1,
            0xA9, 0, 0x8D, *word(labels['interactive']),
            0x20, *word(labels['run_source']), 0x4C, *word(STOP)]
    commands.extend(['undump ' + quoted(snapshot), 'delete',
                     'f $0400 $07e7 20', 'load ' + quoted(source_file) + ' 0',
                     store(STUB, stub), 'r sp=$ff',
                     f'break exec ${STOP:04x}', f'g ${STUB:04x}', 'delete',
                     'save ' + quoted(directory / 'screen.prg') + ' 0 $0400 $07e7',
                     'save ' + quoted(directory / 'error.prg') +
                     f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}'])
    append_capture(commands, directory, labels)
    cases.append(dict(name=directory.name, directory=directory,
                      expected_input=None, expected='42', console_underscores=3))

    directory = run / 'console-gateway-preserves-character-and-index-registers'
    directory.mkdir()
    saved = CAPTURE + 40
    stub = [0xA9, 95, 0xA2, 90, 0xA0, 165,
            0x20, *word(labels.get('rom_putchar', labels['putchar'])),
            0x8D, *word(saved), 0x8E, *word(saved + 1), 0x8C, *word(saved + 2),
            0x4C, *word(STOP)]
    commands.extend(['undump ' + quoted(snapshot), 'delete',
                     'f $0400 $07e7 20', store(STUB, stub), 'r sp=$ff',
                     f'break exec ${STOP:04x}', f'g ${STUB:04x}', 'delete',
                     'save ' + quoted(directory / 'output.prg') + f' 0 ${saved:04x} ${saved + 2:04x}',
                     'save ' + quoted(directory / 'screen.prg') + ' 0 $0400 $07e7',
                     'save ' + quoted(directory / 'error.prg') +
                     f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}'])
    cases.append(dict(name=directory.name, directory=directory,
                      expected_input=None, expected=[95, 90, 165],
                      registers=True, console_underscores=1))
    commands.append('quit')
    script = run / 'keyboard.mon'
    script.write_text('\n'.join(commands) + '\n', encoding='ascii')
    started = time.monotonic()
    failure = None
    try:
        exit_code = run_vice(options.vice, script, run / 'vice.log', options.timeout,
                             [case['directory'] / 'output.prg' for case in cases])
    except Exception as error:
        exit_code, failure = None, str(error)
    results = []
    for case in cases:
        row = dict(name=case['name'], passed=False, expected=case['expected'])
        try:
            directory = case['directory']
            output = (directory / 'output.prg').read_bytes()[2:]
            actual = list(output) if case.get('registers') else output.rstrip(b'\0').decode('latin1')
            error = (directory / 'error.prg').read_bytes()[2]
            checks = dict(native_evaluation_returned=exit_code == 0,
                          no_scheme_error=error == 0, value_matches=actual == case['expected'])
            if case['expected_input'] is not None:
                actual_input = (directory / 'input.prg').read_bytes()[2:]
                checks['keyboard_bytes_match'] = actual_input == case['expected_input']
                row.update(keyboard_petscii=list(case['keys']),
                           expected_input=list(case['expected_input']), actual_input=list(actual_input))
                if '_' in case['expected']:
                    screen = (directory / 'screen.prg').read_bytes()[2:]
                    screen_rows = [screen[i:i + 40] for i in range(0, len(screen), 40)]
                    result_row = next(r for r in reversed(screen_rows) if r.strip(b' '))
                    checks['underscore_result_uses_screen_code_100'] = (
                        result_row.count(100) == case['expected'].count('_') and 31 not in result_row)
                    row['result_screen_codes'] = list(result_row.rstrip(b' '))
            if 'console_underscores' in case:
                screen = (directory / 'screen.prg').read_bytes()[2:]
                checks['display_write_and_write_char_use_screen_code_100'] = (
                    screen.count(100) == case['console_underscores'] and 31 not in screen)
                row['underscore_screen_cells'] = screen.count(100)
            row.update(actual=actual, error=error, checks=checks,
                       passed=all(checks.values()))
        except Exception as error:
            row['failure'] = failure or str(error)
        results.append(row)
        print(('PASS ' if row['passed'] else 'FAIL ') + row['name'], flush=True)
    report = dict(program_sha256=digest, input_labels_sha256=hashlib.sha256(labels_bytes).hexdigest(),
                  engine='VICE x64sc / actual C64 ROM keyboard editor, native REPL and evaluation / 16 MiB REU',
                  capture_note='ROM I/O is unchanged during interactive input/evaluation; only completed values are serialized again to capture ASCII.',
                  passed=sum(row['passed'] for row in results), total=len(results), tests=results,
                  seconds=round(time.monotonic() - started, 3), work_directory=str(run))
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f'{report["passed"]}/{report["total"]} keyboard cases passed; {options.json}', flush=True)
    return 0 if report['passed'] == report['total'] else 1


def append_capture(commands, directory, labels, *, source=False):
    commands.extend([f'f ${OUTPUT:04x} ${OUTPUT_END:04x} 00',
                     store(CAPTURE, output_capture()),
                     store(labels.get('rom_putchar', labels['putchar']), [0x4C, *word(CAPTURE)])])
    stub = []
    if source:
        stub.extend([0xA9, labels['INPUT_BUFFER'] & 255, 0x85, labels['src'],
                     0xA9, labels['INPUT_BUFFER'] >> 8, 0x85, labels['src'] + 1,
                     0xA9, 0, 0x8D, *word(labels['interactive']),
                     0x20, *word(labels['run_source'])])
    stub.extend([0xAD, *word(labels['last_result']), 0x85, labels['val'],
                 0xAD, *word(labels['last_result'] + 1), 0x85, labels['val'] + 1,
                 0xA9, 0, 0x85, labels['outmode'],
                 0x20, *word(labels['pr_write']), 0x4C, *word(STOP)])
    commands.extend([store(STUB, stub), 'r sp=$ff', f'break exec ${STOP:04x}',
                     f'g ${STUB:04x}', 'delete',
                     'save ' + quoted(directory / 'output.prg') + f' 0 ${OUTPUT:04x} ${OUTPUT_END:04x}'])
    if source:
        commands.append('save ' + quoted(directory / 'error.prg') +
                        f' 0 ${labels["error_code"]:04x} ${labels["error_code"]:04x}')


if __name__ == '__main__':
    raise SystemExit(main())
