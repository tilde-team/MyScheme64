# Heap and memory statistics

MyScheme keeps Scheme objects in the 16 MiB REU. Import the heap library to
inspect its allocator and request a garbage collection:

```scheme
(import (scheme base) (myscheme heap))
(heap-free-cells)
(heap-free-bytes)
(heap-stats)
```

There are **32,767 allocatable cells of 8 bytes each**, or **262,136 bytes**.
The physical heap occupies REU addresses `$FC0000` through `$FFFFFF`; its
first eight bytes are reserved. The rest of the REU serves other runtime
storage and the public raw REU interface. These statistics describe the
Scheme heap, rather than all 16 MiB as one pool of interchangeable memory.

## Quick measurements

All the following procedures take no arguments:

| Procedure | Result |
| --- | --- |
| `(heap-total-cells)` | Allocator capacity: `32767`. |
| `(heap-used-cells)` | Cells currently allocated, including garbage not yet collected. |
| `(heap-free-cells)` | Cells on the allocator's free list. |
| `(heap-total-bytes)` | Allocator capacity: `262136.0`. |
| `(heap-used-bytes)` | Allocated cells multiplied by eight. |
| `(heap-free-bytes)` | Free cells multiplied by eight. |
| `(gc-count)` | Number of completed garbage collections since startup. |
| `(gc)` | Collect garbage and return the free-cell count after collection. |

The cell-count and collection-count queries read maintained counters, so they
do not scan the heap. Reading a counter allocates its numeric result. Byte
helpers also allocate while evaluating their arithmetic. Measurements are
taken before allocating the returned value; consecutive queries need not add
up to the capacity because evaluation between them consumes cells.

Byte counts are deliberately inexact numbers: the full capacity exceeds the
implementation's exact-integer range. Multiplication uses `8.0` to avoid
16-bit integer overflow. These byte counts are nevertheless represented
exactly by MyScheme's floating-point format. Cell counts remain exact integers.
The collection counter saturates at `65535`; results above `32767` use an
inexact number to preserve their positive value.

## A coherent report

`(heap-stats)` returns an association list. Its counts and type histogram all
describe the same instant, before the procedure allocates the returned report.

```scheme
(define report (heap-stats))
(cdr (assq 'free-cells report))
(cdr (assq 'free-bytes report))
(cdr (assq 'collections report))
(cdr (assq 'by-type report))
```

| Key | Value |
| --- | --- |
| `total-cells` | `32767`. |
| `used-cells` | Number of allocated cells. |
| `free-cells` | Number of free cells. |
| `total-bytes` | `262136.0`. |
| `used-bytes` | `used-cells` times `8.0`. |
| `free-bytes` | `free-cells` times `8.0`. |
| `cell-bytes` | `8`. |
| `collections` | Completed collection count. |
| `by-type` | Association list of allocated cell counts by object type. |

In a single report, `used-cells + free-cells = total-cells`, and the sum of
the `by-type` counts equals `used-cells`. The report scans all 32,767 cells;
use `heap-free-cells` for frequent measurements in a running computation.

Neither reporting procedure explicitly requests a collection. Constructing a
report allocates lists and numbers, so ordinary automatic collection can occur
if necessary. The captured numbers survive that collection unchanged. The
report itself uses heap space after the measured instant, and retaining old
reports keeps that space allocated. As with any allocating operation, a full
heap of reachable objects can prevent construction of a report.

## Finding what uses cells

`(heap-by-type)` returns only the type association list. To examine a coherent
report that you already have, use its `by-type` entry instead:

```scheme
(define types (cdr (assq 'by-type (heap-stats))))
(cdr (assq 'pairs types))
(cdr (assq 'text-chunks types))
(cdr (assq 'vectors types))
(cdr (assq 'inexact-reals types))
```

Each count is a number of eight-byte cells. The labels are:

```scheme
pairs exact-integers symbols strings booleans nulls primitives closures
characters eof unspecified environments text-chunks continuations
multiple-values parameters errors control-packets winders vectors
bytevectors ports records record-types reserved-25 reserved-26
reserved-27 reserved-28 reserved-29 syntax identifiers locations
core-syntax inexact-reals unknown
```

The reserved labels normally have zero counts. `unknown` collects any
unrecognized future object tags. Free cells appear in `free-cells`, rather
than in the allocated-type list. Static values stored outside the dynamic
heap do not contribute a cell to this histogram.

Types describe the implementation's storage, including internal objects:

* A vector or bytevector uses a header and a backing list with one pair per
  element. Its storage therefore appears under both its own type and `pairs`.
  Referenced Scheme values may require additional cells.
* A string or symbol uses a header and `text-chunks` cells. Each text cell
  holds up to four payload bytes. Strings and symbol names share this storage
  category. Interned symbols remain rooted for the session.
* Closures, environments, syntax and locations include the loaded Scheme
  libraries and definitions as well as objects created by your program.

The report counts allocated objects, not variable ownership. Shared objects
are counted once, and it cannot attribute a cell to one variable or function.
Unreachable objects stay allocated until a collection. Use `(gc)` before a
report when you want an estimate of the currently reachable working set:

```scheme
(gc)
(heap-stats)
```

The collector also scans machine registers and stack memory conservatively.
A stale value that looks like a heap handle can temporarily keep an otherwise
unreachable object alive. Dropping a reference and collecting does not promise
that every obsolete object is reclaimed immediately.

## Comparing a workload

This example keeps a vector alive, then drops it and requests collection. Expect a
change larger than the vector header because its elements use backing pairs
and evaluating these expressions also uses memory.

```scheme
(gc)
(define before (heap-free-cells))
(define samples (make-vector 1000 0))
(- before (heap-free-cells))

(set! samples #f)
(gc)
(heap-free-cells)
```

Use the type report to see the vector's backing storage. Do not assume every
observed delta belongs to the data alone: evaluation creates temporary values,
and retained reports, definitions and interned names also occupy cells.

## Raw REU buffers and C64 RAM

The public raw REU area is `$000000` through `$EFFFFF`: 15 MiB, exposed as
480 banks of 32,768 bytes. It is separate from the Scheme heap. Writing raw
REU bytes does not allocate Scheme cells, and the runtime does not maintain
a free-space counter for your raw buffers. Track their addresses and lengths
in your own buffer allocator. Reserve only this public area; the upper
1 MiB belongs to MyScheme's runtime.

| Memory | Address range | Use |
| --- | --- | --- |
| REU | `$000000` to `$EFFFFF` | 15 MiB of public raw buffers, managed by your program. |
| REU | `$F00000` to `$FBFFFF` | 768 KiB reserved for bootstrap assets, graphics, fill work, indexes, collector and other runtime scratch. |
| REU | `$FC0000` to `$FFFFFF` | 256 KiB object heap; eight bytes reserved, 262,136 bytes allocatable. |
| C64 RAM | `$0801` to below `$B800` | BASIC launch stub, native machine code and resident data. |
| C64 RAM | `$B800` to `$BFFF` | 2 KiB cache containing eight REU heap pages. |
| C64 RAM | `$C000` to `$CD3F` | Input/token buffers, source cache, profile scratch, intern and datum-label tables. |
| C64 RAM | `$E000` to `$EFFF` | 4 KiB Scheme value stack. |
| C64 RAM | `$F000` to `$FFFF` | 4 KiB source buffer for embedding and native tests. |

Native machine code, C64 buffers, the heap cache and the execution stack use
C64 RAM rather than allocatable REU cells. Their fixed reservations are not
subtracted from `heap-free-bytes`; the type histogram is not a C64 RAM map.
Graphics presentation temporarily saves `$CC00` to `$FFFF` to private REU
storage and restores it before Scheme evaluation resumes.
Resetting or restarting MyScheme resets its heap and collection statistics.
