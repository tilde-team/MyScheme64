; Cycle-safe Scheme write/display. putchar accepts an ASCII byte in A.
pr_ptr = $60
pr_number = $62
pr_divisor = $64
pr_remainder = $66
pr_depth = $68
pr_index = $69
pr_length = $6a
pr_saved = $6b
pr_mode = $6c
pr_digit = $6d
pr_scan = $6e
pr_flags = $6f
PR_MAX_DEPTH = 48

pr_reset:
    lda #0
    sta graph_simple
    sta graph_shared
    sta pr_depth
    ldx #PR_MAX_DEPTH*2-1
pr_reset_loop:
    sta pr_objects,x
    sta pr_cursors,x
    sta pr_slow,x
    dex
    bpl pr_reset_loop
    rts

pr_frame:
    lda pr_depth
    asl a
    tax
    rts

; Print a NUL-terminated string at pr_ptr. Intended only for fixed messages.
pr_literal:
    ldy #0
    lda (pr_ptr),y
    beq pr_literal_done
    jsr putchar
    inc pr_ptr
    bne pr_literal
    inc pr_ptr+1
    jmp pr_literal
pr_literal_done:
    rts

pr_write:
    lda pr_depth
    bne pr_nested_write
    jsr graph_scan
pr_nested_write:
    lda pr_depth
    cmp #PR_MAX_DEPTH-1
    bcs pr_depth_limit
pr_enter:
    inc pr_depth
    jsr pr_frame
    lda val
    sta pr_objects,x
    lda val+1
    sta pr_objects+1,x
    jsr graph_prefix
    bcs pr_leave
    ldy #0
    #hlda val
    cmp #T_PAIR
    beq pr_pair
    cmp #T_NIL
    beq pr_nil
    cmp #T_INT
    beq pr_integer
    cmp #T_FLOAT
    beq pr_float
    cmp #T_SYMBOL
    beq pr_symbol
    cmp #T_STRING
    beq pr_string
    cmp #T_CHAR
    beq pr_character
    cmp #T_BOOL
    beq pr_boolean
    cmp #T_PRIM
    beq pr_primitive
    cmp #T_CLOSURE
    beq pr_closure
    cmp #T_EOF
    beq pr_eof
    cmp #T_UNSPEC
    beq pr_unspecified
    cmp #T_VECTOR
    beq pr_vector
    cmp #T_BYTEVECTOR
    beq pr_bytevector
    cmp #T_CONTINUATION
    beq pr_closure
    cmp #T_PARAMETER
    beq pr_closure
    cmp #T_PORT
    beq pr_port
    cmp #T_RECORD
    beq pr_record
    lda #<pr_word_invalid
    sta pr_ptr
    lda #>pr_word_invalid
    sta pr_ptr+1
    jmp pr_fixed
pr_float:
    jsr float_print
    jmp pr_leave
pr_vector:
    lda #'#'
    jsr putchar
    jmp pr_sequence_data
pr_bytevector:
    lda #'#'
    jsr putchar
    lda #'u'
    jsr putchar
    lda #'8'
    jsr putchar
pr_sequence_data:
    ldy #2
    #hlda val
    tax
    iny
    #hlda val
    sta val+1
    stx val
    jsr pr_write
    jmp pr_leave
pr_port:
    lda #<pr_word_port
    sta pr_ptr
    lda #>pr_word_port
    sta pr_ptr+1
    jmp pr_fixed
pr_record:
    lda #<pr_word_record
    sta pr_ptr
    lda #>pr_word_record
    sta pr_ptr+1
    jmp pr_fixed
pr_nil:
    lda #'('
    jsr putchar
    lda #')'
    jsr putchar
    jmp pr_leave
pr_boolean:
    lda #'#'
    jsr putchar
    lda val
    cmp #<false_value
    bne pr_boolean_true
    lda val+1
    cmp #>false_value
    bne pr_boolean_true
    lda #'f'
    bne pr_boolean_emit
pr_boolean_true:
    lda #'t'
pr_boolean_emit:
    jsr putchar
    jmp pr_leave
pr_primitive:
    lda #<pr_word_primitive
    sta pr_ptr
    lda #>pr_word_primitive
    sta pr_ptr+1
    jmp pr_fixed
pr_closure:
    lda #<pr_word_closure
    sta pr_ptr
    lda #>pr_word_closure
    sta pr_ptr+1
    jmp pr_fixed
pr_eof:
    lda #<pr_word_eof
    sta pr_ptr
    lda #>pr_word_eof
    sta pr_ptr+1
    jmp pr_fixed
pr_unspecified:
    lda #<pr_word_unspecified
    sta pr_ptr
    lda #>pr_word_unspecified
    sta pr_ptr+1
pr_fixed:
    jsr pr_literal
    jmp pr_leave

pr_pair:
    jsr pr_frame
    lda val
    sta pr_cursors,x
    sta pr_slow,x
    lda val+1
    sta pr_cursors+1,x
    sta pr_slow+1,x
    lda #0
    ldx pr_depth
    sta pr_phases,x
    lda #'('
    jsr putchar
pr_pair_loop:
    jsr pr_frame
    lda pr_cursors,x
    sta pr_ptr
    lda pr_cursors+1,x
    sta pr_ptr+1
    ldy #2
    #hlda pr_ptr
    sta val
    iny
    #hlda pr_ptr
    sta val+1
    jsr pr_write
    jsr pr_frame
    lda pr_cursors,x
    sta pr_ptr
    lda pr_cursors+1,x
    sta pr_ptr+1
    ldy #4
    #hlda pr_ptr
    sta val
    sta pr_cursors,x
    iny
    #hlda pr_ptr
    sta val+1
    sta pr_cursors+1,x
    ldy #0
    #hlda val
    cmp #T_NIL
    beq pr_pair_close
    cmp #T_PAIR
    bne pr_pair_improper
    lda graph_simple
    bne pr_pair_space
    lda graph_shared
    ora graph_has_cycle
    beq pr_pair_space
    lda val
    sta obj
    lda val+1
    sta obj+1
    jsr graph_flag_read
    and #2
    bne pr_pair_improper
pr_pair_space:
    lda #32
    jsr putchar
    jmp pr_pair_loop
pr_pair_improper:
    lda #32
    jsr putchar
    lda #'.'
    jsr putchar
    lda #32
    jsr putchar
    jsr pr_write
pr_pair_close:
    lda #')'
    jsr putchar
    jmp pr_leave

pr_integer:
    ldy #2
    #hlda val
    sta pr_number
    iny
    #hlda val
    sta pr_number+1
    bpl pr_integer_magnitude
    lda #'-'
    jsr putchar
    sec
    lda #0
    sbc pr_number
    sta pr_number
    lda #0
    sbc pr_number+1
    sta pr_number+1
pr_integer_magnitude:
    jsr pr_decimal
    jmp pr_leave
pr_decimal:
    lda #0
    sta pr_flags
    sta pr_index
pr_integer_place:
    ldx pr_index
    lda pr_decimal_lo,x
    sta pr_divisor
    lda pr_decimal_hi,x
    sta pr_divisor+1
    lda #0
    sta pr_digit
pr_integer_subtract:
    sec
    lda pr_number
    sbc pr_divisor
    sta pr_remainder
    lda pr_number+1
    sbc pr_divisor+1
    bcc pr_integer_digit_done
    sta pr_number+1
    lda pr_remainder
    sta pr_number
    inc pr_digit
    jmp pr_integer_subtract
pr_integer_digit_done:
    lda pr_digit
    bne pr_integer_emit
    lda pr_flags
    bne pr_integer_emit
    lda pr_index
    cmp #4
    bne pr_integer_next
pr_integer_emit:
    lda #1
    sta pr_flags
    lda pr_digit
    clc
    adc #'0'
    jsr putchar
pr_integer_next:
    inc pr_index
    lda pr_index
    cmp #5
    bne pr_integer_place
    rts
pr_decimal_lo: .byte <10000,<1000,<100,<10,<1
pr_decimal_hi: .byte >10000,>1000,>100,>10,>1

; Strings and symbols share the collector's text-chain representation.
pr_string:
    lda outmode
    sta pr_mode
    bne pr_text_start
    lda #34
    jsr putchar
    jmp pr_text_start
pr_symbol:
    lda #2
    sta pr_mode
    lda outmode
    bne pr_text_start
    jsr pr_symbol_needs_bars
    bcc pr_text_start
    lda #3
    sta pr_mode
    lda #'|'
    jsr putchar
pr_text_start:
    ldy #4
    #hlda val
    sta pr_length
    lda #0
    sta pr_index
pr_text_loop:
    lda pr_index
    cmp pr_length
    beq pr_text_end
    lda val
    sta obj
    lda val+1
    sta obj+1
    ldx pr_index
    jsr text_ref
    sta pr_saved
    lda outmode
    bne pr_text_raw
    lda pr_mode
    cmp #2
    beq pr_text_raw
    lda pr_saved
    cmp #92
    beq pr_text_backslash
    lda pr_mode
    cmp #3
    beq pr_text_bar_test
    lda pr_saved
    cmp #34
    beq pr_text_backslash
    jmp pr_text_control_test
pr_text_bar_test:
    lda pr_saved
    cmp #'|'
    beq pr_text_backslash
pr_text_control_test:
    lda pr_saved
    cmp #32
    bcc pr_text_control
    cmp #127
    bcs pr_text_control
pr_text_raw:
    lda pr_saved
    jsr putchar
    jmp pr_text_next
pr_text_backslash:
    lda #92
    jsr putchar
    jmp pr_text_raw
pr_text_control:
    lda #92
    jsr putchar
    lda pr_saved
    cmp #10
    beq pr_text_newline
    cmp #13
    beq pr_text_return
    cmp #9
    beq pr_text_tab
    lda #'x'
    jsr putchar
    lda pr_saved
    jsr pr_hex_byte
    lda #';'
    jsr putchar
    jmp pr_text_next
pr_text_newline:
    lda #'n'
    bne pr_text_escape_emit
pr_text_return:
    lda #'r'
    bne pr_text_escape_emit
pr_text_tab:
    lda #'t'
pr_text_escape_emit:
    jsr putchar
pr_text_next:
    inc pr_index
    jmp pr_text_loop
pr_text_end:
    lda outmode
    bne pr_text_done
    lda pr_mode
    cmp #2
    beq pr_text_done
    cmp #3
    beq pr_text_bar_close
    lda #34
    bne pr_text_close
pr_text_bar_close:
    lda #'|'
pr_text_close:
    jsr putchar
pr_text_done:
    jmp pr_leave

; Conservatively quote symbols that would not round-trip as identifiers.
pr_symbol_needs_bars:
    ldy #4
    #hlda val
    sta pr_length
    beq pr_symbol_bars
    lda val
    sta obj
    lda val+1
    sta obj+1
    ldx #0
    jsr text_ref
    cmp #'0'
    bcc pr_symbol_first_extra
    cmp #'9'+1
    bcc pr_symbol_bars
pr_symbol_first_extra:
    cmp #'#'
    beq pr_symbol_bars
    cmp #'.'
    bne pr_symbol_sign
    lda pr_length
    cmp #1
    beq pr_symbol_bars
    ldx #1
    jsr text_ref
    cmp #'0'
    bcc pr_symbol_sign
    cmp #'9'+1
    bcc pr_symbol_bars
pr_symbol_sign:
    ldx #0
    jsr text_ref
    cmp #'+'
    beq pr_symbol_sign_tail
    cmp #'-'
    bne pr_symbol_scan_start
pr_symbol_sign_tail:
    lda pr_length
    cmp #1
    beq pr_symbol_scan_start
    ldx #1
    jsr text_ref
    cmp #'.'
    beq pr_symbol_bars
    pha
    ora #32
    cmp #'i'
    beq pr_symbol_special_bars
    cmp #'n'
    beq pr_symbol_special_bars
    pla
    cmp #'0'
    bcc pr_symbol_scan_start
    cmp #'9'+1
    bcc pr_symbol_bars
    jmp pr_symbol_scan_start
pr_symbol_special_bars:
    pla
    jmp pr_symbol_bars
pr_symbol_scan_start:
    lda #0
    sta pr_index
pr_symbol_scan_loop:
    ldx pr_index
    jsr text_ref
    cmp #33
    bcc pr_symbol_bars
    cmp #127
    bcs pr_symbol_bars
    cmp #'('
    beq pr_symbol_bars
    cmp #')'
    beq pr_symbol_bars
    cmp #';'
    beq pr_symbol_bars
    cmp #34
    beq pr_symbol_bars
    cmp #39
    beq pr_symbol_bars
    cmp #96
    beq pr_symbol_bars
    cmp #','
    beq pr_symbol_bars
    cmp #'|'
    beq pr_symbol_bars
    cmp #92
    beq pr_symbol_bars
    inc pr_index
    lda pr_index
    cmp pr_length
    bne pr_symbol_scan_loop
    clc
    rts
pr_symbol_bars:
    sec
    rts

pr_character:
    ldy #2
    #hlda val
    sta pr_saved
    lda outmode
    bne pr_character_raw
    lda #'#'
    jsr putchar
    lda #92
    jsr putchar
    ldx #0
pr_character_names:
    lda pr_saved
    cmp rd_char_values,x
    beq pr_character_named
    inx
    cpx #9
    bne pr_character_names
    lda pr_saved
    cmp #33
    bcc pr_character_hex
    cmp #127
    bcs pr_character_hex
pr_character_raw:
    lda pr_saved
    jsr putchar
    jmp pr_leave
pr_character_hex:
    lda #'x'
    jsr putchar
    lda pr_saved
    jsr pr_hex_byte
    jmp pr_leave
pr_character_named:
    lda rd_char_names_lo,x
    sta pr_ptr
    lda rd_char_names_hi,x
    sta pr_ptr+1
    jmp pr_fixed

pr_hex_byte:
    pha
    lsr a
    lsr a
    lsr a
    lsr a
    jsr pr_hex_nibble
    pla
    and #15
pr_hex_nibble:
    cmp #10
    bcc pr_hex_digit
    clc
    adc #'a'-10
    jmp putchar
pr_hex_digit:
    clc
    adc #'0'
    jmp putchar

pr_leave:
    jsr pr_frame
    lda pr_objects,x
    sta val
    lda pr_objects+1,x
    sta val+1
    lda #0
    sta pr_objects,x
    sta pr_objects+1,x
    sta pr_cursors,x
    sta pr_cursors+1,x
    sta pr_slow,x
    sta pr_slow+1,x
    dec pr_depth
    rts
pr_cycle:
    lda #<pr_word_cycle
    sta pr_ptr
    lda #>pr_word_cycle
    sta pr_ptr+1
    jmp pr_literal
pr_depth_limit:
    lda #<pr_word_depth
    sta pr_ptr
    lda #>pr_word_depth
    sta pr_ptr+1
    jmp pr_literal

pr_word_primitive: .null "#<primitive>"
pr_word_closure: .null "#<procedure>"
pr_word_eof: .null "#<eof>"
pr_word_unspecified: .null "#<unspecified>"
pr_word_invalid: .null "#<invalid>"
pr_word_cycle: .null "#<cycle>"
pr_word_depth: .null "#<depth-limit>"
pr_word_port: .null "#<port>"
pr_word_record: .null "#<record>"
pr_phases: .fill PR_MAX_DEPTH,0
printer_roots_begin:
pr_objects: .fill PR_MAX_DEPTH*2,0
pr_cursors: .fill PR_MAX_DEPTH*2,0
pr_slow: .fill PR_MAX_DEPTH*2,0
printer_roots_end:
