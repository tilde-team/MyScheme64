"""Check assembled loader output and full-tag REU binding-cache behavior."""
from pathlib import Path
import hashlib
import json
from test_scheme import Machine, read_labels

root = Path(__file__).resolve().parents[1]
build = root / 'build'
program = (build / 'myscheme.prg').read_bytes()
labels = read_labels(build / 'myscheme.labels')
machine = Machine(program, labels)  # executes the actual 6510 loader
native = (build / 'myscheme-native.prg').read_bytes()
load = int.from_bytes(native[:2], 'little')
assert bytes(machine.mem[load:load + len(native) - 2]) == native[2:]
scheme = (build / 'prelude.pack').read_bytes()
assert machine.reu[0xF50000:0xF50000 + len(scheme)] == scheme
records = [dict(name='native-loader-byte-roundtrip', passed=True),
           dict(name='bootstrap-asset-staged-in-REU', passed=True)]
machine.call('lookup_cache_init')
entries, slots = [], set()
for i in range(1, 10000):
    frame, symbol, binding = 2 * i, (i * 130) & 65534, (i * 6) & 65534
    machine.set_word(labels['ev4'], frame)
    machine.set_word(labels['obj'], symbol)
    machine.call('lookup_address')
    slot = machine.mem[labels['lookup_low']] | machine.mem[labels['lookup_high']] << 8
    if slot in slots:
        continue
    slots.add(slot)
    machine.set_word(labels['tmp'], binding)
    machine.call('lookup_store')
    entries.append((frame, symbol, binding))
    if len(entries) == 600:
        break
assert len(entries) == 600
for frame, symbol, binding in entries:
    machine.set_word(labels['ev4'], frame)
    machine.set_word(labels['obj'], symbol)
    machine.call('lookup_cached')
    assert machine.cpu.p & 1 and machine.word(labels['tmp']) == binding
    # Bit13 changes the full frame tag but hashes to the same direct-map slot.
    machine.set_word(labels['ev4'], frame ^ 0x2000)
    machine.call('lookup_cached')
    assert not machine.cpu.p & 1
machine.call('lookup_cache_init')
for frame, symbol, _ in entries:
    machine.set_word(labels['ev4'], frame)
    machine.set_word(labels['obj'], symbol)
    machine.call('lookup_cached')
    assert not machine.cpu.p & 1
records.append(dict(name='600-cache-entries-full-frame-tags-and-reset', passed=True))
report = dict(program_sha256=hashlib.sha256(program).hexdigest(),
              engine='py65 NMOS 6502 / assembled loader and cache / modeled 16 MiB REU',
              passed=len(records), total=len(records), tests=records)
(build / 'loader-cache-results.json').write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps(report, indent=2))
