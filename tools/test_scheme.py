#!/usr/bin/env python3
"""Execute the assembled 6510 interpreter on py65's NMOS 6502 CPU.

This deliberately runs the PRG's assembly code. C64 KERNAL entry points are
replaced and immediate REU DMA commands are modeled; no Scheme evaluation or
object printing is implemented here. This is not a cycle-accurate C64 model.
Install the sole test dependency with: python -m pip install py65==1.2.0
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
import time

from build_labels import read_labels

try:
    from py65.devices.mpu6502 import MPU
except ImportError:
    raise SystemExit("Install the test CPU first: python -m pip install py65==1.2.0")


ROOT = Path(__file__).resolve().parents[1]


class ExecutionError(RuntimeError):
    pass


class Machine:
    CALL_STUB = 0x02F0
    RETURN_PC = CALL_STUB + 3

    def __init__(self, program: bytes, labels: dict[str, int], initial_state: dict | None = None):
        self.labels = labels
        self.cpu = MPU()
        self.mem = self.cpu.memory
        if len(program) < 3:
            raise ExecutionError("PRG is too short")
        self.load_address = int.from_bytes(program[:2], "little")
        payload = program[2:]
        if self.load_address + len(payload) > 65536:
            raise ExecutionError("PRG payload exceeds 64 KiB")
        self.mem[self.load_address:self.load_address + len(payload)] = payload
        self.cpu.sp = 0xFF
        self.cpu.p = 0x24  # interrupts disabled, decimal arithmetic disabled
        self.output = bytearray()
        self.input = bytearray()
        self.reu = bytearray(16 * 1024 * 1024)
        self.mem[0xDF00] = 0x10
        self.reu_transfers = 0
        self.total_steps = 0
        self.max_vstack_bytes = 0
        self.vstack_base = labels.get("STACK_BASE", 0xE000)
        self.vstack_capacity = labels.get("STACK_END", self.vstack_base + 0x1000) - self.vstack_base
        self.min_hardware_sp = 0xFF
        self.last_pcs: list[int] = []
        self.initialized = initial_state is not None
        self.initial_gc_count = 0
        if not initial_state and program[14:17] == b'MS2':
            # Execute the actual 6510 unpacker, stopping before runtime init.
            self.cpu.pc = labels['start']
            for loader_steps in range(16_000_000):
                if loader_steps and self.cpu.pc == labels['start']:
                    break
                self.cpu.step()
                if self.mem[0xDF01] & 0x80:
                    self.reu_dma()
            else:
                raise ExecutionError('REU program loader did not finish')
        if initial_state:
            self.mem[:] = initial_state["memory"]
            if "reu" in initial_state:
                self.reu[:] = initial_state["reu"]
            for register, value in initial_state["registers"].items():
                setattr(self.cpu, register, value)

    def word(self, address: int) -> int:
        return self.mem[address] | (self.mem[(address + 1) & 0xFFFF] << 8)

    def set_word(self, address: int, value: int) -> None:
        self.mem[address] = value & 255
        self.mem[address + 1] = value >> 8

    def rts(self) -> None:
        self.cpu.sp = (self.cpu.sp + 1) & 255
        low = self.mem[0x100 + self.cpu.sp]
        self.cpu.sp = (self.cpu.sp + 1) & 255
        high = self.mem[0x100 + self.cpu.sp]
        self.cpu.pc = ((high << 8) + low + 1) & 0xFFFF

    def kernal(self) -> bool:
        pc = self.cpu.pc
        if pc == 0xFFD2:  # CHROUT
            self.output.append(self.cpu.a)
        elif pc in (0xFFCF, 0xFFE4):  # CHRIN / GETIN
            self.cpu.a = self.input.pop(0) if self.input else 0
            self.cpu.p &= ~1
        elif pc == 0xFFE1:  # STOP: not pressed
            self.cpu.p &= ~2
            self.cpu.a = 0xFF
        elif pc == 0xFFB7:  # READST
            self.cpu.a = 0
        elif pc in (0xFF81, 0xFF84, 0xFF87, 0xFF8A, 0xFFCC, 0xFFC3):
            pass  # screen/I/O setup, CLRCHN, CLOSE
        else:
            return False
        self.rts()
        return True

    def symbol(self, name: str) -> int:
        try:
            return self.labels[name]
        except KeyError as exc:
            raise ExecutionError(f"Missing assembly label {name!r}") from exc

    def reu_dma(self) -> None:
        """Model the documented immediate transfer path of the 8726 REC.

        The interpreter uses $90/$91 commands (C64->REU / REU->C64).
        Swap, verify, autoload, address hold, 64 KiB length and 24-bit REU
        wrap are modeled as well. Deferred $FF00 triggering and REU IRQ
        delivery need a full machine emulator and are deliberately rejected.
        """
        command = self.mem[0xDF01]
        if not command & 0x10:
            raise ExecutionError("REU deferred $FF00 triggering is outside this test model")
        c64 = self.word(0xDF02)
        expansion = self.word(0xDF04) | (self.mem[0xDF06] << 16)
        length = self.word(0xDF07) or 65536
        control = self.mem[0xDF0A]
        operation = command & 3
        verified = True
        for _ in range(length):
            host_byte = self.mem[c64]
            expansion_byte = self.reu[expansion]
            if operation == 0:
                self.reu[expansion] = host_byte
            elif operation == 1:
                self.mem[c64] = expansion_byte
            elif operation == 2:
                self.mem[c64] = expansion_byte
                self.reu[expansion] = host_byte
            elif host_byte != expansion_byte:
                verified = False
            if not control & 0x80:
                c64 = (c64 + 1) & 0xFFFF
            if not control & 0x40:
                expansion = (expansion + 1) & 0xFFFFFF
        if not command & 0x20:
            self.set_word(0xDF02, c64)
            self.set_word(0xDF04, expansion & 0xFFFF)
            self.mem[0xDF06] = expansion >> 16
            self.set_word(0xDF07, 1)
        self.mem[0xDF00] = 0x50 | (0 if verified else 0x20)
        self.mem[0xDF01] = command & 0x7F
        self.reu_transfers += 1

    def call(self, name: str, max_steps: int = 8_000_000, *, stop_on_empty_input: bool = False) -> int:
        address = self.symbol(name)
        self.mem[self.CALL_STUB:self.RETURN_PC + 1] = [0x20, address & 255, address >> 8, 0]
        self.cpu.pc = self.CALL_STUB
        steps = 0
        vsp = self.labels.get("vsp", 0x36)
        stack_base = self.vstack_base
        while self.cpu.pc != self.RETURN_PC:
            if stop_on_empty_input and self.cpu.pc == 0xFFCF and not self.input:
                break
            if steps >= max_steps:
                self.total_steps += steps
                labels = [key for key, value in self.labels.items() if value == self.cpu.pc]
                near = " / ".join(labels) or "unknown label"
                raise ExecutionError(
                    f"instruction limit {max_steps:,} at ${self.cpu.pc:04x} ({near}); "
                    f"SP=${self.cpu.sp:02x}, vsp=${self.word(vsp):04x}"
                )
            if self.cpu.pc == 0 or (self.mem[self.cpu.pc] == 0 and self.cpu.pc < 0xFF00):
                self.total_steps += steps
                raise ExecutionError(f"unexpected BRK at ${self.cpu.pc:04x}; SP=${self.cpu.sp:02x}")
            if not self.kernal():
                self.cpu.step()
            if self.mem[0xDF01] & 0x80:
                self.reu_dma()
            steps += 1
            if self.cpu.sp < self.min_hardware_sp:
                self.min_hardware_sp = self.cpu.sp
            if steps & 0xFF == 0:
                usage = self.word(vsp) - stack_base
                if 0 <= usage <= self.vstack_capacity and usage > self.max_vstack_bytes:
                    self.max_vstack_bytes = usage
        self.total_steps += steps
        return steps

    def run(self, source: str, max_steps: int) -> tuple[str, int]:
        if not self.initialized:
            self.call("init_runtime", 200_000_000)
        initialization_error = self.mem[self.symbol("error_code")]
        if initialization_error:
            raise ExecutionError(f"init_runtime failed with error {initialization_error}")
        self.initial_gc_count = self.word(self.symbol("gc_count"))
        data = source.encode("ascii") + b"\0"
        source_address = self.labels.get("TEST_BUFFER", 0xC000)
        if len(data) > 4096:
            raise ExecutionError("test source exceeds 4095 bytes")
        self.mem[source_address:source_address + len(data)] = data
        self.set_word(self.labels.get("src", 0x38), source_address)
        self.output.clear()
        self.call("run_source", max_steps)
        error = self.mem[self.symbol("error_code")]
        if error:
            return "", error
        self.output.clear()
        self.mem[self.labels.get("outmode", 0x3F)] = 0
        self.call("pr_write", 2_000_000)
        return self.decoded_output(), 0

    def decoded_output(self) -> str:
        # putchar maps logical ASCII to the C64 lower/upper character set.
        # CHROUT therefore sees a-z as $41..$5a and A-Z as $c1..$da.
        decoded = []
        for byte in self.output:
            if 0x41 <= byte <= 0x5A:
                byte += 0x20
            elif 0xC1 <= byte <= 0xDA:
                byte -= 0x80
            elif byte == 13:
                byte = 10
            decoded.append(chr(byte))
        return "".join(decoded)

    def run_repl(self, source: str, max_steps: int) -> tuple[str, int]:
        for char in source:
            byte = ord(char)
            if "a" <= char <= "z":
                byte -= 32
            elif "A" <= char <= "Z":
                byte += 128
            elif char == "\n":
                byte = 13
            self.input.append(byte)
        self.call("start", max_steps, stop_on_empty_input=True)
        transcript = self.decoded_output()
        transcript = transcript.replace(chr(147), "").replace(chr(14), "")
        # The mock supplies CHRIN characters without the screen editor's echo.
        # Keep output after the initial banner/prompt, including later prompts.
        transcript = transcript.partition("> ")[2]
        return transcript, self.mem[self.symbol("error_code")]


def run_case(case: dict, program: bytes, labels: dict[str, int], initial_state: dict | None = None) -> dict:
    start = time.monotonic()
    machine = Machine(program, labels, None if case.get("mode") == "repl" else initial_state)
    record = {"name": case["name"], "passed": False}
    try:
        runner = machine.run_repl if case.get("mode") == "repl" else machine.run
        actual, error = runner(case["source"], case.get("max_steps", 8_000_000))
        record.update(actual=actual, error=error)
        if case.get("error"):
            record["passed"] = error != 0
            if not record["passed"]:
                record["failure"] = f"expected interpreter error, got {actual!r}"
        elif error:
            record["failure"] = f"interpreter error {error}; expected {case['expect']!r}"
        else:
            record["passed"] = actual == case["expect"]
            if not record["passed"]:
                record["failure"] = f"expected {case['expect']!r}, got {actual!r}"
            elif case.get("require_gc") and machine.word(machine.symbol("gc_count")) == machine.initial_gc_count:
                record["passed"] = False
                record["failure"] = "stress test did not invoke the garbage collector"
            elif machine.max_vstack_bytes > case.get("max_vstack_bytes", machine.vstack_capacity):
                record["passed"] = False
                record["failure"] = f"interpreter stack used {machine.max_vstack_bytes} bytes"
    except Exception as exc:
        record["failure"] = f"{type(exc).__name__}: {exc}"
    record.update(
        instructions=machine.total_steps,
        max_vstack_bytes=machine.max_vstack_bytes,
        min_hardware_sp=machine.min_hardware_sp,
        reu_transfers=machine.reu_transfers,
        garbage_collections=machine.word(labels["gc_count"]) - machine.initial_gc_count if "gc_count" in labels else None,
        seconds=round(time.monotonic() - start, 3),
    )
    return record


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prg", type=Path, default=ROOT / "build" / "myscheme.prg")
    parser.add_argument("--labels", type=Path, default=ROOT / "build" / "myscheme.labels")
    parser.add_argument("--tests", type=Path, default=ROOT / "tests" / "core.json")
    parser.add_argument("--case", help="Run only case names matching this regular expression")
    parser.add_argument("--json", type=Path, help="Save full machine-readable results")
    parser.add_argument("--list", action="store_true", help="List selected test names without running")
    parser.add_argument("--fresh-init", action="store_true", help="Initialize runtime separately for every test instead of cloning a clean initialized machine")
    options = parser.parse_args()
    cases = json.loads(options.tests.read_text(encoding="utf-8"))
    if options.case:
        cases = [case for case in cases if re.search(options.case, case["name"])]
    if not cases:
        parser.error("no matching test cases")
    if options.list:
        print("\n".join(case["name"] for case in cases))
        return 0
    labels = read_labels(options.labels)
    for name in ("init_runtime", "run_source", "error_code", "pr_write"):
        if name not in labels:
            parser.error(f"label {name!r} missing from {options.labels}")
    program = options.prg.read_bytes()
    initial_state = None
    initialization_instructions = 0
    if not options.fresh_init and any(case.get("mode") != "repl" for case in cases):
        template = Machine(program, labels)
        initialization_instructions = template.call("init_runtime", 200_000_000)
        if template.mem[template.symbol("error_code")]:
            raise ExecutionError(f"init_runtime failed with error {template.mem[template.symbol('error_code')]}")
        initial_state = {
            "memory": template.mem[:],
            "reu": bytes(template.reu),
            "registers": {name: getattr(template.cpu, name) for name in ("a", "x", "y", "p", "sp")},
        }
        print(f"Initialized assembled runtime: {initialization_instructions:,} instructions", flush=True)
    results = []
    for case in cases:
        result = run_case(case, program, labels, initial_state)
        results.append(result)
        status = "PASS" if result["passed"] else "FAIL"
        details = result.get("failure", f"{result['instructions']:,} instructions")
        print(f"{status} {case['name']}: {details}", flush=True)
    passed = sum(result["passed"] for result in results)
    print(f"\n{passed}/{len(results)} passed; {sum(r['seconds'] for r in results):.2f}s")
    if options.json:
        options.json.parent.mkdir(parents=True, exist_ok=True)
        report = {
            "passed": passed,
            "total": len(results),
            "program_sha256": hashlib.sha256(program).hexdigest(),
            "initialization_instructions": initialization_instructions,
            "test_suite": options.tests.name,
            "tests": results,
        }
        options.json.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return 0 if passed == len(results) else 1


if __name__ == "__main__":
    sys.exit(main())
