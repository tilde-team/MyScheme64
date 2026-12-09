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
