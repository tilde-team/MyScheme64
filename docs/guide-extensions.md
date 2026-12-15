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
