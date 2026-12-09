; Scheme datum reader. Source bytes are ASCII; strings and characters are bytes.
; rd_read consumes one datum from the NUL-terminated stream at src.
; All partial lists are explicit collector roots, including across #; comments.
rd_ptr = $50
rd_ptr2 = $52
rd_number = $54
rd_product = $56
rd_index = $58
rd_length = $59
rd_negative = $5a
rd_base = $5b
rd_depth = $5c
rd_char = $5d
rd_digit = $5e
rd_flags = $5f
RD_MAX_DEPTH = 48

rd_reset:
    jsr rd_labels_reset
    lda #0
    sta rd_depth
    ldx #RD_MAX_DEPTH*2-1
rd_reset_loop:
    sta rd_heads,x
    sta rd_tails,x
    sta rd_quotes,x
    dex
    bpl rd_reset_loop
    rts

rd_peek:
    ldy #0
rd_peek_offset:
    lda ports_reader_active
    ora ports_reader_active+1
    bne ports_reader_peek
    lda bootstrap_source_active
    bne bootstrap_reader_peek
    lda #0
    sta rd_stream_eof
    lda (src),y
    bne rd_peek_value
    inc rd_stream_eof
    lda #0
rd_peek_value:
    rts

rd_get:
    lda ports_reader_active
    ora ports_reader_active+1
    bne ports_reader_get
    lda bootstrap_source_active
    bne bootstrap_reader_get
    jsr rd_peek
    beq rd_get_end
    inc src
    bne rd_get_end
    inc src+1
rd_get_end:
    rts

; Carry set for an ASCII datum delimiter, including NUL.
rd_delimiter:
    cmp #33
    bcc rd_delimiter_yes
    cmp #'('
    beq rd_delimiter_yes
    cmp #')'
    beq rd_delimiter_yes
    cmp #';'
    beq rd_delimiter_yes
    cmp #34
    beq rd_delimiter_yes
    cmp #39
    beq rd_delimiter_yes
    cmp #96
    beq rd_delimiter_yes
    cmp #','
    beq rd_delimiter_yes
    clc
    rts
rd_delimiter_yes:
    sec
    rts

; Skip spaces, line comments, nested block comments, and datum comments.
rd_skip:
    jsr rd_peek
    beq rd_skip_done
    cmp #33
    bcc rd_skip_space
    cmp #';'
    beq rd_skip_line
    cmp #'#'
    bne rd_skip_done
    ldy #1
    jsr rd_peek_offset
    cmp #'|'
    beq rd_skip_block
    cmp #'!'
    beq rd_directive
    cmp #';'
    bne rd_skip_done
    jsr rd_get
    jsr rd_get
    jsr rd_label_comment_begin
    jsr rd_enter
    jsr rd_read
    dec rd_depth
    jsr rd_label_comment_end
    lda val
    cmp #<eof_value
    bne rd_skip
    lda val+1
    cmp #>eof_value
    beq rd_syntax
    jmp rd_skip
rd_skip_space:
    jsr rd_get
    jmp rd_skip
rd_skip_line:
    jsr rd_get
    bne rd_skip_line_value
    lda rd_stream_eof
    bne rd_skip_done
    jmp rd_skip_line
rd_skip_line_value:
    cmp #10
    beq rd_skip
    cmp #13
    bne rd_skip_line
    jmp rd_skip
rd_skip_block:
    jsr rd_get
    jsr rd_get
    lda #1
    sta rd_flags
rd_block_loop:
    jsr rd_get
    bne rd_block_value
    lda rd_stream_eof
    bne rd_syntax
    lda #0
rd_block_value:
    cmp #'#'
    beq rd_block_open
    cmp #'|'
    bne rd_block_loop
    jsr rd_peek
    cmp #'#'
    bne rd_block_loop
    jsr rd_get
    dec rd_flags
    bne rd_block_loop
    jmp rd_skip
rd_block_open:
    jsr rd_peek
    cmp #'|'
    bne rd_block_loop
    jsr rd_get
    inc rd_flags
    beq rd_syntax
    jmp rd_block_loop
rd_skip_done:
    rts

rd_enter:
    inc rd_depth
    lda rd_depth
    cmp #RD_MAX_DEPTH
    bcs rd_stack_error
    rts
rd_frame:
    lda rd_depth
    asl a
    tax
    rts
rd_stack_error:
    lda #ERR_STACK
    jmp sys_error
rd_syntax:
    lda #1
    sta ctl_error_category
    lda #ERR_SYNTAX
    jmp sys_error
rd_overflow:
    lda #ERR_OVERFLOW
    jmp sys_error

rd_read:
    lda rd_depth
    bne rd_read_nested
    jsr rd_labels_reset
rd_read_nested:
    jsr rd_skip
    jsr rd_peek
    bne rd_read_value
    lda rd_stream_eof
    bne rd_eof
    jmp rd_syntax
rd_read_value:
    cmp #'('
    beq rd_list
    cmp #')'
    beq rd_syntax
    cmp #34
    beq rd_string
    cmp #39
    beq rd_quote
    cmp #96
    beq rd_quote
    cmp #','
    beq rd_quote
    cmp #'|'
    beq rd_bar_symbol
    cmp #'#'
    bne rd_atom
    ldy #1
    jsr rd_peek_offset
    cmp #92
    beq rd_character
    cmp #'('
    beq rd_vector
    ora #32
    cmp #'u'
    beq rd_bytevector
    cmp #'0'
    bcc rd_hash_not_label
    cmp #'9'+1
    bcc rd_label
rd_hash_not_label:
    jmp rd_atom
rd_vector:
    jsr rd_get
    jsr rd_list
    lda val
    sta obj
    lda val+1
    sta obj+1
    jmp data_list_to_vector
rd_bytevector:
    jsr rd_get
    jsr rd_get
    jsr rd_get
    cmp #'8'
    bne rd_syntax
    jsr rd_peek
    cmp #'('
    bne rd_syntax
    jsr rd_list
    lda val
    sta obj
    lda val+1
    sta obj+1
    jmp data_list_to_bytevector
rd_eof:
    lda #<eof_value
    sta val
    lda #>eof_value
    sta val+1
    rts

rd_list:
    jsr rd_get
    jsr rd_enter
    jsr rd_frame
    lda #<nil_value
    sta rd_heads,x
    sta rd_tails,x
    lda #>nil_value
    sta rd_heads+1,x
    sta rd_tails+1,x
rd_list_next:
    jsr rd_skip
    jsr rd_peek
    beq rd_syntax
    cmp #')'
    beq rd_list_close
    cmp #'.'
    bne rd_list_item
    ldy #1
    jsr rd_peek_offset
    jsr rd_delimiter
    bcs rd_list_dot
rd_list_item:
    jsr rd_read
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    jsr rd_frame
    lda rd_heads,x
    cmp #<nil_value
    bne rd_list_attach
    lda rd_heads+1,x
    cmp #>nil_value
    bne rd_list_attach
    lda val
    sta rd_heads,x
    lda val+1
    sta rd_heads+1,x
    jmp rd_list_tail
rd_list_attach:
    lda rd_tails,x
    sta rd_ptr
    lda rd_tails+1,x
    sta rd_ptr+1
    ldy #4
    lda val
    #hsta rd_ptr
    iny
    lda val+1
    #hsta rd_ptr
rd_list_tail:
    lda val
    sta rd_tails,x
    lda val+1
    sta rd_tails+1,x
    jmp rd_list_next
rd_list_dot:
    jsr rd_frame
    lda rd_tails,x
    cmp #<nil_value
    bne rd_dot_read
    lda rd_tails+1,x
    cmp #>nil_value
    beq rd_syntax
rd_dot_read:
    jsr rd_get
    jsr rd_read
    lda val
    cmp #<eof_value
    bne rd_dot_attach
    lda val+1
    cmp #>eof_value
    beq rd_syntax
rd_dot_attach:
    jsr rd_frame
    lda rd_tails,x
    sta rd_ptr
    lda rd_tails+1,x
    sta rd_ptr+1
    ldy #4
    lda val
    #hsta rd_ptr
    iny
    lda val+1
    #hsta rd_ptr
    jsr rd_skip
    jsr rd_peek
    cmp #')'
    bne rd_syntax
rd_list_close:
    jsr rd_get
    jsr rd_frame
    lda rd_heads,x
    sta val
    lda rd_heads+1,x
    sta val+1
    lda #0
    sta rd_heads,x
    sta rd_heads+1,x
    sta rd_tails,x
    sta rd_tails+1,x
    dec rd_depth
    rts

rd_quote:
    jsr rd_get
    ldx #0
    cmp #39
    beq rd_quote_kind
    inx
    cmp #96
    beq rd_quote_kind
    inx
    jsr rd_peek
    cmp #'@'
    bne rd_quote_kind
    jsr rd_get
    ldx #3
rd_quote_kind:
    lda rd_quote_name_lo,x
    sta strptr
    lda rd_quote_name_hi,x
    sta strptr+1
    lda rd_quote_lengths,x
    sta strlen
    jsr rd_enter
    jsr intern
    jsr rd_frame
    lda val
    sta rd_quotes,x
    lda val+1
    sta rd_quotes+1,x
    jsr rd_read
    lda val
    cmp #<eof_value
    bne rd_quote_value
    lda val+1
    cmp #>eof_value
    beq rd_syntax
rd_quote_value:
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    jsr rd_frame
    lda rd_quotes,x
    sta arg1
    lda rd_quotes+1,x
    sta arg1+1
    lda #0
    sta rd_quotes,x
    sta rd_quotes+1,x
    dec rd_depth
    jmp cons

rd_quote_name_lo:
    .byte <rd_word_quote,<rd_word_quasiquote,<rd_word_unquote,<rd_word_splice
rd_quote_name_hi:
    .byte >rd_word_quote,>rd_word_quasiquote,>rd_word_unquote,>rd_word_splice
rd_quote_lengths:
    .byte 5,10,7,16
rd_word_quote: .text "quote"
rd_word_quasiquote: .text "quasiquote"
rd_word_unquote: .text "unquote"
rd_word_splice: .text "unquote-splicing"

; Append A to the shared temporary token. Keep one byte for its NUL.
rd_token_add:
    ldx rd_length
    cpx #255
    beq rd_token_long
    sta TOKEN_BUFFER,x
    inc rd_length
    rts
rd_token_long:
    lda #ERR_INPUT
    jmp sys_error
rd_token_finish:
    ldx rd_length
    lda #0
    sta TOKEN_BUFFER,x
    lda #<TOKEN_BUFFER
    sta strptr
    lda #>TOKEN_BUFFER
    sta strptr+1
    lda rd_length
    sta strlen
    rts

rd_atom:
    jsr rd_get_fold
    sta rd_flags
    lda #0
    sta rd_length
rd_atom_loop:
    jsr rd_peek
    jsr rd_delimiter
    bcs rd_atom_finish
    jsr rd_get
    ldx rd_flags
    beq rd_atom_store
    cmp #'A'
    bcc rd_atom_store
    cmp #'Z'+1
    bcc rd_atom_lower
    ; Unicode full folding within the supported Latin-1 repertoire.
    ; MICRO SIGN folds to Greek mu, outside this implementation's range.
    cmp #$b5
    beq rd_atom_fold_unsupported
    cmp #$c0
    bcc rd_atom_store
    cmp #$d7
    beq rd_atom_store
    cmp #$df
    bcc rd_atom_lower
    bne rd_atom_store
    ; LATIN SMALL LETTER SHARP S expands to two ASCII letters.
    lda #'s'
    jsr rd_token_add
    lda #'s'
    bne rd_atom_store
rd_atom_lower:
    ora #32
rd_atom_store:
    jsr rd_token_add
    jmp rd_atom_loop
rd_atom_fold_unsupported:
    lda #ERR_UNSUPPORTED
    jmp sys_error
rd_atom_finish:
    jsr rd_token_finish
    lda rd_length
    beq rd_syntax
    lda TOKEN_BUFFER
    cmp #'#'
    beq rd_hash_atom
    cmp #'.'
    bne rd_atom_number
    lda rd_length
    cmp #1
    beq rd_syntax
rd_atom_number:
    jsr rd_try_number
    bcs rd_atom_return
    lda TOKEN_BUFFER
    cmp #'+'
    beq rd_atom_signed
    cmp #'-'
    beq rd_atom_signed
    cmp #'.'
    bne rd_atom_numeric_start
rd_atom_signed:
    lda rd_length
    cmp #1
    beq rd_atom_symbol
    lda TOKEN_BUFFER+1
    cmp #'.'
    bne rd_atom_not_fractional_sign
    ldx rd_length
    cpx #3
    bcc rd_atom_symbol
    lda TOKEN_BUFFER+2
    jmp rd_atom_numeric_start
rd_atom_not_fractional_sign:
    ora #32
    cmp #'i'
    beq rd_atom_special_number
    cmp #'n'
    beq rd_atom_special_number
    lda TOKEN_BUFFER+1
rd_atom_numeric_start:
    cmp #'0'
    bcc rd_atom_symbol
    cmp #'9'+1
    bcc rd_syntax
rd_atom_symbol:
    jmp intern
rd_atom_special_number:
    lda rd_length
    cmp #2
    bne rd_atom_not_imaginary_unit
    lda TOKEN_BUFFER+1
    ora #32
    cmp #'i'
    beq rd_syntax
    jmp rd_atom_symbol
rd_atom_not_imaginary_unit:
    cmp #6
    bne rd_atom_symbol
    lda TOKEN_BUFFER+4
    cmp #'.'
    bne rd_atom_symbol
    lda TOKEN_BUFFER+5
    cmp #'0'
    bne rd_atom_symbol
    lda TOKEN_BUFFER+1
    ora #32
    cmp #'i'
    bne rd_atom_nan
    lda TOKEN_BUFFER+2
    ora #32
    cmp #'n'
    bne rd_atom_symbol
    lda TOKEN_BUFFER+3
    ora #32
    cmp #'f'
    beq rd_syntax
    jmp rd_atom_symbol
rd_atom_nan:
    lda TOKEN_BUFFER+2
    ora #32
    cmp #'a'
    bne rd_atom_symbol
    lda TOKEN_BUFFER+3
    ora #32
    cmp #'n'
    beq rd_syntax
    jmp rd_atom_symbol
rd_atom_return:
    rts

rd_hash_atom:
    lda TOKEN_BUFFER+1
    ora #32
    cmp #'t'
    beq rd_true_token
    cmp #'f'
    beq rd_false_token
    jsr rd_try_number
    bcs rd_atom_return
    jmp rd_syntax
rd_true_token:
    lda rd_length
    cmp #2
    beq rd_true
    cmp #5
    bne rd_syntax
    lda TOKEN_BUFFER+2
    ora #32
    cmp #'r'
    bne rd_syntax
    lda TOKEN_BUFFER+3
    ora #32
    cmp #'u'
    bne rd_syntax
    lda TOKEN_BUFFER+4
    ora #32
    cmp #'e'
    bne rd_syntax
rd_true:
    lda #<true_value
    sta val
    lda #>true_value
    sta val+1
    rts
rd_false_token:
    lda rd_length
    cmp #2
    beq rd_false
    cmp #6
    bne rd_syntax
    lda TOKEN_BUFFER+2
    ora #32
    cmp #'a'
    bne rd_syntax
    lda TOKEN_BUFFER+3
    ora #32
    cmp #'l'
    bne rd_syntax
    lda TOKEN_BUFFER+4
    ora #32
    cmp #'s'
    bne rd_syntax
    lda TOKEN_BUFFER+5
    ora #32
    cmp #'e'
    bne rd_syntax
rd_false:
    lda #<false_value
    sta val
    lda #>false_value
    sta val+1
    rts

; Vertical-bar symbols preserve their spelling and allow escaped delimiters.
rd_bar_symbol:
    jsr rd_get
    lda #0
    sta rd_length
rd_bar_loop:
    jsr rd_get
    bne rd_bar_value
    lda rd_stream_eof
    bne rd_syntax
    lda #0
rd_bar_value:
    cmp #'|'
    beq rd_bar_done
    cmp #92
    bne rd_bar_add
    jsr rd_escape
rd_bar_add:
    jsr rd_token_add
    jmp rd_bar_loop
rd_bar_done:
    jsr rd_peek
    jsr rd_delimiter
    bcc rd_syntax
    jsr rd_token_finish
    jmp intern

rd_string:
    jsr rd_get
    lda #0
    sta rd_length
rd_string_loop:
    jsr rd_get
    bne rd_string_value
    lda rd_stream_eof
    bne rd_syntax
    lda #0
rd_string_value:
    cmp #13
    bne rd_string_not_cr
    jsr rd_peek
    cmp #10
    bne rd_string_cr_newline
    jsr rd_get
rd_string_cr_newline:
    lda #10
    jmp rd_string_add
rd_string_not_cr:
    cmp #34
    beq rd_string_done
    cmp #92
    bne rd_string_add
    jsr rd_peek
    cmp #32
    beq rd_string_continue
    cmp #9
    beq rd_string_continue
    cmp #10
    beq rd_string_continue
    cmp #13
    beq rd_string_continue
    jsr rd_escape
rd_string_add:
    jsr rd_token_add
    jmp rd_string_loop
rd_string_done:
    jsr rd_token_finish
    lda #T_STRING
    jmp make_text

rd_escape:
    jsr rd_get
    bne rd_escape_value
    lda rd_stream_eof
    bne rd_syntax
    lda #0
rd_escape_value:
    cmp #'a'
    beq rd_escape_alarm
    cmp #'b'
    beq rd_escape_backspace
    cmp #'t'
    beq rd_escape_tab
    cmp #'n'
    beq rd_escape_newline
    cmp #'r'
    beq rd_escape_return
    cmp #'x'
    beq rd_escape_hex
    cmp #34
    beq rd_escape_done
    cmp #92
    beq rd_escape_done
    cmp #'|'
    beq rd_escape_done
    ; R7RS leaves an unrecognized string escape unspecified. Choose the
    ; escaped character itself (also an extension for escaped identifiers).
    rts
rd_escape_alarm:
    lda #7
    rts
rd_escape_backspace:
    lda #8
    rts
rd_escape_tab:
    lda #9
    rts
rd_escape_newline:
    lda #10
    rts
rd_escape_return:
    lda #13
rd_escape_done:
    rts
rd_escape_hex:
    lda #0
    sta rd_char
    sta rd_digit
rd_escape_hex_loop:
    jsr rd_get
    cmp #';'
    beq rd_escape_hex_done
    jsr rd_hex_digit
    bcc rd_syntax
    pha
    lda rd_char
    and #$f0
    bne rd_escape_hex_overflow
    asl rd_char
    asl rd_char
    asl rd_char
    asl rd_char
    pla
    ora rd_char
    sta rd_char
    inc rd_digit
    jmp rd_escape_hex_loop
rd_escape_hex_overflow:
    pla
    jmp rd_overflow
rd_escape_hex_done:
    lda rd_digit
    beq rd_syntax
    lda rd_char
    rts

; Character literals: one delimiter character is legal immediately after #\.
rd_character:
    jsr rd_get
    jsr rd_get
    jsr rd_get
    bne rd_character_value
    lda rd_stream_eof
    bne rd_syntax
    lda #0
rd_character_value:
    sta rd_char
    lda #0
    sta rd_length
    lda rd_char
    jsr rd_token_add
    jsr rd_delimiter
    bcs rd_char_single
rd_char_token_loop:
    jsr rd_peek
    jsr rd_delimiter
    bcs rd_char_token_done
    jsr rd_get
    jsr rd_token_add
    jmp rd_char_token_loop
rd_char_token_done:
    lda rd_length
    cmp #1
    beq rd_char_single
    jsr rd_token_finish
    lda TOKEN_BUFFER
    ora #32
    cmp #'x'
    beq rd_char_hex
    ldx #0
rd_char_name_loop:
    lda rd_char_names_lo,x
    sta rd_ptr
    lda rd_char_names_hi,x
    sta rd_ptr+1
    stx rd_index
    ldy #0
rd_char_name_compare:
    lda (rd_ptr),y
    beq rd_char_name_end
    sta rd_char
    lda TOKEN_BUFFER,y
    ora #32
    cmp rd_char
    bne rd_char_name_next
    iny
    bne rd_char_name_compare
rd_char_name_end:
    cpy rd_length
    beq rd_char_name_found
rd_char_name_next:
    ldx rd_index
    inx
    cpx #9
    bne rd_char_name_loop
    jmp rd_syntax
rd_char_name_found:
    ldx rd_index
    lda rd_char_values,x
    jmp rd_char_make
rd_char_single:
    lda TOKEN_BUFFER
    jmp rd_char_make
rd_char_hex:
    lda #0
    sta rd_char
    ldx #1
rd_char_hex_loop:
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc rd_syntax
    pha
    lda rd_char
    and #$f0
    bne rd_escape_hex_overflow
    asl rd_char
    asl rd_char
    asl rd_char
    asl rd_char
    pla
    ora rd_char
    sta rd_char
    inx
    cpx rd_length
    bne rd_char_hex_loop
    lda rd_char
rd_char_make:
    sta rd_char
    lda #T_CHAR
    jsr alloc_cell
    ldy #2
    lda rd_char
    #hsta val
    iny
    lda #0
    #hsta val
    rts
rd_char_names_lo:
    .byte <rd_name_alarm,<rd_name_backspace,<rd_name_delete,<rd_name_escape,<rd_name_newline,<rd_name_null,<rd_name_return,<rd_name_space,<rd_name_tab
rd_char_names_hi:
    .byte >rd_name_alarm,>rd_name_backspace,>rd_name_delete,>rd_name_escape,>rd_name_newline,>rd_name_null,>rd_name_return,>rd_name_space,>rd_name_tab
rd_char_values:
    .byte 7,8,127,27,10,0,13,32,9
rd_name_alarm: .null "alarm"
rd_name_backspace: .null "backspace"
rd_name_delete: .null "delete"
rd_name_escape: .null "escape"
rd_name_newline: .null "newline"
rd_name_null: .null "null"
rd_name_return: .null "return"
rd_name_space: .null "space"
rd_name_tab: .null "tab"

; A hexadecimal digit -> A=0..15, carry set. Other A -> carry clear.
rd_hex_digit:
    cmp #'0'
    bcc rd_hex_bad
    cmp #'9'+1
    bcc rd_hex_decimal
    ora #32
    cmp #'a'
    bcc rd_hex_bad
    cmp #'f'+1
    bcs rd_hex_bad
    sec
    sbc #'a'-10
    rts
rd_hex_decimal:
    sec
    sbc #'0'
    sec
    rts
rd_hex_bad:
    clc
    rts

; Try an exact, signed 16-bit integer. Prefixes #b/#o/#d/#x and #e
; are accepted in either order. Invalid numeric tokens signal an error.
; Carry clear means an ordinary identifier, carry set means val is an int.
rd_try_number:
    lda #0
    sta rd_index
    sta rd_negative
    sta rd_flags
    sta rd_number
    sta rd_number+1
    lda #10
    sta rd_base
rd_number_prefix:
    ldx rd_index
    lda TOKEN_BUFFER,x
    cmp #'#'
    bne rd_number_sign
    inc rd_index
    ldx rd_index
    cpx rd_length
    bcs rd_syntax
    lda TOKEN_BUFFER,x
    ora #32
    cmp #'e'
    beq rd_number_exact
    cmp #'b'
    beq rd_number_binary
    cmp #'o'
    beq rd_number_octal
    cmp #'d'
    beq rd_number_decimal
    cmp #'x'
    beq rd_number_hexadecimal
    cmp #'i'
    beq rd_number_inexact
    clc
    rts
rd_number_inexact:
    lda rd_flags
    and #6
    bne rd_syntax
    lda rd_flags
    ora #4
    sta rd_flags
    inc rd_index
    jmp rd_number_prefix
rd_number_exact:
    lda rd_flags
    and #6
    bne rd_syntax
    lda rd_flags
    ora #2
    sta rd_flags
    inc rd_index
    jmp rd_number_prefix
rd_number_binary:
    lda #2
    bne rd_number_radix
rd_number_octal:
    lda #8
    bne rd_number_radix
rd_number_decimal:
    lda #10
    bne rd_number_radix
rd_number_hexadecimal:
    lda #16
rd_number_radix:
    sta rd_base
    lda rd_flags
    and #1
    bne rd_syntax
    lda rd_flags
    ora #1
    sta rd_flags
    inc rd_index
    jmp rd_number_prefix
rd_number_sign:
    cmp #'-'
    beq rd_number_minus
    cmp #'+'
    bne rd_number_first_digit
    inc rd_index
    jmp rd_number_first_digit
rd_number_minus:
    inc rd_index
    inc rd_negative
rd_number_first_digit:
    jsr float_read_number
    bcs rd_number_extended_done
    jsr rd_extended_number
    bcs rd_number_extended_done
    ldx rd_index
    cpx rd_length
    bcs rd_number_not
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc rd_number_not
    cmp rd_base
    bcs rd_number_not
rd_number_digit_loop:
    sta rd_digit
    lda #0
    sta rd_product
    sta rd_product+1
    ldx rd_base
rd_number_multiply:
    clc
    lda rd_product
    adc rd_number
    sta rd_product
    lda rd_product+1
    adc rd_number+1
    sta rd_product+1
    bcs rd_overflow
    dex
    bne rd_number_multiply
    clc
    lda rd_product
    adc rd_digit
    sta rd_number
    lda rd_product+1
    adc #0
    sta rd_number+1
    bcs rd_overflow
    inc rd_index
    ldx rd_index
    cpx rd_length
    beq rd_number_complete
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc rd_syntax
    cmp rd_base
    bcs rd_syntax
    jmp rd_number_digit_loop
rd_number_complete:
    lda rd_number+1
    cmp #$80
    bcc rd_number_sign_apply
    bne rd_overflow
    lda rd_negative
    beq rd_overflow
    lda rd_number
    bne rd_overflow
rd_number_sign_apply:
    lda rd_negative
    beq rd_number_positive
    sec
    lda #0
    sbc rd_number
    sta rd_number
    lda #0
    sbc rd_number+1
    sta rd_number+1
rd_number_positive:
    lda rd_number
    sta num
    lda rd_number+1
    sta num+1
    jsr make_integer
    sec
rd_number_extended_done:
    rts
rd_number_not:
    lda rd_flags
    bne rd_syntax
    ; Tokens starting with a decimal digit are never identifiers.
    lda TOKEN_BUFFER
    cmp #'0'
    bcc rd_number_identifier
    cmp #'9'+1
    bcc rd_syntax
rd_number_identifier:
    clc
    rts

; Interleaved pointers allow the collector to scan these ranges wordwise.
reader_roots_begin:
rd_heads: .fill RD_MAX_DEPTH*2,0
rd_tails: .fill RD_MAX_DEPTH*2,0
rd_quotes: .fill RD_MAX_DEPTH*2,0
reader_roots_end:
