; MyScheme64 -- native 6510 Scheme, assembled with 64tass.
.cpu "6502"
.enc "ascii"
.cdef 0,127,0
.include "architecture.inc"
* = $0801
.word basic_end
.word 10
.byte $9e
.text "2064"
.byte 0
basic_end: .word 0
* = $0810
start:
    sei
    lda #$36
    sta $01
    jsr init_runtime
    lda #<banner
    ldx #>banner
    jsr print_z
repl:
    lda #<prompt
    ldx #>prompt
    jsr print_z
    lda #<INPUT_BUFFER
    sta src
    lda #>INPUT_BUFFER
    sta src+1
    lda #0
    sta input_depth
    sta input_string
    sta input_escape
    sta input_comment
    sta input_bar
    sta input_block
    sta input_previous
    sta input_any
repl_read:
    jsr getchar
    cmp #13
    beq repl_line
    cmp #20
    beq repl_delete
    ; PETSCII shifted upper case is normalized to Scheme ASCII lower case.
    cmp #$c1
    bcc repl_ascii
    cmp #$db
    bcs repl_ascii
    and #$7f
    jmp repl_store
repl_ascii:
    cmp #$41
    bcc repl_store
    cmp #$5b
    bcs repl_store
    ora #$20
repl_store:
    pha
    lda src+1
    cmp #>INPUT_LIMIT
    bcs repl_too_long
    pla
    ldy #0
    sta (src),y
    inc input_any
    pha
    inc src
    bne repl_track
    inc src+1
repl_track:
    pla
    sta input_current
    ldx input_previous
    stx input_before
    sta input_previous
    ldx input_comment
    bne repl_read
    ldx input_block
    beq repl_not_block
    cmp #35
    bne repl_block_open
    ldx input_before
    cpx #124
    bne repl_read
    dec input_block
    lda #0
    sta input_previous
    jmp repl_read
repl_block_open:
    cmp #124
    bne repl_read
    ldx input_before
    cpx #35
    bne repl_read
    inc input_block
    lda #0
    sta input_previous
    jmp repl_read
repl_not_block:
    ldx input_bar
    beq repl_not_bar
    ldx input_escape
    beq repl_bar_char
    dec input_escape
    jmp repl_read
repl_bar_char:
    cmp #92
    bne repl_bar_close
    inc input_escape
repl_bar_close:
    cmp #124
    bne repl_read
    dec input_bar
    jmp repl_read
repl_not_bar:
    ; A delimiter used as a #\ character is data, including quotes/parens.
    sec
    lda src
    sbc #3
    sta tmp
    lda src+1
    sbc #0
    sta tmp+1
    cmp #>INPUT_BUFFER
    bcc repl_not_character
    ldy #0
    lda (tmp),y
    cmp #35
    bne repl_not_character
    iny
    lda (tmp),y
    cmp #92
    beq repl_read
repl_not_character:
    lda input_current
    ldx input_string
    beq repl_outside_string
    ldx input_escape
    beq repl_string_char
    dec input_escape
    jmp repl_read
repl_string_char:
    cmp #92
    bne repl_string_quote
    inc input_escape
repl_string_quote:
    cmp #34
    bne repl_read
    dec input_string
    jmp repl_read
repl_outside_string:
    cmp #124
    bne repl_not_bar_start
    ldx input_before
    cpx #35
    bne repl_bar_start
    inc input_block
    lda #0
    sta input_previous
    jmp repl_read
repl_bar_start:
    inc input_bar
    jmp repl_read
repl_not_bar_start:
    cmp #59
    bne repl_not_comment
    inc input_comment
repl_not_comment:
    cmp #34
    bne repl_not_quote
    inc input_string
repl_not_quote:
    cmp #40
    bne repl_not_open
    inc input_depth
repl_not_open:
    cmp #41
    bne repl_read
    lda input_depth
    beq repl_read
    dec input_depth
    jmp repl_read
repl_delete:
    ; Re-scan edited line state at evaluation; screen editor usually handles DEL.
    jmp repl_read
repl_too_long:
    pla
    lda #<input_error_text
    ldx #>input_error_text
    jsr print_z
    jmp repl
repl_line:
    lda #13
    jsr putchar
    lda #0
    sta input_comment
    sta input_previous
    lda input_depth
    ora input_string
    ora input_bar
    ora input_block
    beq repl_evaluate
    lda #10
    ldy #0
    sta (src),y
    inc src
    bne repl_continue
    inc src+1
repl_continue:
    lda #<continue_prompt
    ldx #>continue_prompt
    jsr print_z
    jmp repl_read
repl_evaluate:
    lda #0
    ldy #0
    sta (src),y
    lda #<INPUT_BUFFER
    sta src
    lda #>INPUT_BUFFER
    sta src+1
    lda #1
    sta interactive
    jsr run_source
    lda error_code
    beq repl
    jsr show_error
    jmp repl

; Callable test/embedding API. Captures C64 ROM workspace before using ZP.
init_runtime:
    sei
    ldx #0
init_capture:
    lda $20,x
    sta kernal_zp,x
    inx
    cpx #$a0
    bne init_capture
    lda #$36
    sta $01
    lda #0
    sta interactive
    sta error_code
    jsr runtime_init
    jsr ctl_init
    jsr rd_reset
    jsr pr_reset
    lda #<STACK_BASE
    sta vsp
    lda #>STACK_BASE
    sta vsp+1
    lda #T_ENV
    jsr alloc_cell
    lda val
    sta global_env
    sta env
    lda val+1
    sta global_env+1
    sta env+1
    ldy #2
    lda #<nil_value
    sta (val),y
    iny
    lda #>nil_value
    sta (val),y
    iny
    lda #<nil_value
    sta (val),y
    iny
    lda #>nil_value
    sta (val),y
    lda #<syntax_names
    sta boot_ptr
    lda #>syntax_names
    sta boot_ptr+1
init_syntax:
    jsr boot_name
    beq init_primitives
    jsr intern
    ldy #0
    lda (strptr),y
    ; boot_name advances boot_ptr to its record's word payload.
    lda boot_ptr
    sta tmp
    lda boot_ptr+1
    sta tmp+1
    lda (tmp),y
    sta obj
    iny
    lda (tmp),y
    sta obj+1
    ldy #0
    lda val
    sta (obj),y
    iny
    lda val+1
    sta (obj),y
    lda #2
    jsr boot_advance
    jmp init_syntax
init_primitives:
    lda #<primitive_table
    sta boot_ptr
    lda #>primitive_table
    sta boot_ptr+1
init_primitive_loop:
    jsr boot_name
    beq init_library
    jsr intern
    lda val
    sta ev1
    lda val+1
    sta ev1+1
    lda #T_PRIM
    jsr alloc_cell
    lda boot_ptr
    sta tmp
    lda boot_ptr+1
    sta tmp+1
    ldy #0
    lda (tmp),y
    ldy #2
    sta (val),y
    ldy #1
    lda (tmp),y
    ldy #3
    sta (val),y
    ldy #2
    lda (tmp),y
    ldy #4
    sta (val),y
    ldy #3
    lda (tmp),y
    ldy #5
    sta (val),y
    lda ev1
    sta obj
    lda ev1+1
    sta obj+1
    jsr bind_define
    lda #4
    jsr boot_advance
    jmp init_primitive_loop
init_library:
    lda boot_control_done
    bne init_library_real
    inc boot_control_done
    lda #<control_primitive_table
    sta boot_ptr
    lda #>control_primitive_table
    sta boot_ptr+1
    jmp init_primitive_loop
init_library_real:
    lda boot_base_done
    bne init_library_final
    inc boot_base_done
    lda #<base_primitive_table
    sta boot_ptr
    lda #>base_primitive_table
    sta boot_ptr+1
    jmp init_primitive_loop
init_library_final:
    lda #<library_source
    sta src
    lda #>library_source
    sta src+1
    jsr run_source
    rts

boot_name:
    lda boot_ptr
    sta strptr
    lda boot_ptr+1
    sta strptr+1
    ldy #0
    lda (strptr),y
    beq boot_name_done
boot_name_loop:
    iny
    lda (strptr),y
    bne boot_name_loop
    sty strlen
    tya
    clc
    adc #1
    jsr boot_advance
    lda #1
boot_name_done:
    rts
boot_advance:
    clc
    adc boot_ptr
    sta boot_ptr
    bcc boot_advance_done
    inc boot_ptr+1
boot_advance_done:
    rts

run_source:
    tsx
    stx error_saved_sp
    lda #0
    sta error_code
    lda #<STACK_BASE
    sta vsp
    lda #>STACK_BASE
    sta vsp+1
run_next:
    jsr rd_read
    lda val
    cmp #<eof_value
    bne run_eval
    lda val+1
    cmp #>eof_value
    beq run_done
run_eval:
    lda val
    sta expr
    lda val+1
    sta expr+1
    lda global_env
    sta env
    lda global_env+1
    sta env+1
    jsr evaluate
    lda val
    sta last_result
    lda val+1
    sta last_result+1
    lda interactive
    beq run_next
    lda val
    cmp #<unspecified_value
    bne run_print
    lda val+1
    cmp #>unspecified_value
    beq run_next
run_print:
    lda #0
    sta outmode
    jsr pr_write
    lda #13
    jsr putchar
    jmp run_next
run_done:
    lda last_result
    sta val
    lda last_result+1
    sta val+1
    rts
sys_error:
    jmp ctl_signal_error
sys_error_fallback:
    sta error_code
    ldx error_saved_sp
    txs
    jsr rd_reset
    jsr pr_reset
    lda #<STACK_BASE
    sta vsp
    lda #>STACK_BASE
    sta vsp+1
    lda #<unspecified_value
    sta val
    lda #>unspecified_value
    sta val+1
    rts
show_error:
    lda #<error_text
    ldx #>error_text
    jsr print_z
    lda error_code
    clc
    adc #48
    jsr putchar
    lda #13
    jmp putchar

; Exchange overlapping interpreter/ROM zero pages ($20..$BF).
; Keep $C0..$FF live so keyboard state/queued input remain visible to VICE.
putchar:
    sta io_char
    txa
    pha
    tya
    pha
    jsr io_swap
    lda #$37
    sta $01
    lda io_char
    ; Map ASCII lower case to C64 unshifted letter PETSCII.
    cmp #97
    bcc putchar_upper
    cmp #123
    bcs putchar_upper
    and #$df
    jmp putchar_rom
putchar_upper:
    cmp #65
    bcc putchar_newline
    cmp #91
    bcs putchar_newline
    ora #$80
putchar_newline:
    cmp #10
    bne putchar_rom
    lda #13
putchar_rom:
    jsr $ffd2
    lda #$36
    sta $01
    jsr io_swap
    pla
    tay
    pla
    tax
    lda io_char
    rts
getchar:
    txa
    pha
    tya
    pha
    jsr io_swap
    lda #$37
    sta $01
    cli
    jsr $ffcf
    sei
    sta io_char
    lda #$36
    sta $01
    jsr io_swap
    pla
    tay
    pla
    tax
    lda io_char
    rts
io_swap:
    ldx #$9f
io_swap_loop:
    lda $20,x
    tay
    lda kernal_zp,x
    sta $20,x
    tya
    sta kernal_zp,x
    dex
    cpx #$ff
    bne io_swap_loop
    rts
print_z:
    sta print_ptr
    stx print_ptr+1
    ldy #0
print_z_loop:
    lda print_ptr
    sta $fb
    lda print_ptr+1
    sta $fc
    lda ($fb),y
    beq print_z_done
    jsr putchar
    inc print_ptr
    bne print_z_loop
    inc print_ptr+1
    jmp print_z_loop
print_z_done:
    rts

.include "evaluator.asm"
.include "control.asm"
.include "base_more.asm"
.include "syntax_extra.asm"
.include "reader.asm"
.include "printer.asm"
.include "runtime.asm"
.include "primitives.asm"
.include "reu.asm"

nil_value: .byte T_NIL,0,0,0,0,0,0,0
true_value: .byte T_BOOL,0,1,0,0,0,0,0
false_value: .byte T_BOOL,0,0,0,0,0,0,0
eof_value: .byte T_EOF,0,0,0,0,0,0,0
unspecified_value: .byte T_UNSPEC,0,0,0,0,0,0,0
boot_control_done: .byte 0
boot_base_done: .byte 0
error_code: .byte 0
error_saved_sp: .byte 0
interactive: .byte 0
global_roots_begin:
last_result: .word unspecified_value
global_roots_end:
boot_ptr: .word 0
print_ptr: .word 0
io_char: .byte 0
input_depth: .byte 0
input_string: .byte 0
input_escape: .byte 0
input_comment: .byte 0
input_any: .byte 0
input_bar: .byte 0
input_block: .byte 0
input_previous: .byte 0
input_before: .byte 0
input_current: .byte 0
kernal_zp: .fill $a0,0
banner: .null 147,14,"MYSCHEME64 - R7RS CORE",13,"16 MB REU TARGET / TYPE EXPRESSIONS",13
prompt: .null "> "
continue_prompt: .null "  "
error_text: .null "ERROR "
input_error_text: .null 13,"INPUT TOO LONG",13
library_source:
.binary "library.scm"
.binary "library_extra.scm"
.binary "base_more.scm"
.byte 0
program_end:
.cerror program_end > TOKEN_BUFFER,"Program overlaps input/work buffers"

ports_reset: rts
