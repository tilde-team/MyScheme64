# Native floating-point numbers

Inexact real numbers use the Commodore BASIC five-byte format: an exponent
and a 32-bit significand, including its implicit leading bit. Values occupy
one Scheme heap cell. Arithmetic and transcendental functions execute the
C64's BASIC ROM on the machine; no host calculation service is involved.
ROM entry points and workspace conventions are checked against the
[annotated BASIC/KERNAL listing](https://www.pagetable.com/c64ref/c64disasm/).

The approximate finite range is `2.94e-39` through `1.70e38`, with about nine
decimal digits of precision. This implementation does not represent NaNs,
infinities, complex values, or non-integral exact rational numbers. Domain
errors and floating-point overflow raise Scheme exceptions. Underflow can
produce inexact zero.

Decimal and exponent syntax such as `1.25`, `.5`, `-2e3`, and `#i42` produces
inexact values. Explicit inexact radix integers and ratios are supported,
including `#i#x10000` and `#i6/3`. Exact syntax retains the signed 16-bit
profile: `#e1.0` is exact `1`; `#e1/2` cannot be represented and raises an
implementation restriction. Unprefixed integer literals retain their exact
interpretation, so write `32768.0` or `#i32768` for that inexact value.

Operations on exact integers retain their checked exact behavior. Mixed
arithmetic produces inexact values. Integer division remains exact when its
result is an exact integer; otherwise `/` can return an inexact real.
`exact` converts integral inexact values only when they fit the exact range.
The integer division procedures operate on the represented integers without
first rounding their real quotient. They report an implementation restriction
when their integer result cannot fit the 32-bit significand.

The complete `(scheme inexact)` library supplies `acos`, `asin`, `atan`,
`cos`, `exp`, `finite?`, `infinite?`, `log`, `nan?`, `sin`, `sqrt`, and `tan`.
The two-argument `atan` handles quadrants, and `log` accepts an optional base.
The C64 ROM's numerical accuracy applies; comparisons of computed
transcendental results should use an appropriate tolerance.

Ordinary decimal output is retained when reading it reconstructs the stored
value. BASIC's short decimal formatter cannot distinguish every 32-bit
significand. For those values, `write` and `number->string` use an exact dyadic
ratio with an inexact prefix, for example `#i3037000499/2147483648`. This is a
standard external representation, and reading it preserves the stored bits.
The radix argument of `number->string` supports 2, 8, 10, and 16. Ratio
components are normalized before division, so a denominator such as `2^159`
does not require an intermediate floating-point value outside the range.
Integer components are bounded to 192 bits and tokens to the reader's
existing buffer limit.

The extension `(number->decimal-string number)` from `(myscheme numeric)`
provides short, human-readable BASIC decimal output. Plot axis labels use the
same formatter. This display form intentionally does not promise serialization
round trips; use `number->string` to preserve stored bits.

ROM calls save the interpreter and BASIC workspaces, bank configuration,
hardware-stack position, and BASIC error vector. BASIC errors return through
the Scheme exception mechanism after that state is restored. The primary
validation engine is VICE with its actual BASIC and KERNAL ROMs and a 16 MiB
REU. The focused suite is `tests/float.json`.
