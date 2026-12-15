; MyScheme64 -- native 6510 Scheme, assembled with 64tass.
.cpu "6502"
.enc "ascii"
.cdef 0,127,0
.include "architecture.inc"
.include "heap_access.inc"
.include "build/prelude.size.inc"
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
    cld
    lda #$35
    sta $01
    lda #1
    sta boot_progress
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
    ; Commodore+@ is the PETSCII low-line glyph. Keep Scheme ASCII inside.
    cmp #$a4
    bne repl_backquote
    lda #$5f
    jmp repl_store
repl_backquote:
    ; Shift+* is PETSCII $C0. Translate it to Scheme's ASCII backquote.
    ; Source files bypass this interactive keyboard normalization.
    cmp #$c0
    bne repl_letters
    lda #$60
    jmp repl_store
repl_letters:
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
    jsr repl_input_room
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
; Reserve the final input byte for the submission's NUL terminator.
; Carry clear if one more payload byte (including continuation LF) fits.
repl_input_room:
    lda src+1
    cmp #>(INPUT_LIMIT-1)
    bne repl_input_room_done
    lda src
    cmp #<(INPUT_LIMIT-1)
repl_input_room_done:
    rts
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
    pha
    jsr repl_input_room
    bcs repl_too_long
    pla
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
    cld
    ldx #0
init_capture:
    lda $20,x
    sta kernal_zp,x
    inx
    cpx #$a0
    bne init_capture
    lda #$35
    sta $01
    lda #0
    sta interactive
    sta error_code
    lda #<boot_heap_text
    ldx #>boot_heap_text
    jsr boot_message
    jsr heap_init
    jsr runtime_init
    jsr lookup_cache_init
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
    #hsta val
    iny
    lda #>nil_value
    #hsta val
    iny
    lda #<nil_value
    #hsta val
    iny
    lda #>nil_value
    #hsta val
    jsr bootstrap_index_init
    lda #<syntax_names
    sta boot_ptr
    lda #>syntax_names
    sta boot_ptr+1
    lda #0
    sta boot_syntax_phase
init_syntax:
    jsr boot_name
    beq init_next_syntax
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
init_next_syntax:
    lda boot_syntax_phase
    bne init_primitives
    inc boot_syntax_phase
    lda #<macro_syntax_names
    sta boot_ptr
    lda #>macro_syntax_names
    sta boot_ptr+1
    jmp init_syntax
init_primitives:
    jsr init_core_bindings
    lda #0
    sta boot_table_index
    lda #<primitive_table
    sta boot_ptr
    lda #>primitive_table
    sta boot_ptr+1
init_primitive_loop:
    jsr boot_name
    beq init_next_table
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
    #hsta val
    ldy #1
    lda (tmp),y
    ldy #3
    #hsta val
    ldy #2
    lda (tmp),y
    ldy #4
    #hsta val
    ldy #3
    lda (tmp),y
    ldy #5
    #hsta val
    lda ev1
    sta obj
    lda ev1+1
    sta obj+1
    jsr bind_define
    lda #4
    jsr boot_advance
    jmp init_primitive_loop
init_next_table:
    inc boot_table_index
    inc boot_table_index
    ldx boot_table_index
    lda boot_primitive_tables,x
    sta boot_ptr
    lda boot_primitive_tables+1,x
    sta boot_ptr+1
    ora boot_ptr
    bne init_primitive_loop
init_library:
    lda #<boot_library_text
    ldx #>boot_library_text
    jsr boot_message
    jsr ports_init
    jsr float_init
    jsr gfx_init
    jsr bootstrap_unpack
    lda #<library_source
    sta src
    lda #>library_source
    sta src+1
    jsr run_bootstrap_source
    lda #0
    sta bootstrap_source_active
    ; Standard procedures retain the bootstrap environment; user definitions
    ; live in a new child and therefore cannot rewrite their dependencies.
    lda #T_ENV
    jsr alloc_cell
    ldy #2
    lda #<nil_value
    #hsta val
    iny
    lda #>nil_value
    #hsta val
    iny
    lda global_env
    #hsta val
    iny
    lda global_env+1
    #hsta val
    lda val
    sta global_env
    lda val+1
    sta global_env+1
    jsr time_init
init_runtime_done:
    rts

; The interactive loader shows startup progress; the embedding entry remains
; silent unless explicitly requested. KERNAL workspace is captured beforehand.
boot_message:
    ldy boot_progress
    beq boot_message_done
    jmp print_z
boot_message_done:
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

; Bootstrap modules contain definitions, not submitted user programs. Read
; and evaluate each definition before reading the next to bound AST storage.
run_bootstrap_source:
    tsx
    stx error_saved_sp
    lda #0
    sta error_code
boot_eval_next:
    jsr rd_read
    lda val
    cmp #<eof_value
    bne boot_eval_form
    lda val+1
    cmp #>eof_value
    beq boot_eval_done
boot_eval_form:
    lda val
    sta expr
    lda val+1
    sta expr+1
    lda global_env
    sta env
    lda global_env+1
    sta env+1
    jsr evaluate
    lda error_code
    beq boot_eval_next
boot_eval_done:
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
    lda #<nil_value
    sta submission_forms
    lda #>nil_value
    sta submission_forms+1
run_next:
    jsr rd_read
    lda val
    cmp #<eof_value
    bne run_collect
    lda val+1
    cmp #>eof_value
    beq run_read_done
run_collect:
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda submission_forms
    sta arg2
    lda submission_forms+1
    sta arg2+1
    jsr cons
    lda val
    sta submission_forms
    lda val+1
    sta submission_forms+1
    jmp run_next
run_read_done:
    lda submission_forms
    cmp #<nil_value
    bne run_eval
    lda submission_forms+1
    cmp #>nil_value
    beq run_done
run_eval:
    lda submission_forms
    sta arg1
    lda submission_forms+1
    sta arg1+1
    jsr ev_reverse
    lda val
    sta args
    lda val+1
    sta args+1
    lda #<nil_value
    sta submission_forms
    lda #>nil_value
    sta submission_forms+1
    lda global_env
    sta env
    lda global_env+1
    sta env+1
    jsr evaluate_program
    jsr run_record_result
run_done:
    lda last_result
    sta val
    lda last_result+1
    sta val+1
    rts
run_record_result:
    lda val
    sta last_result
    lda val+1
    sta last_result+1
    lda interactive
    beq run_record_done
    lda val
    cmp #<unspecified_value
    bne run_print
    lda val+1
    cmp #>unspecified_value
    beq run_record_done
run_print:
    lda #0
    sta outmode
    jsr pr_write
    lda #13
    jsr putchar
run_record_done:
    rts
sys_error:
    jmp ctl_signal_error
sys_error_fallback:
    sta error_code
    ldx error_saved_sp
    txs
    jsr rd_reset
    jsr pr_reset
    jsr ctl_init
    jsr ports_reset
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
    lda #1
    sta error_reporting
    lda #<error_text
    ldx #>error_text
    jsr print_z
    lda error_code
    clc
    adc #48
    jsr putchar
    lda #13
    jsr putchar
    lda #0
    sta error_reporting
    rts

; Exchange overlapping interpreter/ROM zero pages ($20..$BF).
; Keep $C0..$FF live so keyboard state/queued input remain visible to VICE.
putchar:
    pha
    lda error_reporting
    bne putchar_error_rom
    pla
    jsr ports_putchar
    bcc rom_putchar
    rts
putchar_error_rom:
    pla
rom_putchar:
    sta io_char
    txa
    pha
    tya
    pha
    jsr io_swap
    lda #$37
    sta $01
    lda io_char
    ; Translate only the console glyph; redirected ports retain ASCII 95.
    cmp #$5f
    bne putchar_lower
    lda #$a4
    jmp putchar_rom
putchar_lower:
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
    sei
    lda #$35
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
    lda #$35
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
; Generic KERNAL gateway. A/X/Y and carry are inputs; A/X/Y and flags are
; returned, with interpreter IRQ/decimal state restored. io_vector is ROM.
kernal_call:
    sta io_a
    stx io_x
    sty io_y
    php
    pla
    sta io_p
    jsr io_swap
    lda #$37
    sta $01
    lda io_p
    pha
    lda io_a
    ldx io_x
    ldy io_y
    plp
    cli
    jsr io_kernal_trampoline
    php
    sta io_a
    stx io_x
    sty io_y
    pla
    sta io_p
    sei
    lda #$35
    sta $01
    jsr io_swap
    lda io_p
    ora #4
    and #$f7
    pha
    lda io_a
    ldx io_x
    ldy io_y
    plp
    rts
io_kernal_trampoline:
    jmp (io_vector)
; Scheme stream input consumes ready characters directly. The interactive
; REPL separately retains the ROM line editor through getchar/CHRIN.
get_console_char:
    lda #$e4
    sta io_vector
    lda #$ff
    sta io_vector+1
get_console_poll:
    jsr kernal_call
    cmp #0
    beq get_console_poll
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

.align 2
.fill 1,0
nil_value: .byte T_NIL,0,0,0,0,0,0,0
true_value: .byte T_BOOL,0,1,0,0,0,0,0
false_value: .byte T_BOOL,0,0,0,0,0,0,0
eof_value: .byte T_EOF,0,0,0,0,0,0,0
unspecified_value: .byte T_UNSPEC,0,0,0,0,0,0,0
error_code: .byte 0
error_saved_sp: .byte 0
interactive: .byte 0
global_roots_begin:
last_result: .word unspecified_value
submission_forms: .word nil_value
global_roots_end:
boot_ptr: .word 0
boot_table_index: .byte 0
boot_syntax_phase: .byte 0
boot_progress: .byte 0
boot_primitive_tables: .word primitive_table,control_primitive_table,data_primitive_table,ports_primitive_table,macro_primitive_table,base_primitive_table,float_primitive_table,numeric_fast_primitive_table,gfx_primitive_table,time_primitive_table,0
print_ptr: .word 0
io_char: .byte 0
error_reporting: .byte 0
io_vector: .word 0
io_a: .byte 0
io_x: .byte 0
io_y: .byte 0
io_p: .byte 0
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
banner: .null 147,14,"MYSCHEME64 - R7RS SMALL",13,"16 MB REU TARGET / TYPE EXPRESSIONS",13
boot_heap_text: .null 147,14,"MYSCHEME64",13,"SETTING UP REU HEAP...",13
boot_library_text: .null "INSTALLING SCHEME LIBRARIES...",13
prompt: .null "> "
continue_prompt: .null "  "
error_text: .null "ERROR "
input_error_text: .null 13,"INPUT TOO LONG",13
library_source:
    .byte 0 ; Packed source is installed in REU by the self-contained loader.

.include "float.asm"
.include "numeric_fast.asm"
.include "graphics.asm"
.include "time.asm"
.include "evaluator.asm"
.include "syntax_extra.asm"
.include "bootstrap.asm"
.include "bootstrap_stream.asm"
.include "lookup_cache.asm"
.include "bootstrap_index.asm"
.include "control.asm"
.include "data.asm"
.include "ports.asm"
.include "macros.asm"
.include "base_more.asm"
.include "reader.asm"
.include "reader_labels.asm"
.include "reader_extra.asm"
.include "reader_numbers.asm"
.include "printer.asm"
.include "graph_writer.asm"
.include "equality_reu.asm"
.include "runtime.asm"
.include "primitives.asm"
.include "reu.asm"
.include "heap_reu.asm"

program_end:
.cerror program_end > heap_cache,"Program overlaps REU heap cache"
.cerror program_end > TOKEN_BUFFER,"Program overlaps input/work buffers"
