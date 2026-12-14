#!/usr/bin/env python3
"""Check exact root-binding indexing, scope fallback, aliases and GC reuse."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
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
    nil = labels['nil_value']
    true = labels['true_value']
    false = labels['false_value']
    machine.mem[0x20:0xc0] = [0] * 0xa0
    machine.set_word(labels['vsp'], labels['STACK_BASE'])
    machine.call('runtime_init', 3_000_000)
    machine.call('lookup_cache_init')

    def record(name, **details):
        item = dict(name=name, passed=True, **details)
        records.append(item)
        print(json.dumps(item), flush=True)

    def allocate(tag):
        machine.cpu.a = labels[tag]
        machine.call('alloc_cell')
        return machine.word(labels['val'])

    def field(handle, offset, value=None):
        machine.set_word(labels['val'], handle)
        if value is None:
            result = 0
            for byte in (1, 0):
                machine.cpu.y = offset + byte
                machine.call('heap_read_val')
                result = result * 256 + machine.cpu.a
            return result
        for byte in (0, 1):
            machine.cpu.y = offset + byte
            machine.cpu.a = value >> (8 * byte) & 255
            machine.call('heap_write_val')

    def environment(parent):
        handle = allocate('T_ENV')
        field(handle, 2, nil)
        field(handle, 4, parent)
        return handle

    def symbol():
        # Noninterned symbols are deliberately included: positive root
        # bindings must retain them without assistance from intern buckets.
        handle = allocate('T_SYMBOL')
        field(handle, 2, nil)
        return handle

    root = environment(nil)
    machine.set_word(labels['env'], root)
    machine.set_word(labels['global_env'], root)
    machine.reu[0xf60000:0xf70000] = b'\xa5' * 65536
    machine.call('bootstrap_index_init')
    assert not any(machine.reu[0xf60000:0xf70000])
    assert machine.word(labels['bootstrap_index_root']) == root
    record('clear-complete-index-and-capture-root')

    def indexed(key, frame=root):
        machine.set_word(labels['ev4'], frame)
        machine.set_word(labels['obj'], key)
        machine.call('bootstrap_index_lookup')
        return bool(machine.cpu.p & 1), machine.word(labels['tmp'])

    def binding(key, frame=root):
        machine.set_word(labels['env'], frame)
        machine.set_word(labels['obj'], key)
        machine.call('find_binding')
        return None if machine.cpu.p & 1 else machine.word(labels['tmp'])

    def define(key, value, frame=root):
        machine.set_word(labels['env'], frame)
        machine.set_word(labels['obj'], key)
        machine.set_word(labels['val'], value)
        machine.call('bind_define')

    machine.call('prim_gensym')
    key = machine.word(labels['val'])
    assert field(key, 6) == 0, 'gensym was unexpectedly interned'
    assert indexed(key) == (True, 0)
    assert binding(key) is None
    define(key, true)
    original = binding(key)
    assert original and indexed(key) == (True, original)
    define(key, false)
    assert binding(key) == original and field(original, 4) == false
    record('negative-then-new-binding-and-stable-location-update')

    child = environment(root)
    assert not indexed(key, child)[0]
    assert binding(key, child) == original
    define(key, true, child)
    shadow = binding(key, child)
    assert shadow != original and field(shadow, 4) == true
    assert binding(key) == original and field(original, 4) == false
    later = symbol()
    assert binding(later, child) is None
    define(later, true)
    assert binding(later, child) == binding(later)
    record('child-shadowing-and-parent-definition-after-miss')

    identifier = allocate('T_IDENTIFIER')
    field(identifier, 2, key)
    field(identifier, 4, root)
    assert not indexed(identifier)[0]
    assert binding(identifier, child) == original
    record('hygienic-identifiers-use-normal-lexical-fallback')

    alias = symbol()
    location = allocate('T_LOCATION')
    field(location, 2, original)
    define(alias, location)
    assert binding(alias) == original
    assert machine.mem[labels['binding_readonly']] == 1
    record('indexed-alias-follows-shared-location-and-remains-readonly')

    # Verify every symbol in the actual linked root frame has its exact
    # binding in the index, not merely the symbol most recently accessed.
    entry = field(root, 2)
    count = 0
    while entry != nil:
        pair = field(entry, 2)
        name = field(pair, 2)
        assert indexed(name) == (True, pair)
        entry = field(entry, 4)
        count += 1
    assert count == 3
    record('every-root-frame-entry-has-exact-index-location', bindings=count)

    transient = symbol()
    assert indexed(transient) == (True, 0)
    # Leave only the root environment live. The root-bound noninterned key
    # must survive GC; the unbound key must be reclaimed despite its lookup.
    machine.mem[0x20:0xc0] = [0] * 0xa0
    machine.mem[0x100:0x200] = [0] * 0x100
    machine.set_word(labels['vsp'], labels['STACK_BASE'])
    machine.set_word(labels['global_env'], root)
    machine.call('collect_garbage', 15_000_000)
    machine.call('heap_flush', 10_000)
    assert machine.reu[0xfc0000 + key * 4] == labels['T_SYMBOL']
    assert machine.reu[0xfc0000 + transient * 4] == 0
    assert binding(key) == original
    assert indexed(key) == (True, original)
    record('root-bound-noninterned-symbol-survives-garbage-collection')

    # Select a known free handle, then reuse it for a new ordinary symbol.
    # The formerly negative entry must still be empty until it is defined.
    machine.set_word(labels['free_head'], transient)
    replacement = symbol()
    assert replacement == transient and indexed(replacement) == (True, 0)
    define(replacement, true)
    assert binding(replacement) and indexed(replacement)[1] == binding(replacement)
    record('reclaimed-negative-symbol-handle-can-be-defined-after-reuse')

    report = dict(program_sha256=hashlib.sha256(program).hexdigest(),
                  engine='py65 NMOS6502 / assembled binding index and GC / 16 MiB REU',
                  passed=len(records), total=len(records), tests=records)
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n')


if __name__ == '__main__':
    main()
