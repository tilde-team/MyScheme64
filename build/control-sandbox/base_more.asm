; Exact signed16 numeric profile helpers. Intermediates are wider than the
; public number representation so representable final integer results remain
; exact even when sequential signed16 intermediates would overflow.

bm_add:
    lda #0
    sta bm_acc
    sta bm_acc+1
    sta bm_acc+2
bm_add_loop:
    jsr pm_nil_args
    beq bm_return_acc
    jsr pm_next
    jsr pm_get_integer
    jsr bm_operand_extension
    clc
    lda bm_acc
    adc num
    sta bm_acc
    lda bm_acc+1
    adc num+1
    sta bm_acc+1
    lda bm_acc+2
    adc bm_extension
    sta bm_acc+2
    jmp bm_add_loop
bm_subtract:
    jsr pm_next
    jsr pm_get_integer
    jsr bm_operand_extension
    lda num
    sta bm_acc
    lda num+1
    sta bm_acc+1
    lda bm_extension
    sta bm_acc+2
    jsr pm_nil_args
    bne bm_subtract_loop
    sec
    lda #0
    sbc bm_acc
    sta bm_acc
    lda #0
    sbc bm_acc+1
    sta bm_acc+1
    lda #0
    sbc bm_acc+2
    sta bm_acc+2
    jmp bm_return_acc
bm_subtract_loop:
    jsr pm_next
    jsr pm_get_integer
    jsr bm_operand_extension
    sec
    lda bm_acc
    sbc num
    sta bm_acc
    lda bm_acc+1
    sbc num+1
    sta bm_acc+1
    lda bm_acc+2
    sbc bm_extension
    sta bm_acc+2
    jsr pm_nil_args
    bne bm_subtract_loop
bm_return_acc:
    lda bm_acc+2
    beq bm_check_positive
    cmp #$ff
    bne bm_overflow
    lda bm_acc+1
    bpl bm_overflow
    jmp bm_return_word
bm_check_positive:
    lda bm_acc+1
    bmi bm_overflow
bm_return_word:
    lda bm_acc
    sta num
    lda bm_acc+1
    sta num+1
    jmp make_integer
bm_operand_extension:
    lda #0
    ldx num+1
    bpl bm_extension_done
    lda #$ff
bm_extension_done:
    sta bm_extension
    rts
bm_overflow:
    lda #ERR_OVERFLOW
    jmp sys_error

bm_multiply:
    lda args
    sta bm_saved_args
    lda args+1
    sta bm_saved_args+1
    lda #0
    sta bm_zero
bm_multiply_validate:
    jsr pm_nil_args
    beq bm_multiply_start
    jsr pm_next
    jsr pm_get_integer
    lda num
    ora num+1
    bne bm_multiply_validate
    inc bm_zero
    jmp bm_multiply_validate
bm_multiply_start:
    lda bm_zero
    beq bm_multiply_nonzero
    lda #0
    sta num
    sta num+1
    jmp make_integer
bm_multiply_nonzero:
    lda bm_saved_args
    sta args
    lda bm_saved_args+1
    sta args+1
    lda #1
    sta bm_product
    lda #0
    sta bm_product+1
    sta bm_sign
bm_multiply_loop:
    jsr pm_nil_args
    beq bm_product_done
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bpl bm_multiplier_positive
    lda bm_sign
    eor #$80
    sta bm_sign
    sec
    lda #0
    sbc num
    sta num
    lda #0
    sbc num+1
    sta num+1
bm_multiplier_positive:
    lda num
    sta bm_multiplier
    lda num+1
    sta bm_multiplier+1
    lda bm_product
    sta bm_factor
    lda bm_product+1
    sta bm_factor+1
    lda #0
    sta bm_acc
    sta bm_acc+1
bm_product_bits:
    lsr bm_multiplier+1
    ror bm_multiplier
    bcc bm_product_no_add
    clc
    lda bm_acc
    adc bm_factor
    sta bm_acc
    lda bm_acc+1
    adc bm_factor+1
    sta bm_acc+1
    bcs bm_overflow
    jsr bm_check_magnitude
bm_product_no_add:
    lda bm_multiplier
    ora bm_multiplier+1
    beq bm_product_bits_done
    asl bm_factor
    rol bm_factor+1
    bcs bm_overflow
    lda bm_factor+1
    cmp #$80
    bcc bm_product_bits
    bne bm_overflow
    lda bm_factor
    beq bm_product_bits
    jmp bm_overflow
bm_product_bits_done:
    lda bm_acc
    sta bm_product
    lda bm_acc+1
    sta bm_product+1
    jmp bm_multiply_loop
bm_check_magnitude:
    lda bm_acc+1
    cmp #$80
    bcc bm_magnitude_ok
    bne bm_overflow
    lda bm_acc
    bne bm_overflow
bm_magnitude_ok:
    rts
bm_product_done:
    lda bm_product
    sta num
    lda bm_product+1
    sta num+1
    lda bm_sign
    bne bm_product_negative
    lda num+1
    bmi bm_overflow
    jmp make_integer
bm_product_negative:
    sec
    lda #0
    sbc num
    sta num
    lda #0
    sbc num+1
    sta num+1
    jmp make_integer

; Return the same exact integer; all supported numbers are exact integers.
bm_integer_identity:
    jsr pm_next
    jsr pm_get_integer
    lda obj
    sta val
    lda obj+1
    sta val+1
    rts
bm_inexact:
    jsr bm_integer_identity
    lda #ERR_UNSUPPORTED
    jmp sys_error

; Binary exact division. Refuse a nonintegral result rather than truncate it.
; pm_root keeps both operands/list live if remainder allocation collects.
bm_integer_divide:
    lda args
    sta pm_root
    lda args+1
    sta pm_root+1
    jsr prim_remainder
    ldy #2
    lda (val),y
    sta bm_acc
    iny
    lda (val),y
    ora bm_acc
    bne bm_divide_restriction
    lda pm_root
    sta args
    lda pm_root+1
    sta args+1
    jmp prim_quotient
bm_divide_restriction:
    lda #ERR_UNSUPPORTED
    jmp sys_error

bm_acc: .fill 3,0
bm_extension: .byte 0
bm_saved_args: .word 0
bm_product: .word 0
bm_multiplier: .word 0
bm_factor: .word 0
bm_sign: .byte 0
bm_zero: .byte 0
base_primitive_table:
    .null "+"
    .word bm_add
    .byte 0,255
    .null "-"
    .word bm_subtract
    .byte 1,255
    .null "*"
    .word bm_multiply
    .byte 0,255
    .null "%integer-divide"
    .word bm_integer_divide
    .byte 2,2
    .null "exact"
    .word bm_integer_identity
    .byte 1,1
    .null "inexact"
    .word bm_inexact
    .byte 1,1
    .null "exact-integer?"
    .word prim_integer
    .byte 1,1
    .null "complex?"
    .word prim_number
    .byte 1,1
    .null "real?"
    .word prim_number
    .byte 1,1
    .null "rational?"
    .word prim_number
    .byte 1,1
    .null "numerator"
    .word bm_integer_identity
    .byte 1,1
    .null "floor"
    .word bm_integer_identity
    .byte 1,1
    .null "ceiling"
    .word bm_integer_identity
    .byte 1,1
    .null "truncate"
    .word bm_integer_identity
    .byte 1,1
    .null "round"
    .word bm_integer_identity
    .byte 1,1
    .byte 0
