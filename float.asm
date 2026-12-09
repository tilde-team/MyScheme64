; Finite inexact reals: C64 BASIC packed five-byte values in cell bytes2..6.
; ROM ABIs: https://www.pagetable.com/c64ref/c64disasm/
; Every ROM gateway, its RAM buffers and error trampoline must be below $A000.
FP_ADD=0
FP_SUB=1
FP_MUL=2
FP_DIV=3
FP_POWER=4
FP_FLOOR=5
FP_SQRT=6
FP_SIN=7
FP_COS=8
FP_TAN=9
FP_ATAN=10
FP_LOG=11
FP_EXP=12
FP_PARSE=13
FP_FORMAT=14

float_init:
    lda #10
    sta fp_output_base
    rts

; obj numeric -> fp_right, using only integer instructions for exact integers.
fp_operand:
    ldy #0
    #hlda obj
    cmp #T_INT
    beq fp_operand_integer
    cmp #T_FLOAT
    bne pm_type_error
    ldy #2
    ldx #0
fp_operand_copy:
    #hlda obj
    sta fp_right,x
    iny
    inx
    cpx #5
    bne fp_operand_copy
    rts
fp_operand_integer:
    jsr pm_get_payload
fp_word_operand:
    lda #0
    ldx #4
fp_word_clear:
    sta fp_right,x
    dex
    bpl fp_word_clear
    lda num+1
    and #128
    sta fp_sign
    lda num
    sta fp_right+2
    lda num+1
    sta fp_right+1
    bpl fp_word_magnitude
    sec
    lda #0
    sbc fp_right+2
    sta fp_right+2
    lda #0
    sbc fp_right+1
    sta fp_right+1
fp_word_magnitude:
    lda fp_right+1
    ora fp_right+2
    beq fp_operand_done
    lda #144
    sta fp_right
fp_word_normalize:
    lda fp_right+1
    bmi fp_word_sign
    asl fp_right+2
    rol fp_right+1
    dec fp_right
    jmp fp_word_normalize
fp_word_sign:
    and #127
    ora fp_sign
    sta fp_right+1
fp_operand_done:
    rts

fp_right_to_left:
    ldx #4
fp_right_to_left_loop:
    lda fp_right,x
    sta fp_left,x
    dex
    bpl fp_right_to_left_loop
    rts
fp_result_to_left:
    ldx #4
fp_result_to_left_loop:
    lda fp_result,x
    sta fp_left,x
    dex
    bpl fp_result_to_left_loop
    rts
fp_result_to_right:
    ldx #4
fp_result_to_right_loop:
    lda fp_result,x
    sta fp_right,x
    dex
    bpl fp_result_to_right_loop
    rts
fp_left_to_right:
    ldx #4
fp_left_to_right_loop:
    lda fp_left,x
    sta fp_right,x
    dex
    bpl fp_left_to_right_loop
    rts
fp_return_left:
    jsr fp_left_to_right
fp_return_right:
    lda #T_FLOAT
    jsr alloc_cell
    ldy #2
    ldx #0
fp_return_copy:
    lda fp_right,x
    #hsta val
    iny
    inx
    cpx #5
    bne fp_return_copy
    rts

; Preserve Scheme ZP, ROM/BASIC workspace, banking, error vector and CPU stack.
fp_rom:
    sei
    cld
    lda #0
    sta fp_error
    ldx #29
fp_save_low_zp:
    lda $02,x
    sta fp_low_zp,x
    dex
    bpl fp_save_low_zp
    jsr io_swap
    lda $0300
    sta fp_old_error
    lda $0301
    sta fp_old_error+1
    lda #<fp_rom_error
    sta $0300
    lda #>fp_rom_error
    sta $0301
    lda #$37
    sta $01
    tsx
    stx fp_saved_sp
    jsr fp_rom_dispatch
    jmp fp_rom_exit
fp_rom_error:
    stx fp_error
    ldx fp_saved_sp
    txs
fp_rom_exit:
    sei
    cld
    lda #$35
    sta $01
    lda fp_old_error
    sta $0300
    lda fp_old_error+1
    sta $0301
    jsr io_swap
    ldx #29
fp_restore_low_zp:
    lda fp_low_zp,x
    sta $02,x
    dex
    bpl fp_restore_low_zp
    lda fp_error
    beq fp_rom_done
    cmp #20
    beq fp_zero_error
    cmp #15
    beq fp_overflow_error
    jmp pm_range_error
fp_zero_error:
    lda #ERR_DIVZERO
    jmp sys_error
fp_overflow_error:
    jmp pm_overflow
fp_rom_done:
    rts
fp_rom_dispatch:
    lda fp_operation
    cmp #FP_PARSE
    beq fp_rom_parse
    lda #<fp_right
    ldy #>fp_right
    jsr $bba2
    lda fp_operation
    cmp #FP_FORMAT
    beq fp_rom_format
    asl a
    tax
    lda fp_rom_table,x
    sta fp_rom_vector
    lda fp_rom_table+1,x
    sta fp_rom_vector+1
    lda #<fp_left
    ldy #>fp_left
    jsr fp_rom_invoke
fp_rom_store:
    ldx #<fp_result
    ldy #>fp_result
    jsr $bbd4
    lda fp_result
    bne fp_rom_done
    ldx #4
    lda #0
fp_clear_zero:
    sta fp_result,x
    dex
    bpl fp_clear_zero
    rts
fp_rom_invoke:
    jmp (fp_rom_vector)
fp_rom_power:
    ; BF78 is SQR's MOVFM continuation, not a memory-base power entry.
    ; Supply ARG explicitly, preserving the exponent already in FAC.
    jsr $ba8c
    lda $61
    jmp $bf7b
fp_rom_parse:
    lda #<(fp_text-1)
    sta $7a
    lda #>(fp_text-1)
    sta $7b
    jsr $0073
    jsr $bcf3
    jmp fp_rom_store
fp_rom_format:
    jsr $bddd
    ldx #0
    ldy #0
    lda $0100
    cmp #' '
    bne fp_format_copy
    inx
fp_format_copy:
    lda $0100,x
    sta fp_text,y
    beq fp_format_copied
    inx
    iny
    bne fp_format_copy
fp_format_copied:
    sty fp_text_length
    rts
fp_rom_table:
    .word $b867,$b850,$ba28,$bb0f,fp_rom_power,$bccc,$bf71
    .word $e26b,$e264,$e2b4,$e30e,$b9ea,$bfed

; Non-mutating scan: C=1 if at least one argument is inexact.
fp_any_inexact:
    lda args
    sta pm_a
    lda args+1
    sta pm_a+1
fp_any_loop:
    lda pm_a
    cmp #<nil_value
    bne fp_any_pair
    lda pm_a+1
    cmp #>nil_value
    beq fp_any_no
fp_any_pair:
    ldy #2
    #hlda pm_a
    sta obj
    iny
    #hlda pm_a
    sta obj+1
    ldy #0
    #hlda obj
    cmp #T_FLOAT
    beq fp_any_yes
    cmp #T_INT
    bne pm_type_error
    ldy #4
    #hlda pm_a
    tax
    iny
    #hlda pm_a
    sta pm_a+1
    stx pm_a
    jmp fp_any_loop
fp_any_yes:
    sec
    rts
fp_any_no:
    clc
    rts

fp_add:
    jsr fp_any_inexact
    bcc fp_exact_add
    lda #FP_ADD
    sta fp_operation
    lda #0
    ldx #4
fp_add_zero:
    sta fp_left,x
    dex
    bpl fp_add_zero
    jmp fp_arithmetic_loop
fp_exact_add:
    jmp bm_add
fp_subtract:
    jsr fp_any_inexact
    bcc fp_exact_subtract
    lda #FP_SUB
    sta fp_operation
    jsr pm_next
    jsr fp_operand
    jsr fp_right_to_left
    jsr pm_nil_args
    bne fp_arithmetic_loop
    lda fp_left
    beq fp_return_left
    lda fp_left+1
    eor #128
    sta fp_left+1
    jmp fp_return_left
fp_exact_subtract:
    jmp bm_subtract
fp_multiply:
    jsr fp_any_inexact
    bcc fp_exact_multiply
    lda #FP_MUL
    sta fp_operation
    lda #1
    sta num
    lda #0
    sta num+1
    jsr fp_word_operand
    jsr fp_right_to_left
fp_arithmetic_loop:
    jsr pm_nil_args
    beq fp_return_left
    jsr pm_next
    jsr fp_operand
    jsr fp_rom
    jsr fp_result_to_left
    jmp fp_arithmetic_loop
fp_exact_multiply:
    jmp bm_multiply
fp_divide:
    lda #FP_DIV
    bne fp_binary
fp_power:
    lda #FP_POWER
fp_binary:
    sta fp_operation
    jsr pm_next
    jsr fp_operand
    jsr fp_right_to_left
    jsr pm_next
    jsr fp_operand
    jsr fp_validate_power
    jsr fp_rom
    jsr fp_result_to_right
    jmp fp_return_right
fp_validate_power:
    lda fp_operation
    cmp #FP_POWER
    bne fp_power_valid
    lda fp_left
    bne fp_power_nonzero_base
    lda fp_right
    beq fp_power_valid
    lda fp_right+1
    bmi fp_zero_error
    bpl fp_power_valid
fp_power_nonzero_base:
    lda fp_left+1
    bpl fp_power_valid
    jsr fp_integral
    beq pm_range_error
fp_power_valid:
    rts

; Packed finite reals have a lexicographically ordered magnitude.
; Return0equal,1left<right,2left>right.
fp_compare:
    lda fp_left
    ora fp_right
    beq fp_compare_equal
    lda fp_left+1
    eor fp_right+1
    bmi fp_compare_sign
    lda fp_left+1
    and #128
    sta fp_sign
    ldx #0
fp_compare_byte:
    lda fp_left,x
    cmp fp_right,x
    bcc fp_compare_magnitude_less
    bne fp_compare_magnitude_greater
    inx
    cpx #5
    bne fp_compare_byte
fp_compare_equal:
    lda #0
    rts
fp_compare_sign:
    lda fp_left+1
    bmi fp_compare_less
    bpl fp_compare_greater
fp_compare_magnitude_less:
    lda fp_sign
    bmi fp_compare_greater
fp_compare_less:
    lda #1
    rts
fp_compare_magnitude_greater:
    lda fp_sign
    bmi fp_compare_less
fp_compare_greater:
    lda #2
    rts
fp_equal:
    lda #0
    beq fp_relation
fp_less:
    lda #1
    bne fp_relation
fp_greater:
    lda #2
    bne fp_relation
fp_less_equal:
    lda #3
    bne fp_relation
fp_greater_equal:
    lda #4
fp_relation:
    sta fp_relation_mode
    jsr pm_next
    jsr fp_operand
    jsr fp_right_to_left
fp_relation_loop:
    jsr pm_nil_args
    beq pm_true
    jsr pm_next
    jsr fp_operand
    jsr fp_compare
    ldx fp_relation_mode
    beq fp_relation_eq
    cpx #1
    beq fp_relation_lt
    cpx #2
    beq fp_relation_gt
    cpx #3
    beq fp_relation_le
    cmp #1
    beq pm_false
    bne fp_relation_next
fp_relation_eq:
    cmp #0
    bne pm_false
    beq fp_relation_next
fp_relation_lt:
    cmp #1
    bne pm_false
    beq fp_relation_next
fp_relation_gt:
    cmp #2
    bne pm_false
    beq fp_relation_next
fp_relation_le:
    cmp #2
    beq pm_false
fp_relation_next:
    jsr fp_right_to_left
    jmp fp_relation_loop

fp_number_p:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_INT
    beq pm_true
    cmp #T_FLOAT
    beq pm_true
    jmp pm_false
fp_integer_p:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_INT
    beq pm_true
    cmp #T_FLOAT
    bne pm_false
    jsr fp_operand
    jsr fp_integral
    jmp pm_bool
fp_inexact_p:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_FLOAT
    beq pm_true
    jmp pm_false
fp_inexact:
    jsr pm_next
    jsr fp_operand
    jmp fp_return_right
fp_exact:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_INT
    beq fp_return_object
    jsr fp_operand
    jsr fp_exact_word
    jmp make_integer
fp_return_object:
    lda obj
    sta val
    lda obj+1
    sta val+1
    rts

; fp_right integral? A boolean. Keep a shifted unsigned32 magnitude for exact.
fp_integral:
    lda #0
    sta fp_fraction_bits
    lda fp_right
    beq fp_integral_yes
    cmp #129
    bcc fp_integral_no
    cmp #160
    bcs fp_integral_yes
    sec
    lda #160
    sbc fp_right
    tax
    lda fp_right+1
    ora #128
    sta fp_magnitude
    lda fp_right+2
    sta fp_magnitude+1
    lda fp_right+3
    sta fp_magnitude+2
    lda fp_right+4
    sta fp_magnitude+3
fp_integral_shift:
    lsr fp_magnitude
    ror fp_magnitude+1
    ror fp_magnitude+2
    ror fp_magnitude+3
    bcc fp_integral_shift_next
    inc fp_fraction_bits
fp_integral_shift_next:
    dex
    bne fp_integral_shift
    lda fp_fraction_bits
    bne fp_integral_no
fp_integral_yes:
    lda #1
    rts
fp_integral_no:
    lda #0
    rts
fp_exact_word:
    lda fp_right
    bne fp_exact_nonzero
    sta num
    sta num+1
    rts
fp_exact_nonzero:
    cmp #145
    bcs fp_exact_restriction
    jsr fp_integral
    beq fp_exact_restriction
    lda fp_magnitude+3
    sta num
    lda fp_magnitude+2
    sta num+1
    cmp #128
    bcc fp_exact_apply_sign
    bne fp_exact_restriction
    lda num
    bne fp_exact_restriction
    lda fp_right+1
    bpl fp_exact_restriction
fp_exact_apply_sign:
    lda fp_right+1
    bpl fp_operand_done
    sec
    lda #0
    sbc num
    sta num
    lda #0
    sbc num+1
    sta num+1
    rts
fp_exact_restriction:
    lda #ERR_UNSUPPORTED
    jmp sys_error

fp_floor:
    lda #FP_FLOOR
    bne fp_unary
fp_sqrt:
    lda #FP_SQRT
    bne fp_unary
fp_sin:
    lda #FP_SIN
    bne fp_unary
fp_cos:
    lda #FP_COS
    bne fp_unary
fp_tan:
    lda #FP_TAN
    bne fp_unary
fp_atan:
    lda #FP_ATAN
    bne fp_unary
fp_log:
    lda #FP_LOG
    bne fp_unary
fp_exp:
    lda #FP_EXP
fp_unary:
    sta fp_operation
    jsr pm_next
    lda fp_operation
    cmp #FP_FLOOR
    bne fp_unary_float
    ldy #0
    #hlda obj
    cmp #T_INT
    beq fp_return_object
fp_unary_float:
    jsr fp_operand
    jsr fp_rom
    jsr fp_result_to_right
    jmp fp_return_right
fp_abs:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_INT
    bne fp_abs_float
    jsr pm_get_payload
    lda num+1
    bpl fp_return_object
    cmp #128
    bne fp_abs_integer_negate
    lda num
    beq pm_overflow
fp_abs_integer_negate:
    sec
    lda #0
    sbc num
    sta num
    lda #0
    sbc num+1
    sta num+1
    jmp make_integer
fp_abs_float:
    jsr fp_operand
    lda fp_right+1
    and #127
    sta fp_right+1
    jmp fp_return_right

; Float writer/number->string share the ROM's conventional decimal notation.
fp_format:
    jsr fp_operand
    ldx #4
fp_format_save:
    lda fp_right,x
    sta fp_format_value,x
    dex
    bpl fp_format_save
    lda fp_output_base
    cmp #10
    bne fp_format_ratio
    lda #FP_FORMAT
    sta fp_operation
    jsr fp_rom
    lda fp_display_only
    beq fp_format_check_roundtrip
    rts
fp_format_check_roundtrip:
    ; Verify with the same integral normalizer / fractional FIN path as read.
    ; Preserve the reader's token and its two consulted ZP fields: printing
    ; can occur while a caller still has reader state to retain.
    lda fp_format_value
    beq fp_format_human
    lda fp_text_length
    sta fp_human_length
    ldx #31
fp_format_save_human:
    lda fp_text,x
    sta fp_human_text,x
    dex
    bpl fp_format_save_human
    ldx #0
fp_format_save_token:
    lda TOKEN_BUFFER,x
    sta fp_saved_token,x
    inx
    bne fp_format_save_token
    lda rd_base
    sta fp_saved_rd_base
    lda rd_negative
    sta fp_saved_rd_negative
    lda #10
    sta rd_base
    lda #0
    sta rd_negative
    lda fp_text
    cmp #'-'
    bne fp_format_readback
    inc rd_negative
fp_format_readback:
    jsr fp_decimal_integer
    bcs fp_format_restore_reader
    lda #FP_PARSE
    sta fp_operation
    jsr fp_rom
    jsr fp_result_to_right
fp_format_restore_reader:
    lda fp_saved_rd_base
    sta rd_base
    lda fp_saved_rd_negative
    sta rd_negative
    ldx #0
fp_format_restore_token:
    lda fp_saved_token,x
    sta TOKEN_BUFFER,x
    inx
    bne fp_format_restore_token
    ldx #4
fp_format_verify:
    lda fp_right,x
    cmp fp_format_value,x
    bne fp_format_ratio
    dex
    bpl fp_format_verify
    ldx #31
fp_format_restore_human:
    lda fp_human_text,x
    sta fp_text,x
    dex
    bpl fp_format_restore_human
    lda fp_human_length
    sta fp_text_length
fp_format_human:
    lda #0
    sta fp_marker
    ldx #0
fp_format_scan:
    lda fp_text,x
    beq fp_format_scan_done
    cmp #'.'
    beq fp_format_mark
    cmp #'E'
    bne fp_format_next
    lda #'e'
    sta fp_text,x
fp_format_mark:
    inc fp_marker
fp_format_next:
    inx
    bne fp_format_scan
fp_format_scan_done:
    lda fp_marker
    bne fp_format_done
    lda #'.'
    sta fp_text,x
    inx
    lda #'0'
    sta fp_text,x
    inx
    lda #0
    sta fp_text,x
fp_format_done:
    stx fp_text_length
    rts
float_print:
    lda #0
    sta fp_display_only
    lda #10
    sta fp_output_base
    lda val
    sta obj
    lda val+1
    sta obj+1
    jsr fp_format
    lda #0
    sta fp_print_index
fp_print_loop:
    ldx fp_print_index
    lda fp_text,x
    beq fp_print_done
    jsr putchar
    inc fp_print_index
    bne fp_print_loop
fp_print_done:
    rts
fp_number_to_string:
    lda #0
    sta fp_display_only
    beq fp_number_string_common
fp_display_to_string:
    lda #1
    sta fp_display_only
fp_number_string_common:
    lda args
    sta pm_root
    lda args+1
    sta pm_root+1
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_FLOAT
    beq fp_float_to_string
    lda pm_root
    sta args
    lda pm_root+1
    sta args+1
    jmp prim_number_to_string
fp_float_to_string:
    lda #10
    sta fp_output_base
    lda obj
    sta pm_root
    lda obj+1
    sta pm_root+1
    jsr pm_nil_args
    beq fp_float_to_string_ready
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    lda num
    cmp #2
    beq fp_float_radix_ready
    cmp #8
    beq fp_float_radix_ready
    cmp #10
    beq fp_float_radix_ready
    cmp #16
    bne pm_range_error
fp_float_radix_ready:
    sta fp_output_base
fp_float_to_string_ready:
    lda pm_root
    sta obj
    lda pm_root+1
    sta obj+1
    jsr fp_format
    lda #<fp_text
    sta strptr
    lda #>fp_text
    sta strptr+1
    lda fp_text_length
    sta strlen
    lda #T_STRING
    jmp make_text

; Reader hook after prefix/sign scanning. Exact syntax keeps the old parser.
float_read_number:
    lda rd_flags
    and #2
    bne fp_read_plain
    ldx rd_index
    cpx rd_length
    bcs fp_read_plain
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc fp_read_dot
    cmp rd_base
    bcc fp_read_scan_start
fp_read_dot:
    lda TOKEN_BUFFER,x
    cmp #'.'
    bne fp_read_plain
    lda rd_base
    cmp #10
    bne fp_read_plain
    inx
    cpx rd_length
    bcs fp_read_plain
    lda TOKEN_BUFFER,x
    cmp #'0'
    bcc fp_read_plain
    cmp #'9'+1
    bcs fp_read_plain
fp_read_scan_start:
    lda rd_flags
    and #4
    sta fp_marker
    ldx rd_index
fp_read_scan:
    cpx rd_length
    beq fp_read_scan_done
    lda TOKEN_BUFFER,x
    cmp #'/'
    beq fp_read_slash
    ldy rd_base
    cpy #10
    bne fp_read_scan_next
    cmp #'.'
    beq fp_read_mark
    ora #32
    cmp #'e'
    bne fp_read_scan_next
fp_read_mark:
    inc fp_marker
fp_read_scan_next:
    inx
    bne fp_read_scan
fp_read_scan_done:
    lda fp_marker
    beq fp_read_plain
    lda rd_base
    cmp #10
    bne fp_read_radix
    jsr fp_decimal_text
    lda fp_nonzero_digits
    beq fp_read_zero
    jsr fp_decimal_integer
    bcs fp_read_return
    lda #FP_PARSE
    sta fp_operation
    jsr fp_rom
    jsr fp_result_to_right
    jmp fp_read_return
fp_read_slash:
    lda rd_flags
    and #4
    bne float_read_ratio
fp_read_plain:
    clc
    rts
fp_read_radix:
    lda rd_index
    sta fp_input_index
    lda rd_length
    sta fp_input_end
    jsr fp_radix_integer
    jsr fp_apply_read_sign
    jmp fp_read_return
fp_read_zero:
    lda #0
    ldx #4
fp_read_zero_loop:
    sta fp_right,x
    dex
    bpl fp_read_zero_loop
fp_read_return:
    jsr fp_return_right
    sec
    rts

; Decimal grammar is checked before FIN, which otherwise accepts prefixes.
fp_decimal_text:
    lda #0
    sta fp_digits
    sta fp_decimal_point
    sta fp_text_length
    sta fp_nonzero_digits
    ldx rd_index
    lda rd_negative
    beq fp_decimal_mantissa
    lda #'-'
    jsr fp_text_append
fp_decimal_mantissa:
    cpx rd_length
    beq fp_decimal_end
    lda TOKEN_BUFFER,x
    cmp #'0'
    bcc fp_decimal_non_digit
    cmp #'9'+1
    bcs fp_decimal_non_digit
    cmp #'0'
    beq fp_decimal_zero_digit
    inc fp_nonzero_digits
fp_decimal_zero_digit:
    inc fp_digits
    jsr fp_text_append
    inx
    bne fp_decimal_mantissa
fp_decimal_non_digit:
    cmp #'.'
    bne fp_decimal_exponent
    lda fp_decimal_point
    bne rd_syntax
    inc fp_decimal_point
    lda #'.'
    jsr fp_text_append
    inx
    bne fp_decimal_mantissa
fp_decimal_exponent:
    ora #32
    cmp #'e'
    bne rd_syntax
    lda fp_digits
    beq rd_syntax
    lda #'E'
    jsr fp_text_append
    inx
    cpx rd_length
    bcs rd_syntax
    lda TOKEN_BUFFER,x
    cmp #'+'
    beq fp_decimal_exp_sign
    cmp #'-'
    bne fp_decimal_exp_start
fp_decimal_exp_sign:
    jsr fp_text_append
    inx
fp_decimal_exp_start:
    lda #0
    sta fp_digits
fp_decimal_exp_loop:
    cpx rd_length
    beq fp_decimal_end
    lda TOKEN_BUFFER,x
    cmp #'0'
    bcc rd_syntax
    cmp #'9'+1
    bcs rd_syntax
    inc fp_digits
    jsr fp_text_append
    inx
    bne fp_decimal_exp_loop
fp_decimal_end:
    lda fp_digits
    beq rd_syntax
    ldy fp_text_length
    lda #0
    sta fp_text,y
    rts
fp_text_append:
    ldy fp_text_length
    cpy #254
    bcs rd_overflow
    sta fp_text,y
    inc fp_text_length
    rts

; FIN's iterative decimal multiply can lose a bit even for representable
; 32-bit integers. Integral decimal/exponent forms use the bigint normalizer.
; Strip decimal zeroes first, permitting large cancelling mantissas as well.
fp_decimal_integer:
    lda #0
    sta fp_decimal_count
    sta fp_decimal_fraction
    sta fp_decimal_dot
    sta fp_exponent_value
    sta fp_exponent_value+1
    sta fp_exponent_negative
    ldx #0
    lda fp_text
    cmp #'-'
    bne fp_decimal_integer_scan
    inx
fp_decimal_integer_scan:
    lda fp_text,x
    beq fp_decimal_integer_power
    cmp #'E'
    beq fp_decimal_integer_exponent
    cmp #'.'
    bne fp_decimal_integer_digit
    inc fp_decimal_dot
    inx
    bne fp_decimal_integer_scan
fp_decimal_integer_digit:
    ldy fp_decimal_dot
    beq fp_decimal_integer_significant
    inc fp_decimal_fraction
fp_decimal_integer_significant:
    ldy fp_decimal_count
    bne fp_decimal_integer_store
    cmp #'0'
    beq fp_decimal_integer_next
fp_decimal_integer_store:
    sta TOKEN_BUFFER,y
    inc fp_decimal_count
fp_decimal_integer_next:
    inx
    bne fp_decimal_integer_scan
fp_decimal_integer_exponent:
    inx
    lda fp_text,x
    cmp #'-'
    bne fp_decimal_integer_plus
    inc fp_exponent_negative
    inx
    bne fp_decimal_integer_exp_loop
fp_decimal_integer_plus:
    cmp #'+'
    bne fp_decimal_integer_exp_loop
    inx
fp_decimal_integer_exp_loop:
    lda fp_text,x
    beq fp_decimal_integer_exp_done
    and #15
    sta fp_digit
    asl fp_exponent_value
    rol fp_exponent_value+1
    lda fp_exponent_value
    sta fp_scale_low
    lda fp_exponent_value+1
    sta fp_scale_high
    asl fp_exponent_value
    rol fp_exponent_value+1
    asl fp_exponent_value
    rol fp_exponent_value+1
    clc
    lda fp_exponent_value
    adc fp_scale_low
    sta fp_exponent_value
    lda fp_exponent_value+1
    adc fp_scale_high
    sta fp_exponent_value+1
    clc
    lda fp_exponent_value
    adc fp_digit
    sta fp_exponent_value
    bcc fp_decimal_integer_exp_limit
    inc fp_exponent_value+1
fp_decimal_integer_exp_limit:
    lda fp_exponent_value+1
    cmp #>1000
    bcc fp_decimal_integer_exp_next
    bne fp_decimal_integer_exp_huge
    lda fp_exponent_value
    cmp #<1000
    bcc fp_decimal_integer_exp_next
fp_decimal_integer_exp_huge:
    lda fp_exponent_negative
    beq pm_overflow
    lda #0
    ldx #4
fp_decimal_integer_tiny:
    sta fp_right,x
    dex
    bpl fp_decimal_integer_tiny
    sec
    rts
fp_decimal_integer_exp_next:
    inx
    bne fp_decimal_integer_exp_loop
fp_decimal_integer_exp_done:
    lda fp_exponent_negative
    beq fp_decimal_integer_power
    sec
    lda #0
    sbc fp_exponent_value
    sta fp_exponent_value
    lda #0
    sbc fp_exponent_value+1
    sta fp_exponent_value+1
fp_decimal_integer_power:
    sec
    lda fp_exponent_value
    sbc fp_decimal_fraction
    sta fp_exponent_value
    lda fp_exponent_value+1
    sbc #0
    sta fp_exponent_value+1
fp_decimal_integer_trim:
    ldx fp_decimal_count
    dex
    lda TOKEN_BUFFER,x
    cmp #'0'
    bne fp_decimal_integer_trimmed
    dec fp_decimal_count
    inc fp_exponent_value
    bne fp_decimal_integer_trim
    inc fp_exponent_value+1
    jmp fp_decimal_integer_trim
fp_decimal_integer_trimmed:
    lda fp_exponent_value+1
    bmi fp_decimal_integer_fractional
    bne pm_overflow
    clc
    lda fp_exponent_value
    adc fp_decimal_count
    bcs pm_overflow
    cmp #40
    bcs pm_overflow
    sta fp_input_end
    ldx fp_decimal_count
    lda #'0'
fp_decimal_integer_append:
    cpx fp_input_end
    beq fp_decimal_integer_convert
    sta TOKEN_BUFFER,x
    inx
    bne fp_decimal_integer_append
fp_decimal_integer_convert:
    lda #0
    sta fp_input_index
    jsr fp_big_integer
    clc
    lda fp_right
    adc fp_component_scale
    bcs pm_overflow
    sta fp_right
    jsr fp_apply_read_sign
    sec
    rts
fp_decimal_integer_fractional:
    ; FIN should see the reduced coefficient, rather than overflow on a long
    ; run of decimal zeroes that the exponent subsequently cancels.
    lda #0
    sta fp_text_length
    lda rd_negative
    beq fp_decimal_fractional_unsigned
    lda #'-'
    jsr fp_text_append
fp_decimal_fractional_unsigned:
    ldx #0
fp_decimal_fractional_copy:
    lda TOKEN_BUFFER,x
    jsr fp_text_append
    inx
    cpx fp_decimal_count
    bne fp_decimal_fractional_copy
    lda #'E'
    jsr fp_text_append
    lda #'-'
    jsr fp_text_append
    jsr fp_big_clear
    sec
    lda #0
    sbc fp_exponent_value
    sta fp_big
    lda #0
    sbc fp_exponent_value+1
    sta fp_big+1
    lda #10
    sta fp_output_base
    jsr fp_big_emit
    ldy fp_text_length
    lda #0
    sta fp_text,y
    clc
    rts

; Explicit-inexact radix integers use the same packed arithmetic as operators.
fp_radix_integer:
    lda fp_input_index
    cmp fp_input_end
    beq rd_syntax
    lda #0
    ldx #4
fp_radix_clear:
    sta fp_parse_acc,x
    dex
    bpl fp_radix_clear
fp_radix_loop:
    ldx fp_input_index
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc rd_syntax
    cmp rd_base
    bcs rd_syntax
    sta fp_digit
    lda #0
    sta num+1
    lda rd_base
    sta num
    jsr fp_word_operand
    ldx #4
fp_radix_acc_left:
    lda fp_parse_acc,x
    sta fp_left,x
    dex
    bpl fp_radix_acc_left
    lda #FP_MUL
    sta fp_operation
    jsr fp_rom
    jsr fp_result_to_left
    lda fp_digit
    sta num
    lda #0
    sta num+1
    jsr fp_word_operand
    lda #FP_ADD
    sta fp_operation
    jsr fp_rom
    ldx #4
fp_radix_acc_save:
    lda fp_result,x
    sta fp_parse_acc,x
    dex
    bpl fp_radix_acc_save
    inc fp_input_index
    lda fp_input_index
    cmp fp_input_end
    bne fp_radix_loop
    jmp fp_result_to_right
float_read_ratio:
    ; Re-find slash because the exact-ratio fallback can enter here too.
    lda rd_index
    sta fp_input_index
    tax
fp_ratio_find:
    cpx rd_length
    bcs rd_syntax
    lda TOKEN_BUFFER,x
    cmp #'/'
    beq fp_ratio_found
    inx
    bne fp_ratio_find
fp_ratio_found:
    stx fp_input_end
    stx fp_slash
    jsr fp_big_integer
    lda fp_component_scale
    sta fp_numerator_scale
    ldx #4
fp_ratio_numerator:
    lda fp_right,x
    sta fp_ratio_saved,x
    dex
    bpl fp_ratio_numerator
    lda fp_slash
    clc
    adc #1
    sta fp_input_index
    lda rd_length
    sta fp_input_end
    jsr fp_big_integer
    ldx #4
fp_ratio_left:
    lda fp_ratio_saved,x
    sta fp_left,x
    dex
    bpl fp_ratio_left
    lda #FP_DIV
    sta fp_operation
    jsr fp_rom
    jsr fp_result_to_right
    lda fp_right
    beq fp_ratio_scaled
    sec
    lda fp_numerator_scale
    sbc fp_component_scale
    sta fp_scale_low
    lda #0
    sbc #0
    sta fp_scale_high
    clc
    lda fp_right
    adc fp_scale_low
    sta fp_right
    lda #0
    adc fp_scale_high
    bmi fp_ratio_underflow
    bne pm_overflow
    lda fp_right
    bne fp_ratio_scaled
fp_ratio_underflow:
    lda #0
    ldx #4
fp_ratio_underflow_zero:
    sta fp_right,x
    dex
    bpl fp_ratio_underflow_zero
fp_ratio_scaled:
    jsr fp_apply_read_sign
    jmp fp_read_return
fp_apply_read_sign:
    lda rd_negative
    beq fp_operand_done
    lda fp_right
    beq fp_operand_done
    lda fp_right+1
    eor #128
    sta fp_right+1
    rts

; Binary floats are rational. Remove powers of two from their significand.
fp_numerator:
    lda #0
    beq fp_fraction
fp_denominator:
    lda #1
fp_fraction:
    sta fp_fraction_mode
    jsr pm_next
    jsr fp_operand
    lda fp_right
    cmp #129
    bcc fp_fraction_parts
    jsr fp_integral
    beq fp_fraction_parts
    lda fp_fraction_mode
    beq fp_return_right
    jmp fp_return_one
fp_fraction_parts:
    lda fp_right
    beq fp_fraction_zero
    sec
    sbc #160
    sta fp_binary_scale
    lda fp_right+1
    and #128
    sta fp_sign
    lda fp_right+1
    ora #128
    sta fp_magnitude
    lda fp_right+2
    sta fp_magnitude+1
    lda fp_right+3
    sta fp_magnitude+2
    lda fp_right+4
    sta fp_magnitude+3
fp_fraction_reduce:
    lda fp_magnitude+3
    and #1
    bne fp_fraction_reduced
    lsr fp_magnitude
    ror fp_magnitude+1
    ror fp_magnitude+2
    ror fp_magnitude+3
    inc fp_binary_scale
    bne fp_fraction_reduce
fp_fraction_reduced:
    lda fp_fraction_mode
    bne fp_fraction_denominator
    lda #160
    sta fp_right
fp_fraction_normalize:
    lda fp_magnitude
    bmi fp_fraction_normalized
    asl fp_magnitude+3
    rol fp_magnitude+2
    rol fp_magnitude+1
    rol fp_magnitude
    dec fp_right
    jmp fp_fraction_normalize
fp_fraction_normalized:
    and #127
    ora fp_sign
    sta fp_right+1
    lda fp_magnitude+1
    sta fp_right+2
    lda fp_magnitude+2
    sta fp_right+3
    lda fp_magnitude+3
    sta fp_right+4
    jmp fp_return_right
fp_fraction_denominator:
    sec
    lda #129
    sbc fp_binary_scale
    bcs fp_exact_restriction
    ; Negative scale subtraction naturally wraps only when exponent>255.
    sta fp_right
    lda #0
    ldx #4
fp_fraction_denominator_clear:
    sta fp_right,x
    dex
    bne fp_fraction_denominator_clear
    jmp fp_return_right
fp_fraction_zero:
    lda fp_fraction_mode
    beq fp_return_right
fp_return_one:
    lda #1
    sta num
    lda #0
    sta num+1
    jsr fp_word_operand
    jmp fp_return_right

; Normalize bounded 192-bit integer components before division. In particular
; a dyadic denominator2^159 need never be represented as an overflowing float.
fp_big_integer:
    jsr fp_big_clear
    lda fp_input_index
    cmp fp_input_end
    beq rd_syntax
fp_big_digit:
    ldx fp_input_index
    lda TOKEN_BUFFER,x
    jsr rd_hex_digit
    bcc rd_syntax
    cmp rd_base
    bcs rd_syntax
    sta fp_digit
    ldx #23
fp_big_factor_copy:
    lda fp_big,x
    sta fp_big_factor,x
    lda #0
    sta fp_big,x
    dex
    bpl fp_big_factor_copy
    lda rd_base
    sta fp_big_count
fp_big_multiply:
    ldx #24
    ldy #0
    clc
fp_big_add_factor:
    lda fp_big,y
    adc fp_big_factor,y
    sta fp_big,y
    iny
    dex
    bne fp_big_add_factor
    bcs fp_exact_restriction
    dec fp_big_count
    bne fp_big_multiply
    clc
    lda fp_big
    adc fp_digit
    sta fp_big
    bcc fp_big_digit_done
    ldx #1
fp_big_digit_carry:
    inc fp_big,x
    bne fp_big_digit_done
    inx
    cpx #24
    bcc fp_big_digit_carry
    jmp fp_exact_restriction
fp_big_digit_done:
    inc fp_input_index
    lda fp_input_index
    cmp fp_input_end
    bne fp_big_digit
fp_big_to_float:
    lda #0
    sta fp_component_scale
    jsr fp_big_nonzero
    bne fp_big_normalize_start
    ldx #4
    lda #0
fp_big_zero_float:
    sta fp_right,x
    dex
    bpl fp_big_zero_float
    rts
fp_big_normalize_start:
    lda #192
    sta fp_component_scale
fp_big_normalize:
    lda fp_big+23
    bmi fp_big_normalized
    jsr fp_big_shift_left
    dec fp_component_scale
    jmp fp_big_normalize
fp_big_normalized:
    and #127
    sta fp_right+1
    lda fp_big+22
    sta fp_right+2
    lda fp_big+21
    sta fp_right+3
    lda fp_big+20
    sta fp_right+4
    lda #128
    sta fp_right
    lda fp_big+19
    bpl fp_big_normal_done
    and #127
    ldx #18
fp_big_round_sticky:
    ora fp_big,x
    dex
    bpl fp_big_round_sticky
    cmp #0
    bne fp_big_round_up
    lda fp_right+4
    and #1
    beq fp_big_normal_done
fp_big_round_up:
    inc fp_right+4
    bne fp_big_normal_done
    inc fp_right+3
    bne fp_big_normal_done
    inc fp_right+2
    bne fp_big_normal_done
    inc fp_right+1
    bpl fp_big_normal_done
    lda #0
    sta fp_right+1
    inc fp_right
fp_big_normal_done:
    rts
fp_big_clear:
    lda #0
    ldx #23
fp_big_clear_loop:
    sta fp_big,x
    dex
    bpl fp_big_clear_loop
    rts
fp_big_nonzero:
    lda #0
    ldx #23
fp_big_nonzero_loop:
    ora fp_big,x
    dex
    bpl fp_big_nonzero_loop
    cmp #0
    rts
fp_big_shift_left:
    ldx #0
    ldy #24
    clc
fp_big_left_loop:
    rol fp_big,x
    inx
    dey
    bne fp_big_left_loop
    rts
fp_big_shift_right:
    ldx #23
    ldy #24
    clc
fp_big_right_loop:
    ror fp_big,x
    dex
    dey
    bne fp_big_right_loop
    rts

; Exact dyadic external representation in the requested radix, marked #i.
; Used only when shorter decimal FOUT text cannot preserve the stored bits.
fp_format_ratio:
    lda #0
    sta fp_text_length
    sta fp_denominator_power
    lda #'#'
    jsr fp_text_append
    lda #'i'
    jsr fp_text_append
    lda fp_output_base
    cmp #10
    beq fp_ratio_format_sign
    lda #'#'
    jsr fp_text_append
    lda #'x'
    ldx fp_output_base
    cpx #16
    beq fp_ratio_format_prefix
    lda #'o'
    cpx #8
    beq fp_ratio_format_prefix
    lda #'b'
fp_ratio_format_prefix:
    jsr fp_text_append
fp_ratio_format_sign:
    lda fp_format_value+1
    bpl fp_ratio_format_unsigned
    lda #'-'
    jsr fp_text_append
fp_ratio_format_unsigned:
    jsr fp_big_clear
    lda fp_format_value+4
    sta fp_big
    lda fp_format_value+3
    sta fp_big+1
    lda fp_format_value+2
    sta fp_big+2
    lda fp_format_value+1
    ora #128
    sta fp_big+3
    lda fp_format_value
    beq fp_ratio_format_zero
    cmp #160
    bcc fp_ratio_format_denominator
    sec
    sbc #160
    sta fp_big_count
    beq fp_ratio_format_numerator
fp_ratio_format_integer_shift:
    jsr fp_big_shift_left
    dec fp_big_count
    bne fp_ratio_format_integer_shift
    beq fp_ratio_format_numerator
fp_ratio_format_denominator:
    sec
    lda #160
    sbc fp_format_value
    sta fp_denominator_power
fp_ratio_format_reduce:
    lda fp_big
    and #1
    bne fp_ratio_format_numerator
    jsr fp_big_shift_right
    dec fp_denominator_power
    bne fp_ratio_format_reduce
    beq fp_ratio_format_numerator
fp_ratio_format_zero:
    jsr fp_big_clear
fp_ratio_format_numerator:
    jsr fp_big_emit
    lda #'/'
    jsr fp_text_append
    jsr fp_big_clear
    lda #1
    sta fp_big
    lda fp_denominator_power
    beq fp_ratio_format_emit_denominator
    sta fp_big_count
fp_ratio_format_denominator_shift:
    jsr fp_big_shift_left
    dec fp_big_count
    bne fp_ratio_format_denominator_shift
fp_ratio_format_emit_denominator:
    jsr fp_big_emit
    ldy fp_text_length
    lda #0
    sta fp_text,y
    rts
fp_big_emit:
    lda #0
    sta fp_reverse_count
fp_big_emit_digit:
    lda #0
    sta fp_big_remainder
    ldy #23
fp_big_divide_byte:
    lda fp_big,y
    sta fp_big_byte
    ldx #8
fp_big_divide_bit:
    asl fp_big_byte
    rol fp_big_remainder
    lda fp_big_remainder
    cmp fp_output_base
    bcc fp_big_divide_next
    sbc fp_output_base
    sta fp_big_remainder
    inc fp_big_byte
fp_big_divide_next:
    dex
    bne fp_big_divide_bit
    lda fp_big_byte
    sta fp_big,y
    dey
    bpl fp_big_divide_byte
    lda fp_big_remainder
    cmp #10
    bcc fp_big_digit_decimal
    clc
    adc #'a'-10
    bne fp_big_digit_store
fp_big_digit_decimal:
    clc
    adc #'0'
fp_big_digit_store:
    ldx fp_reverse_count
    sta fp_reverse,x
    inc fp_reverse_count
    jsr fp_big_nonzero
    bne fp_big_emit_digit
    ldx fp_reverse_count
fp_big_emit_reverse:
    dex
    lda fp_reverse,x
    jsr fp_text_append
    cpx #0
    bne fp_big_emit_reverse
    rts

; Integer division uses the represented integers, not a rounded real ratio.
fp_integer_quotient:
    lda #0
    beq fp_integer_divide
fp_integer_remainder:
    lda #1
    bne fp_integer_divide
fp_integer_modulo:
    lda #2
    bne fp_integer_divide
fp_integer_floor_quotient:
    lda #3
fp_integer_divide:
    sta fp_div_mode
    jsr pm_next
    jsr fp_operand
    lda fp_right+1
    and #128
    sta fp_div_sign_n
    jsr fp_big_from_float
    ldx #23
fp_div_save_numerator:
    lda fp_big,x
    sta fp_dividend,x
    dex
    bpl fp_div_save_numerator
    jsr pm_next
    jsr fp_operand
    lda fp_right+1
    and #128
    sta fp_div_sign_d
    jsr fp_big_from_float
    jsr fp_big_nonzero
    beq fp_zero_error
    ldx #23
    lda #0
fp_div_prepare:
    sta fp_div_remainder,x
    lda fp_big,x
    sta fp_big_factor,x
    lda fp_dividend,x
    sta fp_big,x
    lda #0
    dex
    bpl fp_div_prepare
    lda #192
    sta fp_div_count
fp_div_bit:
    jsr fp_big_shift_left
    ldx #0
    ldy #24
fp_div_shift_remainder:
    rol fp_div_remainder,x
    inx
    dey
    bne fp_div_shift_remainder
    ldx #23
fp_div_compare:
    lda fp_div_remainder,x
    cmp fp_big_factor,x
    bcc fp_div_next_bit
    bne fp_div_subtract
    dex
    bpl fp_div_compare
fp_div_subtract:
    ldx #0
    ldy #24
    sec
fp_div_subtract_byte:
    lda fp_div_remainder,x
    sbc fp_big_factor,x
    sta fp_div_remainder,x
    inx
    dey
    bne fp_div_subtract_byte
    lda fp_big
    ora #1
    sta fp_big
fp_div_next_bit:
    dec fp_div_count
    bne fp_div_bit
    lda fp_div_mode
    beq fp_div_choose_quotient
    cmp #3
    beq fp_div_choose_floor
    cmp #2
    beq fp_div_choose_modulo
    lda fp_div_sign_n
    sta fp_div_result_sign
    jmp fp_div_choose_remainder
fp_div_choose_floor:
    jsr fp_div_remainder_nonzero
    beq fp_div_choose_quotient
    lda fp_div_sign_n
    eor fp_div_sign_d
    bpl fp_div_choose_quotient
    ldx #0
fp_div_increment_quotient:
    inc fp_big,x
    bne fp_div_choose_quotient
    inx
    cpx #24
    bcc fp_div_increment_quotient
    jmp pm_overflow
fp_div_choose_quotient:
    lda fp_div_sign_n
    eor fp_div_sign_d
    sta fp_div_result_sign
    jmp fp_div_return
fp_div_choose_modulo:
    lda fp_div_sign_d
    sta fp_div_result_sign
    jsr fp_div_remainder_nonzero
    beq fp_div_choose_remainder
    lda fp_div_sign_n
    eor fp_div_sign_d
    bpl fp_div_choose_remainder
    ldx #0
    ldy #24
    sec
fp_div_modulo_complement:
    lda fp_big_factor,x
    sbc fp_div_remainder,x
    sta fp_big,x
    inx
    dey
    bne fp_div_modulo_complement
    jmp fp_div_return
fp_div_choose_remainder:
    ldx #23
fp_div_copy_remainder:
    lda fp_div_remainder,x
    sta fp_big,x
    dex
    bpl fp_div_copy_remainder
fp_div_return:
    jsr fp_big_to_float
    ; Refuse an integer result that needs more than32 significand bits.
    lda #0
    ldx #19
fp_div_result_exact:
    ora fp_big,x
    dex
    bpl fp_div_result_exact
    cmp #0
    bne fp_exact_restriction
    lda fp_right
    beq fp_return_right
    clc
    adc fp_component_scale
    bcs pm_overflow
    sta fp_right
    lda fp_right+1
    ora fp_div_result_sign
    sta fp_right+1
    jmp fp_return_right
fp_div_remainder_nonzero:
    lda #0
    ldx #23
fp_div_remainder_or:
    ora fp_div_remainder,x
    dex
    bpl fp_div_remainder_or
    cmp #0
    rts
fp_big_from_float:
    jsr fp_integral
    beq pm_type_error
    jsr fp_big_clear
    lda fp_right
    beq fp_big_from_done
    lda fp_right+4
    sta fp_big
    lda fp_right+3
    sta fp_big+1
    lda fp_right+2
    sta fp_big+2
    lda fp_right+1
    ora #128
    sta fp_big+3
    lda fp_right
    cmp #160
    bcc fp_big_from_fraction
    sec
    sbc #160
    sta fp_big_count
    beq fp_big_from_done
fp_big_from_left:
    jsr fp_big_shift_left
    dec fp_big_count
    bne fp_big_from_left
    rts
fp_big_from_fraction:
    sec
    lda #160
    sbc fp_right
    sta fp_big_count
fp_big_from_right:
    jsr fp_big_shift_right
    dec fp_big_count
    bne fp_big_from_right
fp_big_from_done:
    rts

fp_left: .fill 5,0
fp_right: .fill 5,0
fp_result: .fill 5,0
fp_magnitude: .fill 4,0
fp_low_zp: .fill 30,0
fp_text: .fill 256,0
fp_text_length: .byte 0
fp_sign: .byte 0
fp_operation: .byte 0
fp_relation_mode: .byte 0
fp_error: .byte 0
fp_saved_sp: .byte 0
fp_old_error: .word 0
fp_rom_vector: .word 0
fp_fraction_bits: .byte 0
fp_marker: .byte 0
fp_print_index: .byte 0
fp_parse_acc: .fill 5,0
fp_ratio_saved: .fill 5,0
fp_input_index: .byte 0
fp_input_end: .byte 0
fp_digit: .byte 0
fp_slash: .byte 0
fp_digits: .byte 0
fp_decimal_point: .byte 0
fp_nonzero_digits: .byte 0
fp_fraction_mode: .byte 0
fp_binary_scale: .byte 0
fp_component_scale: .byte 0
fp_numerator_scale: .byte 0
fp_scale_low: .byte 0
fp_scale_high: .byte 0
fp_format_value: .fill 5,0
fp_output_base: .byte 10
fp_denominator_power: .byte 0
fp_big: .fill 24,0
fp_big_factor: .fill 24,0
fp_big_count: .byte 0
fp_big_remainder: .byte 0
fp_big_byte: .byte 0
fp_reverse: .fill 192,0
fp_reverse_count: .byte 0
fp_display_only: .byte 0
fp_decimal_count: .byte 0
fp_decimal_fraction: .byte 0
fp_decimal_dot: .byte 0
fp_exponent_value: .word 0
fp_exponent_negative: .byte 0
fp_saved_token: .fill 256,0
fp_human_text: .fill 32,0
fp_human_length: .byte 0
fp_saved_rd_base: .byte 0
fp_saved_rd_negative: .byte 0
fp_dividend: .fill 24,0
fp_div_remainder: .fill 24,0
fp_div_mode: .byte 0
fp_div_sign_n: .byte 0
fp_div_sign_d: .byte 0
fp_div_result_sign: .byte 0
fp_div_count: .byte 0

float_primitive_table:
    .null "+"
    .word fp_add
    .byte 0,255
    .null "-"
    .word fp_subtract
    .byte 1,255
    .null "*"
    .word fp_multiply
    .byte 0,255
    .null "="
    .word fp_equal
    .byte 2,255
    .null "<"
    .word fp_less
    .byte 2,255
    .null ">"
    .word fp_greater
    .byte 2,255
    .null "<="
    .word fp_less_equal
    .byte 2,255
    .null ">="
    .word fp_greater_equal
    .byte 2,255
    .null "number?"
    .word fp_number_p
    .byte 1,1
    .null "complex?"
    .word fp_number_p
    .byte 1,1
    .null "real?"
    .word fp_number_p
    .byte 1,1
    .null "rational?"
    .word fp_number_p
    .byte 1,1
    .null "integer?"
    .word fp_integer_p
    .byte 1,1
    .null "inexact?"
    .word fp_inexact_p
    .byte 1,1
    .null "inexact"
    .word fp_inexact
    .byte 1,1
    .null "exact"
    .word fp_exact
    .byte 1,1
    .null "%float-divide"
    .word fp_divide
    .byte 2,2
    .null "%float-power"
    .word fp_power
    .byte 2,2
    .null "floor"
    .word fp_floor
    .byte 1,1
    .null "abs"
    .word fp_abs
    .byte 1,1
    .null "sqrt"
    .word fp_sqrt
    .byte 1,1
    .null "sin"
    .word fp_sin
    .byte 1,1
    .null "cos"
    .word fp_cos
    .byte 1,1
    .null "tan"
    .word fp_tan
    .byte 1,1
    .null "%float-atan"
    .word fp_atan
    .byte 1,1
    .null "%float-log"
    .word fp_log
    .byte 1,1
    .null "exp"
    .word fp_exp
    .byte 1,1
    .null "number->string"
    .word fp_number_to_string
    .byte 1,2
    .null "%float-numerator"
    .word fp_numerator
    .byte 1,1
    .null "%float-denominator"
    .word fp_denominator
    .byte 1,1
    .null "%float-display-string"
    .word fp_display_to_string
    .byte 1,1
    .null "%float-quotient"
    .word fp_integer_quotient
    .byte 2,2
    .null "%float-remainder"
    .word fp_integer_remainder
    .byte 2,2
    .null "%float-modulo"
    .word fp_integer_modulo
    .byte 2,2
    .null "%float-floor-quotient"
    .word fp_integer_floor_quotient
    .byte 2,2
    .byte 0
