# MyScheme64

Native 6510 Scheme for the Commodore 64, VICE, and Commodore 64 Ultimate,
with **16 MiB REU required**. The runtime implements the R7RS-small base
interface, finite floating-point arithmetic, C64 graphics, and native plots.
All calculations and rendering run on the C64; no desktop backend is used.

The illustrated [MyScheme Usage Guide](docs/MyScheme-Usage-Guide.pdf) covers
startup, Scheme programming, the full base reference, floating point,
graphics, plotting, REU access, and Ultimate turbo controls.

The plotting library includes points, connected lines, function/parametric/
polar curves, contours, 3D wire meshes and surfaces, box plots, pies, bars,
histograms, heatmaps, error bars, vectors, steps, impulses, filled curves,
candlesticks/OHLC, labels, bubbles, and multiplots. It is a Scheme API:
**it does not implement the gnuplot language or complete gnuplot feature parity**.
The canvas is a 320x200 binary bitmap with two global C64 palette colors.

## Run

The release contains one `myscheme.prg` for both C64 Ultimate and VICE,
the same program in `build/myscheme.prg`, and a D64 disk with that program
and examples. The timing-enabled release disk is also provided as
`myscheme-time.d64`.

```powershell
./run-vice.ps1
```

The launcher enables the 16 MiB REU and uses VICE warp for initialization,
then returns to normal speed at the first prompt. Its default executable is
`../GTK3VICE-3.10-win64/bin/x64sc.exe`; override with `-Vice`.
On the Ultimate, enable its REU, load the PRG, and `RUN` (`SYS 2064`).
Initialization executes substantial Scheme code and is slow at stock 1 MHz;
turbo is recommended. Reset the machine to exit.

At `>` enter complete forms and press Return. Unclosed parentheses,
strings, escaped identifiers, and block comments continue across lines.

## Floating point

```scheme
(+ 1.5 2.25)
(/ 3 2)
(import (scheme inexact) (myscheme numeric))
(number->decimal-string (sqrt 2))
(sin 0.5)
```

The first results are `3.75`, `1.5`, and `"1.41421356"`.
Exact integers retain the range -32768..32767. Inexact reals use the C64
BASIC five-byte format (32-bit significand, about nine decimal digits),
with approximate nonzero magnitudes `2.94e-39`..`1.70e38`.
Write `32768.0` or `#i32768` when an inexact large integer is intended.
NaNs, infinities, non-real complex numbers, and nonintegral exact rationals
are not represented. Numeric overflow and domain errors raise exceptions.

`number->string`/`write` preserve floating-point bits on reading back,
using a standard `#iN/D` representation when a short decimal cannot do so.
`number->decimal-string` provides short display text for people and labels.
See [floating-point details](docs/FLOATING-POINT.md).

## Timing function calls

```scheme
(import (scheme inexact) (scheme time) (myscheme time))
(time (sqrt 2))
(time-call (lambda () (+ 20 22)))
```

`time` prints `Elapsed: ... s` and preserves the expression's returned
value or values. It measures elapsed C64 time with 0.1-second resolution;
VICE warp changes how quickly that time passes relative to the desktop.
For plots, time `(plot-render! p)` to exclude waiting for a viewer keypress.

The standard `(scheme time)` library exports `current-jiffy`,
`jiffies-per-second`, and `current-second`. Jiffies are exact whole seconds
and report a restriction beyond 32767 seconds, preserving the exact16
numeric profile. Absolute TAI calendar time requires explicit
`set-current-second!` calibration; ordinary elapsed timing works immediately.
See [timing usage and clock limits](docs/TIMING.md).

## Graphics and plots

```scheme
(import (myscheme graphics))
(graphics-open)
(graphics-clear 0)
(graphics-color! 1 6)
(draw-line! 0 0 319 199)
(draw-circle! 160 100 40)
(fill-ellipse! 80 100 30 15)
(graphics-text! 16 16 "Scheme graphics")
(graphics-show!)
```

`graphics-show!` displays the buffered image until a key is pressed, then
restores the text display and interpreter RAM. Drawing is clipped to the
canvas. See [graphics and turbo reference](GRAPHICS.txt).

```scheme
(import (scheme inexact) (myscheme plot))
(define p (make-plot -3.2 3.2 -1.2 1.2
  '((title . "SINE") (grid . #t))))
(plot-function! p sin -3.14 3.14 32)
(plot-show! p)
```

Plotting supports shared scenes, axes, labels, logarithmic transforms,
clipping, sampling and multiple overlaid series. Modest sample counts and
grids suit the C64 heap. See [plot API and limits](docs/PLOTTING.md) and
[examples](examples/plot-gallery.scm). With the release disk mounted as
device 8, `(include "plot-gallery.scm")` runs the gallery.
`plots-2d.scm` and `plots-3d.scm` show five and three charts respectively:
each key advances to the next calculation, and the prompt returns after
the final chart. Progress messages appear between pictures. In the supplied
Windows VICE configuration, **Alt+W** toggles warp to speed up calculations.

## Ultimate turbo option

Enable software control in the Ultimate's Turbo Mode menu first.

```scheme
(turbo-supported?)
(turbo! 15)
(turbo! 0)
```

The speed argument is a hardware index 0..15: index 15 selects 48 MHz on
the original Ultimate64 or 64 MHz on Elite-II/C64 Ultimate models using
that table. Ordinary VICE/C64 returns `#f` without writing turbo registers.
Hardware clock changes have not been tested on a physical Ultimate.
See the [official control register documentation](https://1541u-documentation.readthedocs.io/en/latest/config/turbo_mode.html).

The single `myscheme.prg` requests index 15 before decompression and Scheme
initialization when it detects exposed Ultimate registers. Ordinary VICE
and C64 systems continue without turbo writes. Rebuild with
`./build.ps1 -UltimateTurboIndex -1` to leave startup speed unchanged, or
select another index with `-UltimateTurboIndex 0` through `15`.

## Build and verify

Python 3 and `../64tass-1.60.3243/64tass.exe` are required.

```powershell
./build.ps1
./build.ps1 -Test
./build.ps1 -Conformance
python tools/vice_loader.py
python tools/vice_smoke.py
python tools/vice_graphics_smoke.py
```

To rebuild the example disk after building the program:

```powershell
python tools/make_disk.py
```

The build assembles `myscheme-native.prg`, compresses native code and the
Scheme bootstrap using LZ/Huffman coding, and assembles the self-contained
`myscheme.prg`. The loader stages both assets in REU before expanding native
code. Its PRG stays below the C64 I/O area; resident code stays below C000.
`myscheme-native.prg` is an intermediate image; run the packed PRG.
The expanded Scheme source streams from REU and definitions are evaluated
one at a time during initialization. User submissions retain ordinary
whole-program continuation semantics.
Bootstrap decompression uses already-written REU source as a 65535-byte
history window, with two temporary RAM pages for output and cached history.

Native VICE tests execute the actual 6510 program with BASIC/KERNAL ROMs.
The retained 702-case Chibi suite is an **exact16/ASCII compatibility
baseline**, not a test of every newly supported floating-point input.
Focused floating-point, graphics and plotting suites add that coverage.
Preserve [Chibi's source and BSD license](tests/vendor/chibi/COPYING).
See [conformance and verification](docs/CONFORMANCE.md) and the packaged
`build/release-validation.json` for executable hashes and matching reports.

## Memory

Values are 16-bit handles into 32767 eight-byte REU heap cells; collection
uses an iterative REU worklist. The Scheme value stack is 4 KiB. Strings
and symbols hold at most 255 bytes; characters cover U+0000..U+00FF.

```scheme
(import (myscheme heap))
(heap-stats)
(heap-free-cells)
(heap-used-cells)
(heap-total-cells)                 ; 32767
(gc-count)
(gc)                               ; collect, then report free cells
```

`heap-stats` returns an association list with `total-cells`, `used-cells`,
`free-cells`, `cell-bytes` (8), and `collections`. Counts describe one
snapshot before allocating the returned objects; reading statistics does
not force collection. Used cells include unreachable objects until the
collector reclaims them. The counter saturates at 65535 collections and
returns an inexact number above 32767. See the
[heap statistics reference](docs/guide-extensions.md#heap-statistics).

Public raw REU access has **480 banks**, each 32768 bytes, bank 0..479 and
offset 0..32767. The last public byte is `$EFFFFF`; byte values are 0..255.
`(reu-bank-count)` returns 480. The upper 1 MiB is reserved for runtime use.

| Reserved REU | Use |
| --- | --- |
| F00000..F1FFFF | Expanded Scheme bootstrap |
| F20000..F2FFFF | Framebuffer, palette, presentation backups |
| F30000..F4FFFF | Flood-fill work storage |
| F50000..F6FFFF | Packed Scheme/native load assets |
| F70000..FBFFFF | Equality, collector, binding cache, graph writer |
| FC0000..FFFFFF | Scheme object heap |

CPU RAM C000..CCFF contains token/input buffers, REU cache, bootstrap cache,
symbol buckets and datum labels; E000..EFFF is the Scheme stack and
F000..FFFF is the embedding source buffer. Display temporarily saves
CC00..FFFF in REU, presents bitmap RAM at E000, then restores it before
Scheme resumes. BASIC/KERNAL workspaces are preserved around ROM calls.
