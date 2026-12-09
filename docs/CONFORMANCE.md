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
`(scheme write)`, `(scheme eval)`, and `(scheme repl)`. Other optional
standard libraries are omitted. In particular, this release does not
advertise `(scheme char)`, `(scheme inexact)`, `(scheme complex)`,
`(scheme file)`, or `(scheme lazy)`. Optional libraries may be omitted
under [R7RS 1.3.1](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-3.html#node_sec_1.3.1).
The built-in registry checks that every declared export is bound; this
interface check is separate from the semantic tests reported below.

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

All represented numbers are **exact integers from -32768 to 32767**.
The numeric type predicates reflect the integer/rational/real/complex
subtype relationship. Operations return the mathematically correct
representable result or raise an implementation restriction; they do
not silently wrap, truncate a nonintegral quotient, or relabel an exact
number as inexact. `inexact` reports an unsupported representation.
Radix integer forms, integral ratios, and explicit-exact decimal/exponent
forms with representable integer values are accepted. Inexact constants,
nonintegral rationals, and non-real complex values are outside this profile.

[R7RS 6.2.3](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-8.html#node_sec_6.2.3)
allows a coherent subset of the numeric tower and restricted ranges;
[6.2.7](https://standards.scheme.org/corrected-r7rs/r7rs-Z-H-8.html#node_sec_6.2.7)
describes conversion when a representation cannot be supplied. Every
required numeric identifier is bound; numeric restrictions are distinct
from missing procedures.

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
| Public raw REU storage | 494 x 32768 bytes, `$000000..$F6FFFF` |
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

REU regions `$F70000..$FBFFFF` hold cyclic equality work, the collector
worklist, environment lookup cache, and graph-writer flags/labels.
Public REU operations reject these regions and the heap banks.

`write` uses datum labels when cycles require them and does not label
acyclic sharing. `write-shared` preserves all repeated pairs/vectors;
`write-simple` does not detect cycles and may fail to terminate on cyclic
data, as permitted by its specification. Opaque procedures, ports,
continuations, and records have diagnostic printed representations.

## Verified executable

The final PRG is 46188 bytes, SHA-256:

`1a56fa76167a2f504828233508168dfe8fde48a760ee216141c682b3d075db3e`

Reports record the executable hash and input-suite hashes. The release
validation matrix is finalized in `build/release-validation.json`.

| Validation | Cases | Report |
| --- | ---: | --- |
| Core, reader, runtime, REU, collection, required-feature probes, data, ports, syntax | 345 | `build/classic-final-results.json` |
| Numeric reader, adversarial audit, control, remaining base procedures | 270 | `build/control-final-results.json` |
| Hygienic macros, derived forms, library behavior | 102 | `build/macros-libraries-final-results.json` |
| Independent Chibi R7RS profile | 702 | `build/chibi-final-results.json` |
| Native isolated reader/graph writer | 23 | `build/reader-native-results.json` |
| Direct collector graph shapes, each collected twice | 3 | `build/gc-direct/worklist-results.json` |
| Native REPL input-buffer boundaries | 7 | `build/repl-boundary-results.json` |
| Real 1541-II disk inclusion and library inventory | 13 | `build/disk-includes-final-results.json` |
| Native disk-extension EOF and NUL-byte checks | 3 | `build/disk-raw-final-results.json` |
| BASIC PRG loader through `SYS 2064` | 1 scenario | `build/vice-loader-results.json` |
| Unmodified PRG with actual C64 ROM keyboard/screen and last public REU byte | 1 scenario | `build/vice-smoke-results.json` |

The 717 authored Scheme cases include all 20 original required-feature
probes. The 702 independent groups contain 718 assertion sites; some
groups perform multiple comparisons. These counts describe test inputs,
not a count of proven language requirements.

The native VICE runner executes the assembled PRG with a real 16 MiB
REU model and C64 ROMs, restoring a complete initialized machine snapshot
for each case. Only its test output path is redirected to a recorder;
reading, expansion, evaluation, ports, collection, and DMA remain native
6510 instructions. The ROM smoke check uses the original output path.
The isolated low-level tools use py65 NMOS 6502 instruction execution
and immediate DMA modeling, without initializing the Scheme bootstrap.
VICE checks expected results/errors and required collection events, with
an emulated-cycle limit. The JSON fields `max_steps` and `max_vstack_bytes`
are py65 harness assertions; VICE does not measure those instruction-count
or stack-high-water bounds. Completing the long tail-call cases does
exercise the runtime's enforced 4 KiB stack limit.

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
The upstream profile conservatively uses ASCII even though this runtime
also represents Latin-1 characters. Additional authored tests cover
Latin-1 UTF-8 conversion.

The retained upstream source mentions 211 of the 238 base exports;
the audit names the other 27. Export presence is checked separately,
and targeted suites supplement the upstream tests. Neither identifier
mentions nor passing examples prove exhaustive semantic coverage.

## Practical validation limits

There are no known unfinished required language features in this release.
Passing these suites is substantial regression evidence, not formal
certification. Physical C64/Commodore 64 Ultimate hardware has not been
tested; machine integration was checked in VICE. Startup executes about
686 million CPU cycles because the complete Scheme bootstrap runs on
the 6510. This is roughly 11-12 minutes at stock 1 MHz; the supplied
launcher temporarily enables warp for that stage.
