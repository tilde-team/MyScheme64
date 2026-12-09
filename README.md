# MyScheme64

A native Commodore 64 / 6510 implementation of R7RS-small, written in
64tass assembly. A **16 MiB REU is required**. The release implements the
complete 238-identifier `(scheme base)` interface, hygienic macros,
reusable continuations, multiple values, dynamic winding, exceptions,
parameters, records, libraries, and textual/binary ports.

The numeric profile is exact signed 16-bit integers; characters cover
U+0000 through U+00FF. Unsupported numeric results and exhausted resources
raise implementation restrictions. See [CONFORMANCE.md](docs/CONFORMANCE.md)
for the precise profile, validation evidence, and platform limits.

## Run

`myscheme.prg` and `build/myscheme.prg` are the same self-contained program.
`myscheme.d64` contains that PRG under the name `MYSCHEME`.

```powershell
./run-vice.ps1
```

The launcher enables a 16 MiB REU and uses warp while initializing the
Scheme libraries, then restores normal speed at the first keyboard prompt.
The default VICE installation is `../GTK3VICE-3.10-win64/bin/x64sc.exe`;
override it with `-Vice`. Startup executes substantial Scheme bootstrap
code (about 686 million CPU cycles, or 11-12 minutes at stock 1 MHz).
On a Commodore 64 Ultimate, enable the
16 MiB REU, load the PRG, and `RUN`; turbo is recommended for startup.
The BASIC loader invokes `SYS 2064`. Reset to leave the interpreter.

At `>` enter Scheme and press Return. A submission may span lines when
parentheses, strings, escaped identifiers, or block comments remain open.
The editor uses the lower/upper character set: unshifted letters enter
lowercase Scheme text, and shifted letters enter uppercase text.

```scheme
(+ 20 22)
(import (scheme base) (scheme read) (scheme write))
(define-syntax swap!
  (syntax-rules () ((_ a b) (let ((tmp a)) (set! a b) (set! b tmp)))))
(call-with-values (lambda () (values 20 22)) +)
(guard (e (else 'caught)) (error "example"))
(let ((p (open-output-string))) (write '#(1 2 3) p) (get-output-string p))
(reu-u8-set! 493 32767 42)
(reu-u8-ref 493 32767)
```

The REU extensions expose **494 banks of 32768 bytes**, bank 0..493,
offset 0..32767, byte value 0..255. `(reu-bank-count)` returns 494.
The last public address is `$F6FFFF`; the upper 576 KiB is reserved for
the heap and runtime tables. Reserved banks cannot be accessed through
these extensions. Public REU bytes are raw storage, not Scheme roots.

`include` and `include-ci` read Commodore DOS SEQ files on device 8.
Mount a D64 using 1541/1541-II drive emulation; the tiny-file EOF
workaround uses that DOS's `M-R` metadata interface. Other IEC file
backends have not been validated.

## Build

Requires Python 3 (standard library only) and the requested
`../64tass-1.60.3243/64tass.exe`:

```powershell
./build.ps1
```

Override `-Assembler` or `-OutputDirectory` as needed. The script packs
the Scheme bootstrap and assembles `main.asm`, creating the PRG, labels,
and listing. There is no host interpreter in the resulting program.

## Verify

```powershell
./build.ps1 -Test
./build.ps1 -Conformance
python tools/vice_smoke.py
python tools/vice_loader.py
python tools/vice_disk_tests.py --json build/disk-includes-final-results.json
```

The native VICE suites run the assembled 6510 reader, evaluator, printer,
collector, and REU DMA. They share a clean initialized machine snapshot
and replace only ROM character output with a test recorder. The smoke
check separately boots the unmodified program with actual C64 ROM input
and output, injects a keyboard expression, and checks the last public REU
byte. It saves `build/vice-screen.png` and monitor logs.

The independent profile suite is generated from the vendored Chibi R7RS
tests by `tools/extract_chibi_tests.py`. Its audit lists all 1106 upstream
groups and the static reasons for the 404 exclusions; interpreter results
are never used to choose tests. The 702 retained groups contain 718
assertion sites. Preserve the upstream source and
[BSD license](tests/vendor/chibi/COPYING) when redistributing.

Optional direct machine-code checks require `py65==1.2.0`:

```powershell
python tools/test_reader_native.py
python tools/check_gc_graphs.py
python tools/test_repl_boundaries.py
```

The final release reports and exact executable hash are recorded in
[the conformance report](docs/CONFORMANCE.md). Tests are evidence of
behavior, not an exhaustive proof of every Scheme program.

## Storage and implementation

Heap objects use 16-bit handles into **32767 eight-byte REU heap cells**;
static constants use references to C64 RAM.
A writeback page cache serves object access. Mark/sweep collection uses
an iterative REU worklist; closures, continuations, ports, graph labels,
and interned symbols participate in tracing. The C64 value/continuation
stack is 4 KiB. Tail calls reuse continuation storage.

| C64 address | Use |
| --- | --- |
| `$0801`..`$BC6A` | BASIC loader, native runtime, packed bootstrap |
| `$C000`..`$C0FF` | Token buffer |
| `$C100`..`$C7FF` | Interactive submission buffer |
| `$C800`..`$C8FF` | REU heap cache |
| `$C900`..`$C9FF` | Bootstrap source cache |
| `$CA00`..`$CBFF` | Symbol hash buckets |
| `$CC00`..`$CCFF` | Reader datum labels |
| `$E000`..`$EFFF` | Scheme value/continuation stack |
| `$F000`..`$FFFF` | Embedding/test source buffer |

BASIC and KERNAL ROM are banked out during evaluation. ROM calls restore
banking and preserve overlapping zero-page workspace. IRQs are enabled
while waiting for keyboard input. The REU and the reserved RAM ranges
belong to the interpreter while it runs.

`main.asm` supplies startup, the REPL, and embedding entry points;
`evaluator.asm`, `control.asm`, and `syntax_extra.asm` implement evaluation;
`macros.asm`/`macros.scm` and `libraries.scm` implement expansion and imports.
`reader*.asm`, `printer.asm`, and `graph_writer.asm` handle data;
`data.asm`/`data.scm` and `ports.asm` supply aggregate types and I/O.
`runtime.asm`, `heap_reu.asm`, `gc_mark.asm`, `lookup_cache.asm`, and
`reu.asm` provide memory management and DMA. `architecture.inc` describes
the ABI; `heap_access.inc` and `heap_stubs.inc` implement cached object access.
