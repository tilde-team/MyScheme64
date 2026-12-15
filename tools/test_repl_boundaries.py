"""Execute native REPL buffer boundaries without bootstrapping Scheme."""
from pathlib import Path
import argparse
import hashlib
import json

from test_scheme import Machine, read_labels

root = Path(__file__).resolve().parents[1]
build = root / 'build'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--prg', type=Path, default=build / 'myscheme.prg')
parser.add_argument('--labels', type=Path, default=build / 'myscheme.labels')
parser.add_argument('--json', type=Path, default=build / 'repl-boundary-results.json')
options = parser.parse_args()
program = options.prg.read_bytes()
labels = read_labels(options.labels)
results = []


def exercise(name, entry, pointer, stop, expected_pointer, *, depth=0, byte=None):
    machine = Machine(program, labels)
    machine.set_word(labels['src'], pointer)
    machine.mem[labels['input_depth']] = depth
    machine.mem[labels['putchar']] = 0x60  # Isolate editing from ROM output.
    machine.mem[0xC7FF] = 0xCC
    sentinel = bytes((i ^ 0xA5) & 255 for i in range(256))
    machine.mem[0xC800:0xC900] = sentinel
    machine.cpu.a = ord('a')
    machine.cpu.pc = labels[entry]
    for _ in range(2000):
        if machine.cpu.pc == labels[stop]:
            break
        machine.cpu.step()
    else:
        raise AssertionError(f'{name}: did not reach {stop}')
    assert machine.word(labels['src']) == expected_pointer, name
    assert bytes(machine.mem[0xC800:0xC900]) == sentinel, name + ': cache overwritten'
    if byte is not None:
        assert machine.mem[pointer] == byte, name + ': wrong input byte'
    if stop == 'repl_too_long':
        assert machine.cpu.sp == 0xFE, name + ': rejection lost pending character'
        assert machine.mem[0xC7FF] == 0xCC, name + ': terminator reservation overwritten'
    results.append(dict(name=name, passed=True))
    print('PASS', name)


exercise('character-before-last-page', 'repl_store', 0xC6FF, 'repl_read', 0xC700,
         byte=ord('a'))
exercise('last-payload-character', 'repl_store', 0xC7FE, 'repl_read', 0xC7FF,
         byte=ord('a'))
exercise('reject-character-in-terminator-slot', 'repl_store', 0xC7FF,
         'repl_too_long', 0xC7FF)
exercise('reject-character-at-cache', 'repl_store', 0xC800,
         'repl_too_long', 0xC800)
exercise('last-continuation-newline', 'repl_line', 0xC7FE,
         'repl_continue', 0xC7FF, depth=1, byte=10)
exercise('reject-continuation-in-terminator-slot', 'repl_line', 0xC7FF,
         'repl_too_long', 0xC7FF, depth=1)
exercise('full-submission-terminator', 'repl_line', 0xC7FF,
         'run_source', labels['INPUT_BUFFER'], byte=0)

report = dict(program_sha256=hashlib.sha256(program).hexdigest(),
              engine='py65 NMOS 6502 / assembled REPL editor / ROM output bypassed',
              passed=len(results), total=len(results), tests=results)
options.json.parent.mkdir(parents=True, exist_ok=True)
options.json.write_text(
    json.dumps(report, indent=2) + '\n', encoding='utf-8')
