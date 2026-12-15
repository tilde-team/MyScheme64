# Native C64 plots

`(myscheme plot)` builds charts in the C64's 320 by 200 REU framebuffer.
Sampling, statistics, contour construction, 3-D projection, and rasterization
run on the C64. No desktop renderer or network service is used.

```scheme
(import (scheme base) (scheme inexact) (myscheme plot))
(define p (make-plot -3.2 3.2 -1.2 1.2
  '((title . "SINE") (x-label . "X") (y-label . "Y") (grid . #t))))
(plot-function! p sin -3.14 3.14 48 '((label . "SIN X")))
(plot-show! p)
```

Press a key to return from the plot to Scheme. `plot-render!` draws without
displaying; `plot-show!` renders and then calls the blocking `graphics-show!`.
In `plots-2d.scm` a key advances through five charts; `plots-3d.scm` has three.
The REPL prompt returns only after the last chart. Between charts the text
screen shows a `Rendering n/total` message while the next image is computed.
At stock 1 MHz this can take a long time. The supplied Windows VICE hotkeys
use **Alt+W** to toggle warp mode; enable it during calculation and disable
it when normal speed is wanted. Ultimate `turbo!` does not enable VICE warp.
Displaying a plot preserves the interpreter's RAM, stack, and text display.
For a gallery, load one of the files in [examples](../examples/plot-gallery.scm)
through a mounted C64 disk and `include`. Filenames follow Commodore DOS
conventions, rather than Windows paths.

This is a Scheme plotting library with broad native chart support. It does
not interpret the gnuplot command language or emulate all gnuplot terminals,
plugins, interactive mouse behavior, or specialized styles.

## Scenes and options

`(make-plot xmin xmax ymin ymax [options])` creates a retained scene. Every
`plot-…!` addition returns that scene; several series can be overlaid in order.
`plot-clear!` removes the series. `plot-series` returns their order of addition.
An optional final argument is an association list, with dotted key/value pairs:

```scheme
(plot-lines! p '((0 0) (1 1) (2 0))
  '((label . "MEASURED") (marker . cross)))
(plot-points! p '((0 0.1) (1 0.9) (2 0.1)) '((marker . square)))
```

Each XY point is a list or vector whose first two fields are X and Y.
`#f` between points breaks a connected curve. Sampled functions also leave a
gap when evaluation raises an exception or returns a non-real value. Segments
and filled shapes are clipped to the viewport. Function sampling does not
attempt to discover a discontinuity between two valid sampled endpoints;
increase the sample count or insert explicit gaps where needed.

| Scene option | Default | Meaning |
| --- | --- | --- |
| `title`, `x-label`, `y-label` | `""` | ASCII labels; the Y label is horizontal |
| `viewport` | `#(36 18 310 174)` | Inclusive left, top, right, bottom pixel bounds |
| `axes` | `#t` | Numeric ticks and tick labels; the frame remains visible |
| `ticks` | `4` | Number of intervals, from 1 through 10 |
| `grid` | `#f` | Draw grid lines at tick positions |
| `x-log`, `y-log` | `#f` | Base-10 coordinate scales; coordinates must be positive |
| `legend` | `#t` | Show each series' `label`, when supplied |
| `foreground`, `background` | `1`, `0` | Global C64 color numbers, 0 through 15 |

Use `(plot-option! p 'title "NEW TITLE")` to change an option. Numeric labels
are limited to seven characters and legend labels to ten, to fit the screen.
Text uses an 8 by 8 font. Hires pixels have two states; foreground/background
colors apply to the whole canvas. Markers and hatch densities distinguish
series. The five fill levels, `shade` 0 through 4, use horizontal patterns
with 0%, 25%, 50%, 75%, and 100% foreground coverage.

`plot-coordinate`, `plot-map-x`, and `plot-map-y` convert data coordinates to
pixels. `plot-bounds` computes `(xmin xmax ymin ymax)` for a point collection,
ignoring `#f` gaps and expanding a constant dimension by one unit each way.

## Native chart families

All procedures below take the scene as their first argument and accept one
optional final options alist. Series options override the corresponding
scene defaults where applicable.

| Procedure | Data or remaining arguments | Native behavior |
| --- | --- | --- |
| `plot-points!`, alias `plot-scatter!` | `points` | `marker`: `dot`, `plus`, `cross`, or `square` |
| `plot-lines!`, alias `plot-line!` | `points` | Connected segments, with explicit gaps |
| `plot-lines-points!` | `points` | Connected segments and markers |
| `plot-function!` | `f from to count` | Uniform sampling of Y = f(X) |
| `plot-parametric!` | `fx fy from to count` | Uniform parameter sampling of X(t), Y(t) |
| `plot-polar!` | `radius from to count` | Radians; maps R(t) to Cartesian coordinates |
| `plot-steps!` | `points` | `step`: `post` or `pre` |
| `plot-impulses!` | `points` | Vertical lines from `baseline`, default 0 |
| `plot-filled-curves!` | `points` | Area between the curve and `baseline` |
| `plot-bars!`, alias `plot-bar!` | `points` | Data-unit `width` (default 0.7), `baseline`, and `shade` |
| `plot-histogram!` | `values bins` | Equal bins spanning the scene's X range |
| `plot-box!`, alias `plot-boxplot!` | `x values` | Quartiles, median, Tukey whiskers, and outlier crosses |
| `plot-pie!` | `values` | Nonnegative slices; optional `labels` list |
| `plot-error-bars!` | `((x y error) …)` or `((x y low high) …)` | Symmetric errors or explicit bounds; `width` controls caps |
| `plot-vectors!` | `((x y dx dy) …)` | Directed segments with pixel-sized arrowheads |
| `plot-candlesticks!` | `((x open high low close) …)` | Hollow rising bodies and solid falling bodies |
| `plot-ohlc!` | same financial rows | High/low stems and open/close ticks |
| `plot-bubbles!` | `((x y radius) …)` | Circular outlines; radius in pixels, limited to 1..20 |
| `plot-labels!` | `((x y "text") …)` | Positioned annotations |
| `plot-heatmap!` | `grid` | Five-density filled cells; optional `z-range` |
| `plot-contour!` | `grid levels` | Interpolated marching-squares isolines |
| `plot-wireframe!`, alias `plot-mesh!` | `grid` | Orthographic mesh along both grid directions |
| `plot-surface!` | `grid` | Depth-sorted filled quadrilaterals, with optional mesh |

`plot-sample` returns sampled XY data without adding a series. Counts must be
2 through 1024. `plot-histogram-data` returns bin-center/count pairs:

```scheme
(plot-histogram-data '(0 1 2 3 4 5 6 7 8 9 10) 2 0 10)
; two bins centered at 2.5 and 7.5, containing 5 and 6 values
```

Bins are left-inclusive and right-exclusive, except that the final bin includes
the upper bound. Values outside the supplied range are omitted. Bin counts are
frequencies, not probability densities. There may be 1 through 256 bins.

`plot-quantile` uses linear interpolation at position `(n - 1) * q` in the sorted
sample, for 0 <= q <= 1. `plot-summary` returns minimum, first quartile, median,
third quartile, and maximum. Box whiskers end at the extreme observations
within 1.5 interquartile ranges of the quartiles; more distant observations
are rendered as outliers. Empty samples and all-zero pie totals are errors.

## Grids, contours, and 3-D views

```scheme
(define g (plot-grid (lambda (x y) (- (* x x) (* y y)))
                    -2 2 -2 2 8 8))
(define c (make-plot -2 2 -2 2 '((title . "CONTOURS"))))
(plot-contour! c g '(-2 -1 0 1 2))
(plot-show! c)

(define m (make-plot -2 2 -2 2 '((axes . #f) (title . "WIRE MESH"))))
(plot-wireframe! m g '((azimuth . 45) (elevation . 30)))
(plot-show! m)
```

`plot-grid` samples `f(x,y)` at `nx` by `ny` nodes, including both ends of each
range. Each dimension is 2 through 64; the heap can impose a lower practical
limit. An exception while sampling a grid propagates to the caller. Contours
linearly interpolate each crossed cell edge and resolve saddle ambiguity with
the bilinear asymptotic determinant. Heatmaps fill the regions between grid
nodes using the average of their four corners.

3-D options are `azimuth` and `elevation` in degrees, `zoom` (default 0.26),
and an optional `(z-range . (zmin zmax))`. Otherwise Z is scaled from the data.
The projection normalizes each data dimension before rotating it. Wireframes
show all edges. With `axes` enabled, projected X/Y/Z axes replace the 2-D
numeric ticks; `x-label`, `y-label`, and `z-label` name these axes.
Surfaces use a painter's ordering of filled grid cells and
five hatch densities; `(mesh . #f)` removes their outlines. This is an
orthographic height-field renderer, without perspective, lighting, arbitrary
polygon models, or an exact hidden-surface algorithm for intersecting geometry.

`(plot-multiplot! plots rows columns)` renders up to four rows and four columns
on the same canvas, preserving each scene's options afterward. Display the
result with `(graphics-show!)` from `(myscheme graphics)`. Two by two panels
are a useful practical limit for readable labels; use fewer ticks on small
panels. Foreground/background colors remain global to the canvas.

Start with 24–64 curve samples and grids around 8 by 8. Rendering is native
6510 work, so dense surfaces, many contour levels, and large statistics samples
can be slow. The framebuffer lives in the REU, while scenes and sampled values
share the Scheme heap. Turbo on the Commodore 64 Ultimate or VICE warp can help.

The optimized renderer batches framebuffer-byte updates and horizontal
spans, caches coordinate transforms within each render, and reuses projected
mesh vertices. Caches are rebuilt for each render so option/data changes take
effect immediately. Projected vertices consume temporary heap storage;
use `(heap-free-cells)` from `(myscheme heap)` when increasing grid sizes.
See [measured benchmarks and reproduction instructions](PLOTTING-PERFORMANCE.md).

## Validation

`tests/plotting.json` contains native framebuffer probes for every named chart
family, coordinate and logarithmic transforms, clipping, gaps, bin edges,
quantiles, contour saddles, surface fills, and panel preservation. They execute
through `tools/vice_tests.py` on the assembled interpreter. Plot display is
checked separately because it waits for a keyboard event. Development raster
stubs are useful for algorithm checks and are not release conformance evidence.
