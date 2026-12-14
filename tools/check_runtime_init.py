"""Verify the assembled bulk-DMA free-list initializer byte for byte."""
from pathlib import Path
import argparse
import hashlib
import json
from test_scheme import Machine
from build_labels import read_labels

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prg', type=Path, default=ROOT / 'build/myscheme-native.prg')
    parser.add_argument('--labels', type=Path, default=ROOT / 'build/myscheme.labels')
    parser.add_argument('--json', type=Path, default=ROOT / 'build/runtime-init-results.json')
    options = parser.parse_args()
    program = options.prg.read_bytes()
    labels = read_labels(options.labels)
    machine = Machine(program, labels)
    heap_start = 0xFC0000
    machine.reu[heap_start:] = bytes([0xA5]) * 0x40000
    guards = {0xFBFFF8: b'PREHEAP!', 0xF90000: b'LOOKUP!!', 0: b'PUBLIC!!'}
    for address, value in guards.items():
        machine.reu[address:address + len(value)] = value
    machine.mem[0xC900:0xCC00] = [0xA5] * 0x300

    # Leave a dirty cached first free cell before resetting the heap. A
    # direct DMA initializer must discard this stale page, including its tag.
    machine.call('heap_init')
    machine.set_word(labels['rt_work'], 2)
    machine.cpu.y = 0
    machine.call('heap_read_rt_work')
    machine.cpu.a = 99
    machine.cpu.y = 0
    machine.call('heap_write_rt_work')
    transfer_start = machine.reu_transfers
    cycle_start = machine.cpu.processorCycles
    steps = machine.call('runtime_init', 5_000_000)
    transfers = machine.reu_transfers - transfer_start
    cycles = machine.cpu.processorCycles - cycle_start

    expected = bytearray(0x40000)
    for handle in range(2, 65536, 2):
        following = (handle + 2) & 65535
        offset = handle * 4 + 2
        expected[offset:offset + 2] = following.to_bytes(2, 'little')
    checks = {
        'all_256_KiB_match_free_cell_layout': machine.reu[heap_start:] == expected,
        'handle_zero_reservation_is_zero': machine.reu[heap_start:heap_start + 8] == bytes(8),
        'head_is_handle_two': machine.word(labels['free_head']) == 2,
        'intern_head_is_static_nil': machine.word(labels['intern_head']) == labels['nil_value'],
        'symbol_buckets_are_zero': machine.mem[0xCA00:0xCC00] == [0] * 512,
        'only_1024_page_transfers': transfers == 1024,
        'other_REU_regions_preserved': all(
            machine.reu[address:address + len(value)] == value
            for address, value in guards.items()),
    }
    machine.set_word(labels['rt_work'], 2)
    machine.cpu.y = 0
    machine.call('heap_read_rt_work')
    checks['stale_cached_heap_page_discarded'] = machine.cpu.a == 0
    allocated = []
    for _ in range(3):
        machine.cpu.a = labels['T_INT']
        machine.call('alloc_cell')
        allocated.append(machine.word(labels['val']))
    checks['allocator_consumes_new_free_list'] = (
        allocated == [2, 4, 6] and machine.word(labels['free_head']) == 8)
    report = dict(
        program_sha256=hashlib.sha256(program).hexdigest(),
        engine='py65 NMOS 6502 / assembled runtime initializer / modeled 16 MiB REU',
        passed=sum(checks.values()), total=len(checks), checks=checks,
        instructions=steps, cpu_cycles_excluding_DMA=cycles,
        REU_transfers=transfers, REU_bytes_written=0x40000)
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    for name, passed in checks.items():
        print(('PASS ' if passed else 'FAIL ') + name, flush=True)
    print(json.dumps({name: report[name] for name in
                      ('passed', 'total', 'instructions', 'cpu_cycles_excluding_DMA', 'REU_transfers')}))
    return int(report['passed'] != report['total'])


if __name__ == '__main__':
    raise SystemExit(main())
