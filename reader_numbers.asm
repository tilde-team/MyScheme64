; Extended exact integer syntax for the signed16 numeric profile.
; Called once from rd_number_first_digit after prefixes/sign are consumed.
; C=0 continues the ordinary digit parser (possibly with normalized digits).
; C=1 returns val. No recursion into rd_try_number is used.
rd_extended_number:
    ; Ordinary identifiers such as / and foo/bar are not ratio literals.
    ldx rd_index
    cpx rd_length
    bcs rn_plain
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc rn_maybe_leading_dot
    cmp rd_base
    bcc rn_numeric_start
rn_maybe_leading_dot:
    lda TOKEN_BUFFER,x
    cmp #'.'
    bne rn_plain
    lda rd_flags
    and #2
    beq rn_plain
    lda rd_base
    cmp #10
    bne rn_plain
rn_numeric_start:
    lda #0
    sta rn_marker
    ldx rd_index
rn_scan:
    cpx rd_length
    beq rn_scan_done
    lda TOKEN_BUFFER,x
    cmp #'/'
    beq rn_ratio
    cmp #'.'
    beq rn_mark_decimal
    ora #32
    cmp #'e'
    bne rn_scan_next
rn_mark_decimal:
    inc rn_marker
rn_scan_next:
    inx
    bne rn_scan
rn_scan_done:
    lda rn_marker
    beq rn_plain
    lda rd_flags
    and #2
    beq rn_plain
    lda rd_base
    cmp #10
    beq rn_decimal
rn_plain:
    clc
    rts

rn_ratio:
    stx rn_slash
    stx rn_end
    lda rd_index
    sta rn_input
    jsr rn_unsigned
    lda rd_number
    sta rn_numerator
    lda rd_number+1
    sta rn_numerator+1
    lda rn_slash
    clc
    adc #1
    sta rn_input
    lda rd_length
    sta rn_end
    jsr rn_unsigned
    lda rd_number
    sta rn_divisor
    lda rd_number+1
    sta rn_divisor+1
    ora rd_number
    beq rn_zero_divisor
    lda rn_numerator
    sta rd_number
    lda rn_numerator+1
    sta rd_number+1
    lda #0
    sta rn_remainder
    sta rn_remainder+1
    ldx #16
rn_divide:
    asl rd_number
    rol rd_number+1
    rol rn_remainder
    rol rn_remainder+1
    lda rn_remainder+1
    cmp rn_divisor+1
    bcc rn_divide_next
    bne rn_divide_subtract
    lda rn_remainder
    cmp rn_divisor
    bcc rn_divide_next
rn_divide_subtract:
    sec
    lda rn_remainder
    sbc rn_divisor
    sta rn_remainder
    lda rn_remainder+1
    sbc rn_divisor+1
    sta rn_remainder+1
    inc rd_number
rn_divide_next:
    dex
    bne rn_divide
    lda rn_remainder
    ora rn_remainder+1
    bne rn_nonintegral
    jmp rd_number_complete
rn_nonintegral:
    lda rd_flags
    and #2
    bne rn_restriction
    jmp float_read_ratio
rn_zero_divisor:
    lda #ERR_DIVZERO
    jmp sys_error
rn_restriction:
    lda #ERR_UNSUPPORTED
    jmp sys_error

; Parse digits rn_input..rn_end in rd_base to an unsigned16 magnitude.
rn_unsigned:
    lda #0
    sta rd_number
    sta rd_number+1
    lda rn_input
    cmp rn_end
    beq rn_bad_syntax
rn_unsigned_digit:
    ldx rn_input
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc rn_bad_syntax
    cmp rd_base
    bcs rn_bad_syntax
    sta rd_digit
    lda #0
    sta rd_product
    sta rd_product+1
    ldx rd_base
rn_unsigned_multiply:
    clc
    lda rd_product
    adc rd_number
    sta rd_product
    lda rd_product+1
    adc rd_number+1
    sta rd_product+1
    bcs rn_overflow
    dex
    bne rn_unsigned_multiply
    clc
    lda rd_product
    adc rd_digit
    sta rd_number
    lda rd_product+1
    adc #0
    sta rd_number+1
    bcs rn_overflow
    inc rn_input
    lda rn_input
    cmp rn_end
    bne rn_unsigned_digit
    rts
rn_bad_syntax:
    jmp rd_syntax
rn_overflow:
    jmp rd_overflow

rn_decimal:
    lda #0
    sta rn_count
    sta rn_fraction
    sta rn_dot
    sta rn_nonzero
    sta rn_exponent
    sta rn_exponent+1
    sta rn_exp_negative
    lda rd_index
    sta rn_input
rn_mantissa:
    ldx rn_input
    cpx rd_length
    beq rn_mantissa_done
    lda TOKEN_BUFFER,x
    cmp #'0'
    bcc rn_mantissa_other
    cmp #'9'+1
    bcs rn_mantissa_other
    ldy rn_count
    sta TOKEN_BUFFER,y
    cmp #'0'
    beq rn_mantissa_zero
    lda #1
    sta rn_nonzero
rn_mantissa_zero:
    inc rn_count
    lda rn_dot
    beq rn_mantissa_next
    inc rn_fraction
rn_mantissa_next:
    inc rn_input
    jmp rn_mantissa
rn_mantissa_other:
    cmp #'.'
    bne rn_exponent_start
    lda rn_dot
    bne rn_bad_syntax
    inc rn_dot
    jmp rn_mantissa_next
rn_exponent_start:
    ora #32
    cmp #'e'
    bne rn_bad_syntax
    lda rn_count
    beq rn_bad_syntax
    inc rn_input
    ldx rn_input
    lda TOKEN_BUFFER,x
    cmp #'-'
    beq rn_exponent_minus
    cmp #'+'
    bne rn_exponent_digits
    inc rn_input
    bne rn_exponent_digits
rn_exponent_minus:
    inc rn_exp_negative
    inc rn_input
rn_exponent_digits:
    lda rd_length
    sta rn_end
    jsr rn_unsigned
    lda rd_number
    sta rn_exponent
    lda rd_number+1
    sta rn_exponent+1
rn_mantissa_done:
    lda rn_count
    beq rn_bad_syntax
    lda rn_nonzero
    bne rn_nonzero_mantissa
    lda #0
    sta rd_number
    sta rd_number+1
    jmp rd_number_complete
rn_nonzero_mantissa:
    lda rn_exp_negative
    bne rn_negative_exponent
    ; Net decimal shift = positive exponent - fractional digit count.
    sec
    lda rn_exponent
    sbc rn_fraction
    sta rn_shift
    lda rn_exponent+1
    sbc #0
    bcc rn_remove_fraction
    bne rn_overflow
    jmp rn_append_zeroes
rn_remove_fraction:
    sec
    lda rn_fraction
    sbc rn_exponent
    sta rn_shift
    jmp rn_remove_zeroes
rn_negative_exponent:
    lda rn_exponent+1
    bne rn_restriction
    clc
    lda rn_fraction
    adc rn_exponent
    bcs rn_restriction
    sta rn_shift
rn_remove_zeroes:
    lda rn_shift
    beq rn_normalized
    ldx rn_count
    beq rn_restriction
    dex
    lda TOKEN_BUFFER,x
    cmp #'0'
    bne rn_restriction
    dec rn_count
    dec rn_shift
    jmp rn_remove_zeroes
rn_append_zeroes:
    lda rn_shift
    beq rn_normalized
    ldx rn_count
    cpx #255
    beq rn_overflow
    lda #'0'
    sta TOKEN_BUFFER,x
    inc rn_count
    dec rn_shift
    jmp rn_append_zeroes
rn_normalized:
    lda rn_count
    sta rd_length
    tax
    lda #0
    sta TOKEN_BUFFER,x
    sta rd_index
    sta rd_number
    sta rd_number+1
    clc
    rts

rn_input: .byte 0
rn_end: .byte 0
rn_slash: .byte 0
rn_numerator: .word 0
rn_divisor: .word 0
rn_remainder: .word 0
rn_marker: .byte 0
rn_count: .byte 0
rn_fraction: .byte 0
rn_dot: .byte 0
rn_nonzero: .byte 0
rn_exponent: .word 0
rn_exp_negative: .byte 0
rn_shift: .byte 0
