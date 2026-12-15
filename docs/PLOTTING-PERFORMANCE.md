# Plotting performance

The plotting engine executes on the emulated or physical C64. Its running
time includes Scheme evaluation, floating-point arithmetic, temporary heap
objects and garbage collection, clipping, rasterization and REU transfers.
The CPU's turbo setting is therefore not a direct multiplier for every part
of a plot.

The December 2026 optimization retains framebuffer bytes while drawing,
updates horizontal spans by byte masks, caches per-render coordinate bounds,
reuses mapped endpoints in connected lines, and projects each mesh vertex
once. Public plot objects retain their original seven-slot layout. A fresh
internal render descriptor prevents cached coordinates from surviving scene
option changes or multiplot viewport changes. Wireframe edges retain both
directions where the original rasterizer's endpoint order affects pixels.

The coordinate descriptor and projected-grid cache use temporary Scheme heap
cells while a render is active. Avoiding repeated calculations can reduce
temporary allocation, but retaining projected vertices also consumes space.
Keep grids modest and use the heap statistics to inspect available storage;
turbo does not increase the heap's capacity.

## Measured results

The optimized executable has SHA-256
`f63b14eebbfac09a071d43d1c9d39fcf7ff8ed8b4d4139152b6c6b53f1cd6882`.
The four chart-rendering workloads below achieved **1.25x to 2.44x the
baseline throughput**. All six complete bitmap and palette captures
matched byte for byte. These are PAL VICE measurements, rather than physical
C64 Ultimate turbo timings.

| Workload | Baseline cycles | Optimized cycles | Speedup | Timed GC, before/after |
| --- | ---: | ---: | ---: | ---: |
| Graphics fills, lines and text | 35,958,715 | 29,703,179 | 1.21x | 0 / 0 |
| Sine sampling, 24 points | 32,219,126 | 32,309,565 | 1.00x | 0 / 0 |
| Sine rendering, 24 points and axes | 2,795,048,026 | 1,145,700,801 | 2.44x | 20 / 8 |
| Wireframe rendering, 5 by 5 | 2,899,334,191 | 1,959,633,962 | 1.48x | 17 / 13 |
| Contour rendering, 5 by 5, 3 levels | 4,033,020,681 | 2,384,176,031 | 1.69x | 28 / 17 |
| Surface rendering with mesh, 5 by 5 | 4,458,661,909 | 3,566,254,897 | 1.25x | 29 / 25 |

The selected six workloads together used 14,254,242,648 cycles before and
9,117,778,435 afterward: **36.0% fewer cycles**, or **1.56x** combined
throughput. This total describes this suite's mixture of workloads. The
sampling control used 0.28% more cycles and remains effectively unchanged;
the main improvements are in rendering. The GC columns count collections
inside each measured workload, after both builds performed collection in
the untimed setup.

The [comparison report](../build/plot-speed-validation-20261215/plot-benchmark-results.json)
retains exact cycle counts, frame hashes, input hashes and clock checkpoints.
Its [baseline record](../build/plot-speed-validation-20261215/plot-benchmark-baseline-results.json)
and [raw candidate record](../build/plot-speed-validation-20261215/plot-benchmark-candidate-raw-results.json)
retain the complete measurements used in the comparison. Earlier runs that
did not normalize setup collection were discarded from the published
comparison, because leftover setup garbage skewed the short control cases.

## Reproduce the measurements

From the source directory, with the neighboring VICE distribution available:

```powershell
python tools/vice_plot_benchmark.py --prg build/myscheme.prg `
  --labels build/myscheme.labels --work-dir build/plot-benchmark `
  --json build/plot-benchmark-results.json --jobs 4
```

The harness initializes the complete Scheme program with a 16 MiB REU. To
reuse an existing matching initialization, add
`--snapshot-from PATH/TO/INITIALIZATION`. Its executable SHA-256 must match
the program under test. To compare against a previous report, add
`--compare PATH/TO/BASELINE-RESULTS.json`; the complete benchmark fixture
hash and individual setup/workload hashes must match.

Before and after runs can also complete independently. Compare their saved
64-bit records without rerunning emulation:

```powershell
python tools/vice_plot_benchmark.py --result-from build/candidate-results.json `
  --compare build/baseline-results.json --json build/plot-comparison.json
```

The baseline executable is the unified heap-statistics build with SHA-256
`3f3ac3e7ac0c9fdfebffe5a8f0763a52631b81bb83aba2f4273d4897f3a94b11`,
recorded in Git commit `6288defcd07f4c92cebe2011a2b5ef7307e3feda`.
Check out that commit separately and build it to reproduce the baseline.

## Measurement scope

Each case restores a matching initialized snapshot, runs its setup and an
explicit untimed `(gc)`, and then measures a frozen Scheme workload with
VICE's CPU cycle counter. Collecting first avoids timing an arbitrary amount
of garbage left by setup in one build but not the other. The timed
interval includes reading and evaluating that workload, garbage collection
that it triggers, drawing and a final native framebuffer-cache flush. It
excludes interpreter startup, the case's setup, printing a returned plot,
framebuffer extraction, and waiting for a viewer keypress.

The harness reads the full 64-bit CPU clock from snapshots taken at the
timing checkpoints. It verifies their program counters and checks the low
32 bits against the monitor register dumps. This avoids the Windows monitor's
32-bit stopwatch formatting wrap, including runs longer than one full wrap.
VICE defines its [clock as a 64-bit value](https://github.com/VICE-Team/svn-mirror/blob/main/vice/src/types.h)
and stores it first in the [C64 CPU snapshot module](https://github.com/VICE-Team/svn-mirror/blob/main/vice/src/mainc64cpu.c).

Sampling and rendering have separate cases. The curve-rendering case already
has its 24 samples; the mesh, contour and surface cases already have their
5 by 5 grid. Those render numbers therefore do not include constructing the
data. The separate sampling case measures construction of 24 sine samples.

The harness captures all 8,192 bitmap bytes and all 1,024 palette bytes after
the timed flush. Candidate frame hashes must match the baseline exactly.
It also checks that setup and drawing raise no exception, both setups perform
collection, the workload returns
`#t`, the full frame was transferred, and drawing/sampling has the expected
nonblank/blank bitmap. Setup and timed collection counts, restored free-cell
counts, and free cells immediately before and after the workload are retained
to help explain allocation-related differences.

These measurements use PAL VICE cycles. Parallel emulator instances change
host completion time, rather than the emulated cycle measurements. The
reports do not measure a physical C64 Ultimate in turbo mode, and converting
cycle counts by simply dividing by its advertised MHz would not establish
hardware wall-clock time. Full-frame equality on these workloads complements
the graphics and plotting regression suites; it is not exhaustive proof for
every possible scene.

## Practical settings

Start with 24 curve samples and a 5 by 5 grid, then increase detail as needed.
Fewer contour levels reduce repeated cell processing. For a quick preview,
disable numeric axes, grid and legend, use a wireframe instead of a filled
surface, or suppress a surface's mesh. Reuse sampled data between views.
Redisplay an unchanged framebuffer with `graphics-show!`; `plot-show!`
renders the scene again.

Time a render without the keypress wait or serialization of its plot object:

```scheme
(import (myscheme plot) (myscheme graphics) (myscheme time))
(time (begin (plot-render! p) #t))
(graphics-show!)
```
