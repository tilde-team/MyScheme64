#!/usr/bin/env python3
"""Exercise the assembled multi-page REU cache, including eviction and flags."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import random

from test_scheme import Machine, read_labels


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, required=True)
    parser.add_argument('--labels', type=Path, required=True)
    parser.add_argument('--json', type=Path, required=True)
    options = parser.parse_args()
    program = options.prg.read_bytes()
    labels = read_labels(options.labels)
    machine = Machine(program, labels)
    records = []
    pages = labels['HEAP_CACHE_PAGES']
    assert pages == 8
    assert labels['heap_cache'] == 0xb800
    random_source = random.Random(0x651016)

    def record(name, **details):
        item = dict(name=name, passed=True, **details)
        records.append(item)
        print(json.dumps(item), flush=True)

    def address(handle, offset):
        return 0xfc0000 + handle * 4 + offset

    def access(handle, offset, value=None):
        machine.set_word(labels['val'], handle)
        original_zp = machine.mem[0x20:0xc0].copy()
        a = random_source.randrange(256) if value is None else value
        x = random_source.randrange(256)
        # The interpreter keeps decimal mode disabled. All other arithmetic
        # flags, including caller carry/overflow, must retain LDA/STA semantics.
        p = random_source.choice((0x24, 0x25, 0x64, 0x65, 0xa4, 0xa5, 0xe4, 0xe5))
        machine.cpu.a, machine.cpu.x, machine.cpu.y, machine.cpu.p = a, x, offset, p
        machine.call('heap_read_val' if value is None else 'heap_write_val', 10_000)
        assert machine.cpu.x == x and machine.cpu.y == offset, 'X/Y changed'
        assert machine.mem[0x20:0xc0] == original_zp, 'public zero page changed'
        if value is None:
            expected_flags = (p & 0x4d) | (0x80 if machine.cpu.a & 128 else 0) | (2 if machine.cpu.a == 0 else 0)
            assert machine.cpu.p & 0xcf == expected_flags, 'LDA flags changed'
        else:
            assert machine.cpu.a == value, 'STA changed A'
            assert machine.cpu.p & 0xcf == p & 0xcf, 'STA flags changed'
        return machine.cpu.a

    machine.call('heap_init')
    assert machine.mem[labels['heap_valid']:labels['heap_valid'] + pages] == [0] * pages
    assert machine.mem[labels['heap_dirty']:labels['heap_dirty'] + pages] == [0] * pages
    record('initialize-all-eight-cache-lines')

    handles = [2 + 64 * slot for slot in range(pages)]
    for slot, handle in enumerate(handles):
        machine.reu[address(handle, 2)] = 40 + slot
    before = machine.reu_transfers
    for _ in range(200):
        for slot, handle in enumerate(handles):
            assert access(handle, 2) == 40 + slot
    transfers = machine.reu_transfers - before
    assert transfers == pages, f'working set required {transfers} DMA transfers'
    record('eight-page-working-set-stays-resident', accesses=1600, dma_transfers=transfers)

    for slot, handle in enumerate(handles):
        access(handle, 2, 180 + slot)
        assert machine.reu[address(handle, 2)] == 40 + slot, 'premature writeback'
    original_x = machine.cpu.x
    machine.call('heap_flush', 10_000)
    assert machine.cpu.x == original_x, 'flush changed X'
    for slot, handle in enumerate(handles):
        assert machine.reu[address(handle, 2)] == 180 + slot
    assert machine.mem[labels['heap_dirty']:labels['heap_dirty'] + pages] == [0] * pages
    record('flush-writes-all-eight-dirty-lines')

    for first, second in ((2, 514), (2, 0x8002), (0x3ffe, 0xbffe)):
        access(first, 7, 91)
        access(second, 7, 173)
        assert access(first, 7) == 91
        assert access(second, 7) == 173
        machine.call('heap_flush', 10_000)
        assert machine.reu[address(first, 7)] == 91
        assert machine.reu[address(second, 7)] == 173
    record('collisions-write-back-and-check-full-tags')

    access(0xfffe, 7, 255)
    assert access(0xfffe, 7) == 255
    machine.call('heap_flush', 10_000)
    assert machine.reu[0xffffff] == 255
    record('last-byte-of-sixteen-megabyte-REU')

    machine.call('heap_init')
    before = machine.reu_transfers
    machine.mem[0xc003] = 0
    assert access(0xc001, 2) == 0
    access(0xc001, 2, 128)
    assert access(0xc001, 2) == 128
    machine.mem[5] = 99
    assert access(0, 5) == 99
    access(0, 5, 77)
    assert machine.mem[5] == 77
    assert machine.reu_transfers == before
    assert machine.mem[labels['heap_dirty']:labels['heap_dirty'] + pages] == [0] * pages
    record('static-and-null-addresses-bypass-REU-cache')

    expected = {}
    reference_heap = bytearray(machine.reu[0xfc0000:])
    all_handles = [2 * random_source.randrange(1, 32768) for _ in range(400)]
    for _ in range(6000):
        handle = random_source.choice(all_handles)
        offset = random_source.randrange(8)
        at = address(handle, offset)
        if random_source.randrange(3):
            value = random_source.randrange(256)
            access(handle, offset, value)
            expected[at] = value
            reference_heap[at - 0xfc0000] = value
        else:
            # A selected page may be dirty; the reference tracks individual
            # byte writes rather than relying on the backing REU copy.
            assert access(handle, offset) == reference_heap[at - 0xfc0000]
    machine.call('heap_flush', 10_000)
    for at, value in expected.items():
        assert machine.reu[at] == value
    assert machine.reu[0xfc0000:] == reference_heap, 'unwritten REU heap bytes changed'
    record('randomized-read-write-eviction-and-register-semantics', accesses=6000,
           written_bytes=len(expected))

    report = dict(program_sha256=hashlib.sha256(program).hexdigest(),
                  engine='py65 NMOS6502 / actual assembled cache / modeled 16 MiB REU DMA',
                  passed=len(records), total=len(records), tests=records)
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n')


if __name__ == '__main__':
    main()
