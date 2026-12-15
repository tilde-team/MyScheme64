#!/usr/bin/env python3
"""Check assembled heap counters and result allocation without bootstrapping Scheme.

Runs the native allocator, collector and statistics entries on py65 with
modeled REU DMA. Synthetic full heaps make automatic collection and the
exact16/unsigned16 boundaries practical to exercise directly.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import time

from build_labels import read_labels
from test_scheme import Machine

ROOT = Path(__file__).resolve().parents[1]
HEAP_START = 0xFC0000
TOTAL = 32767


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT / 'build/myscheme-native.prg')
    parser.add_argument('--labels', type=Path, default=ROOT / 'build/myscheme.labels')
    parser.add_argument('--json', type=Path, default=ROOT / 'build/heap-stats-results.json')
    options = parser.parse_args()
    program = options.prg.read_bytes()
    labels = read_labels(options.labels)
    records = []
    started = time.monotonic()

    def record(name, **details):
        records.append(dict(name=name, passed=True, **details))
        print('PASS', name, flush=True)

    def clear_roots(machine):
        machine.mem[0x20:0xC0] = [0] * 0xA0
        machine.mem[0x100:0x200] = [0] * 0x100
        for prefix in ('reader', 'printer', 'global', 'control', 'ports'):
            begin, end = labels[prefix + '_roots_begin'], labels[prefix + '_roots_end']
            machine.mem[begin:end] = [0] * (end - begin)
        for name, length in (('INTERN_BUCKETS', 0x200), ('RD_LABEL_TABLE', 0x100)):
            begin = labels[name]
            machine.mem[begin:begin + length] = [0] * length
        machine.set_word(labels['vsp'], labels['STACK_BASE'])
        machine.set_word(labels['args'], labels['nil_value'])

    # Exercise the real initializer once; later cases clone that low-level
    # state rather than running the large Scheme bootstrap.
    template = Machine(program, labels)
    template.call('heap_init')
    template.set_word(labels['free_count'], 123)
    template.set_word(labels['gc_count'], 456)
    init_steps = template.call('runtime_init', 50_000_000)
    template.call('heap_flush')
    assert template.word(labels['free_count']) == TOTAL
    assert template.word(labels['gc_count']) == 0
    assert template.word(labels['free_head']) == 2
    for handle in range(2, 65536, 2):
        at = HEAP_START + 4 * handle
        following = (handle + 2) & 65535
        expected = bytes((0, 0, following & 255, following >> 8, 0, 0, 0, 0))
        assert template.reu[at:at + 8] == expected, f'bad free cell ${handle:04x}'
    record('runtime-init-resets-counters-and-free-list', instructions=init_steps)
    clear_roots(template)
    initial_state = {
        'memory': template.mem[:],
        'reu': bytes(template.reu),
        'registers': {name: getattr(template.cpu, name) for name in ('a', 'x', 'y', 'p', 'sp')},
    }

    def fresh():
        return Machine(program, labels, initial_state)

    def cell(machine, handle):
        if handle & 1:
            return bytes(machine.mem[handle:handle + 8])
        at = HEAP_START + 4 * handle
        return bytes(machine.reu[at:at + 8])

    def number(machine, handle):
        data = cell(machine, handle)
        if data[0] == labels['T_INT']:
            return int.from_bytes(data[2:4], 'little', signed=True), 'exact'
        assert data[0] == labels['T_FLOAT'], f'not a number: {data.hex()}'
        exponent, high, middle, low, tail = data[2:7]
        if exponent == 0:
            return 0.0, 'inexact'
        significand = ((high & 127) | 128) << 24 | middle << 16 | low << 8 | tail
        return (-1 if high & 128 else 1) * significand * 2.0 ** (exponent - 160), 'inexact'

    def call_number(machine, entry):
        machine.call(entry, 20_000_000)
        machine.call('heap_flush')
        return number(machine, machine.word(labels['val']))

    def call_snapshot(machine, entry='prim_heap_snapshot', length=4):
        machine.call(entry, 20_000_000)
        machine.call('heap_flush')
        current = machine.word(labels['val'])
        values = []
        seen = set()
        while current != labels['nil_value']:
            assert current not in seen, 'snapshot list is cyclic'
            seen.add(current)
            pair = cell(machine, current)
            assert pair[0] == labels['T_PAIR'], 'snapshot list is improper'
            values.append(number(machine, int.from_bytes(pair[2:4], 'little')))
            current = int.from_bytes(pair[4:6], 'little')
        assert len(values) == length
        return values

    def call_profile(machine):
        # Each scan must read every heap page exactly once, independently
        # of result construction and ordinary heap-cache DMA afterwards.
        pages = []
        original_dma = machine.reu_dma

        def tracked_dma():
            if (machine.mem[0xDF01] & 3 == 1 and
                    machine.word(0xDF02) == 0xC800):
                assert machine.word(0xDF07) == 256
                pages.append(machine.word(0xDF04) | machine.mem[0xDF06] << 16)
            original_dma()

        machine.reu_dma = tracked_dma
        try:
            result = call_snapshot(machine, 'prim_heap_profile', 40)
        finally:
            machine.reu_dma = original_dma
        assert pages == list(range(HEAP_START, 0x1000000, 256))
        assert all(kind == 'exact' for _, kind in result[:3] + result[4:])
        values = [value for value, _ in result]
        total, used, available, _ = values[:4]
        bins = values[4:]
        assert len(bins) == 36
        assert sum(bins) == total == TOTAL
        assert bins[0] == available
        assert sum(bins[1:]) == used
        return values

    def fill_heap(machine, free_cells):
        # Set cells to scalar integers so the collector need not trace a
        # giant graph. Conservative stack/register roots may keep a few.
        boundary = TOTAL - free_cells
        for index in range(boundary):
            machine.reu[HEAP_START + 8 * (index + 1)] = labels['T_INT']
        machine.call('heap_init')
        machine.set_word(labels['free_head'], 2 * (boundary + 1) if free_cells else 0)
        machine.set_word(labels['free_count'], free_cells)

    def check_live_accounting(machine):
        machine.call('heap_flush')
        used = sum(machine.reu[HEAP_START + 8 * index] != 0 for index in range(1, TOTAL + 1))
        assert used + machine.word(labels['free_count']) == TOTAL

    machine = fresh()
    for index in range(257):
        machine.cpu.a = labels['T_INT']
        machine.call('alloc_cell')
        assert machine.word(labels['val']) == 2 * (index + 1)
        assert machine.word(labels['free_count']) == TOTAL - index - 1
    assert machine.word(labels['free_head']) == 516
    assert machine.word(labels['gc_count']) == 0
    check_live_accounting(machine)
    record('allocator-decrements-current-count-across-byte-borrow', allocated=257)

    for entry, expected in (
        ('prim_heap_total_cells', TOTAL),
        ('prim_heap_free_cells', TOTAL),
        ('prim_heap_used_cells', 0),
    ):
        machine = fresh()
        assert call_number(machine, entry) == (expected, 'exact')
        assert machine.word(labels['free_count']) == TOTAL - 1
        assert machine.word(labels['gc_count']) == 0
    record('empty-heap-statistics-sample-before-one-result-allocation')

    for counter in (0, 32767, 32768, 65535):
        machine = fresh()
        machine.set_word(labels['gc_count'], counter)
        assert call_number(machine, 'prim_gc_count') == (
            counter, 'exact' if counter <= 32767 else 'inexact')
        assert machine.word(labels['gc_count']) == counter
        assert machine.word(labels['free_count']) == TOTAL - 1
    record('collection-count-preserves-unsigned-boundaries', values=[0, 32767, 32768, 65535])

    machine = fresh()
    machine.set_word(labels['gc_count'], 65535)
    values = call_snapshot(machine)
    assert values == [(TOTAL, 'exact'), (0, 'exact'), (TOTAL, 'exact'), (65535, 'inexact')]
    assert machine.word(labels['free_count']) == TOTAL - 8
    assert machine.word(labels['gc_count']) == 65535
    record('snapshot-is-coherent-and-does-not-force-collection')

    machine = fresh()
    # The bootstrap source reader and intern buckets must not be damaged
    # when a Scheme program requests a profile during (include ...).
    guard_start, guard_end = 0xC900, 0xCC00
    guard = [(index * 73 + 29) & 255 for index in range(guard_end - guard_start)]
    machine.mem[guard_start:guard_end] = guard
    values = call_profile(machine)
    assert values == [TOTAL, 0, TOTAL, 0, TOTAL] + [0] * 35
    assert machine.word(labels['free_count']) == TOTAL - 80
    assert machine.word(labels['gc_count']) == 0
    assert machine.mem[guard_start:guard_end] == guard
    record('profile-counts-free-heap-and-preserves-source-reader-and-intern-storage',
           bulk_page_fetches=1024, returned_values=40, result_cells=80)

    machine = fresh()
    for _ in range(257):
        machine.cpu.a = labels['T_INT']
        machine.call('alloc_cell')
    # Deliberately leave dirty cache lines unflushed. The profile must see
    # their latest tags, including the carry between 255 and 256 objects.
    values = call_profile(machine)
    assert values[:4] == [TOTAL, 257, TOTAL - 257, 0]
    assert values[4:] == [TOTAL - 257, 0, 257] + [0] * 33
    check_live_accounting(machine)
    record('profile-flushes-dirty-cached-tags-and-counts-across-byte-carry', allocated=257)

    machine = fresh()
    expected = [0] + list(range(1, 35)) + [257]
    used = sum(expected)
    fill_heap(machine, TOTAL - used)
    index = 1
    for tag, count in enumerate(expected[1:], 1):
        stored_tag = tag if tag < 35 else 255
        for _ in range(count):
            machine.reu[HEAP_START + 8 * index] = stored_tag
            index += 1
    expected[0] = TOTAL - used
    values = call_profile(machine)
    assert values[:4] == [TOTAL, used, TOTAL - used, 0]
    assert values[4:] == expected
    check_live_accounting(machine)
    record('profile-categorizes-every-tag-and-unknown-tags', bins=36, allocated=used)

    for entry, expected in (('prim_heap_free_cells', 0), ('prim_heap_used_cells', TOTAL)):
        machine = fresh()
        fill_heap(machine, 0)
        assert call_number(machine, entry) == (expected, 'exact')
        assert machine.word(labels['gc_count']) == 1
        assert machine.word(labels['free_count']) > 32000
        check_live_accounting(machine)
    record('full-heap-statistics-preserve-pre-collection-values')

    for available in (0, 1):
        machine = fresh()
        fill_heap(machine, available)
        machine.set_word(labels['gc_count'], 17)
        values = call_snapshot(machine)
        assert values == [
            (TOTAL, 'exact'), (TOTAL - available, 'exact'),
            (available, 'exact'), (17, 'exact'),
        ], values
        assert machine.word(labels['gc_count']) == 18
        assert machine.word(labels['free_count']) > 32000
        check_live_accounting(machine)
    record('snapshot-survives-automatic-collection-during-result-construction')

    for available in (0, 1):
        machine = fresh()
        fill_heap(machine, available)
        machine.set_word(labels['gc_count'], 17)
        values = call_profile(machine)
        assert values[:4] == [TOTAL, TOTAL - available, available, 17]
        assert values[4:] == [available, 0, TOTAL - available] + [0] * 33
        assert machine.word(labels['gc_count']) == 18
        assert machine.word(labels['free_count']) > 32000
        check_live_accounting(machine)
    record('profile-keeps-frozen-counts-and-entire-result-rooted-through-automatic-collection')

    machine = fresh()
    machine.set_word(labels['gc_count'], 65534)
    machine.call('collect_garbage', 20_000_000)
    assert machine.word(labels['gc_count']) == 65535
    machine.call('collect_garbage', 20_000_000)
    assert machine.word(labels['gc_count']) == 65535
    check_live_accounting(machine)
    record('collection-count-saturates-at-65535')

    machine = fresh()
    machine.call('prim_gc', 20_000_000)
    machine.call('heap_flush')
    free = machine.word(labels['free_count'])
    assert number(machine, machine.word(labels['val'])) == (free + 1, 'exact')
    assert machine.word(labels['gc_count']) == 1
    check_live_accounting(machine)
    record('gc-result-measures-free-cells-before-its-result-allocation')

    report = dict(
        program_sha256=hashlib.sha256(program).hexdigest(),
        engine='py65 NMOS 6502 / assembled heap runtime / modeled 16 MiB REU DMA',
        passed=len(records), total=len(records), seconds=round(time.monotonic() - started, 3),
        tests=records,
    )
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({name: report[name] for name in ('passed', 'total', 'seconds')}), flush=True)


if __name__ == '__main__':
    main()
