"""Execute the assembled startup loader against modeled Ultimate turbo registers.

This checks 6502 control flow, guards, gate ordering, retry bounds, and the
post-decompression request. It does not emulate Ultimate CPU acceleration.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess

from py65.devices.mpu6502 import MPU

from build_labels import read_labels
from huffpack import compress as huffman_compress
from lzpack import compress
from test_scheme import Machine

ROOT = Path(__file__).resolve().parents[1]


class Registers(list):
    def __init__(self, *, exposed=True, initial=0, gate=None, gate_reserved=0, ready_cycles=0):
        super().__init__([0] * 65536)
        self.exposed = exposed
        self.speed = initial
        self.gate = gate
        self.gate_reserved = gate_reserved
        self.ready_cycles = ready_cycles
        self.cpu = None
        self.writes = []

    def __getitem__(self, address):
        if isinstance(address, int):
            if address == 0xD031:
                return self.speed if self.exposed else 0xFF
            if address == 0xD030:
                return 0xFF if self.gate is None else self.gate | self.gate_reserved
        return super().__getitem__(address)

    def __setitem__(self, address, value):
        if isinstance(address, int) and address in (0xD030, 0xD031):
            cycles = self.cpu.processorCycles if self.cpu else 0
            self.writes.append((address, value, cycles))
            if not self.exposed or cycles < self.ready_cycles:
                return
            if address == 0xD030:
                if self.gate is not None:
                    self.gate = value & 1
            elif self.gate != 0:
                self.speed = value & 0x8F
            return
        super().__setitem__(address, value)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--assembler', type=Path,
                        default=ROOT.parent / '64tass-1.60.3243/64tass.exe')
    parser.add_argument('--work-dir', type=Path, default=ROOT / 'build/loader-turbo-tests')
    parser.add_argument('--json', type=Path, default=ROOT / 'build/loader-turbo-results.json')
    parser.add_argument('--candidate-dir', type=Path,
                        help='Also check both complete PRGs and their loader labels from this build.')
    options = parser.parse_args()
    work = options.work_dir.resolve()
    work.mkdir(parents=True, exist_ok=True)
    native = bytes(range(128)) * 4
    packed = huffman_compress(compress(native, 65535, 3, True))
    scheme = b'Scheme bootstrap fixture\0'
    (work / 'native.pack').write_bytes(packed)
    (work / 'scheme.pack').write_bytes(scheme)

    def quote(path):
        return '"' + str(path).replace('\\', '/') + '"'

    fixtures = {}
    for variant, index in [('normal', -1), ('turbo', 15)]:
        prefix = work / variant
        source = (f'NATIVE_LOAD = $1000\nNATIVE_START = $1000\n'
                  f'NATIVE_SIZE = {len(native)}\nPACKED_NATIVE_SIZE = {len(packed)}\n'
                  f'PACKED_SCHEME_SIZE = {len(scheme)}\nULTIMATE_TURBO_INDEX = {index}\n'
                  '.cpu "6502"\n.enc "ascii"\n.cdef 0,127,0\n'
                  '.include ' + quote(ROOT / 'loader.asm') + '\n'
                  'packed_native: .binary ' + quote(work / 'native.pack') + '\n'
                  'packed_scheme: .binary ' + quote(work / 'scheme.pack') + '\n'
                  'loader_end:\n')
        prefix.with_suffix('.asm').write_text(source, encoding='ascii')
        subprocess.run([str(options.assembler.resolve()), '-a', '-B', '-C', '--cbm-prg',
                        '-l', str(prefix.with_suffix('.labels')), '-o', str(prefix.with_suffix('.prg')),
                        str(prefix.with_suffix('.asm'))], check=True, capture_output=True)
        fixtures[variant] = (prefix.with_suffix('.prg').read_bytes(),
                             read_labels(prefix.with_suffix('.labels')))
    records = []

    def run_helper(name, registers, expected, *, delayed=False, timeout=False, variant='turbo'):
        program, labels = fixtures[variant]
        load = int.from_bytes(program[:2], 'little')
        begin = labels['relocated_stub'] - load + 2
        count = labels['relocated_stub_end'] - labels['relocated_stub']
        base = labels['native_decoder']
        assert base + count <= 0xD000
        registers[base:base + count] = program[begin:begin + count]
        address = labels['loader_turbo_request']
        registers[0x0200:0x0204] = [0x20, address & 255, address >> 8, 0xEA]
        cpu = MPU(memory=registers, pc=0x0200)
        registers.cpu = cpu
        cpu.sp = 0xFF
        for steps in range(2_000_000):
            if cpu.pc == 0x0203:
                break
            cpu.step()
        else:
            raise AssertionError(name + ': unbounded retry')
        assert bool(cpu.p & 1) == expected, name
        assert registers[labels['loader_turbo_verified']] == int(expected), name
        if expected:
            assert registers.speed == 15, name
            if registers.gate is not None:
                assert registers.gate == 1, name
        if not registers.exposed or registers.speed & 0x70:
            assert not registers.writes, name
        if expected and not delayed:
            assert cpu.processorCycles < 200, name + ': unnecessary delay'
        if delayed:
            assert cpu.processorCycles >= registers.ready_cycles, name
        if timeout:
            assert 2_500_000 < cpu.processorCycles < 3_000_000, cpu.processorCycles
        records.append(dict(name=name, passed=True, cycles=cpu.processorCycles,
                            register_writes=len(registers.writes)))
        print('PASS', name, flush=True)

    run_helper('unimplemented-registers-never-written', Registers(exposed=False), False)
    run_helper('reserved-bits-reject-unrecognized-device', Registers(initial=0x70), False)
    run_helper('register-mode-immediate-readback', Registers(), True)
    run_helper('already-enabled-speed-has-no-delay', Registers(initial=15), True)
    gate = Registers(gate=0)
    run_helper('enable-bit-mode-enables-gate-before-speed', gate, True)
    assert gate.writes[0][:2] == (0xD030, 1)
    run_helper('gate-reserved-high-bits-do-not-prevent-enable', Registers(gate=0, gate_reserved=0xFE), True)
    run_helper('temporarily-ignored-speed-write-retried', Registers(ready_cycles=50_000), True, delayed=True)
    run_helper('temporarily-ignored-gate-write-retried', Registers(gate=0, ready_cycles=50_000), True, delayed=True)
    run_helper('permanently-ignored-request-has-bounded-timeout', Registers(ready_cycles=100_000_000), False,
               timeout=True)

    def run_loader(name, variant, registers, reset_during_decode=False,
                   expected_native=native, expected_scheme=scheme):
        program, labels = fixtures[variant]
        load = int.from_bytes(program[:2], 'little')
        registers[load:load + len(program) - 2] = program[2:]
        cpu = MPU(memory=registers, pc=labels['loader_start'])
        registers.cpu = cpu
        cpu.sp = 0xF6
        machine = Machine.__new__(Machine)
        machine.mem = registers
        machine.reu = bytearray(16 * 1024 * 1024)
        machine.reu_transfers = 0
        calls, reset = 0, False
        for steps in range(16_000_000):
            if steps and cpu.pc == labels['NATIVE_START']:
                break
            if cpu.pc == labels.get('loader_turbo_request'):
                calls += 1
            if reset_during_decode and calls == 1 and cpu.pc == labels['nd_token'] and not reset:
                registers.speed = 0
                if registers.gate is not None:
                    registers.gate = 0
                reset = True
            cpu.step()
            if registers[0xDF01] & 0x80:
                machine.reu_dma()
        else:
            raise AssertionError(name + ': loader did not complete')
        native_load = labels['NATIVE_LOAD']
        assert bytes(registers[native_load:native_load + len(expected_native)]) == expected_native, name
        assert machine.reu[0xF50000:0xF50000 + len(expected_scheme)] == expected_scheme, name
        if labels.get('ULTIMATE_TURBO_INDEX', -1) < 0 or not registers.exposed:
            assert not registers.writes, name
        else:
            assert calls == 2 and registers.speed == 15, name
        if reset_during_decode:
            assert reset, name
        records.append(dict(name=name, passed=True, cycles=cpu.processorCycles,
                            register_writes=len(registers.writes), turbo_requests=calls,
                            firmware_reset_injected=reset))
        print('PASS', name, flush=True)

    run_loader('normal-build-never-touches-present-turbo-registers', 'normal', Registers(gate=0))
    run_loader('turbo-build-on-standard-C64-never-writes-registers', 'turbo', Registers(exposed=False))
    run_loader('turbo-loader-reasserts-request-after-decompression', 'turbo', Registers())
    run_loader('post-decompression-request-recovers-late-firmware-reset', 'turbo', Registers(gate=0), True)
    if options.candidate_dir:
        candidate = options.candidate_dir.resolve()
        for stem, variant in [('myscheme', 'candidate-normal'), ('myscheme-turbo', 'candidate-turbo')]:
            fixtures[variant] = ((candidate / (stem + '.prg')).read_bytes(),
                                 read_labels(candidate / (stem + '-loader.labels')))
        candidate_native = (candidate / 'myscheme-native.prg').read_bytes()[2:]
        candidate_scheme = (candidate / 'prelude.pack').read_bytes()
        run_helper('candidate-ignored-speed-write-retried', Registers(ready_cycles=50_000), True,
                   delayed=True, variant='candidate-turbo')
        run_loader('candidate-normal-build-has-no-register-writes', 'candidate-normal', Registers(gate=0),
                   expected_native=candidate_native, expected_scheme=candidate_scheme)
        run_loader('candidate-standard-C64-has-no-register-writes', 'candidate-turbo', Registers(exposed=False),
                   expected_native=candidate_native, expected_scheme=candidate_scheme)
        run_loader('candidate-late-firmware-reset-recovered-after-full-decode', 'candidate-turbo', Registers(gate=0),
                   True, expected_native=candidate_native, expected_scheme=candidate_scheme)
    report = dict(engine='py65 NMOS 6502 / actual loader assembly / modeled Ultimate registers and REU',
                  loader_source_sha256=hashlib.sha256((ROOT / 'loader.asm').read_bytes()).hexdigest(),
                  passed=len(records), total=len(records), tests=records,
                  fixtures={name: hashlib.sha256(value[0]).hexdigest() for name, value in fixtures.items()},
                  limitations='Register timing is modeled; physical Ultimate acceleration is not emulated.')
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, indent=2) + '\n')
    print(f'{len(records)}/{len(records)} loader turbo checks passed')


if __name__ == '__main__':
    main()
