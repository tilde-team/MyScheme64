# R7RS-small implementation and validation

This release implements the complete required `(scheme base)` interface
and the R7RS-small language within the numeric, character, and storage
profile below. No required feature is intentionally left as an unfinished
stub. The interface inventory contains **238 exports**, independently
compared with the [standard library appendix](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-10.html).
The runtime inventory `%missing-base-exports` returns `()`.

Implemented areas include lexical and auxiliary syntax bindings, hygienic
`syntax-rules`, local recursive syntax, all required derived forms,
proper tail evaluation, reusable first-class continuations, multiple
values, `dynamic-wind`, exception handlers and error objects, dynamic
parameters, generative records, vectors and bytevectors, library definitions
and import modifiers, string/bytevector ports, datum labels, cyclic equality,
and graph-preserving reading/writing. Imports share live binding locations
and protect imported bindings against assignment. Standard procedures use
their protected library environment when user globals are redefined.

## Libraries and extensions

Provided standard libraries are `(scheme base)`, `(scheme read)`,
`(scheme write)`, `(scheme eval)`, `(scheme repl)`, `(scheme inexact)`, and
`(scheme time)`.
Custom libraries are `(myscheme numeric)`, `(myscheme graphics)`,
`(myscheme plot)`, `(myscheme time)`, and `(myscheme heap)`.
Other optional standard libraries are omitted, including
`(scheme char)`, `(scheme complex)`, `(scheme file)`, and `(scheme lazy)`.
Optional libraries may be omitted under
[R7RS 1.3.1](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-3.html#node_sec_1.3.1).
Export-presence checks and semantic tests are separate validation steps.

The interactive environment also provides native C64 SEQ file helpers
and the REU extensions. `include`, `include-ci`, and library inclusion
use the C64 file path. Disk filenames follow Commodore DOS conventions
on device 8; these are not host Windows paths. The disk path requires
1541/1541-II-compatible DOS, including its `M-R` channel metadata interface.
This includes a workaround for the classic drive ROM's tiny-file EOF bug,
described in [Commodore DOS](https://www.pagetable.com/174).
Use an emulated 1541 drive and mounted D64 in VICE or the Ultimate.
Other IEC backends have not been validated. The optional file library
remains omitted because complete filesystem semantics have not been
established. In-memory standard port behavior is tested independently.

`(features)` reports `r7rs`, `myscheme64`, `c64`, `reu`, and `little-endian`.
It does not claim `exact-closed`, a full numeric tower, or full Unicode.

## Numeric and character profile

Exact integers remain **-32768..32767**. Inexact finite reals use the
C64 BASIC five-byte representation with a 32-bit significand (about nine
decimal digits). Its nonzero magnitude range is approximately
`2.94e-39`..`1.70e38`. Arithmetic and transcendental functions run the C64
ROM on the 6510. Mixed operations produce inexact values; exact-only
operations retain their checked behavior. `/` retains an exact integral
result when representable and otherwise may produce an inexact result.

The reader accepts decimal/exponent notation, explicit `#i` constants,
inexact radix integers, and ratios. Explicit `#e` values must fit the exact
profile. Nonintegral exact rationals, non-real complex numbers, infinities,
and NaNs are not represented. Overflow/domain errors raise exceptions;
underflow can yield inexact zero. `exact` on an inexact value can report a
restriction when the exact result is unavailable.

`write` and `number->string` preserve stored float bits on reading back.
When BASIC's short decimal output cannot do that, they use legal `#iN/D`
notation. The ratio parser normalizes large integer components before
floating division; components are limited to 192 bits. The extension
`number->decimal-string` supplies short human-readable display text.
See [numeric implementation and examples](FLOATING-POINT.md).

[R7RS 6.2.3](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-8.html#node_sec_6.2.3)
permits a coherent subset of the numeric tower and restricted ranges;
[6.2.7](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-8.html#node_sec_6.2.7)
describes conversions when a representation cannot be supplied.

Characters cover **U+0000..U+00FF**, including the complete required ASCII
repertoire. Character integers use those Unicode scalar values.
UTF-8 conversion supports this repertoire and reports a restriction for
valid scalar values outside it; malformed UTF-8 is rejected. Strings
contain these single-byte character values. The console translates
between Scheme characters and the C64 PETSCII editor/screen conventions.
The reader's fold directives apply Unicode full case folding to this
repertoire, including the expansion of sharp s to `ss`. Folding micro
sign would require unsupported U+03BC and raises an implementation
restriction. Vertical-bar identifiers preserve their spelling.
The optional Unicode character-property/case library is omitted.
The minimum character requirements appear in
[R7RS 6.6](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-8.html#node_sec_6.6).

## Storage limits

| Resource | Limit |
| --- | --- |
| REU | 16 MiB required |
| Heap | 32767 eight-byte cells in REU `$FC0000..$FFFFFF` |
| Public raw REU storage | 480 x 32768 bytes, `$000000..$EFFFFF` |
| Exact integers and sequence indices | -32768..32767; indices nonnegative |
| String or symbol length | 255 characters/bytes |
| Reader nesting | 47 active container/quotation/comment frames |
| Datum labels per read | 64 |
| Procedure arguments | 255 |
| Scheme value/continuation stack | 4096 bytes |
| Interactive submission buffer | 1792 bytes including terminator |
| Embedding source buffer | 4096 bytes including terminator |
| `equal?` compared-object combinations | 16384 |

Available heap cells also constrain aggregate sizes. Interned symbols
remain interned for the process lifetime. Captured continuations copy
the active explicit stack into collectible heap data and can be invoked
repeatedly. Collection traces reachable objects with an REU worklist;
the public raw REU region is not scanned as Scheme object storage.
Storage exhaustion reports an implementation restriction. A final
allocation-failure fallback returns to the REPL if an exception object
cannot itself be allocated.

The upper 1 MiB is private: F0/F1 contain expanded bootstrap source;
F2 contains the graphics canvas and presentation backups; F3/F4 hold flood
work storage; F5/F6 contain packed load assets; F7..FB hold equality, GC,
8192 binding-cache entries, and writer work; FC..FF hold objects. Public
REU operations reject all these banks.

The self-contained PRG uses a native LZ/Huffman loader and remains below
D000 when loaded. It stages assets in REU, expands resident code below
C000, and streams up to 128 KiB of bootstrap source. Bootstrap definitions
are read/evaluated individually to reduce peak storage; submitted user
programs retain whole-sequence continuation semantics.

`write` uses datum labels when cycles require them and does not label
acyclic sharing. `write-shared` preserves all repeated pairs/vectors;
`write-simple` does not detect cycles and may fail to terminate on cyclic
data, as permitted by its specification. Opaque procedures, ports,
continuations, and records have diagnostic printed representations.

## Graphics, plotting, and turbo

All graphics, statistics, sampling, contour construction, 3D projection, and
rasterization run on the C64. The framebuffer is a 320x200 binary bitmap
with two global C64 palette colors. An explicit blocking presentation saves
and restores CC00..FFFF in REU so the live Scheme stack and continuations
survive. A key returns to the text REPL. The unified executable requests
startup turbo when Ultimate software control is enabled. Turbo functions
probe for exposed hardware registers and return false on ordinary VICE.
Physical Ultimate clock changes have not been tested.

See [graphics/turbo](../GRAPHICS.txt) and [plotting](PLOTTING.md). Native
plot families cover all the specifically requested chart types and several
additional styles. This is **not complete gnuplot compatibility**: there is
no gnuplot command-language interpreter, terminal/plugin emulation, or full
interactive gnuplot feature set. No host renderer is used.

## Executable and validation evidence

The time library uses CIA2 time-of-day hardware independently of the IRQ
jiffy counter and CPU turbo. `current-jiffy` returns exact whole seconds
from a fixed per-run epoch; `jiffies-per-second` is exact 1. Values beyond
32767 seconds raise a restriction instead of wrapping or becoming inexact.
The extension `time` measures elapsed time at 0.1-second resolution and
preserves zero, one, or multiple results. `current-second` supplies inexact
TAI seconds only after explicit calibration because no calendar RTC is
assumed. Polling extends the hardware day counter during evaluation; more
than 24 hours without a sample is outside this clock's supported usage.
See [timing and calendar setup](TIMING.md) for range and precision limits.


The current packaged executable hash, byte count, compiler, and matching
report inventory are in `build/release-validation.json`. The build's
`myscheme-image.json` also records the packed and native image hashes.
`SHA256SUMS.json` covers packaged source, artifacts, reports, and examples.

The current validation covers heap statistics and allocation/collection
boundaries, the authored Scheme suites, the 702-case Chibi compatibility
baseline, floating point, graphics, plotting, timing, disk I/O, keyboard
shortcuts, display restoration, the actual BASIC loader, modeled Ultimate
turbo registers, and byte-exact disk extraction. Individual reports carry
their binary and suite hashes. Earlier reports retain their original hashes
as historical evidence; the current report inventory identifies the checks
run against this executable.

The native VICE runner executes the assembled 6510 with real C64 ROMs and
a 16 MiB REU, restoring an initialized snapshot before each source case.
Only test character output is redirected to a recorder. ROM, disk, and
presentation smoke checks separately use actual I/O. VICE uses wall-time
watchdogs; a fixed cycle cap is inappropriate for larger native plots.
The JSON fields `max_steps` and `max_vstack_bytes` are assertions of the
optional py65 harness, not VICE instruction/stack measurements.

Passing tests provide regression evidence, not formal certification.

## Independent upstream coverage

The upstream source is the unmodified
[Chibi R7RS suite](https://github.com/ashinn/chibi-scheme/blob/master/tests/r7rs-tests.scm),
vendored as `tests/vendor/chibi/r7rs-tests.scm` with its BSD-3-Clause
`COPYING`. Source SHA-256:

`1d712e27d81f7a04c2efefb004d786db512c4855bc6028100990501564810be5`

`tools/extract_chibi_tests.py` classifies all **1106** upstream groups by
the declared profile, retaining **702** and excluding **404**. Exclusions
are determined from source syntax, omitted optional libraries, and
numeric/character limits before interpreter results are available.
Expected expressions, enclosing lexical context, and needed setup are
preserved. `tests/chibi-profile-audit.json` records source spans, reasons,
helper provenance, and export inventory; regeneration is deterministic.
This retained 702-group selection is the original exact16/ASCII compatibility
baseline. Its historical omitted-library/numeric filters intentionally do
not describe all the newly implemented inexact features; focused float and
plot suites provide that additional coverage. The baseline uses ASCII
even though this runtime
also represents Latin-1 characters. Additional authored tests cover
Latin-1 UTF-8 conversion.

The retained upstream source mentions 211 of the 238 base exports;
the audit names the other 27. Export presence is checked separately,
and targeted suites supplement the upstream tests. Neither identifier
mentions nor passing examples prove exhaustive semantic coverage.

## Practical validation limits

Physical C64/Ultimate hardware has not been tested; machine integration is
verified in VICE. Large retained scenes and grids are bounded by the 32767
object handles even though framebuffer and runtime work storage use REU.
Stock-speed initialization and complex plots can be slow; VICE warp or
Ultimate turbo is recommended. Character repertoire, text length, stack,
and reader limits remain as documented above.
