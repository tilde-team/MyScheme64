# Faster startup on the C64 Ultimate

## Use the shared executable

Use `myscheme.prg` on both the C64 Ultimate and VICE, with a 16 MiB REU.
It requests speed index 15 before native decompression and again before
Scheme initialization when exposed Ultimate registers are detected.
Ordinary VICE and C64 systems proceed without turbo-register writes.

The release disk is `myscheme.d64`. Use `LOAD"*",8,1` followed by `RUN`,
or select the program explicitly with `LOAD"MYSCHEME",8,1`.
There is no separate startup-turbo executable. Rebuild with
`./build.ps1 -UltimateTurboIndex -1` to preserve the startup speed, or
choose another index with `-UltimateTurboIndex 0` through `15`.

In the Ultimate settings, select **C64U Turbo Registers** for Turbo Control
(**U64 Turbo Registers** on older Ultimate boards). The loader can then
request the faster speed. Manual mode also works if you set a faster CPU
speed yourself before starting the PRG. In manual/off modes,
software cannot change the speed through the turbo register.

The official [turbo register documentation](https://1541u-documentation.readthedocs.io/en/latest/config/turbo_mode.html)
describes the speed indices and software-control modes. The
[hardware measurements in the firmware repository](https://github.com/GideonZ/1541ultimate/issues/874)
also identify the C64U menu name and report that reset-time register writes
can be ignored briefly. MyScheme retries requests whose readback has not
taken effect; retries are bounded so an unavailable setting cannot hang
startup. It enables the separate turbo gate when that register is exposed.

Index 15 selects the highest entry in the device's speed table. This is a
speed index, not a MHz argument. Physical throughput also depends on VIC
activity and REU DMA, so startup need not scale in direct proportion to the
nominal CPU speed.

## Check the setting

At the Scheme prompt:

```scheme
(turbo-supported?)
(turbo-mode)
```

With software turbo registers exposed, these should report `#t` and the
current index. The default build requests index 15. A `#f` result can
mean the firmware setting hides the registers; manual turbo can still be
active in that case.

Before starting Scheme, BASIC can read the same register:

```basic
PRINT PEEK(53297)
```

Only interpret this as a turbo register when software control is enabled.
A read of 255 normally means the register is unavailable. In register mode,
the low four bits contain the index; bit 7 controls badline timing.

## Startup work

The PRG contains native 6510 code and compressed Scheme libraries. Startup
unpacks those libraries, reads their definitions, and evaluates them to
construct the initial environment. This is substantial computation after
the file has loaded. At stock C64 speed, it can take many minutes.

The runtime builds the heap's free list with block DMA and uses eight
256-byte heap-cache pages at `$B800..$BFFF`. It shows initialization
messages while preparing the heap and libraries. Resident native code
stays below `$B800` and is checked at assembly time against the heap cache.

An exact symbol-to-binding index in REU `$F60000..$F6FFFF` accelerates the
retained bootstrap environment. This area is reused after the native code
has been decompressed. Lexical frames, hygienic identifiers, live import
locations, and garbage collection retain their existing semantics.

Historical PAL VICE/BASIC-loader measurements, from SYS entry to the first
Scheme keyboard request, recorded the following earlier builds:

| Build | C64 cycles |
| --- | ---: |
| Previous timing release (`02189e31`) | 1,437,470,497 |
| Startup update with keyboard shortcut (`046c751b`) | 871,113,777 |

Those builds differed by **39.4% in startup cycles**, or about 1.65 times
the startup throughput at the same clock rate. File-transfer time is
excluded. These historical results do not measure the current executable
or physical Ultimate wall-clock startup time.

Public REU storage and Scheme interfaces remain unchanged. Startup clock
initialization still occurs after the libraries are ready, so `(time ...)`
does not include boot time. See `build/startup-release-validation-20261214` for the
source-checkout validation reports. Hardware turbo behavior still requires
confirmation on a physical Ultimate; ordinary VICE does not emulate that
register interface.
