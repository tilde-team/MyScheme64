NATIVE_LOAD = $801
NATIVE_START = $810
NATIVE_SIZE = 43329
PACKED_NATIVE_SIZE = 28046
PACKED_SCHEME_SIZE = 21373
ULTIMATE_TURBO_INDEX = 15
.cpu "6502"
.enc "ascii"
.cdef 0,127,0
.include "../loader.asm"
packed_native: .binary "native.pack"
packed_scheme: .binary "prelude.pack"
loader_end:
.cerror * > $d000,"Packed PRG crosses the C64 I/O area"
