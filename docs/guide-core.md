# Getting started with MyScheme

MyScheme is a native Scheme interpreter for the Commodore 64, VICE, and
Commodore 64 Ultimate. A 16 MiB REU is required. Scheme evaluation, number
calculations, graphics, and plotting execute on the C64. The Windows tools
assemble programs, prepare disk images, and test the emulator; they are not
an execution backend for Scheme calculations.

This guide describes the December 2026 build with finite floating point,
graphics, native plots, timing, heap statistics, and Ultimate turbo controls. It documents the
implemented interface and its practical limits. Passing the supplied tests
is regression evidence, not formal certification of every R7RS behavior.

## Release files and first launch

Use the files in the sibling `MyScheme` release folder. `MyScheme64` contains
the development source. Both contain the source needed to rebuild the
interpreter, but the ready-to-run release is `MyScheme`.

| File | Purpose |
| --- | --- |
| `myscheme.prg` | Unified self-contained executable for C64, Ultimate and VICE. |
| `myscheme.d64` | Release disk containing `MYSCHEME` first, followed by Scheme examples. |
| `run-vice.ps1` | Launch the unified PRG with a 16 MiB REU. |
| `examples/plot-gallery.scm` | Four-panel plotting example. |
| `examples/plots-2d.scm`, `examples/plots-3d.scm` | More plotting examples. |
| `build/release-validation.json` | Build hashes and matching test reports. |
| `SHA256SUMS.json` | Checksums for the packaged release files. |

In PowerShell, open the `MyScheme` folder and run:

```powershell
./run-vice.ps1
```

The launcher enables the 16 MiB REU and uses VICE warp during
initialization. It returns to normal speed at the first input request.
Its default emulator is the sibling
`GTK3VICE-3.10-win64/bin/x64sc.exe`; `-Vice` accepts another executable.
The ordinary launcher does not automatically attach the example disk.
Attach `myscheme.d64` to drive 8 in VICE to use the examples.

For manual VICE startup, enable REU emulation and select 16384 KiB. Attach
the release D64 to an emulated 1541 or 1541-II drive as device 8. From BASIC:

```basic
LOAD "MYSCHEME",8,1
RUN
```

The PRG starts at BASIC address 2049 and uses `SYS 2064` internally. When
loading a loose PRG through VICE, use its normal PRG autostart facility.
Run the packed `myscheme.prg`; `build/myscheme-native.prg` is an intermediate
image used by the build, not the complete standalone application.

On an Ultimate, enable a 16 MiB REU, mount the D64 on its emulated 1541
drive, and load the same PRG. Enable "C64U Turbo Registers" in the Ultimate
Turbo Control menu ("U64 Turbo Registers" on older boards) to permit startup
acceleration. The unified loader requests hardware speed index 15 when the
registers are exposed. It leaves unavailable hardware untouched, so ordinary
VICE uses its configured speed. If software control is disabled on the
Ultimate, its menu speed remains in effect. Physical Ultimate clock changes
have not been tested. Stock-speed initialization and complex plots are slow,
so VICE warp or Ultimate turbo is useful.

Wait for the MyScheme banner and the `>` prompt. Reset the emulated or
physical C64 to exit the interpreter. Reset discards the current Scheme
environment and raw REU contents must be treated as volatile.

## Your first interactive session

Type each form and press Return. The examples show source only; omit any
printed result or explanatory comment when typing.

```scheme
(+ 20 22)
(define radius 5)
(* radius radius)
(list 'answer (+ 20 22))
```

The results are `42`, an unspecified definition result, `25`, and
`(answer 42)`. MyScheme normally suppresses an unspecified result, so a
definition may simply produce another prompt. Several complete forms may
be placed in one submission; their ordinary values are printed in order.

An unfinished parenthesized form, string, escaped identifier, or block
comment continues across lines. Enter a small definition over several
lines like this:

```scheme
(define (sum-to n)
  (let loop ((i n) (total 0))
    (if (= i 0) total
        (loop (- i 1) (+ total i)))))
(sum-to 10)
```

The answer is `55`. The iterative call is in tail position: it does not
keep a growing chain of pending Scheme returns. Non-tail recursion such
as `(+ 1 (recur ...))` still consumes the finite continuation stack.

The interactive submission buffer holds 1791 payload bytes plus its
terminator. Inserted continuation newlines count toward that total. An
oversized entry reports `INPUT TOO LONG`. Put larger programs in a SEQ
source file and use `include`. Large included programs also need enough
heap for their parsed forms and evaluation state.

The C64 editor and Scheme character values are different encodings.
Unshifted PETSCII letters are normalized to ASCII lower case for Scheme;
shifted letters can supply uppercase. This normalization also applies
inside typed strings. Use escapes such as `\x41;` when an exact character
value matters. Existing source files use their actual source bytes.
On the C64/C64U keyboard, Shift+asterisk supplies Scheme backquote. Its
PETSCII graphics glyph is normalized to ASCII 96 before reading the form,
including inside typed strings and character literals. Commodore-logo + @
supplies underscore (ASCII 95); the left-arrow shortcut also remains valid.
Console output renders underscores with PETSCII 164, the low-line glyph.
Source-file bytes and redirected output retain their ASCII values. The
backquote still displays the C64 graphics glyph during line editing.
The KERNAL screen editor handles ordinary current-line editing before
Return. Do not assume a command history or multi-line editing facility.

## Values, source notation, and printing

Parentheses build applications and lists. The first element of an
application names a procedure or syntax form. A bare identifier looks up
a binding; quotation asks for data instead.

```scheme
(define color 'blue)
color
'color
'(red green blue)
(cons 'head 'tail)
```

The last value is a dotted pair, `(head . tail)`. The empty list is `'()`.
Only `#f` counts as false in tests; `0`, `""`, and `'()` are true.
Booleans also accept the long spellings `#true` and `#false`.

| Kind | Examples |
| --- | --- |
| Exact integer | `42`, `-32768`, `#b101010`, `#o52`, `#x2a` |
| Inexact real | `1.25`, `.5`, `-2e3`, `#i42`, `#i#x10000` |
| Character | `#\a`, `#\space`, `#\newline`, `#\x41` |
| String | `"hello"`, `"line\nnext"`, `"A=\x41;"` |
| Symbol | `'sample`, `'\|two words\|`, `'\|123\|` |
| List or pair | `'(1 2 3)`, `'(a . b)` |
| Vector | `#(1 2 3)` or `(vector 1 2 3)` |
| Bytevector | `#u8(0 42 255)` or `(bytevector 0 42 255)` |

Exact integers are signed 16-bit values. Inexact reals use the finite
five-byte C64 BASIC format, with about nine decimal digits. Write
`32768.0` or `#i32768` when a large inexact integer is intended; the bare
integer `32768` exceeds the exact range. The numeric chapter explains
arithmetic, explicit exactness, precision, ratios, and serialization.

Named characters are `alarm`, `backspace`, `delete`, `escape`, `newline`,
`null`, `return`, `space`, and `tab`. Strings support escaped quote,
backslash, `\n`, `\r`, `\t`, `\a`, `\b`, and hexadecimal escapes
`\xHH;`. A backslash followed by a line ending and surrounding intraline
whitespace continues a string without inserting the physical newline.
Characters cover U+0000 through U+00FF; strings and symbols hold at most
255 character bytes. This is Latin-1-sized storage, not full Unicode.
The C64 console uses PETSCII and its own font; representing a character
does not guarantee that its Unicode glyph appears on the screen.

Semicolon comments run to the end of a line. `#| ... |#` block comments
nest. `#;` skips the next datum, including a whole list. Identifiers are
normally case sensitive. `#!fold-case` and `#!no-fold-case` change reader
folding; vertical-bar identifiers preserve spelling. Use ordinary lowercase
ASCII for portable filenames and routine interactive identifiers.

Quasiquotation constructs data while evaluating selected parts:

```scheme
(define middle '(2 3))
`(1 ,@middle ,(+ 2 2))
```

The result is `(1 2 3 4)`. Comma is `unquote`; comma-at is
`unquote-splicing`. These forms have meaning inside quasiquotation.

`write` produces external Scheme notation. `display` prints a string's
contents without quotes. The REPL uses write-style output. Use
`number->decimal-string` for short floating-point display text; ordinary
number serialization may use a bit-preserving `#iN/D` form.

Cycles and shared structure use datum labels:

```scheme
(define loop-data (cons 'a '()))
(set-cdr! loop-data loop-data)
(write loop-data)
(newline)
```

The printed form is `#0=(a . #0#)`. Labels are local to one outer datum;
use nonnegative label numbers 0..32767, with at most 64 distinct labels.
A label
must already be defined when referenced; forward references, duplicate
definitions, and a label that merely names itself are rejected. `write`
labels cycles, `write-shared` also preserves acyclic sharing, and
`write-simple` can loop on cyclic structures. Do not use ordinary list
traversals on a cycle unless the procedure explicitly supports it.

# Writing Scheme programs

## Bindings, procedures, and control flow

Use `define` for top-level names or internal definitions. A procedure
definition is shorthand for a `lambda`. Bindings are lexical: a procedure
remembers the environment in which it was created.

```scheme
(define (make-counter start)
  (let ((value start))
    (lambda ()
      (set! value (+ value 1))
      value)))
(define next-count (make-counter 40))
(list (next-count) (next-count))
```

The result is `(41 42)`. `set!` updates an existing binding; it does not
declare a new name. Use distinct names for experimental procedures rather
than overwriting the standard procedures you still want to call.

Fixed and variable argument lists are supported:

```scheme
(define (first-and-rest first . rest) (list first rest))
(first-and-rest 1 2 3)
(apply + '(10 20 12))
```

The results are `(1 (2 3))` and `42`. The procedure argument limit is 255.

`let` evaluates initializers in the surrounding environment; its bindings
are then visible in the body. `let*` permits later initializers to use
earlier bindings. `letrec` and `letrec*` establish recursive bindings;
use `letrec*` when sequential initialization dependencies matter. Named
`let` provides a local tail-recursive loop.

`if` selects a branch. `and` and `or` short-circuit and can return values
other than booleans. `cond` tests clauses in order, while `case` compares
a key with listed datums. `when` and `unless` are convenient conditional
sequences. `begin` groups a sequence. `do` supplies an iteration form:

```scheme
(do ((i 0 (+ i 1))
     (total 0 (+ total i)))
    ((= i 10) total))
```

This returns `45`. The step expressions see the previous iteration's
bindings. Avoid depending on unspecified evaluation ordering of unrelated
procedure arguments or `let` initializers; use `let*` or a sequence when
side-effect order matters.

## Collections and mutable data

Lists link pairs. `car` selects the first field and `cdr` selects the
remaining field. `list-ref` and `list-tail` use zero-based indices.
`set-car!`, `set-cdr!`, and `list-set!` mutate existing storage. Use fresh
storage from constructors or copies when mutation is intended; portable
Scheme programs do not modify quoted constants.

```scheme
(define items (list 10 20 30))
(list-set! items 1 42)
(map (lambda (x) (+ x 1)) items)
(assoc 'green '((red . 1) (green . 5) (blue . 6)))
```

The map result is `(11 43 31)` and the association result is `(green . 5)`.
Membership operations return a matching tail, not merely true. Association
operations return a matching pair. Their q/v variants use `eq?`/`eqv?`;
`member` and `assoc` default to structural `equal?` and accept an optional
comparison procedure.

Vectors hold arbitrary Scheme values. Bytevectors hold exact byte values
0 through 255. A vector index must be within the existing length; assignment
does not automatically grow the collection.

```scheme
(define samples (vector 10 20 30))
(vector-set! samples 1 42)
(vector->list samples)
(define bytes (make-bytevector 4 0))
(bytevector-u8-set! bytes 2 255)
(bytevector-u8-ref bytes 2)
```

Strings hold characters, rather than bytes with an arbitrary encoding.
Use bytevectors for raw files, binary data, and UTF-8 byte sequences.

```scheme
(define text (string-copy "abc"))
(string-set! text 1 #\x)
(string->list text)
(utf8->string (string->utf8 "hello"))
```

The first result is `(#\a #\x #\c)`. UTF-8 conversion handles this
implementation's U+0000..U+00FF repertoire. It rejects malformed UTF-8 and
cannot produce a character outside that range.

Sequence slicing uses a start index inclusive and an end index exclusive.
When omitted, start defaults to zero and end to the sequence length.
Copy operations create fresh sequence storage. Copy-into operations use
an existing destination; they handle overlapping source/destination ranges.
`map`, `string-map`, and `vector-map` construct results. Their `for-each`
counterparts are for side effects. With several sequences, mapping stops
at the shortest sequence. Sizes are limited by exact indices and the
available heap, even when a constructor accepts a large length.

## Records

`define-record-type` declares a fresh type, constructor, predicate, field
accessors, and optional field mutators. Each evaluation creates a distinct
type; a record of another type is rejected by its accessors.

```scheme
(define-record-type <point>
  (make-point x y)
  point?
  (x point-x set-point-x!)
  (y point-y set-point-y!))
(define pt (make-point 20 22))
(set-point-x! pt 42)
(list (point? pt) (point-x pt) (point-y pt))
```

The result is `(#t 42 22)`. Constructor arguments select and order the
fields initialized by that constructor. Initialize any field before
depending on its value. Records print diagnostically rather than as
portable source that reconstructs their type.

## Hygienic macros

Use `define-syntax` and `syntax-rules` for pattern-based macros. `_` is a
pattern wildcard. `...` repeats patterns and template elements. Identifiers
listed after `syntax-rules` are literal bindings rather than pattern
variables. Rules are tried in order.

```scheme
(define-syntax collect
  (syntax-rules ()
    ((_ value ...) (list value ...))))
(collect 20 22)
```

The result is `(20 22)`. A hygienic macro does not capture an unrelated
caller binding simply because it uses the same temporary name:

```scheme
(define-syntax swap!
  (syntax-rules ()
    ((_ a b)
     (let ((temp a))
       (set! a b)
       (set! b temp)))))
(let ((temp 1) (x 42))
  (swap! temp x)
  (list temp x))
```

This returns `(42 1)`. Introduced procedure names also retain their
definition-site bindings. `let-syntax` defines local macros whose
transformers see the enclosing context; `letrec-syntax` permits recursive
local syntax bindings. Nested and nonfinal ellipses, dotted patterns,
vector patterns/templates, and custom ellipsis identifiers are supported.
Malformed patterns, mismatched repetition lengths, or an invocation with
no matching rule raise an error. Macro expansion allocates Scheme data;
keep deeply nested/generated forms modest on this machine.

## Multiple values and continuations

`values` returns zero or more values to a consumer that expects them.
Use `call-with-values`, `define-values`, `let-values`, or `let*-values` to
receive them. Do not treat multiple values as an automatically constructed
list.

```scheme
(call-with-values (lambda () (values 20 22)) +)
(let-values (((a b) (values 20 22))) (+ a b))
```

Both return `42`. The receiving formal argument list controls how many
values are accepted. Dotted or single-identifier formals can collect the
remaining values.

`call/cc` is an alias for `call-with-current-continuation`. Its procedure
receives a continuation representing the rest of the current computation.
Calling that continuation transfers control; pending work on the abandoned
path does not continue.

```scheme
(call/cc
  (lambda (escape)
    (+ 1 (escape 42))))
```

This returns `42`, rather than `43`. Continuations are first-class,
reusable procedures. This bounded example invokes one more than once:

```scheme
(let ((saved #f) (count 0))
  (let ((answer
         (+ 1 (call/cc
                (lambda (k) (set! saved k) 9)))))
    (set! count (+ count 1))
    (if (< count 3) (saved 41) answer)))
```

The final result is `42`. Capturing a continuation copies the active
explicit stack into heap data, so keeping many large continuations retains
heap storage. Invoking a saved continuation can repeat later expressions
from its original submission, including side effects. It is not a general
"undo" command.

`dynamic-wind` calls a before thunk, a body thunk, and an after thunk.
The before/after thunks also run when continuation transfers enter or leave
the dynamic extent. Use this for state that must follow control transfers:

```scheme
(let ((path '()))
  (define (add x) (set! path (cons x path)))
  (dynamic-wind
    (lambda () (add 'enter))
    (lambda () (add 'body))
    (lambda () (add 'leave)))
  (reverse path))
```

The normal result is `(enter body leave)`. The body's values are preserved.

## Parameters and exceptions

A parameter is a procedure: call it with no argument to read its current
value and with one argument to set it. An optional converter validates or
normalizes new values. `parameterize` temporarily changes parameter
bindings and restores the appropriate values across continuation transfers.

```scheme
(define level (make-parameter 1 abs))
(parameterize ((level -42)) (level))
(level)
```

The results are `42` and `1`. The current input, output, and error ports
are parameters too.

Use `guard` for ordinary error recovery. A raised condition may be any
Scheme object; `error` constructs an error object with a message and
irritants. Test `error-object?` before reading those properties.

```scheme
(guard (condition
        ((error-object? condition)
         (error-object-message condition))
        (else "other condition"))
  (error "example failure" 20 22))
```

This returns `"example failure"`. A native type/range/domain error usually
has the generic message `"implementation error"`; read/file error
predicates distinguish those categories where applicable.

`with-exception-handler` installs a low-level handler around a thunk.
For a noncontinuable `raise`, the handler must transfer control, typically
using an escape continuation or `guard`; simply returning raises another
noncontinuable exception. A handler for `raise-continuable` can return
values to the signaling expression.

Severe heap or stack exhaustion may bypass Scheme handlers because there
is insufficient storage to construct an error object or handler frame.
The interpreter falls back to the REPL. Do not depend on `guard` to recover
from every resource exhaustion.

# Input, output, disks, and libraries

## Ports and in-memory I/O

A port is an input/output endpoint. Textual ports carry characters and
datums; binary ports carry byte values. Use the matching operations.
Most reading/writing procedures default to the current corresponding port
when the optional port is omitted.

```scheme
(define input (open-input-string "20 22"))
(list (read input) (read input) (eof-object? (read input)))
(close-input-port input)
```

The list is `(20 22 #t)`. End of input is a distinct EOF object, not `#f`
and not the empty list. Test with `eof-object?`. `peek-char`/`peek-u8` do
not consume their next value; the corresponding `read` operation does.

```scheme
(define output (open-output-string))
(display "answer=" output)
(write (+ 20 22) output)
(get-output-string output)
```

The result is `"answer=42"`. The accumulated output must fit the string
limit. Binary memory ports use `open-input-bytevector`,
`open-output-bytevector`, and `get-output-bytevector`.

`read-line` removes a line ending and recognizes LF, CR, and CRLF.
`read-string`/`read-bytevector` return up to a requested count, a shorter
sequence at EOF, or EOF if nothing could be read. A zero count returns an
empty sequence. Counts can be larger than the string limit when the input
ends earlier; any actual returned string must still fit 255 bytes.
`read-bytevector!` fills a selected range and returns the number of bytes
read, or EOF if none were read. Output slices likewise use inclusive start
and exclusive end indices.

`close-port` closes either direction; direction-specific variants require
the corresponding port type. `call-with-port` calls its procedure with
the port and closes it on ordinary return, preserving returned values.
Do not assume it provides an after action on every nonlocal escape; use
appropriate dynamic control if guaranteed cleanup on such transfers is
needed. Close disk ports promptly to return their finite channels.

## C64 sequential files

Native disk helpers are available in the interactive environment even
though `(scheme file)` is not registered. They work through C64 DOS on
device 8, not the host Windows filesystem. Use an emulated 1541/1541-II
drive and a mounted D64. The validated path needs compatible DOS `M-R`
channel metadata; arbitrary IEC or host-directory backends are not
guaranteed to work.

Use plain Commodore DOS filenames of at most 16 characters. The helper
uppercases ASCII lowercase names and supplies the SEQ type/open mode.
Do not add `,s,r` or `,s,w` yourself. Empty names, spaces/control characters,
commas, and wildcard characters are rejected. Up to eight file data
channels are available. A newly created output name should not already
exist; an existing name can cause a file error rather than automatic
replacement.

This example creates a new SEQ file, closes it, then reads its values:

```scheme
(define disk-out (open-output-file "demo-data"))
(write '(20 22) disk-out)
(newline disk-out)
(close-output-port disk-out)
(define disk-in (open-input-file "demo-data"))
(read disk-in)
(close-input-port disk-in)
```

The read result is `(20 22)`. Binary file helpers use
`open-binary-input-file` and `open-binary-output-file`, with `read-u8`,
`write-u8`, and bytevector operations. `call-with-input-file` and
`call-with-output-file` open a port, call a procedure, and close it on
ordinary return. `with-input-from-file` and `with-output-to-file` temporarily
bind the current port while calling a no-argument thunk. `file-exists?`
tests opening a file; `delete-file` scratches a named file. Use deletion
only on files you intend to remove.

For program source, save ordinary ASCII Scheme text as a SEQ file. Its
filename may end in `.scm`, but the Commodore file type remains SEQ.
Include the source in the current lexical context:

```scheme
(include "program.scm")
```

`include-ci` reads with case folding. Several filenames may be supplied;
their forms are included in order. On the release example disk:

```scheme
(include "plot-gallery.scm")
```

The gallery displays four panels and waits for a key. The other example
files are `plots-2d.scm` and `plots-3d.scm`. Rendering can take substantial
time at stock speed. A host path such as `C:\...` is not a valid way to
open a Windows file from Scheme.

## Standard libraries and user libraries

The interactive environment preloads the usual procedures. Explicit
imports make dependencies clear and are required inside a user library.
The provided standard libraries are:

| Library | Exports/purpose |
| --- | --- |
| `(scheme base)` | The 238-entry base syntax/procedure interface below. |
| `(scheme read)` | `read`. |
| `(scheme write)` | `display`, `write`, `write-shared`, `write-simple`. |
| `(scheme eval)` | `environment`, `eval`. |
| `(scheme repl)` | `interaction-environment`. |
| `(scheme inexact)` | Twelve real-number math/predicate procedures. |
| `(scheme time)` | `current-jiffy`, `jiffies-per-second`, `current-second`. |

Custom libraries are `(myscheme numeric)`, `(myscheme graphics)`,
`(myscheme plot)`, `(myscheme time)`, and `(myscheme heap)`. The timing chapter explains
the `time` macro, elapsed-clock limits, and calendar calibration.
REU and native file helpers remain interactive
extensions; no `(myscheme reu)` library is registered. Other optional
standard libraries are omitted, including `(scheme case-lambda)`,
`(scheme char)`, `(scheme complex)`, `(scheme cxr)`, `(scheme file)`,
`(scheme lazy)`, `(scheme load)`, `(scheme process-context)`, and `(scheme r5rs)`.
Some extra interactive helper procedures may exist
without constituting a complete registered optional library.

```scheme
(define-library (demo arithmetic)
  (export answer)
  (import (scheme base))
  (begin
    (define (answer) (+ 20 22))))
(import (demo arithmetic))
(answer)
```

The answer is `42`. A library keeps unexported bindings private.
Instantiation is lazy and occurs once when imported. Circular imports
are rejected. Library declarations support `export`, `import`, `begin`,
`include`, `include-ci`, `include-library-declarations`, and `cond-expand`.
An export can rename a binding with `(rename internal external)`.

Import sets can select, exclude, prefix, or rename names:

```scheme
(import (prefix (only (scheme base) + *) number:))
(number:+ 20 22)
```

The other forms are `(except library names ...)` and
`(rename library (old new) ...)`. Imports share live binding locations,
so an exported library procedure sees updates made inside its library.
Imported bindings themselves are protected against assignment and
conflicting imports in the same environment are errors. Prefer prefixes
when combining libraries with the same exported names.

`cond-expand` checks implementation features or library availability:

```scheme
(cond-expand
  ((and c64 reu) 'c64-with-reu)
  (else 'other-system))
```

`features` returns `(r7rs myscheme64 c64 reu little-endian)`. Requirements
can use `and`, `or`, `not`, and `(library library-name)`.

`eval` evaluates a datum, not a source string. Import the environment
operations for portable usage:

```scheme
(import (scheme eval) (scheme repl))
(eval '(+ 20 22) (environment '(scheme base)))
```

This returns `42` in a fresh environment containing that library's
bindings. User globals are not automatically visible there. Use
`(interaction-environment)` to refer to the interactive environment.
To evaluate source text, first read its datum from a textual port.

# Raw REU storage and resource management

## REU byte-access API

The REU is larger than the C64's address space. Public access uses a
bank and offset, each representable by an exact 16-bit integer. A public
bank is 32768 bytes; it is a logical API bank rather than a 65536-byte
hardware bank. The three procedures are:

| Signature | Meaning |
| --- | --- |
| `(reu-bank-count)` | Returns `480`. |
| `(reu-u8-ref bank offset)` | Reads one byte, returning an exact integer. |
| `(reu-u8-set! bank offset byte)` | Writes one byte; result unspecified. |

Banks are 0..479, offsets 0..32767, and bytes 0..255. All arguments must
be exact integers. Byte addressing is `bank * 32768 + offset`; the first
public byte is `$000000`, the last is `$EFFFFF`. Public capacity is
15 MiB. The remaining 1 MiB is private interpreter/graphics storage and
the API rejects attempts to address it.

```scheme
(reu-u8-set! 10 0 20)
(reu-u8-set! 10 1 22)
(+ (reu-u8-ref 10 0) (reu-u8-ref 10 1))
```

This returns `42`. Allocate a range in your own application and keep a
record of which ranges your data uses. Read only bytes you have initialized;
power-on contents are unspecified. The runtime does not provide a
public REU allocator or persistent filesystem. Do not assume contents
survive reset, emulator restart, or replacement of the REU image.

A small bytevector transfer can be written in Scheme:

```scheme
(define (store-bytes bank start bytes)
  (do ((i 0 (+ i 1)))
      ((= i (bytevector-length bytes)))
    (reu-u8-set! bank (+ start i)
      (bytevector-u8-ref bytes i))))
(store-bytes 10 100 #u8(10 20 30 40))
(reu-u8-ref 10 102)
```

The result is `30`. This example requires the whole transfer to remain
within one bank. For a cross-bank transfer, explicitly wrap offset 32767
to offset 0 of the next bank; do not try to construct the exact integer
32768 in an intermediate expression. Per-byte interpreted loops are
suited to modest transfers. There is no public bulk DMA procedure in
this release.

Raw REU bytes are not Scheme heap cells and are not traced by the garbage
collector. Saving an internal object handle as two raw bytes does not keep
that object alive, and its value may later be reused. Serialize application
data explicitly instead of treating raw bytes as durable Scheme pointers.

## Resource limits and practical habits

| Resource | Limit |
| --- | --- |
| Required REU | 16 MiB. |
| Public raw REU | 480 logical banks of 32768 bytes, 15 MiB total. |
| Scheme heap | 32767 eight-byte cells, shared by all Scheme objects. |
| Exact integer range | -32768..32767. |
| Character repertoire | U+0000..U+00FF. |
| String/symbol length | 255 characters/bytes. |
| Procedure arguments | 255. |
| Reader frames | 47 active container/quotation/comment frames. |
| Datum labels | 64 per read. |
| Scheme value/continuation stack | 4096 bytes. |
| Interactive submission | 1791 payload bytes plus terminator. |
| Embedding source buffer | 4095 payload bytes plus terminator. |
| `equal?` compared-object combinations | 16384. |
| Open disk data files | Up to eight. |

Most heap cells are not free after bootstrap: the interpreter's Scheme
libraries and plotting definitions occupy part of the same heap as your
data. A 16 MiB REU therefore does not mean a 16 MiB Scheme object heap.
Use `(heap-free-cells)` for a quick counter, or import `(myscheme heap)`
and call `(heap-stats)` for a coherent count and object-type histogram.
The Heap and memory statistics chapter explains these measurements.
Large vectors/lists, retained plot scenes, strings, and captured
continuations compete for those cells. Interned symbols persist for the
session, so generating unlimited fresh symbol names eventually exhausts
storage even after other data becomes unreachable.

The collector runs automatically. The interactive extension `(gc)` requests
a collection; it does not make reachable data disappear. Drop references
to large obsolete structures, keep plot sample/grid sizes modest, use
tail-recursive loops, and avoid accumulating saved continuations. Write
raw numeric/sample payloads into your allocated public REU ranges when a
compact byte representation is more appropriate than Scheme objects.

Do not poke interpreter RAM or the private REU region. That region holds
bootstrap assets, framebuffers/backups, flood-fill work data, equality/GC/
binding/writer workspaces, and the object heap. The graphics viewer saves
and restores high RAM so ordinary procedures and continuations survive
presentation; it does not create a separate unlimited application heap.

## Diagnosing errors

An unhandled implementation error returns to the prompt. The compact
legacy display prints `ERROR ` followed by a single character derived
from the error number. Codes 1..9 display as those digits; code 10 displays
`ERROR :`, and code 11 displays `ERROR ;`.

| Internal code | Typical cause |
| --- | --- |
| 1 | Malformed syntax or reader input. |
| 2 | Incorrect argument type, such as `(car 1)`. |
| 3 | Incorrect number of arguments. |
| 4 | An unbound identifier. |
| 5 | Heap exhaustion. |
| 6 | Explicit stack exhaustion. |
| 7 | Numeric overflow. |
| 8 | Division by zero. |
| 9 | An index, length, byte, or other argument outside its range. |
| 10 | Implementation restriction, unsupported representation, or a raised user error. |
| 11 | Input or file-path failure. |

The raw numeric code is not a substitute for Scheme exception categories.
Use `guard`, `error-object?`, `read-error?`, and `file-error?` when writing
error-aware programs. For an unexpected failure, retry a small isolated
form, check spelling/parentheses/types/ranges, and check whether an exact
intermediate exceeded 32767. If a disk operation fails, verify the D64,
device 8, compatible drive, plain filename, available channels, and that
an output file of the same name does not already exist.

If the gallery appears unresponsive before showing its image, it may
still be computing. Use VICE warp or configured Ultimate turbo. Once the
image is visible, a key returns to the text interpreter. If a non-tail
recursion or oversized retained scene exhausts storage, reset and rerun a
smaller workload if necessary. Reset loses the session's definitions.

# Complete (scheme base) reference

The following categorized inventory covers all 238 names in this build's
`%base-exports` list. Some entries are syntax or auxiliary keywords, not
callable procedures. Square brackets in signatures mean optional
arguments; an ellipsis means repetition, subject to the implementation's
argument/storage limits. `start` is inclusive and `end` is exclusive.
Names ending in `!` mutate state; many such operations return an
unspecified value. Numeric operations use the finite numeric profile
described in this guide rather than an unrestricted numeric tower.

## Core and derived syntax

| Names | Form / purpose |
| --- | --- |
| `quote` | `(quote datum)` or `'datum`: literal data. |
| `quasiquote`, `unquote`, `unquote-splicing` | Backquote, comma, comma-at: construct partly evaluated data. |
| `lambda` | `(lambda formals body ...)`: lexical procedure. |
| `if` | `(if test consequent [alternate])`: conditional selection. |
| `set!` | `(set! name expression)`: update a bound location. |
| `begin` | `(begin form ...)`: evaluate a sequence. |
| `define` | `(define name expression)` or `(define (name args ...) body ...)`. |
| `define-values` | `(define-values formals expression)`: bind multiple results. |
| `let`, `let*` | Parallel or sequential local initialization; named `let` also loops. |
| `letrec`, `letrec*` | Recursive local bindings, with sequential initialization for the starred form. |
| `let-values`, `let*-values` | Bind groups of multiple values, parallel or sequential. |
| `and`, `or` | Short-circuit tests returning the selected operand value. |
| `cond` | `(cond (test result ...) ... (else result ...))`; supports `=>`. |
| `case` | `(case key ((datum ...) result ...) ...)`; supports `=>` and `else`. |
| `when`, `unless` | `(when test body ...)`, `(unless test body ...)`. |
| `do` | `(do ((var init [step]) ...) (test result ...) command ...)`. |
| `define-syntax` | `(define-syntax name transformer)`: bind syntax. |
| `syntax-rules` | Pattern/template macro transformer, including ellipses. |
| `let-syntax`, `letrec-syntax` | Local syntax bindings; recursive local syntax for the latter. |
| `syntax-error` | `(syntax-error message argument ...)`: signal a syntax error. |
| `define-record-type` | Declare a generative record type and its constructor/accessors. |
| `parameterize` | `(parameterize ((parameter value) ...) body ...)`. |
| `guard` | `(guard (condition clause ...) body ...)`: exception recovery. |
| `cond-expand` | Select forms by feature/library requirements. |
| `include`, `include-ci` | Include one or more SEQ source files; latter folds case. |
| `else`, `=>`, `...`, `_` | Auxiliary keyword bindings in the corresponding syntax contexts. |

## Procedures, control, equality, and booleans

| Names | Signature / purpose |
| --- | --- |
| `procedure?` | `(procedure? obj)`: procedure, continuation, or other callable value. |
| `apply` | `(apply proc argument ... final-list)`: call using a final argument list. |
| `call-with-current-continuation`, `call/cc` | `(call/cc proc)`: pass the current continuation to `proc`. |
| `values` | `(values obj ...)`: return zero or more values. |
| `call-with-values` | `(call-with-values producer consumer)`. |
| `dynamic-wind` | `(dynamic-wind before thunk after)`: dynamic entry/exit actions. |
| `make-parameter` | `(make-parameter initial [converter])`. |
| `with-exception-handler` | `(with-exception-handler handler thunk)`. |
| `raise`, `raise-continuable` | Raise a condition; only the latter permits the handler to return. |
| `eq?`, `eqv?`, `equal?` | `(predicate a b)`: identity, equivalence, structural comparison. |
| `boolean?` | `(boolean? obj)`. |
| `boolean=?` | `(boolean=? a b ...)`: compare boolean values. |
| `not` | `(not obj)`: true only when `obj` is `#f`. |
| `features` | `(features)`: implementation feature symbols. |

## Numeric base procedures

| Names | Signature / purpose |
| --- | --- |
| `number?`, `complex?`, `real?`, `rational?` | `(predicate obj)`: numeric classification in the represented subset. |
| `integer?`, `exact-integer?` | `(predicate obj)`: integral number or exact integer. |
| `exact?`, `inexact?` | `(predicate number)`: exactness classification. |
| `=`, `<`, `>`, `<=`, `>=` | `(comparison a b ...)`: compare numbers in sequence. |
| `zero?`, `positive?`, `negative?` | `(predicate number)`: sign test. |
| `odd?`, `even?` | `(predicate integer)`: integer parity. |
| `+`, `*` | `(op number ...)`: sum/product; empty identities are 0 and 1. |
| `-`, `/` | `(op first remaining ...)`: negation/reciprocal or successive operations. |
| `abs`, `square` | `(abs x)`, `(square x)`: magnitude or square. |
| `min`, `max` | `(op number ...)`: one or more operands; mixed exactness yields inexact. |
| `quotient`, `remainder` | `(op n d)`: truncate-toward-zero integer division. |
| `modulo` | `(modulo n d)`: integer remainder with the divisor's sign. |
| `truncate-quotient`, `truncate-remainder`, `truncate/` | `(op n d)`: quotient, remainder, or both values toward zero. |
| `floor-quotient`, `floor-remainder`, `floor/` | `(op n d)`: quotient, remainder, or both values with floor division. |
| `gcd`, `lcm` | `(op integer ...)`: nonnegative greatest common divisor/least common multiple. |
| `numerator`, `denominator` | `(op rational)`: represented rational's components, when representable. |
| `floor`, `ceiling`, `truncate`, `round` | `(op real)`: integral rounding; `round` resolves half ties to even. |
| `rationalize` | `(rationalize x tolerance)`: simple rational approximation within available representation. |
| `expt` | `(expt base exponent)`: exponentiation with checked numeric behavior. |
| `exact-integer-sqrt` | `(exact-integer-sqrt k)`: two values, integer root and remainder. |
| `exact`, `inexact` | `(op number)`: convert exactness when representation permits. |
| `number->string` | `(number->string number [radix])`: bit-preserving external representation. |
| `string->number` | `(string->number string [radix])`: number or `#f`; radix 2, 8, 10, or 16. |

## Pairs, lists, symbols, and characters

| Names | Signature / purpose |
| --- | --- |
| `pair?`, `null?`, `list?` | `(predicate obj)`: pair, empty list, proper finite list. |
| `cons` | `(cons car-value cdr-value)`: a new pair. |
| `car`, `cdr` | `(selector pair)`: pair fields. |
| `caar`, `cadr`, `cdar`, `cddr` | `(selector pair)`: compositions of two field selections. |
| `set-car!`, `set-cdr!` | `(mutator pair value)`: mutate a pair field. |
| `list` | `(list obj ...)`: new proper list. |
| `make-list` | `(make-list k [fill])`: repeated fill, default `#f`. |
| `length` | `(length list)`: proper-list length. |
| `append` | `(append list ... final-tail)`: concatenate; the final argument may be a tail. |
| `reverse` | `(reverse list)`: a reversed copy. |
| `list-tail`, `list-ref` | `(op list k)`: tail or element at index `k`. |
| `list-set!` | `(list-set! list k value)`: replace one element. |
| `list-copy` | `(list-copy obj)`: fresh pair spine, preserving a nonpair tail. |
| `memq`, `memv`, `member` | `(member obj list [compare])`; q/v use fixed identity/equivalence. |
| `assq`, `assv`, `assoc` | `(assoc obj alist [compare])`; q/v use fixed identity/equivalence. |
| `map`, `for-each` | `(op proc list ...)`: mapped result list or side-effect traversal. |
| `symbol?` | `(symbol? obj)`. |
| `symbol=?` | `(symbol=? a b ...)`: compare symbols. |
| `symbol->string`, `string->symbol` | Convert between symbols and their spelling; symbols are interned. |
| `char?` | `(char? obj)`. |
| `char=?`, `char<?`, `char>?`, `char<=?`, `char>=?` | `(comparison char1 char2 ...)`: character ordering. |
| `char->integer`, `integer->char` | Convert character and scalar integer, restricted to 0..255. |

## Strings

| Names | Signature / purpose |
| --- | --- |
| `string?` | `(string? obj)`. |
| `make-string` | `(make-string k [char])`: new string; give a fill when its value matters. |
| `string` | `(string char ...)`: new string from characters. |
| `string-length`, `string-ref` | `(string-length s)`, `(string-ref s k)`. |
| `string-set!` | `(string-set! s k char)`: replace a character. |
| `string=?`, `string<?`, `string>?`, `string<=?`, `string>=?` | `(comparison s1 s2 ...)`: case-sensitive ordering. |
| `substring` | `(substring s start end)`: fresh selected text. |
| `string-copy` | `(string-copy s [start [end]])`: fresh string. |
| `string-copy!` | `(string-copy! to at from [start [end]])`: copy into existing storage. |
| `string-append` | `(string-append s ...)`: new concatenated string. |
| `string-fill!` | `(string-fill! s char [start [end]])`. |
| `string->list`, `string->vector` | `(op s [start [end]])`: selected characters as a sequence. |
| `list->string` | `(list->string chars)`: string from character list. |
| `string-map`, `string-for-each` | `(op proc s ...)`: map characters or perform side effects. |
| `string->utf8` | `(string->utf8 s [start [end]])`: encoded bytevector. |
| `utf8->string` | `(utf8->string bytes [start [end]])`: decode supported UTF-8. |

## Vectors and bytevectors

| Names | Signature / purpose |
| --- | --- |
| `vector?`, `bytevector?` | `(predicate obj)`. |
| `vector`, `bytevector` | `(vector obj ...)`, `(bytevector byte ...)`: constructors. |
| `make-vector`, `make-bytevector` | `(op k [fill])`; defaults are `#f` and 0. |
| `vector-length`, `bytevector-length` | `(op sequence)`: length. |
| `vector-ref`, `bytevector-u8-ref` | `(op sequence k)`: element or byte. |
| `vector-set!`, `bytevector-u8-set!` | `(op sequence k value)`: mutate one element. |
| `vector->list`, `vector->string` | `(op vector [start [end]])`: conversion of selected elements. |
| `list->vector` | `(list->vector list)`: fresh vector. |
| `vector-copy`, `bytevector-copy` | `(op sequence [start [end]])`: fresh selected storage. |
| `vector-copy!`, `bytevector-copy!` | `(op to at from [start [end]])`: copy into existing storage. |
| `vector-append`, `bytevector-append` | `(op sequence ...)`: concatenate into fresh storage. |
| `vector-fill!` | `(vector-fill! v value [start [end]])`. |
| `vector-map`, `vector-for-each` | `(op proc vector ...)`: mapped vector or side-effect traversal. |

## Ports, I/O, EOF, and errors

| Names | Signature / purpose |
| --- | --- |
| `port?`, `input-port?`, `output-port?`, `textual-port?`, `binary-port?` | `(predicate obj)`: port kind/direction. |
| `input-port-open?`, `output-port-open?` | `(predicate port)`: corresponding direction remains open. |
| `current-input-port`, `current-output-port`, `current-error-port` | Parameters selecting default ports; zero arguments read the port. |
| `close-port`, `close-input-port`, `close-output-port` | `(op port)`: close the port. |
| `call-with-port` | `(call-with-port port proc)`: call and close on ordinary return. |
| `open-input-string`, `open-input-bytevector` | `(op sequence)`: fresh memory input port. |
| `open-output-string`, `open-output-bytevector` | `(op)`: fresh memory output port. |
| `get-output-string`, `get-output-bytevector` | `(op port)`: accumulated memory output. |
| `read-char`, `peek-char` | `(op [port])`: consume/look at a character or EOF. |
| `read-u8`, `peek-u8` | `(op [port])`: consume/look at a byte or EOF. |
| `char-ready?`, `u8-ready?` | `(predicate [port])`: whether the corresponding read can proceed. |
| `read-line` | `(read-line [port])`: line without its ending, or EOF. |
| `read-string`, `read-bytevector` | `(op count [port])`: up to count elements, or EOF. |
| `read-bytevector!` | `(read-bytevector! bytes [port [start [end]]])`: fill a range. |
| `write-char`, `write-u8` | `(op value [port])`: write one character/byte. |
| `newline` | `(newline [port])`: line ending. |
| `write-string`, `write-bytevector` | `(op sequence [port [start [end]]])`: write a selected range. |
| `flush-output-port` | `(flush-output-port [port])`. |
| `eof-object`, `eof-object?` | `(eof-object)` constructs/returns EOF; `(eof-object? obj)` tests it. |
| `error` | `(error message irritant ...)`: raise an error object. |
| `error-object?` | `(error-object? obj)`: error-object predicate. |
| `error-object-message`, `error-object-irritants` | `(op error-object)`: message string or irritant list. |
| `read-error?`, `file-error?` | `(predicate obj)`: test the corresponding error-object category. |

`read` is supplied by `(scheme read)` and `display`/`write`/`write-shared`/
`write-simple` by `(scheme write)`, rather than the base library's export
list. `eval` and environment constructors belong to their libraries as
described above. The complete inventory does not imply that arbitrary
unbounded source, data, or numeric representations fit the C64 target.
