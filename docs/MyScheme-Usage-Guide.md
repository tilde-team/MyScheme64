# Using this guide

MyScheme runs Scheme programs, floating-point calculations, graphics, and
plots on a C64 or Ultimate with a 16 MiB REU. VICE emulates that complete
machine. No desktop gnuplot backend is used. The graphics canvas is
320 by 200 pixels with two global colors. All specifically requested plot
families are available through Scheme procedures; the gnuplot command
language, terminal/plugin system, and full feature set are not implemented.

Start with Getting started, then Writing Scheme programs. The I/O chapter
explains disk filenames and libraries. Raw REU storage is separate from
Scheme-managed objects. The complete base reference covers all 238 exports.
The later chapters provide the heap, numeric, graphics, turbo, plot, and timing references
and complete examples. Use the PDF contents, bookmarks, or text search to
find a procedure. Code blocks omit the interactive prompt: type the forms,
not a leading greater-than sign. Semicolons introduce example comments.

The numeric model combines exact signed 16-bit integers with finite
five-byte inexact reals, roughly nine decimal digits. Character values are
Latin-1, while the physical console uses PETSCII. The heap, stack, source,
and string limits described later apply even with a 16 MiB REU. Complex
plots are slow at stock speed: begin with small samples and use VICE warp
or the optional Ultimate controls where appropriate.

The guide is tied to the verified build identified in its page footers. It documents supported behavior
and practical restrictions; passing tests do not imply formal certification.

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

# Floating-point calculations

MyScheme performs arithmetic on the C64 itself. Inexact arithmetic and
transcendental functions use the Commodore BASIC ROM. No desktop calculator,
network service, or external plotting program participates in evaluation.

## First calculations

Enter these forms at the Scheme prompt. An explicit import also makes the
dependencies clear when the forms are saved as a program.

```scheme
(import (scheme base) (scheme inexact) (myscheme numeric))
(+ 1.5 2.25)                        ; 3.75
(/ 3 2)                            ; 1.5
(number->decimal-string (sqrt 2))   ; "1.41421356"
(sin 0.5)
(log 100 10)
(expt 2.0 10)
```

Use `number->decimal-string` for short decimal text intended for people.
Ordinary `write` and `number->string` may show an inexact ratio to preserve
all stored bits. That ratio is valid Scheme numeric syntax, not an error.

## Representation, range, and exactness

There are two implemented numeric representations:

| Representation | Range and meaning |
| --- | --- |
| Exact integer | Signed 16-bit integer, -32768 through 32767. |
| Inexact real | Commodore five-byte binary floating point: exponent and 32-bit significand, including the implicit leading bit. About nine decimal digits of precision. |

The approximate nonzero inexact magnitude range is 2.94e-39 through 1.70e38.
Overflow and invalid domains raise exceptions. Very small results can
underflow to inexact zero. This profile has no NaN, infinity, non-real
complex value, or nonintegral exact rational object.

An unprefixed whole-number literal is exact. Therefore `32768` exceeds the
exact-integer range; write `32768.0` or `#i32768` for an inexact value.
Decimal points and decimal exponents normally request inexact values.

| Input | Interpretation |
| --- | --- |
| `42`, `-7`, `#x2a`, `#b101010` | Exact integers. |
| `1.25`, `.5`, `-2e3`, `1e-6` | Inexact decimal values. |
| `#i42`, `#i#x10000` | Explicitly inexact integer values. |
| `1/2`, `#i1/2`, `#i#x1/10` | Inexact ratios in this profile. The last value is 1/16. |
| `#e1.0`, `#e6/3` | Exact values when the result is an integer in range. |
| `#e1/2`, `#e0.5` | An implementation-restriction exception: an exact fraction cannot be represented. |

Not every finite decimal is exactly representable in binary. Values such as
0.1 are rounded when read, and later operations round again. Avoid testing
computed transcendental values for exact equality. Use a tolerance suited
to the scale of the calculation:

```scheme
(define (near? a b)
  (< (abs (- a b)) 1e-6))
(near? (* (sqrt 2) (sqrt 2)) 2.0)
```

Operations on exact operands retain checked exact behavior. They do not
automatically widen an overflowing exact result. Introduce an inexact
operand before a calculation that is expected to exceed the exact range:

```scheme
(* 300.0 300)                ; inexact 90000
(exact 12.0)                ; exact 12
(inexact 12)                ; inexact 12.0
```

`exact` accepts only integral inexact values that fit -32768..32767. A
fractional conversion or a value outside that range raises an exception.

## Arithmetic and numeric procedures

The base library supplies `+`, `-`, `*`, `/`, comparisons `=`, `<`, `>`,
`<=`, `>=`, and the ordinary numeric predicates. Mixed exact/inexact
arithmetic produces inexact results. `/` retains an exact quotient when
exact-integer operands divide evenly; a fractional quotient is inexact.
`(/ x)` computes the reciprocal. Division by zero raises an exception.

| Procedure family | Use |
| --- | --- |
| `number?`, `complex?`, `real?`, `rational?` | Recognize represented numbers; all represented numbers are finite real rationals. These names do not imply support for non-real complex objects. |
| `integer?`, `exact-integer?` | Test integral value, or specifically the exact-integer representation. An inexact whole number can satisfy `integer?`. |
| `exact?`, `inexact?`, `exact`, `inexact` | Inspect or convert exactness within the supported ranges. |
| `zero?`, `positive?`, `negative?`, `odd?`, `even?` | Sign and parity. Parity procedures require integral values. |
| `abs`, `min`, `max` | Magnitude and extrema. Mixed extrema preserve inexactness even when the selected mathematical value equals an exact operand. |
| `floor`, `ceiling`, `truncate`, `round` | Integer-valued rounding. `round` uses ties to even; an inexact argument yields an inexact rounded value. |
| `quotient`, `remainder`, `modulo` | Integral division with truncate or floor conventions. Integral inexact operands are accepted. |
| `truncate-quotient`, `truncate-remainder`, `truncate/` | Truncation toward zero. The slash procedure returns quotient and remainder as two values. |
| `floor-quotient`, `floor-remainder`, `floor/` | Floor division. The slash procedure returns two values. |
| `gcd`, `lcm` | Integral greatest common divisor and least common multiple, subject to numeric representation limits. |
| `numerator`, `denominator` | Parts of the represented rational value. For an inexact value these describe its binary rational value, not the original decimal spelling. |
| `rationalize` | Find a simple value within the supplied tolerance, subject to the finite numeric profile. |
| `expt` | Power. Exact integer powers retain the checked exact path when applicable; other supported powers use inexact arithmetic. |

For signed division, these examples show the difference in conventions:

```scheme
(quotient -7.0 3)        ; -2.0
(remainder -7.0 3)       ; -1.0
(modulo -7.0 3)          ;  2.0
(call-with-values
  (lambda () (floor/ -7.0 3))
  list)                 ; (-3.0 2.0)
```

The inexact integer-division procedures divide the represented integers
without first rounding a real quotient and then truncating it. Their exact
intermediate work is wider than a float. If the requested integer result
cannot be represented by the 32-bit significand, an implementation
restriction is reported rather than silently returning a neighboring
integer.

## Transcendental functions

`(scheme inexact)` exports all twelve of its standard procedures:

| Call | Meaning and domains |
| --- | --- |
| `(sqrt x)` | Nonnegative square root; negative real arguments are errors in this real-only profile. |
| `(sin x)`, `(cos x)`, `(tan x)` | Trigonometric functions with arguments in radians. |
| `(asin x)`, `(acos x)` | Inverse trigonometric functions; real domain -1..1. Results are radians. |
| `(atan y)` | Principal arctangent in radians. |
| `(atan y x)` | Quadrant-aware angle for the point (x,y); the origin is an error. |
| `(log x)` | Natural logarithm; x must be positive. |
| `(log x base)` | Logarithm to a positive valid base other than 1. |
| `(exp x)` | Exponential function, subject to overflow/underflow. |
| `(finite? x)` | `#t` for represented reals; a non-real/non-numeric argument is an error. |
| `(infinite? x)` | `#f` for represented reals; infinities are not stored. |
| `(nan? x)` | `#f` for represented numbers; NaNs are not stored. |

Obtain pi from the implemented functions rather than assuming a built-in
constant named `pi`:

```scheme
(define pi (* 4 (atan 1)))
(define degrees->radians (lambda (d) (* d (/ pi 180.0))))
(number->decimal-string (sin (degrees->radians 30)))
```

The BASIC ROM's numerical accuracy applies. Tangent near an odd multiple
of pi/2 and inverse functions near their endpoints can be sensitive to
rounding. Catch errors with `guard` when a computation's domain is not
known in advance.

## Numeric strings and readable output

`(number->string n [radix])` and `(string->number text [radix])` support
radices 2, 8, 10, and 16. A numeric string must contain one numeric token;
surrounding whitespace or trailing comments are not accepted. Invalid
numeric text normally returns `#f`; an invalid radix argument is an error.
An explicit radix prefix in the string overrides the default radix.

```scheme
(string->number "1.25")       ; 1.25
(string->number "#i10" 16)    ; inexact 16
(string->number "ff" 16)      ; exact 255
(string->number "not-a-number")
```

`write` and `number->string` prioritize reading back the same floating-point
bits. If the BASIC short decimal formatter loses a stored bit, MyScheme
writes a dyadic ratio such as `#i3037000499/2147483648`. Radix-specific
output uses the corresponding readable inexact ratio form. Ratio
components may use up to 192 bits; the ordinary token-length limit still
applies. These wide components are reader/formatter intermediates, not a
general arbitrary-precision Scheme integer type.

```scheme
(define saved (number->string (sqrt 2)))
(eqv? (sqrt 2) (string->number saved))
(number->decimal-string (sqrt 2))
```

The final call returns human-readable decimal text. It does not promise a
bit-for-bit serialization round trip. `(myscheme numeric)` exports
`number->decimal-string`, the twelve inexact procedures, `exact`,
`inexact`, `number->string`, and `string->number`.

# Drawing graphics

Import the graphics library explicitly in saved programs:

```scheme
(import (scheme base) (myscheme graphics))
```

## The canvas and drawing cycle

The canvas is a 320 by 200 binary bitmap stored in private REU memory.
Coordinates begin at the upper left. X increases rightward and Y increases
downward. Pixel state 0 means background and state 1 means foreground.
There are two global C64 palette colors, not a separate color per shape.

Drawing changes the buffered picture while the text display remains
available. Call `graphics-show!` after constructing the picture. It waits
for a key and then returns to Scheme, restoring the previous text display,
interpreter RAM, stack, and continuation state.

```scheme
(graphics-open)
(graphics-clear 0)
(graphics-color! 1 6)
(draw-line! 0 0 319 199)
(draw-rectangle! 10 10 130 80)
(fill-circle! 210 70 30)
(draw-ellipse! 160 150 80 20)
(graphics-text! 16 184 "PRESS A KEY")
(graphics-show!)
```

Except for the bounded triangle accelerator, drawing is clipped to the
canvas. Supply exact integers for drawing coordinates, radii, and paint
values. `12.0` is mathematically integral but is inexact; convert it with
`exact` when necessary. Rectangle corners and shape endpoints are inclusive.

Paint defaults to 1. Optional paint 0 erases using the background state.
Erasing is unrelated to which C64 palette color is currently assigned to
the background.

## Session, canvas, and color reference

| Call | Behavior |
| --- | --- |
| `(graphics-open)` | Initialize the canvas if necessary and begin a drawing session. Repeated calls preserve existing pixels. |
| `(graphics-on!)` | Alias of `graphics-open`. |
| `(graphics-close)` | End the drawing-session state; no new bitmap presentation is performed. |
| `(graphics-off!)` | Alias of `graphics-close`. |
| `(graphics-clear [paint])` | Set every pixel to paint, default 0. |
| `(graphics-clear! [paint])` | Alias of `graphics-clear`. |
| `(graphics-color! foreground [background])` | Set global palette colors, each an exact integer 0..15. Omitting background retains its current color. The initial colors are foreground 1 and background 0. |
| `(graphics-width)` | Return exact 320. |
| `(graphics-height)` | Return exact 200. |
| `(graphics-pixel x y)` | Return pixel state 0 or 1; return 0 outside the canvas. |
| `(graphics-show!)` | Present the buffered image until a key is pressed, then restore the text environment and return. |

Palette numbers follow the C64 palette:

| Number | Color | Number | Color |
| --- | --- | --- | --- |
| 0 | Black | 8 | Orange |
| 1 | White | 9 | Brown |
| 2 | Red | 10 | Light red |
| 3 | Cyan | 11 | Dark gray |
| 4 | Purple | 12 | Gray |
| 5 | Green | 13 | Light green |
| 6 | Blue | 14 | Light blue |
| 7 | Yellow | 15 | Light gray |

Changing the palette recolors existing pixels as well as future drawing.
If foreground and background are identical, the picture appears blank even
though its pixel states remain distinct.

## Points, lines, rectangles, and text

The following names are equivalent pairs. Each optional paint is 0 or 1.

| Canonical call | Equivalent name |
| --- | --- |
| `(draw-point! x y [paint])` | `graphics-point` |
| `(draw-line! x0 y0 x1 y1 [paint])` | `graphics-line` |
| `(draw-rectangle! x0 y0 x1 y1 [paint])` | `graphics-rectangle` |
| `(fill-rectangle! x0 y0 x1 y1 [paint])` | `graphics-fill-rectangle` |
| `(graphics-text! x y text [paint])` | `graphics-text` |

Lines use inclusive integer endpoints. Rectangle corner order can be
reversed. A filled rectangle includes its boundary. Text uses transparent
8 by 8 glyphs: only glyph pixels are painted. Supported glyphs are printable
ASCII; newline advances eight pixels and returns to the original X origin.
To place text over a solid panel, fill its background rectangle first.

```scheme
(graphics-clear)
(fill-rectangle! 8 8 135 31 1)
(graphics-text! 16 16 "SCHEME" 0)
(draw-line! -100 100 500 100)
(graphics-show!)
```

## Circles, ellipses, ovals, and flood fill

| Call | Meaning |
| --- | --- |
| `(draw-circle! cx cy radius [paint])` | Circular outline. Alias: `graphics-circle`. |
| `(fill-circle! cx cy radius [paint])` | Filled circle. Alias: `graphics-fill-circle`. |
| `(draw-ellipse! cx cy rx ry [paint])` | Elliptical outline with horizontal and vertical radii. Aliases: `draw-oval!`, `graphics-ellipse`. |
| `(fill-ellipse! cx cy rx ry [paint])` | Filled ellipse. Aliases: `fill-oval!`, `graphics-fill-ellipse`. |
| `(flood-fill! x y [paint])` | Fill the four-connected region containing the seed. |

Centers and radii must be exact integers; radii must be nonnegative. A
zero-radius circle is a point. One zero ellipse radius gives a line; both
zero give a point. Curved boundaries are rounded to bitmap pixels, so this
is raster geometry rather than an infinitely precise geometric outline.

Flood fill follows horizontal and vertical neighbors. Pixels touching only
at a diagonal are not connected. Close the boundary before filling it.
The seed is a pixel coordinate, not a color value.

```scheme
(graphics-clear)
(draw-rectangle! 40 40 120 120)
(flood-fill! 80 80)
(draw-oval! 230 80 50 25)
(fill-oval! 230 150 30 15)
(graphics-show!)
```

## Filled triangles and hatch densities

The native accelerator has two names:

```scheme
(graphics-fill-triangle! x1 y1 x2 y2 x3 y3 [shade])
(fill-triangle! x1 y1 x2 y2 x3 y3 [shade])
```

Its vertices must already lie within x=0..319 and y=0..199. This procedure
raises an error for out-of-range vertices instead of clipping them. The
plotting layer clips filled polygons before invoking the accelerator.
Either vertex order is accepted. Boundaries are included; a zero-area
triangle draws nothing.

Shade defaults to 4 and must be an exact integer 0..4. Filling is opaque:
pattern gaps are explicitly painted as background, so the pattern can
erase existing foreground pixels.

| Shade | Foreground coverage | Row pattern |
| --- | --- | --- |
| 0 | 0% | Background throughout. |
| 1 | 25% | Foreground where absolute canvas y is divisible by 4. |
| 2 | 50% | Foreground on even absolute rows. |
| 3 | 75% | Background where absolute canvas y is divisible by 4. |
| 4 | 100% | Solid foreground. |

```scheme
(graphics-clear)
(fill-triangle! 30 170 150 20 280 170 2)
(graphics-show!)
```

## What presentation preserves

`graphics-show!` saves and restores CPU RAM from $CC00 through $FFFF,
including the Scheme stack and source buffer, plus VIC/CIA display registers.
The visible bitmap uses $E000; the durable drawing buffer stays in REU.
Continuations resume with their interpreter state intact after a key returns
to text mode. This blocking viewer suspends Scheme evaluation while the
picture is visible. Change and redraw the scene after returning; drawing
commands alone do not provide an animation loop with an active REPL.

# Commodore 64 Ultimate turbo controls

Turbo is optional and separate from VICE warp. VICE warp accelerates the
host emulator; these Scheme procedures request hardware speed changes on
an Ultimate that exposes the corresponding software-control registers.
Ordinary C64 VICE reports the hardware interface unavailable.

## Enable the appropriate Ultimate menu setting

For indexed speeds, configure the Ultimate Turbo Mode menu to expose
"U64 Turbo Registers" (wording can appear as "C64U Turbo Registers" on
some models). The single `myscheme.prg` works on both Ultimate and VICE.
It requests index 15 before native decompression and again before Scheme
initialization when the Ultimate registers are exposed. On ordinary VICE
and C64 systems it leaves hardware speed unchanged. To preserve the
startup speed on an Ultimate too, rebuild with
`./build.ps1 -UltimateTurboIndex -1`.

```scheme
(import (myscheme graphics))
(turbo-supported?)
(turbo! 15)
(turbo-mode)
(turbo! 0)
```

If supported and exposed, `turbo!` returns `#t` after successful register
readback. `turbo-mode` returns the current index, not a measured MHz value.
On ordinary VICE these calls report `#f`; they do not turn VICE warp on.

| Call | Purpose |
| --- | --- |
| `(turbo-supported?)` | Probe for the exposed Ultimate register interface. |
| `(ultimate-turbo-supported?)` | Alias of `turbo-supported?`. |
| `(turbo! index [badlines?])` | Request index 0..15; the optional boolean defaults to `#t`, preserving normal badline timing. |
| `(ultimate-turbo! index [badlines?])` | Alias of `turbo!`. |
| `(turbo-mode)` | Current index 0..15, or `#f` if unavailable. |
| `(turbo-enable! boolean)` | Request enabled/normal speed through the separate Turbo Enable Bit interface, if exposed and accepted. |

`(turbo! 15 #f)` explicitly disables normal badline timing while requesting
the speed. This can change display timing, so retain the default unless
that change is intentional.

The hardware index tables differ by model:

| Index | Original Ultimate64 MHz | Elite-II table MHz |
| --- | --- | --- |
| 0 | 1 | 1 |
| 1 | 2 | 2 |
| 2 | 3 | 3 |
| 3 | 4 | 4 |
| 4 | 5 | 6 |
| 5 | 6 | 8 |
| 6 | 8 | 10 |
| 7 | 10 | 12 |
| 8 | 12 | 14 |
| 9 | 14 | 16 |
| 10 | 16 | 20 |
| 11 | 20 | 24 |
| 12 | 24 | 32 |
| 13 | 32 | 40 |
| 14 | 40 | 48 |
| 15 | 48 | 64 |

In the separate "Turbo Enable Bit" mode, the menu chooses the accelerated
speed. `turbo-enable!` requests that menu speed with `#t` or normal speed
with `#f`. It returns `#f` when the register interface cannot be detected or
the request is not accepted. Manual/off menu modes are not changed by these
procedures. This implementation first probes the Ultimate interface before
writing either turbo-control register.

Register detection and successful readback are not speed measurements.
The unavailable-hardware path was verified in ordinary VICE. Clock changes
on a physical Ultimate have not been tested. The authoritative hardware
reference is the Ultimate documentation's Turbo Mode page:
https://1541u-documentation.readthedocs.io/en/latest/config/turbo_mode.html

# Plotting with native Scheme scenes

The plotting library creates charts entirely on the C64. It supplies points,
lines, sampled functions, parametric and polar curves, bars, histograms,
box plots, pies, error bars, vectors, steps, impulses, filled curves,
financial charts, labels, bubbles, heatmaps, contours, wire meshes, filled
surfaces, and multiple panels. All share the same 320 by 200 graphics canvas.

This is a Scheme plotting API. It does not read gnuplot scripts or provide
complete gnuplot feature parity, terminal drivers, plugins, interactive
mouse behavior, or arbitrary desktop image formats. The examples below
use only the C64 runtime.

## A complete first plot

```scheme
(import (scheme base) (scheme inexact) (myscheme plot))
(define p
  (make-plot -3.2 3.2 -1.2 1.2
    '((title . "SINE") (grid . #t) (ticks . 4))))
(plot-function! p sin -3.14 3.14 24)
(plot-show! p)
```

Press a key to return to Scheme. `plot-show!` renders and presents the
picture; it does not leave the viewer running in the background.
Use `(time (plot-render! p))` from `(myscheme time)` to measure calculation
and drawing separately. Timing `plot-show!` also includes waiting for a key;
see the Timing calls on the C64 chapter for the complete timing reference.

For disk examples, mount `myscheme.d64` as drive/device 8 and enter:

```scheme
(include "plot-gallery.scm")
(include "plots-2d.scm")
(include "plots-3d.scm")
```

The first file shows one four-panel gallery. The 2-D and 3-D example files
show several pictures in sequence; press a key after each picture to allow
the program to advance.

## Scene lifecycle and complete control reference

A scene retains its ranges, option association list, and data series. Use
the public procedures instead of editing its internal vectors directly.
Adding a series does not draw immediately. Later added series are rendered
after earlier ones and can cover them.

| Call | Result or effect |
| --- | --- |
| `(make-plot xmin xmax ymin ymax [options])` | New scene. Both numeric ranges must increase strictly. |
| `(plot? object)` | Whether object has the plot-scene representation. |
| `(plot-options p)` | Current option association list. |
| `(plot-option! p key value)` | Set an option by adding its effective value; return p. |
| `(plot-series p)` | List of series in addition/render order. |
| `(plot-clear! p)` | Remove all retained series; preserve ranges and options; return p. |
| `(plot-render! p [clear?])` | Render into the buffer and return p. Default `clear?` is true; `#f` retains existing pixels for overlays. |
| `(plot-show! p)` | Clear/render, show until a key, return unspecified. |
| `(plot-map-x p x)` | Rounded exact pixel X for the scene transform. |
| `(plot-map-y p y)` | Rounded exact pixel Y for the scene transform. |
| `(plot-coordinate p x y)` | Two-element pixel-coordinate list. |
| `(plot-bounds points)` | `(xmin xmax ymin ymax)`, ignoring `#f` gaps. Constant dimensions expand by one unit in either direction. |
| `(plot-multiplot! plots rows columns)` | Render panels on one buffer; call `graphics-show!` to present it. |

The mapping helpers transform coordinates; they are not a promise that an
off-scale value lies on the canvas. Ordinary series are clipped during
rendering. A direct mapping that would overflow the exact pixel-result
range can raise an error.

## Scene options

Use a quoted association list of dotted pairs:

```scheme
(define p
  (make-plot 0 10 0 10
    '((title . "MEASUREMENTS") (x-label . "TIME")
      (y-label . "VALUE") (grid . #t))))
(plot-option! p 'ticks 2)
```

Use `#t` and `#f` for booleans. Write a symbol such as `cross` as the value
inside the quoted list; an unquoted call to `plot-option!` needs `'cross`.

| Scene option | Default | Meaning |
| --- | --- | --- |
| `title` | `""` | Caption above the panel. |
| `x-label`, `y-label` | `""` for 2-D | Axis labels; the Y label is horizontal. |
| `z-label` | `"Z"` in 3-D | Projected Z-axis label. In 3-D, X/Y labels default to `"X"` and `"Y"` when absent. |
| `viewport` | `#(36 18 310 174)` | Exact inclusive pixel bounds: left, top, right, bottom. Must lie inside the canvas with positive width and height. |
| `axes` | `#t` | Numeric ticks in 2-D or projected axes in 3-D. The rectangular panel frame is still drawn when false. |
| `ticks` | `4` | Tick intervals, integer 1..10. |
| `grid` | `#f` | Grid lines at 2-D tick positions. |
| `x-log`, `y-log` | `#f` | Base-10 transforms; corresponding ranges and plotted values must be positive. |
| `legend` | `#t` | Render series labels when supplied. |
| `foreground`, `background` | `1`, `0` | Global C64 palette numbers 0..15. |

ASCII labels use an 8 by 8 font. Numeric labels are shortened to seven
characters; legend entries are limited to ten. Small panels need fewer
ticks and short captions. Colors apply to the entire framebuffer, including
all panels.

The `baseline`, `width`, `shade`, and `marker` options described below may
be set on a scene as defaults and overridden by an individual XY series.
`width` also supplies the default box width. `azimuth` and `elevation` may
be set on a scene and overridden by a 3-D series. Other options listed as
series options below should be supplied with the series that uses them.

## Point and line data

Each XY point is a list or vector. The first field is X and the second is Y.
The collection can itself be a list or vector. Use `#f` between points to
break a connected line. All numeric plotting transforms use inexact math
before coordinates are rounded to exact pixels.

```scheme
(plot-lines! p '((1 2) (3 7) (5 4) (8 8))
  '((label . "LINE")))
(plot-points! p '#(#(1 3) #(3 6) #(5 5) #(8 7))
  '((marker . cross) (label . "POINTS")))
(plot-show! p)
```

Every series-adding procedure below takes a scene as its first argument
and returns that scene. Unless stated otherwise, it accepts one optional
final options association list. Pass an empty list when no options are
needed; do not pass several separate option lists.

## The complete series API

| Procedure and remaining arguments | Data and behavior |
| --- | --- |
| `plot-points! p points [options]` | Markers only. Alias: `plot-scatter!`. |
| `plot-lines! p points [options]` | Connected line segments. Alias: `plot-line!`. |
| `plot-lines-points! p points [options]` | Connected segments and markers. |
| `plot-function! p f from to count [options]` | Sample y=f(x) on an inclusive uniform X range. |
| `plot-parametric! p fx fy from to count [options]` | Sample x=fx(t), y=fy(t) on an inclusive uniform parameter range. |
| `plot-polar! p radius from to count [options]` | Sample radius as a function of angle, in radians, and convert to XY. |
| `plot-bars! p points [options]` | Vertical filled bars at XY positions. Alias: `plot-bar!`. |
| `plot-histogram! p values bins [options]` | Bin values over the scene's X range and add frequency bars. |
| `plot-box! p x values [options]` | Box-and-whisker plot at X. Alias: `plot-boxplot!`. |
| `plot-pie! p values [options]` | Nonnegative slice values with a positive total. |
| `plot-error-bars! p points [options]` | Rows `(x y error)` or `(x y low high)`; draws markers and vertical bars with caps. |
| `plot-vectors! p points [options]` | Rows `(x y dx dy)`; directed segments with pixel-sized arrowheads. |
| `plot-steps! p points [options]` | Staircase segments. Series option `step` is `post` by default or `pre`. |
| `plot-impulses! p points [options]` | Vertical line from baseline to each XY point. |
| `plot-filled-curves! p points [options]` | Fill between consecutive curve segments and baseline. |
| `plot-candlesticks! p points [options]` | Rows `(x open high low close)`; hollow rising bodies, solid falling bodies. |
| `plot-ohlc! p points [options]` | The same financial rows, drawn as high/low stems and open/close ticks. |
| `plot-labels! p points [options]` | Rows `(x y "text")`; place text at transformed positions. |
| `plot-bubbles! p points [options]` | Rows `(x y radius)`; round and clamp radius to 1..20 pixels, then draw circular outlines. |
| `plot-heatmap! p grid [options]` | Fill grid cells with hatch densities derived from their average corner values. |
| `plot-contour! p grid levels [options]` | Interpolate isolines at the supplied level values. |
| `plot-wireframe! p grid [options]` | Orthographic mesh following both grid directions. Alias: `plot-mesh!`. |
| `plot-surface! p grid [options]` | Depth-sorted filled grid cells, with optional outlines. |

XY defaults are `baseline` 0, `width` 0.7 data units, `shade` 2, and
`marker` `plus`. A marker may be `dot`, `plus`, `cross`, or `square`.
Error-bar cap width, bar width, financial-chart width, and box width use
data X units, not pixel units. Bubble radii use pixels. An error-bar row
with four fields supplies explicit low/high bounds rather than two error
magnitudes.

The series-only `label` option gives a legend entry. Pie series accept
`labels`, a list of slice-caption strings. Pie hatch densities cycle through
the four nonzero patterns; slice values are relative weights rather than
percentages. A positive total is required even when some individual slices
are zero.

## Points, connected lines, and sampled curves

This complete program overlays two point collections:

```scheme
(import (scheme base) (myscheme plot))
(let ((p (make-plot 0 10 0 10
           '((title . "POINTS AND LINES") (grid . #t)))))
  (plot-lines! p '((1 2) (3 7) (5 4) (8 8))
    '((label . "LINE")))
  (plot-points! p '((1 3) (3 6) (5 5) (8 7))
    '((marker . cross) (label . "POINTS")))
  (plot-show! p))
```

Sample counts for functions and parametric curves must be 2..1024, with
`from < to`. Begin with 24 or 32 points on the C64. A function exception or
non-real result leaves a gap in sampled XY data. The renderer does not
automatically locate a discontinuity between two valid samples; insert
explicit gaps or choose sampling appropriate to the function.

```scheme
(import (scheme base) (scheme inexact) (myscheme plot))
(let ((p (make-plot -1.2 1.2 -1.2 1.2
           '((title . "PARAMETRIC CIRCLE")))))
  (plot-parametric! p cos sin 0 6.283185307 24)
  (plot-show! p))

(let ((p (make-plot -2 2 -2 2 '((title . "POLAR")))))
  (plot-polar! p
    (lambda (a) (+ 1 (* 0.5 (cos (* 3 a)))))
    0 6.283185307 32)
  (plot-show! p))
```

`(plot-sample f from to count)` returns the sampled XY list without adding
it to a scene. Keep it in a variable if the same data will be drawn using
more than one style.

## Bar charts, histograms, box plots, and pies

For bars, X is the bar center and Y is its endpoint. Change `baseline` to
draw from another Y value. Filled bars use the same five opaque hatch
densities as the native triangle filler.

```scheme
(import (scheme base) (myscheme plot))
(let ((p (make-plot 0 5 0 12 '((title . "BAR CHART")))))
  (plot-bars! p '((1 5) (2 8) (3 7) (4 9))
    '((width . 0.6) (shade . 2)))
  (plot-show! p))

(let ((p (make-plot 0 10 0 6 '((title . "HISTOGRAM")))))
  (plot-histogram! p '(1 1 2 2 3 4 5 5 5 7 8 9) 5)
  (plot-show! p))

(let ((p (make-plot 0 4 0 12 '((title . "BOX PLOTS")))))
  (plot-box! p 1 '(1 2 3 4 5 6 7 8 11))
  (plot-box! p 3 '(2 3 4 4 5 5 6 7 8))
  (plot-show! p))

(let ((p (make-plot -1 1 -1 1
           '((title . "PIE CHART") (axes . #f)))))
  (plot-pie! p '(2 3 5) '((labels . ("A" "B" "C"))))
  (plot-show! p))
```

Histogram bin counts must be 1..256. Bins are left-inclusive and
right-exclusive, except that the final bin includes the upper endpoint.
Values outside the selected range are ignored. Counts are raw frequencies,
not normalized densities. `plot-histogram!` uses the scene's X range;
`(plot-histogram-data values bins lo hi)` instead returns bin-center/count
pairs for a separately supplied range.

Box plots use linearly interpolated sample quartiles, corresponding to
position `(n - 1) * q` in sorted data. Whiskers reach the extreme observations
within 1.5 interquartile ranges of the quartiles; more distant values get
cross markers. `(plot-quantile values q)` returns one quantile for
0 <= q <= 1. `(plot-summary values)` returns minimum, first quartile,
median, third quartile, and maximum. Supply a nonempty numeric sample.

## Error bars, steps, filled curves, and annotations

```scheme
(import (scheme base) (myscheme plot))
(let ((p (make-plot 0 5 0 12
           '((title . "BARS WITH ERRORS")))))
  (plot-bars! p '((1 5) (2 8) (3 7) (4 9)))
  (plot-error-bars! p '((1 5 1) (2 8 2) (3 7 1) (4 9 1))
    '((marker . dot) (width . 0.3)))
  (plot-show! p))

(let ((p (make-plot 0 10 0 10
           '((title . "STEPS AND IMPULSES")))))
  (plot-steps! p '((1 2) (3 6) (6 4) (9 8))
    '((step . post)))
  (plot-impulses! p '((2 3) (5 5) (8 7)))
  (plot-show! p))

(let ((p (make-plot 0 10 0 10 '((title . "FILLED CURVE")))))
  (plot-filled-curves! p '((1 2) (3 7) (6 4) (9 8))
    '((baseline . 0) (shade . 1)))
  (plot-lines! p '((1 2) (3 7) (6 4) (9 8)))
  (plot-labels! p '((3 8 "PEAK")))
  (plot-show! p))
```

For vectors use displacement fields, such as `(2 2 4 3)` for an arrow from
(2,2) to (6,5). Financial charts use `(x open high low close)` rows; validate
that high and low match the intended data because the library draws the
supplied values rather than correcting the financial record. Use
`plot-bubbles!` for circular outlines whose radius is a screen size, not a
third plotted data axis.

## Logarithmic axes

```scheme
(import (scheme base) (myscheme plot))
(let ((p (make-plot 1 100 1 100
           '((title . "LOG SCALES")
             (x-log . #t) (y-log . #t) (grid . #t)))))
  (plot-lines-points! p '((1 1) (10 10) (100 100)))
  (plot-show! p))
```

Ranges must remain positive on a logarithmic axis. Nonpositive data points
cannot be transformed and produce gaps in ordinary point/line mapping.
Do not use the default zero baseline for bars, impulses, or filled curves
on a logarithmic Y axis; provide a positive baseline inside the intended
domain. Exact/inexact overflow during mapping can also leave a gap.

## Grids, contour plots, and heatmaps

`(plot-grid f xmin xmax ymin ymax nx ny)` samples a numeric function of X
and Y. Both ranges increase strictly; each node count is 2..64. These are
node counts, so a 5 by 5 grid has 4 by 4 cells. Both range endpoints are
included. The practical grid limit can be much smaller than 64 by 64
because sampled values, vectors, scenes, and evaluation frames share the
Scheme object heap.

`plot-grid?` recognizes a sampled grid. Grid sampling propagates a function
exception to the caller; it does not store gaps like `plot-sample`.
Construct a function that is valid across the entire grid or catch an
exception around grid construction.

```scheme
(import (scheme base) (scheme inexact) (myscheme plot))
(let* ((g (plot-grid
            (lambda (x y) (* (sin x) (cos y)))
            -3 3 -3 3 5 5))
       (p (make-plot -3 3 -3 3
            '((title . "CONTOURS")))))
  (plot-contour! p g '(-0.5 0 0.5))
  (plot-show! p))

(let* ((g (plot-grid (lambda (x y) (- (* x x) (* y y)))
            -2 2 -2 2 5 5))
       (p (make-plot -2 2 -2 2
            '((title . "HEATMAP AND CONTOURS")))))
  (plot-heatmap! p g '((z-range . (-4 4))))
  (plot-contour! p g '(-2 0 2))
  (plot-show! p))
```

Contours use interpolated marching-squares edges. Ambiguous saddle cells
are resolved using the bilinear asymptotic determinant. A heatmap assigns
each cell a hatch density from the average of its four corner values.
Its series-only `z-range` specifies lower and upper values; omit it for
the data-derived range. A constant data range is automatically expanded
for default scaling. Supply an increasing pair when overriding it.

## Three-dimensional wire meshes and filled surfaces

The 3-D renderer treats a grid as a height field z=f(x,y). A wire mesh draws
all grid-cell edges in both directions. A surface fills the cells in a
back-to-front painter's order and optionally draws their outlines.

```scheme
(import (scheme base) (myscheme plot))
(let* ((g (plot-grid (lambda (x y) (- (* x x) (* y y)))
            -2 2 -2 2 5 5))
       (p (make-plot -2 2 -2 2
            '((title . "WIRE MESH") (axes . #f)))))
  (plot-wireframe! p g
    '((azimuth . 45) (elevation . 30) (zoom . 0.26)))
  (plot-show! p))

(let* ((g (plot-grid (lambda (x y) (- (* x x) (* y y)))
            -2 2 -2 2 5 5))
       (p (make-plot -2 2 -2 2
            '((title . "SURFACE") (axes . #f)))))
  (plot-surface! p g
    '((azimuth . 45) (elevation . 30) (mesh . #t)))
  (plot-show! p))
```

| 3-D option | Default | Scope |
| --- | --- | --- |
| `azimuth` | 45 degrees | Scene default or series override. |
| `elevation` | 30 degrees | Scene default or series override. |
| `zoom` | 0.26 | Series option; scales the projected height field to the viewport. |
| `z-range` | Grid's data range | Series option, a list `(zmin zmax)` with increasing bounds. |
| `mesh` | `#t` | Surface-series option; false suppresses cell outlines. |

X, Y, and Z dimensions are normalized before rotation. This is orthographic
projection, not perspective. With `axes` true, projected X/Y/Z axes replace
the ordinary 2-D numeric ticks. Use the scene's `x-label`, `y-label`, and
`z-label` for those axes. Wireframes do not hide rear edges. Filled surfaces
use five hatch densities and painter's ordering, without lighting or an
exact hidden-surface solution for intersecting geometry. Arbitrary polygon
models, volumetric data, and a gnuplot-compatible 3-D terminal are absent.

## Multiple panels and overlays

`plot-multiplot!` takes a list of scenes plus row and column counts. Each
dimension may be 1..4 and the scene list must fit the panel count. It clears
the canvas, temporarily assigns viewports, renders the scenes, and restores
their original option lists. It does not display by itself.

```scheme
(import (scheme base) (scheme inexact)
        (myscheme plot) (myscheme graphics))
(let ((a (make-plot -3.2 3.2 -1.2 1.2
           '((title . "SINE") (ticks . 2))))
      (b (make-plot 0 10 0 6
           '((title . "HISTOGRAM") (ticks . 2)))))
  (plot-function! a sin -3.14 3.14 24)
  (plot-histogram! b '(1 1 2 3 4 5 5 7 8 9) 5)
  (plot-multiplot! (list a b) 1 2)
  (graphics-show!))
```

Two by two is a useful practical upper limit for readable text at this
resolution. All panels share global foreground/background colors. If
different scenes request different colors, the final color selection
affects the whole displayed picture.

For a manually composed overlay, use `(plot-render! p)` for the first
scene, `(plot-render! q #f)` for another, then `(graphics-show!)`. Later
rendering can overwrite existing axes and filled pixels, so a single scene
with several series is usually easier to control.

## Plot performance, memory, and troubleshooting

Sampling, statistics, transforms, clipping, filling, and text drawing are
native C64 work. Complex plots can take a long time at 1 MHz. VICE warp and
Ultimate turbo help execution speed; neither increases the number of
Scheme object handles. Begin with about 24 curve samples, 5 by 5 grids, and
a few contour levels. Increase them only after checking the result.

The optimized renderer combines adjacent pixels in a cached bitmap byte and
updates horizontal spans by byte. Every public drawing call commits its
pending changes before returning. Plot rendering also caches coordinate
transforms for that render and projects each mesh vertex once. Changing a
scene's options or data takes effect on the next render. Shared wireframe
edges are still drawn in both original directions, preserving their
Bresenham pixel patterns.

The transform and projected-vertex caches use additional temporary heap
cells. Large grids can therefore need more working memory while rendering,
even though they perform fewer repeated calculations. Reduce grid dimensions
if rendering raises a storage error. Benchmark cases, measured speedups,
bitmap comparisons, and limitations are in
[Plotting performance](PLOTTING-PERFORMANCE.md).

The four chart-rendering benchmarks recorded speedups of 1.25x to 2.44x
in PAL VICE cycle counts. The separate sampling workload was essentially
unchanged. These measurements do not establish physical Ultimate wall-clock
speedups.

For an existing scene named `p`, measure rendering separately from waiting
for a key:

```scheme
(import (myscheme time) (myscheme graphics))
(time (begin (plot-render! p) #t))
(graphics-show!)
```

Returning `#t` avoids printing the full plot object after the timed call.
Use `graphics-show!` again to redisplay the unchanged framebuffer;
`plot-show!` renders the scene again before displaying it.

The REU framebuffer does not consume the Scheme object heap, but plot
scenes, sampled numbers, lists, vectors, and temporary calculation frames
do. Reuse a small grid for several views rather than constructing several
copies. Clear retained series with `plot-clear!` or drop references to a
scene so ordinary garbage collection can reclaim it. A numerical maximum
such as 64 grid nodes per axis is an API bound, not a guarantee that the
largest allowed grid will fit in the remaining heap.

| Symptom | Check or action |
| --- | --- |
| Drawing commands leave text visible | This is normal buffered drawing. Call `graphics-show!` or `plot-show!`. |
| The picture seems stuck | The viewer waits for a key. Return or another key resumes Scheme; a large plot may still be computing before presentation. |
| Nothing visible after presentation | Use different foreground/background colors; check ranges, viewport, positive log domains, and whether data lies in range. |
| An expected line is absent | Check explicit `#f` gaps, domain errors while sampling/mapping, and whether only one valid point remains. |
| A curve crosses an asymptote | The sampler connects adjacent valid samples. Add explicit gaps or select a better sample range/density. |
| A radius or drawing coordinate is rejected | Drawing coordinates/radii require exact integers; use `exact` after rounding. Triangle vertices must already be on-screen. |
| A bar vanishes on a logarithmic axis | Supply a positive baseline; the default is zero. |
| A chart exhausts storage | Reduce samples, grid dimensions, contour levels, or retained series. Turbo changes speed, not heap capacity. |
| `turbo-supported?` is false in VICE | Expected for ordinary C64 VICE. Use emulator warp for faster calculation. |
| A gnuplot command is unrecognized | Use the Scheme plotting API; the gnuplot command language is not implemented. |

# Timing calls on the C64

MyScheme provides the standard `(scheme time)` library and the extension
`(myscheme time)`. The clocks and timing reports execute on the C64 itself.
No desktop stopwatch, VICE monitor connection, or host calculation service
is required.

## Time one expression

```scheme
(import (scheme base) (myscheme time))

(time (+ 20 22))
```

The macro prints a line such as `Elapsed: 0.6 s`, then returns the expression's
value, here `42`. The displayed duration is an example: actual time depends
on the expression, machine speed, interpreter state, and garbage collection.

Use it around a function call:

```scheme
(define (work count)
  (let loop ((left count) (answer 0))
    (if (= left 0) answer
        (loop (- left 1) (+ answer 1)))))

(time (work 100))
```

`time` accepts exactly one expression. To time several operations, make
them a single `begin` expression:

```scheme
(time
  (begin
    (work 50)
    (work 100)))
```

The body is evaluated once, in its original lexical environment. The macro
is hygienic: local variables named `time-call`, `start`, or `results` do not
capture the helper procedures or internal bindings.

## Time a zero-argument procedure

`time-call` is the procedure form. It accepts a zero-argument thunk:

```scheme
(time-call (lambda () (work 100)))
```

Both forms preserve zero, one, or multiple returned values:

```scheme
(call-with-values
  (lambda () (time (values 20 22)))
  +)
```

This prints one timing report and returns `42` from the final `+` consumer.
The reporting line goes to the current output port, so it can be captured:

```scheme
(define report (open-output-string))
(define answer
  (parameterize ((current-output-port report))
    (time (work 100))))

answer
(get-output-string report)
```

The end timestamp is taken before printing the timing report. Thus the
duration includes calling the thunk, evaluating its body, allocations,
garbage collection, I/O and waiting performed by that body, and timing-wrapper
overhead. It excludes printing the timing report itself
and the REPL's later printing of the returned value. Nested `time` calls
print separate reports; the outer measurement includes the inner report.

An exception propagates normally and does not print a completion report.
A continuation escape also skips the report. If a saved continuation later
re-enters the timed computation and reaches a normal return, it can print
another report; its elapsed interval includes time spent outside the
computation. These forms measure elapsed time, not exclusive CPU usage.

## Measure plotting separately from keyboard waiting

Use `plot-render!` to measure calculation and drawing without waiting for
the viewer to be dismissed:

```scheme
(import (scheme base) (myscheme time)
        (myscheme plot) (myscheme graphics))

(define p (make-plot 0 10 0 10 '((title . "TIMED PLOT"))))
(plot-lines! p '((1 2) (3 7) (5 4) (8 8)))
(time (plot-render! p))
(graphics-show!)
```

Timing `(plot-show! p)` instead includes the time spent waiting for a key.
Likewise, timing an entire `include` of a multi-chart example includes all
its calculations and all the viewer waits.

The elapsed hardware clock has 0.1-second resolution. Very short operations can
report zero or be dominated by timing-wrapper overhead. Repeat a small
operation in a loop and measure the batch when necessary. Exact integers
still have the ordinary -32768..32767 limit, so keep loop counts and exact
accumulators in range.

VICE warp changes how quickly emulated time passes relative to your PC's
wall clock. The report measures elapsed C64 time; it is not the number of
seconds you waited at the desktop while warp was enabled. Ultimate turbo
changes C64 CPU execution speed relative to the hardware time source;
ordinary C64 VICE does not expose that Ultimate interface. Neither mode
increases the Scheme heap capacity.

## Standard `(scheme time)` reference

```scheme
(import (scheme base) (scheme time))
(current-jiffy)
(jiffies-per-second)
```

The standard library exports exactly these three procedures:

| Procedure | Behavior in this implementation |
| --- | --- |
| `(current-jiffy)` | Exact count of whole seconds since the timing clock was initialized after bootstrap. Range 0..32767. |
| `(jiffies-per-second)` | Exact `1`, matching the coarse standard jiffy unit. |
| `(current-second)` | Inexact calendar time in TAI seconds since 1970-01-01 00:00:00 TAI, after explicit calibration. |

`current-jiffy` and the private elapsed clock used by `time` share the same
startup origin, but expose different precision. The standard jiffy count
uses one-second units to fit the exact-integer profile for more than nine
hours. Once the count exceeds 32767, `current-jiffy` raises an implementation
restriction rather than returning an inexact integer or silently wrapping.
The private elapsed clock used by `time` does not have this nine-hour
exact-integer restriction.

The usual manual elapsed-time calculation is therefore available for
intervals within that range, with one-second resolution:

```scheme
(let ((before (current-jiffy)))
  (work 100)
  (/ (- (current-jiffy) before) (jiffies-per-second)))
```

Use `time` when a tenth-of-a-second report is more useful. Setting the
calendar clock does not change the monotonic jiffy origin or reset an
active elapsed-time measurement.

## Calendar-clock calibration

A plain C64 and its REU do not supply a trusted calendar date. MyScheme
therefore does not invent the current date or silently treat uptime as
TAI calendar time. `current-second` raises an implementation restriction
until the extension `set-current-second!` has supplied a reference value.
Timing calls with `time`, `time-call`, or `current-jiffy` need no calendar
calibration.

```scheme
(import (scheme base) (scheme time) (myscheme time))

(clock-set?)
; Initially #f.

(set-current-second! 0.0)
; For illustration only: assign the TAI epoch, not today's date.

(clock-set?)
; Now #t.

(current-second)
; TAI epoch plus elapsed C64 time since that assignment.
```

For a meaningful calendar reading, replace the demonstration value with
a trusted current TAI timestamp. TAI differs from UTC and POSIX/Unix time;
do not assume a Unix timestamp is already a TAI timestamp. The C64 BASIC
floating-point representation still applies, so large epoch values have
less fractional precision than the small uptime values used by `time`.
Modern calendar timestamps normally need an inexact literal, such as a
decimal point or `#i` prefix, because they exceed the exact-integer range.

## Extension `(myscheme time)` reference

| Form or procedure | Meaning |
| --- | --- |
| `(time expression)` | Hygienic macro; evaluate once, print `Elapsed: <decimal> s`, preserve all returned values. |
| `(time-call thunk)` | Procedure form taking a zero-argument procedure; same reporting and value preservation. |
| `(set-current-second! tai-seconds)` | Calibrate the calendar clock from a numeric TAI timestamp. |
| `(clock-set?)` | Return whether calendar calibration has been supplied. |

`time` and these calibration helpers are extensions; they are deliberately
not added to the three-name standard `(scheme time)` export set. They are
also present in MyScheme's interactive environment. In a program with
explicit imports, use `(myscheme time)` for them.

The elapsed clock uses the CIA2 time-of-day hardware rather than the
KERNAL's IRQ-maintained software jiffy counter. It therefore continues
while Scheme evaluation masks normal IRQs. This also keeps timing
independent of the interpreter's allocation rate and of BASIC arithmetic
calls. The implementation requires ownership of that CIA2 clock; software
that reprograms it can invalidate timing results.

Initialization selects 50 Hz when the KERNAL identifies a PAL machine and
60 Hz for NTSC. The machine's TOD input frequency must match that choice.
For an NTSC VICE configuration, use both `-ntsc` and `-power60`; selecting
NTSC video alone can retain a 50 Hz power setting. Ordinary PAL VICE uses
the default 50 Hz setting. Custom power-frequency configurations are not
automatically detected.

The CIA2 clock supplies time of day, not a date. Its state must be sampled
at least once in every 24-hour interval to extend day rollover correctly.
The evaluator polls it during Scheme execution, but leaving a blocking
keyboard/viewer operation or a suspended emulator unattended for more than
a full day can lose whole days from the elapsed count. The private counter
holds unsigned 32-bit tenths of a second, roughly 13.6 years; exhaustion
raises an implementation restriction rather than wrapping. The five-byte
numeric representation can also reduce fractional precision after very
long uptimes. None of these clocks provides persistent time across reset.

# Build, verification, and further reading

## Release identity and rebuilding

This guide describes the optimized plotting release compiled with 64tass 1.60.3243.
The same myscheme.prg runs on the C64 Ultimate and VICE. The packed PRG is self-contained.
The intermediate myscheme-native.prg is not the program to launch.

| Artifact | Verified identity |
| --- | --- |
| Unified PRG | 50,392 bytes; requests Ultimate speed index 15 when exposed. |
| SHA-256 | `f63b14eebbfac09a071d43d1c9d39fcf7ff8ed8b4d4139152b6c6b53f1cd6882` |

From the source folder in PowerShell, using Python 3 and the supplied
neighboring assembler and VICE folders:

```powershell
./build.ps1
python tools/make_disk.py
./run-vice.ps1
```

The build packs native code and the Scheme bootstrap with LZ/Huffman
coding. The loader stages these in private REU storage before expansion.
User calculations and drawing then execute on the C64. Host build and test
tools are development utilities, not a calculation or rendering backend.

The loader detects exposed Ultimate turbo registers before writes and
requests index 15 before native decompression and again before Scheme
initialization. Ordinary C64/VICE runs use the same executable and leave
unavailable turbo registers untouched. Ultimate software turbo control must
be enabled in the device menu. Rebuild with ./build.ps1 -UltimateTurboIndex -1
to leave startup speed unchanged on every device.

## Validation record

The 22 report sets below identify their tested programs or build-tool inputs.
Use program hashes to match runtime validation to an executable. Sharded
runs preserve the original case indices and order. Their retained prefix
provenance can contain unexecuted rows; canonical reports use only completed,
disjoint cases. This is regression evidence, not exhaustive proof or formal
R7RS certification. Physical Ultimate clock changes have not been tested.

| Packaged report | Passed / total |
| --- | --- |
| `plot-speed-validation-20261215/authored-results.json` | 717 / 717 |
| `plot-speed-validation-20261215/chibi-results.json` | 702 / 702 |
| `plot-speed-validation-20261215/extended-results.json` | 166 / 166 |
| `plot-speed-validation-20261215/graphics-results.json` | 50 / 50 |
| `plot-speed-validation-20261215/plotting-results.json` | 38 / 38 |
| `plot-speed-validation-20261215/plotting-performance-results.json` | 10 / 10 |
| `plot-speed-validation-20261215/grid-memory-results.json` | 1 / 1 |
| `plot-speed-validation-20261215/runtime-init-results.json` | 9 / 9 |
| `plot-speed-validation-20261215/gc-graphs-results.json` | 3 / 3 |
| `plot-speed-validation-20261215/heap-cache-results.json` | 7 / 7 |
| `plot-speed-validation-20261215/bootstrap-index-results.json` | 8 / 8 |
| `plot-speed-validation-20261215/heap-native-results.json` | 13 / 13 |
| `plot-speed-validation-20261215/graphics-cache-results.json` | 10 / 10 |
| `plot-speed-validation-20261215/display-results.json` | 4 / 4 |
| `plot-speed-validation-20261215/keyboard-results.json` | 18 / 18 |
| `plot-speed-validation-20261215/disk-results.json` | 13 / 13 |
| `plot-speed-validation-20261215/repl-boundary-results.json` | 7 / 7 |
| `plot-speed-validation-20261215/loader-results.json` | 1 / 1 |
| `plot-speed-validation-20261215/loader-turbo-results.json` | 16 / 16 |
| `plot-speed-validation-20261215/disk-roundtrip-results.json` | 4 / 4 |
| `plot-speed-validation-20261215/lzpack-results.json` | 9 / 9 |
| `plot-speed-validation-20261215/plot-benchmark-results.json` | 6 / 6 |

## Sources and companion material

The 702 retained Chibi groups are the original exact16/ASCII compatibility
baseline. They do not cover every newly supported float input. Focused
float, graphics, and plot suites add coverage. Read build/release-validation.json
and docs/CONFORMANCE.md for provenance and profile details. SHA256SUMS.json
records release-file checksums. The Chibi source and BSD license remain
under tests/vendor/chibi; the project license is LICENSE.

The source-verified API references in this guide were checked against
libraries.scm, float.scm/float.asm, graphics.scm/graphics.asm, plotting.scm,
time.scm/time.asm, heap.scm/heap_stats.asm,
ports.asm/data.scm, architecture.inc, and the focused tests. Companion
references are README.md, GRAPHICS.txt, docs/FLOATING-POINT.md,
docs/PLOTTING.md, docs/PLOTTING-PERFORMANCE.md, docs/TIMING.md, docs/HEAP.md,
and docs/CONFORMANCE.md. Example files are on the D64 and
in examples/. These describe the shipped implementation's behavior.

- [R7RS-small corrected report and standard libraries](https://standards.scheme.org/corrected-r7rs/)
- [Official Ultimate turbo settings and registers](https://1541u-documentation.readthedocs.io/en/latest/config/turbo_mode.html)
- [VICE settings and resources manual](https://vice-emu.sourceforge.io/vice_6.html)
- [Annotated Commodore BASIC/KERNAL listing](https://www.pagetable.com/c64ref/c64disasm/)

The external pages above were checked on 09 December 2026. Device menus and
firmware can differ; use the documentation for the installed model/firmware.
