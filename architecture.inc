; MyScheme64 shared ABI. All Scheme values are 16-bit pointers to 8-byte cells.
T_FREE = 0
T_PAIR = 1
T_INT = 2
T_SYMBOL = 3
T_STRING = 4
T_BOOL = 5
T_NIL = 6
T_PRIM = 7
T_CLOSURE = 8
T_CHAR = 9
T_EOF = 10
T_UNSPEC = 11
T_ENV = 12
T_TEXT = 13
; pair: +2 car, +4 cdr. int/char: +2 little-endian value.
; symbol/string: +2 text chain, +4 length (0..255), +6 intern link.
; text: +2 next cell, +4..7 four bytes. closure: +2 params,+4 body,+6 env.
; env: +2 binding alist, +4 parent. primitive: +2 code, +4 minimum,+5 maximum (255=unbounded).
val = $20
obj = $22
arg1 = $24
arg2 = $26
tmp = $28
tmp2 = $2a
expr = $2c
env = $2e
args = $30
proc = $32
cont = $34
vsp = $36
src = $38
num = $3a
strptr = $3c
strlen = $3e
outmode = $3f
intern_head = $40
global_env = $42
ev1 = $44
ev2 = $46
ev3 = $48
ev4 = $4a
ev5 = $4c
ev6 = $4e
; reader owns $50..$5f; printer $60..$6f;
; runtime owns $70..$9f; primitives $a0..$bf.
TOKEN_BUFFER = $c000
INPUT_BUFFER = $c100
INPUT_LIMIT = $c800
STACK_BASE = $e000
STACK_END = $f000
HEAP_BASE = $0002
HEAP_END = $10000
HEAP_STEP = 2
HEAP_CELLS = (HEAP_END-HEAP_BASE)/HEAP_STEP
REU_USER_BANKS = 480
T_CONTINUATION = 14
T_VALUES = 15
T_PARAMETER = 16
T_ERROR = 17
T_PACKET = 18
T_CONTROL = 18
T_WINDER = 19
T_VECTOR = 20
T_BYTEVECTOR = 21
T_PORT = 22
T_RECORD = 23
T_RECORDTYPE = 24
T_SYNTAX = 30
T_IDENTIFIER = 31
T_LOCATION = 32
T_CORE = 33
T_FLOAT = 34
HEAP_TYPE_BINS = T_FLOAT+2 ; tags 0..34, then one unknown/future-tag bucket
BOOT_SOURCE_BANK = $f0
BOOT_PACKED_BANK = $f5
TEST_BUFFER = $f000
INTERN_BUCKETS = $ca00
; Runtime: alloc_cell A=tag -> val, cons arg1/arg2 -> val,
; make_integer num -> val; make_text A=tag,strptr/strlen -> val;
; intern strptr/strlen -> val. Helpers preserve public ZP except val;
; interning a new symbol also updates intern_head.
; text_ref obj=string/symbol,X=index -> A. text_set additionally A=byte.
; stack_push A=lo,X=hi; stack_pop -> A=lo,X=hi; preserve other public regs.
; Reader rd_read: src=NUL-terminated input -> val; advances src.
; Printer pr_write: val, outmode=0 write/1 display -> CHROUT via putchar.
; Primitive entry args=proper evaluated list, result val; src/vsp preserved.
; sys_error A=code never returns. err_* constants below.
ERR_SYNTAX = 1
ERR_TYPE = 2
ERR_ARITY = 3
ERR_UNBOUND = 4
ERR_HEAP = 5
ERR_STACK = 6
ERR_OVERFLOW = 7
ERR_DIVZERO = 8
ERR_RANGE = 9
ERR_UNSUPPORTED = 10
ERR_INPUT = 11
