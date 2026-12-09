#!/usr/bin/env python3
"""Exercise the assembled REU mark/sweep collector on explicit object graphs."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import time

from test_scheme import Machine, read_labels


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, required=True)
    parser.add_argument('--labels', type=Path, required=True)
    parser.add_argument('--json', type=Path, required=True)
    options = parser.parse_args()
    program = options.prg.read_bytes()
    labels = read_labels(options.labels)
    records = []

    def exercise(name, cells, root):
        started = time.monotonic()
        machine = Machine(program, labels)
        machine.mem[0x20:0xc0] = [0] * 0xa0
        machine.mem[0x100:0x200] = [0] * 0x100
        for prefix in ('reader', 'printer', 'global', 'control', 'ports'):
            begin, end = labels[prefix + '_roots_begin'], labels[prefix + '_roots_end']
            machine.mem[begin:end] = [0] * (end - begin)
        for name_, length in (('INTERN_BUCKETS', 0x200), ('RD_LABEL_TABLE', 0x100)):
            begin = labels[name_]
            machine.mem[begin:begin + length] = [0] * length
        machine.mem[labels['heap_valid']] = 0
        machine.mem[labels['heap_dirty']] = 0
        machine.set_word(labels['vsp'], labels['STACK_BASE'])
        machine.set_word(labels['val'], root)
        machine.set_word(labels['gc_count'], 0)

        def location(handle):
            return 0xfc0000 + handle * 4

        for handle, tag, fields in cells:
            address = location(handle)
            machine.reu[address] = tag
            for index, field in enumerate(fields):
                at = address + 2 + index * 2
                machine.reu[at:at + 2] = field.to_bytes(2, 'little')
        # A live, unrooted cell must be reclaimed by the same sweep.
        machine.reu[location(0xfffe)] = labels['T_INT']
        registers = machine.mem[0x20:0x50].copy()
        instructions = machine.call('collect_garbage', 15_000_000)
        machine.call('heap_flush', 10_000)

        def validate():
            assert machine.mem[0x20:0x50] == registers, 'public registers changed'
            assert machine.word(labels['gc_queue_offset']) == 0, 'worklist not empty'
            assert machine.word(labels['gc_marked_count']) == len(cells), 'wrong mark count'
            assert machine.word(labels['free_count']) == 32767 - len(cells), 'wrong free count'
            assert machine.reu[location(0xfffe)] == 0, 'unreachable cell survived'
            for handle, tag, _ in cells:
                assert machine.reu[location(handle)] == tag, 'reachable cell reclaimed'
                assert machine.reu[location(handle) + 1] == 0, 'mark not cleared'

        validate()
        repeat = machine.call('collect_garbage', 15_000_000)
        machine.call('heap_flush', 10_000)
        validate()
        assert machine.word(labels['gc_count']) == 2
        record = dict(name=name, passed=True, reachable_cells=len(cells),
                      marked_cells=machine.word(labels['gc_marked_count']),
                      free_cells=machine.word(labels['free_count']),
                      instructions=instructions, repeat_instructions=repeat,
                      seconds=round(time.monotonic() - started, 3))
        records.append(record)
        print(json.dumps(record), flush=True)

    pair, closure, integer = (labels[x] for x in ('T_PAIR', 'T_CLOSURE', 'T_INT'))
    exercise('deep-chain', [(2 * (i + 1), pair, (0, 2 * (i + 2) if i < 4095 else 0))
                            for i in range(4096)], 2)
    comb = []
    for i in range(1024):
        first = 2 * (1025 + 2 * i)
        comb.append((2 * (i + 1), closure,
                     (2 * (i + 2) if i < 1023 else 0, first, first + 2)))
        comb.extend(((first, integer, (0,)), (first + 2, integer, (0,))))
    exercise('branching-frontier', comb, 2)
    exercise('cyclic-shared-graph', [(2, pair, (4, 4)), (4, closure, (2, 4, 2))], 2)
    report = dict(program_sha256=hashlib.sha256(program).hexdigest(),
                  engine='py65 NMOS 6502 / assembled collector / modeled 16 MiB REU DMA',
                  passed=len(records), total=3, tests=records)
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
