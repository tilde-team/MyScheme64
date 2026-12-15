; MyScheme64 native procedures. Evaluated argument list in args; result in val.
pm_a = $a0
pm_b = $a2
pm_c = $a4
pm_d = $a6
pm_n = $a8
pm_m = $aa
pm_i = $ac
pm_j = $ae
pm_list = $b0
pm_tail = $b2
pm_root = $b4
pm_tmp = $b6

pm_type_error:
    lda #ERR_TYPE
    jmp sys_error
pm_range_error:
    lda #ERR_RANGE
    jmp sys_error
pm_overflow:
    lda #ERR_OVERFLOW
    jmp sys_error
pm_arity_error:
    lda #ERR_ARITY
    jmp sys_error
pm_unspecified:
    lda #<unspecified_value
    sta val
    lda #>unspecified_value
    sta val+1
    rts
pm_true:
    lda #<true_value
    sta val
    lda #>true_value
    sta val+1
    rts
pm_false:
    lda #<false_value
    sta val
    lda #>false_value
    sta val+1
    rts
pm_bool:
    cmp #0
    beq pm_false
    jmp pm_true
pm_nil_args:
    lda args
    cmp #<nil_value
    bne pm_nil_args_done
    lda args+1
    cmp #>nil_value
pm_nil_args_done:
    rts
pm_obj_nil:
    lda obj
    cmp #<nil_value
    bne pm_obj_nil_done
    lda obj+1
    cmp #>nil_value
pm_obj_nil_done:
    rts
pm_next:
    jsr pm_nil_args
    beq pm_arity_error
    ldy #0
    #hlda args
    cmp #T_PAIR
    bne pm_type_error
    ldy #2
    #hlda args
    sta obj
    iny
    #hlda args
    sta obj+1
    iny
    #hlda args
    tax
    iny
    #hlda args
    sta args+1
    stx args
    rts
pm_get_integer:
    ldy #0
    #hlda obj
    cmp #T_INT
    bne pm_type_error
pm_get_payload:
    ldy #2
    #hlda obj
    sta num
    iny
    #hlda obj
    sta num+1
    rts
pm_require_pair:
    ldy #0
    #hlda obj
    cmp #T_PAIR
    bne pm_type_error
    rts
pm_require_string:
    ldy #0
    #hlda obj
    cmp #T_STRING
    bne pm_type_error
    rts
pm_require_char:
    ldy #0
    #hlda obj
    cmp #T_CHAR
    bne pm_type_error
    rts
pm_word_to_val:
    #hlda obj
    sta val
    iny
    #hlda obj
    sta val+1
    rts
pm_cdr_obj:
    jsr pm_require_pair
    ldy #4
    #hlda obj
    tax
    iny
    #hlda obj
    sta obj+1
    stx obj
    rts
pm_return_n:
    lda pm_n
    sta num
    lda pm_n+1
    sta num+1
    jmp make_integer

prim_add:
    lda #0
    sta pm_n
    sta pm_n+1
pm_add_loop:
    jsr pm_nil_args
    beq pm_return_n
    jsr pm_next
    jsr pm_get_integer
    clc
    lda pm_n
    adc num
    sta pm_n
    lda pm_n+1
    adc num+1
    sta pm_n+1
    bvs pm_overflow
    jmp pm_add_loop
prim_subtract:
    jsr pm_next
    jsr pm_get_integer
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    jsr pm_nil_args
    bne pm_sub_loop
    jsr pm_negate_n
    jmp pm_return_n
pm_sub_loop:
    jsr pm_next
    jsr pm_get_integer
    sec
    lda pm_n
    sbc num
    sta pm_n
    lda pm_n+1
    sbc num+1
    sta pm_n+1
    bvs pm_overflow
    jsr pm_nil_args
    bne pm_sub_loop
    jmp pm_return_n
pm_negate_n:
    lda pm_n+1
    cmp #$80
    bne pm_negate_n_ok
    lda pm_n
    beq pm_overflow
pm_negate_n_ok:
    sec
    lda #0
    sbc pm_n
    sta pm_n
    lda #0
    sbc pm_n+1
    sta pm_n+1
    rts
prim_abs:
    jsr pm_next
    jsr pm_get_integer
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    bpl pm_abs_positive
    jsr pm_negate_n
pm_abs_positive:
    jmp pm_return_n
prim_multiply:
    lda #1
    sta pm_n
    lda #0
    sta pm_n+1
pm_mul_loop:
    jsr pm_nil_args
    beq pm_return_n
    jsr pm_next
    jsr pm_get_integer
    jsr pm_multiply_two
    jmp pm_mul_loop
pm_multiply_two:
    lda pm_n+1
    eor num+1
    and #$80
    sta pm_sign
    jsr pm_abs_operands
    lda pm_n
    sta pm_product_x
    lda pm_n+1
    sta pm_product_x+1
    lda #0
    sta pm_product_x+2
    sta pm_product_x+3
    sta pm_product
    sta pm_product+1
    sta pm_product+2
    sta pm_product+3
    ldx #16
pm_mul_bits:
    lsr num+1
    ror num
    bcc pm_mul_shift
    clc
    lda pm_product
    adc pm_product_x
    sta pm_product
    lda pm_product+1
    adc pm_product_x+1
    sta pm_product+1
    lda pm_product+2
    adc pm_product_x+2
    sta pm_product+2
    lda pm_product+3
    adc pm_product_x+3
    sta pm_product+3
pm_mul_shift:
    asl pm_product_x
    rol pm_product_x+1
    rol pm_product_x+2
    rol pm_product_x+3
    dex
    bne pm_mul_bits
    lda pm_product+2
    ora pm_product+3
    bne pm_overflow
    lda pm_product
    sta pm_n
    lda pm_product+1
    sta pm_n+1
    jmp pm_apply_sign
pm_abs_operands:
    lda pm_n+1
    bpl pm_abs_rhs
    sec
    lda #0
    sbc pm_n
    sta pm_n
    lda #0
    sbc pm_n+1
    sta pm_n+1
pm_abs_rhs:
    lda num+1
    bpl pm_abs_operands_done
    sec
    lda #0
    sbc num
    sta num
    lda #0
    sbc num+1
    sta num+1
pm_abs_operands_done:
    rts
pm_apply_sign:
    lda pm_sign
    bmi pm_apply_negative
    lda pm_n+1
    bmi pm_overflow
    rts
pm_apply_negative:
    lda pm_n+1
    cmp #$80
    bcc pm_apply_negate
    bne pm_overflow
    lda pm_n
    bne pm_overflow
pm_apply_negate:
    sec
    lda #0
    sbc pm_n
    sta pm_n
    lda #0
    sbc pm_n+1
    sta pm_n+1
    rts
prim_quotient:
    lda #0
    beq pm_div_entry
prim_remainder:
    lda #1
    bne pm_div_entry
prim_modulo:
    lda #2
pm_div_entry:
    sta pm_mode
    jsr pm_next
    jsr pm_get_integer
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    sta pm_dividend_sign
    jsr pm_next
    jsr pm_get_integer
    lda num
    ora num+1
    bne pm_div_nonzero
    lda #ERR_DIVZERO
    jmp sys_error
pm_div_nonzero:
    lda num
    sta pm_divisor
    lda num+1
    sta pm_divisor+1
    eor pm_n+1
    and #$80
    sta pm_sign
    jsr pm_abs_operands
    lda #0
    sta pm_m
    sta pm_m+1
    ldx #16
pm_div_bits:
    asl pm_n
    rol pm_n+1
    rol pm_m
    rol pm_m+1
    lda pm_m+1
    cmp num+1
    bcc pm_div_bit_done
    bne pm_div_subtract
    lda pm_m
    cmp num
    bcc pm_div_bit_done
pm_div_subtract:
    sec
    lda pm_m
    sbc num
    sta pm_m
    lda pm_m+1
    sbc num+1
    sta pm_m+1
    inc pm_n
pm_div_bit_done:
    dex
    bne pm_div_bits
    lda pm_mode
    bne pm_div_remainder
    jsr pm_apply_sign
    jmp pm_return_n
pm_div_remainder:
    lda pm_m
    sta pm_n
    lda pm_m+1
    sta pm_n+1
    lda pm_dividend_sign
    and #$80
    sta pm_sign
    jsr pm_apply_sign
    lda pm_mode
    cmp #2
    bne pm_div_return
    lda pm_n
    ora pm_n+1
    beq pm_div_return
    lda pm_n+1
    eor pm_divisor+1
    bpl pm_div_return
    clc
    lda pm_n
    adc pm_divisor
    sta pm_n
    lda pm_n+1
    adc pm_divisor+1
    sta pm_n+1
pm_div_return:
    jmp pm_return_n

; Compare signed pm_n and num. A=0 equal,1 less,2 greater.
pm_compare:
    lda pm_n+1
    eor #$80
    sta pm_compare_high
    lda num+1
    eor #$80
    cmp pm_compare_high
    bcc pm_compare_greater
    bne pm_compare_less
    lda pm_n
    cmp num
    bcc pm_compare_less
    bne pm_compare_greater
    lda #0
    rts
pm_compare_less:
    lda #1
    rts
pm_compare_greater:
    lda #2
    rts
prim_num_equal:
    lda #0
    beq pm_num_relation
prim_less:
    lda #1
    bne pm_num_relation
prim_greater:
    lda #2
    bne pm_num_relation
prim_less_equal:
    lda #3
    bne pm_num_relation
prim_greater_equal:
    lda #4
pm_num_relation:
    sta pm_mode
    lda #T_INT
    sta pm_expected
    jmp pm_relation
prim_char_equal:
    lda #0
    beq pm_char_relation
prim_char_less:
    lda #1
    bne pm_char_relation
prim_char_greater:
    lda #2
    bne pm_char_relation
prim_char_less_equal:
    lda #3
    bne pm_char_relation
prim_char_greater_equal:
    lda #4
pm_char_relation:
    sta pm_mode
    lda #T_CHAR
    sta pm_expected
pm_relation:
    jsr pm_next
    jsr pm_relation_payload
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
pm_relation_loop:
    jsr pm_nil_args
    beq pm_true
    jsr pm_next
    jsr pm_relation_payload
    jsr pm_compare
    ldx pm_mode
    beq pm_relation_eq
    cpx #1
    beq pm_relation_lt
    cpx #2
    beq pm_relation_gt
    cpx #3
    beq pm_relation_le
    cmp #1
    beq pm_false
    jmp pm_relation_next
pm_relation_eq:
    cmp #0
    bne pm_false
    jmp pm_relation_next
pm_relation_lt:
    cmp #1
    bne pm_false
    jmp pm_relation_next
pm_relation_gt:
    cmp #2
    bne pm_false
    jmp pm_relation_next
pm_relation_le:
    cmp #2
    beq pm_false
pm_relation_next:
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    jmp pm_relation_loop
pm_relation_payload:
    ldy #0
    #hlda obj
    cmp pm_expected
    bne pm_type_error
    jmp pm_get_payload

prim_zero:
    jsr pm_next
    jsr pm_get_integer
    lda num
    ora num+1
    beq pm_true
    jmp pm_false
prim_positive:
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bmi pm_false
    ora num
    beq pm_false
    jmp pm_true
prim_negative:
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bmi pm_true
    jmp pm_false
prim_odd:
    jsr pm_next
    jsr pm_get_integer
    lda num
    and #1
    jmp pm_bool
prim_even:
    jsr pm_next
    jsr pm_get_integer
    lda num
    and #1
    eor #1
    jmp pm_bool
prim_min:
    lda #1
    bne pm_minmax
prim_max:
    lda #2
pm_minmax:
    sta pm_mode
    jsr pm_next
    jsr pm_get_integer
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
pm_minmax_loop:
    jsr pm_nil_args
    beq pm_return_n
    jsr pm_next
    jsr pm_get_integer
    jsr pm_compare
    cmp pm_mode
    beq pm_minmax_loop
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    jmp pm_minmax_loop

prim_cons:
    jsr pm_next
    lda obj
    sta arg1
    lda obj+1
    sta arg1+1
    jsr pm_next
    lda obj
    sta arg2
    lda obj+1
    sta arg2+1
    jmp cons
prim_car:
    jsr pm_next
    jsr pm_require_pair
    ldy #2
    jmp pm_word_to_val
prim_cdr:
    jsr pm_next
    jsr pm_require_pair
    ldy #4
    jmp pm_word_to_val
prim_set_car:
    lda #2
    bne pm_set_pair
prim_set_cdr:
    lda #4
pm_set_pair:
    sta pm_field
    jsr pm_next
    jsr pm_require_pair
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    ldy pm_field
    lda obj
    #hsta pm_a
    iny
    lda obj+1
    #hsta pm_a
    jmp pm_unspecified
prim_list:
    lda args
    sta val
    lda args+1
    sta val+1
    rts
prim_not:
    jsr pm_next
    lda obj
    cmp #<false_value
    bne pm_false
    lda obj+1
    cmp #>false_value
    beq pm_true
    jmp pm_false
prim_null:
    jsr pm_next
    jsr pm_obj_nil
    beq pm_true
    jmp pm_false

; Generic predicates obtain expected tag from compact procedure entry points.
prim_number:
prim_integer:
prim_exact:
    lda #T_INT
    bne pm_predicate
prim_boolean:
    lda #T_BOOL
    bne pm_predicate
prim_pair:
    lda #T_PAIR
    bne pm_predicate
prim_symbol:
    lda #T_SYMBOL
    bne pm_predicate
prim_string:
    lda #T_STRING
    bne pm_predicate
prim_char:
    lda #T_CHAR
    bne pm_predicate
prim_eof:
    lda #T_EOF
pm_predicate:
    sta pm_expected
    jsr pm_next
    ldy #0
    #hlda obj
    cmp pm_expected
    beq pm_true
    jmp pm_false
prim_inexact:
    jsr pm_next
    jmp pm_false
prim_procedure:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_PRIM
    beq pm_true
    cmp #T_CLOSURE
    beq pm_true
    cmp #T_CONTINUATION
    beq pm_true
    cmp #T_PARAMETER
    beq pm_true
    jmp pm_false

prim_eq:
    jsr pm_next
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    lda obj
    cmp pm_a
    bne pm_false
    lda obj+1
    cmp pm_a+1
    beq pm_true
    jmp pm_false
prim_eqv:
    jsr pm_next
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    lda obj
    sta pm_b
    lda obj+1
    sta pm_b+1
    jsr pm_eqv_objects
    jmp pm_bool
pm_eqv_objects:
    lda pm_a
    cmp pm_b
    bne pm_eqv_values
    lda pm_a+1
    cmp pm_b+1
    beq pm_equal_yes
pm_eqv_values:
    ldy #0
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_no
    cmp #T_INT
    beq pm_equal_payload
    cmp #T_FLOAT
    beq pm_equal_float
    cmp #T_CHAR
    bne pm_equal_no
pm_equal_payload:
    ldy #2
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_no
    iny
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_no
pm_equal_yes:
    lda #1
    rts
pm_equal_float:
    ldy #2
pm_equal_float_loop:
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_no
    iny
    cpy #7
    bne pm_equal_float_loop
    jmp pm_equal_yes
pm_equal_no:
    lda #0
    rts
prim_equal:
    jsr equal_seen_init
    jsr pm_next
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    lda obj
    sta pm_b
    lda obj+1
    sta pm_b+1
    lda vsp
    sta pm_equal_base
    lda vsp+1
    sta pm_equal_base+1
pm_equal_loop:
    jsr pm_eqv_objects
    bne pm_equal_next
    ldy #0
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_fail
    cmp #T_PAIR
    beq pm_equal_pairs
    cmp #T_VECTOR
    beq pm_equal_vectors
    cmp #T_BYTEVECTOR
    beq pm_equal_vectors
    cmp #T_STRING
    bne pm_equal_fail
    ldy #4
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_fail
    sta pm_count
    lda #0
    sta pm_offset
pm_equal_strings:
    lda pm_offset
    cmp pm_count
    beq pm_equal_next
    lda pm_a
    sta obj
    lda pm_a+1
    sta obj+1
    ldx pm_offset
    jsr text_ref
    sta pm_character
    lda pm_b
    sta obj
    lda pm_b+1
    sta obj+1
    ldx pm_offset
    jsr text_ref
    cmp pm_character
    bne pm_equal_fail
    inc pm_offset
    jmp pm_equal_strings
pm_equal_vectors:
    ldy #4
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_fail
    iny
    #hlda pm_a
    #hcmp pm_b
    bne pm_equal_fail
    ldy #2
    #hlda pm_a
    sta pm_tmp
    iny
    #hlda pm_a
    sta pm_tmp+1
    dey
    #hlda pm_b
    tax
    iny
    #hlda pm_b
    sta pm_b+1
    stx pm_b
    lda pm_tmp
    sta pm_a
    lda pm_tmp+1
    sta pm_a+1
    jmp pm_equal_loop
pm_equal_pairs:
    jsr equal_seen
    bcs pm_equal_next
    ldy #5
    #hlda pm_a
    tax
    dey
    #hlda pm_a
    jsr stack_push
    ldy #5
    #hlda pm_b
    tax
    dey
    #hlda pm_b
    jsr stack_push
    ldy #2
    #hlda pm_a
    sta pm_tmp
    iny
    #hlda pm_a
    sta pm_tmp+1
    dey
    #hlda pm_b
    tax
    iny
    #hlda pm_b
    sta pm_b+1
    stx pm_b
    lda pm_tmp
    sta pm_a
    lda pm_tmp+1
    sta pm_a+1
    jmp pm_equal_loop
pm_equal_next:
    lda vsp
    cmp pm_equal_base
    bne pm_equal_pop
    lda vsp+1
    cmp pm_equal_base+1
    beq pm_true
pm_equal_pop:
    jsr stack_pop
    sta pm_b
    stx pm_b+1
    jsr stack_pop
    sta pm_a
    stx pm_a+1
    jmp pm_equal_loop
pm_equal_fail:
    lda pm_equal_base
    sta vsp
    lda pm_equal_base+1
    sta vsp+1
    jmp pm_false

; Floyd cycle detection; improper and circular lists are false.
prim_list_p:
    jsr pm_next
    lda obj
    sta pm_a
    sta pm_b
    lda obj+1
    sta pm_a+1
    sta pm_b+1
pm_list_p_loop:
    lda pm_b
    sta obj
    lda pm_b+1
    sta obj+1
    jsr pm_obj_nil
    beq pm_true
    ldy #0
    #hlda obj
    cmp #T_PAIR
    bne pm_false
    jsr pm_cdr_obj
    jsr pm_obj_nil
    beq pm_true
    ldy #0
    #hlda obj
    cmp #T_PAIR
    bne pm_false
    jsr pm_cdr_obj
    lda obj
    sta pm_b
    lda obj+1
    sta pm_b+1
    lda pm_a
    sta obj
    lda pm_a+1
    sta obj+1
    jsr pm_cdr_obj
    lda obj
    sta pm_a
    cmp pm_b
    bne pm_list_p_save
    lda obj+1
    cmp pm_b+1
    beq pm_false
pm_list_p_save:
    lda obj+1
    sta pm_a+1
    jmp pm_list_p_loop
prim_length:
    jsr pm_next
    lda #0
    sta pm_n
    sta pm_n+1
pm_length_loop:
    jsr pm_obj_nil
    beq pm_return_n
    jsr pm_cdr_obj
    inc pm_n
    bne pm_length_loop
    inc pm_n+1
    bpl pm_length_loop
    jmp pm_overflow
prim_reverse:
    jsr pm_next
    lda obj
    sta pm_list
    lda obj+1
    sta pm_list+1
    lda #<nil_value
    sta pm_root
    lda #>nil_value
    sta pm_root+1
pm_reverse_loop:
    lda pm_list
    sta obj
    lda pm_list+1
    sta obj+1
    jsr pm_obj_nil
    beq pm_return_root
    jsr pm_require_pair
    ldy #2
    #hlda obj
    sta arg1
    iny
    #hlda obj
    sta arg1+1
    lda pm_root
    sta arg2
    lda pm_root+1
    sta arg2+1
    jsr cons
    lda val
    sta pm_root
    lda val+1
    sta pm_root+1
    jsr pm_cdr_obj
    lda obj
    sta pm_list
    lda obj+1
    sta pm_list+1
    jmp pm_reverse_loop
pm_return_root:
    lda pm_root
    sta val
    lda pm_root+1
    sta val+1
    rts
prim_append:
    lda #<nil_value
    sta pm_root
    sta pm_tail
    lda #>nil_value
    sta pm_root+1
    sta pm_tail+1
    jsr pm_nil_args
    beq pm_return_root
pm_append_arg:
    jsr pm_next
    jsr pm_nil_args
    beq pm_append_final
pm_append_list:
    jsr pm_obj_nil
    beq pm_append_arg
    jsr pm_require_pair
    ldy #2
    #hlda obj
    sta arg1
    iny
    #hlda obj
    sta arg1+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    jsr pm_append_node
    jsr pm_cdr_obj
    jmp pm_append_list
pm_append_final:
    lda pm_root
    cmp #<nil_value
    bne pm_append_attach
    lda pm_root+1
    cmp #>nil_value
    bne pm_append_attach
    lda obj
    sta val
    lda obj+1
    sta val+1
    rts
pm_append_attach:
    ldy #4
    lda obj
    #hsta pm_tail
    iny
    lda obj+1
    #hsta pm_tail
    jmp pm_return_root
pm_append_node:
    lda pm_root
    cmp #<nil_value
    bne pm_append_node_link
    lda pm_root+1
    cmp #>nil_value
    bne pm_append_node_link
    lda val
    sta pm_root
    lda val+1
    sta pm_root+1
    jmp pm_append_node_tail
pm_append_node_link:
    ldy #4
    lda val
    #hsta pm_tail
    iny
    lda val+1
    #hsta pm_tail
pm_append_node_tail:
    lda val
    sta pm_tail
    lda val+1
    sta pm_tail+1
    rts
prim_list_tail:
    lda #0
    beq pm_list_index
prim_list_ref:
    lda #1
pm_list_index:
    sta pm_mode
    jsr pm_next
    lda obj
    sta pm_list
    lda obj+1
    sta pm_list+1
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bmi pm_range_error
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    lda pm_list
    sta obj
    lda pm_list+1
    sta obj+1
pm_list_index_loop:
    lda pm_n
    ora pm_n+1
    beq pm_list_index_done
    jsr pm_cdr_obj
    sec
    lda pm_n
    sbc #1
    sta pm_n
    bcs pm_list_index_loop
    dec pm_n+1
    jmp pm_list_index_loop
pm_list_index_done:
    lda pm_mode
    beq pm_return_obj
    jsr pm_require_pair
    ldy #2
    jmp pm_word_to_val
pm_return_obj:
    lda obj
    sta val
    lda obj+1
    sta val+1
    rts

prim_char_to_integer:
    jsr pm_next
    jsr pm_require_char
    jsr pm_get_payload
    jmp make_integer
prim_integer_to_char:
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    lda num
    jmp make_character
prim_char_upcase:
    lda #0
    beq pm_char_case
prim_char_downcase:
    lda #1
pm_char_case:
    sta pm_mode
    jsr pm_next
    jsr pm_require_char
    ldy #2
    #hlda obj
    ldx pm_mode
    bne pm_char_lower
    cmp #$61
    bcc pm_char_case_done
    cmp #$7b
    bcs pm_char_case_done
    and #$df
    jmp pm_char_case_done
pm_char_lower:
    cmp #$41
    bcc pm_char_case_done
    cmp #$5b
    bcs pm_char_case_done
    ora #$20
pm_char_case_done:
    jmp make_character

prim_string_length:
    jsr pm_next
    jsr pm_require_string
    ldy #4
    #hlda obj
    sta num
    lda #0
    sta num+1
    jmp make_integer
prim_string_ref:
    lda #0
    beq pm_string_index
prim_string_set:
    lda #1
pm_string_index:
    sta pm_mode
    jsr pm_next
    jsr pm_require_string
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    ldy #4
    #hlda obj
    sta pm_count
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    lda num
    cmp pm_count
    bcs pm_range_error
    sta pm_offset
    lda pm_mode
    beq pm_string_index_read
    jsr pm_next
    jsr pm_require_char
    ldy #2
    #hlda obj
    sta pm_character
    lda pm_a
    sta obj
    lda pm_a+1
    sta obj+1
    ldx pm_offset
    lda pm_character
    jsr text_set
    jmp pm_unspecified
pm_string_index_read:
    lda pm_a
    sta obj
    lda pm_a+1
    sta obj+1
    ldx pm_offset
    jsr text_ref
    jmp make_character
prim_make_string:
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    lda num
    sta strlen
    lda #0
    sta pm_character
    jsr pm_nil_args
    beq pm_make_string_fill
    jsr pm_next
    jsr pm_require_char
    ldy #2
    #hlda obj
    sta pm_character
pm_make_string_fill:
    ldx #0
    lda pm_character
pm_make_string_loop:
    cpx strlen
    beq pm_make_buffer_string
    sta TOKEN_BUFFER,x
    inx
    bne pm_make_string_loop
pm_make_buffer_string:
    lda #<TOKEN_BUFFER
    sta strptr
    lda #>TOKEN_BUFFER
    sta strptr+1
    lda #T_STRING
    jmp make_text
prim_string_constructor:
    lda #0
    sta strlen
pm_string_constructor_loop:
    jsr pm_nil_args
    beq pm_make_buffer_string
    jsr pm_next
    jsr pm_require_char
    ldx strlen
    cpx #255
    beq pm_range_error
    ldy #2
    #hlda obj
    sta TOKEN_BUFFER,x
    inc strlen
    jmp pm_string_constructor_loop
prim_string_append:
    lda #0
    sta strlen
pm_string_append_arg:
    jsr pm_nil_args
    beq pm_make_buffer_string
    jsr pm_next
    jsr pm_require_string
    ldy #4
    #hlda obj
    sta pm_count
    lda #0
    sta pm_offset
pm_string_append_copy:
    lda pm_offset
    cmp pm_count
    beq pm_string_append_arg
    ldx strlen
    cpx #255
    beq pm_range_error
    ldx pm_offset
    jsr text_ref
    ldx strlen
    sta TOKEN_BUFFER,x
    inc strlen
    inc pm_offset
    jmp pm_string_append_copy
prim_substring:
    lda #0
    beq pm_copy_string_entry
prim_string_copy:
    lda #1
pm_copy_string_entry:
    sta pm_mode
    jsr pm_next
    jsr pm_require_string
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    ldy #4
    #hlda obj
    sta pm_end
    lda #0
    sta pm_offset
    lda pm_mode
    beq pm_copy_string_start
    jsr pm_nil_args
    beq pm_copy_string_ready
pm_copy_string_start:
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    lda num
    cmp pm_end
    bcc pm_copy_string_start_ok
    bne pm_range_error
pm_copy_string_start_ok:
    sta pm_offset
    jsr pm_nil_args
    beq pm_copy_string_ready
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    lda num
    cmp pm_end
    bcc pm_copy_string_end_ok
    bne pm_range_error
pm_copy_string_end_ok:
    cmp pm_offset
    bcc pm_range_error
    sta pm_end
pm_copy_string_ready:
    lda pm_a
    sta obj
    lda pm_a+1
    sta obj+1
    lda #0
    sta strlen
pm_copy_string_loop:
    lda pm_offset
    cmp pm_end
    beq pm_make_buffer_string
    ldx pm_offset
    jsr text_ref
    ldx strlen
    sta TOKEN_BUFFER,x
    inc strlen
    inc pm_offset
    jmp pm_copy_string_loop
prim_symbol_to_string:
    lda #T_SYMBOL
    bne pm_text_conversion
prim_string_to_symbol:
    lda #T_STRING
pm_text_conversion:
    sta pm_expected
    jsr pm_next
    ldy #0
    #hlda obj
    cmp pm_expected
    bne pm_type_error
    ldy #4
    #hlda obj
    sta strlen
    lda #0
    sta pm_offset
pm_text_conversion_copy:
    lda pm_offset
    cmp strlen
    beq pm_text_conversion_make
    ldx pm_offset
    jsr text_ref
    ldx pm_offset
    sta TOKEN_BUFFER,x
    inc pm_offset
    jmp pm_text_conversion_copy
pm_text_conversion_make:
    lda #<TOKEN_BUFFER
    sta strptr
    lda #>TOKEN_BUFFER
    sta strptr+1
    lda pm_expected
    cmp #T_STRING
    beq pm_text_intern
    lda #T_STRING
    jmp make_text
pm_text_intern:
    jmp intern
prim_string_equal:
    lda #0
    beq pm_string_plain
prim_string_less:
    lda #1
    bne pm_string_plain
prim_string_greater:
    lda #2
    bne pm_string_plain
prim_string_less_equal:
    lda #3
    bne pm_string_plain
prim_string_greater_equal:
    lda #4
pm_string_plain:
    ldx #0
    beq pm_string_relation_entry
prim_string_ci_equal:
    lda #0
    beq pm_string_fold
prim_string_ci_less:
    lda #1
    bne pm_string_fold
prim_string_ci_greater:
    lda #2
    bne pm_string_fold
prim_string_ci_less_equal:
    lda #3
    bne pm_string_fold
prim_string_ci_greater_equal:
    lda #4
pm_string_fold:
    ldx #1
pm_string_relation_entry:
    sta pm_mode
    stx pm_casefold
    jsr pm_next
    jsr pm_require_string
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
pm_string_equal_arg:
    jsr pm_nil_args
    beq pm_true
    jsr pm_next
    jsr pm_require_string
    lda obj
    sta pm_b
    lda obj+1
    sta pm_b+1
    ldy #4
    #hlda pm_a
    sta pm_i
    #hcmp pm_b
    bcc pm_string_min_length
    #hlda pm_b
pm_string_min_length:
    sta pm_count
    lda #0
    sta pm_offset
pm_string_equal_chars:
    lda pm_offset
    cmp pm_count
    beq pm_string_prefix_equal
    lda pm_a
    sta obj
    lda pm_a+1
    sta obj+1
    ldx pm_offset
    jsr text_ref
    jsr pm_fold_character
    sta pm_character
    lda pm_b
    sta obj
    lda pm_b+1
    sta obj+1
    ldx pm_offset
    jsr text_ref
    jsr pm_fold_character
    cmp pm_character
    bcc pm_string_greater_result
    bne pm_string_less_result
    inc pm_offset
    jmp pm_string_equal_chars
pm_string_prefix_equal:
    ldy #4
    #hlda pm_a
    #hcmp pm_b
    bcc pm_string_less_result
    bne pm_string_greater_result
    lda #0
    beq pm_string_test_relation
pm_string_less_result:
    lda #1
    bne pm_string_test_relation
pm_string_greater_result:
    lda #2
pm_string_test_relation:
    ldx pm_mode
    beq pm_string_relation_eq
    cpx #1
    beq pm_string_relation_lt
    cpx #2
    beq pm_string_relation_gt
    cpx #3
    beq pm_string_relation_le
    cmp #1
    beq pm_false
    jmp pm_string_relation_next
pm_string_relation_eq:
    cmp #0
    bne pm_false
    jmp pm_string_relation_next
pm_string_relation_lt:
    cmp #1
    bne pm_false
    jmp pm_string_relation_next
pm_string_relation_gt:
    cmp #2
    bne pm_false
    jmp pm_string_relation_next
pm_string_relation_le:
    cmp #2
    beq pm_false
pm_string_relation_next:
    lda pm_b
    sta pm_a
    lda pm_b+1
    sta pm_a+1
    jmp pm_string_equal_arg
pm_fold_character:
    ldx pm_casefold
    beq pm_fold_done
    cmp #$41
    bcc pm_fold_done
    cmp #$5b
    bcs pm_fold_done
    ora #$20
pm_fold_done:
    rts

; Number conversion implements exact 16-bit integers and radices 2..36.
prim_number_to_string:
    jsr pm_next
    jsr pm_get_integer
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    and #$80
    sta pm_num_negative
    jsr pm_get_radix
    lda pm_n+1
    bpl pm_number_string_magnitude
    sec
    lda #0
    sbc pm_n
    sta pm_n
    lda #0
    sbc pm_n+1
    sta pm_n+1
pm_number_string_magnitude:
    lda #0
    sta pm_count
pm_number_string_digit:
    lda pm_radix
    sta num
    lda #0
    sta num+1
    jsr pm_unsigned_divide
    lda pm_m
    cmp #10
    bcc pm_number_string_decimal
    clc
    adc #87
    jmp pm_number_string_store
pm_number_string_decimal:
    clc
    adc #48
pm_number_string_store:
    ldx pm_count
    sta TOKEN_BUFFER,x
    inc pm_count
    lda pm_n
    ora pm_n+1
    bne pm_number_string_digit
    lda pm_num_negative
    beq pm_number_string_reverse
    ldx pm_count
    lda #45
    sta TOKEN_BUFFER,x
    inc pm_count
pm_number_string_reverse:
    ldy pm_count
    dey
    ldx #0
pm_number_string_swap:
    stx pm_offset
    cpy pm_offset
    bcc pm_number_string_ready
    beq pm_number_string_ready
    lda TOKEN_BUFFER,x
    sta pm_character
    lda TOKEN_BUFFER,y
    sta TOKEN_BUFFER,x
    lda pm_character
    sta TOKEN_BUFFER,y
    inx
    dey
    jmp pm_number_string_swap
pm_number_string_ready:
    lda pm_count
    sta strlen
    jmp pm_make_buffer_string
pm_get_radix:
    lda #10
    sta pm_radix
    jsr pm_nil_args
    beq pm_get_radix_done
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    lda num
    cmp #2
    bcc pm_range_error
    cmp #37
    bcs pm_range_error
    sta pm_radix
pm_get_radix_done:
    rts
pm_unsigned_divide:
    lda #0
    sta pm_m
    sta pm_m+1
    ldx #16
pm_unsigned_divide_bit:
    asl pm_n
    rol pm_n+1
    rol pm_m
    rol pm_m+1
    lda pm_m+1
    cmp num+1
    bcc pm_unsigned_divide_next
    bne pm_unsigned_divide_sub
    lda pm_m
    cmp num
    bcc pm_unsigned_divide_next
pm_unsigned_divide_sub:
    sec
    lda pm_m
    sbc num
    sta pm_m
    lda pm_m+1
    sbc num+1
    sta pm_m+1
    inc pm_n
pm_unsigned_divide_next:
    dex
    bne pm_unsigned_divide_bit
    rts

prim_string_to_number:
    jsr pm_next
    jsr pm_require_string
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    ldy #4
    #hlda obj
    sta pm_count
    jsr pm_get_radix
    lda pm_a
    sta obj
    lda pm_a+1
    sta obj+1
    lda #0
    sta pm_num_negative
    sta pm_offset
    sta pm_n
    sta pm_n+1
    lda pm_count
    beq pm_false
    ldx #0
    jsr text_ref
    cmp #45
    beq pm_string_number_negative
    cmp #43
    bne pm_string_number_digit
    inc pm_offset
    jmp pm_string_number_nonempty
pm_string_number_negative:
    lda #$80
    sta pm_num_negative
    inc pm_offset
pm_string_number_nonempty:
    lda pm_offset
    cmp pm_count
    beq pm_false
pm_string_number_digit:
    ldx pm_offset
    jsr text_ref
    cmp #48
    bcc pm_false
    cmp #58
    bcc pm_string_number_decimal
    ora #$20
    cmp #$61
    bcc pm_false
    cmp #$7b
    bcs pm_false
    sec
    sbc #87
    jmp pm_string_number_value
pm_string_number_decimal:
    sec
    sbc #48
pm_string_number_value:
    cmp pm_radix
    bcs pm_false
    sta pm_digit
    ; Accumulate a negative value so -32768 can be represented exactly.
    lda pm_n
    sta pm_m
    lda pm_n+1
    sta pm_m+1
    lda #0
    sta pm_n
    sta pm_n+1
    ldx pm_radix
pm_string_number_multiply:
    clc
    lda pm_n
    adc pm_m
    sta pm_n
    lda pm_n+1
    adc pm_m+1
    sta pm_n+1
    bvs pm_false
    dex
    bne pm_string_number_multiply
    sec
    lda pm_n
    sbc pm_digit
    sta pm_n
    lda pm_n+1
    sbc #0
    sta pm_n+1
    bvs pm_false
    inc pm_offset
    lda pm_offset
    cmp pm_count
    bcc pm_string_number_digit
    lda pm_num_negative
    bne pm_string_number_return
    lda pm_n+1
    cmp #$80
    bne pm_string_number_positive
    lda pm_n
    beq pm_false
pm_string_number_positive:
    jsr pm_negate_n
pm_string_number_return:
    jmp pm_return_n

prim_write:
    lda #0
    beq pm_output
prim_display:
    lda #1
pm_output:
    sta outmode
    jsr pm_next
    lda obj
    sta val
    lda obj+1
    sta val+1
    jsr pr_write
    jmp pm_unspecified
prim_newline:
    lda #13
    jsr putchar
    jmp pm_unspecified
prim_write_char:
    jsr pm_next
    jsr pm_require_char
    ldy #2
    #hlda obj
    jsr putchar
    jmp pm_unspecified
prim_gc:
    jsr collect_garbage
    lda free_count
    sta num
    lda free_count+1
    sta num+1
    jmp make_integer

.include "heap_stats.asm"

pm_mode: .byte 0
pm_sign: .byte 0
pm_dividend_sign: .byte 0
pm_divisor: .word 0
pm_product: .fill 4,0
pm_product_x: .fill 4,0
pm_compare_high: .byte 0
pm_expected: .byte 0
pm_field: .byte 0
pm_count: .byte 0
pm_offset: .byte 0
pm_end: .byte 0
pm_character: .byte 0
pm_equal_seen_count: .byte 0
pm_equal_base: .word 0
pm_casefold: .byte 0
pm_num_negative: .byte 0
pm_radix: .byte 10
pm_digit: .byte 0

primitive_table:
    ; Records are ASCII name/NUL, native entry, minimum and maximum arity.
    .byte 43,0 ; +
    .word prim_add
    .byte 0,255
    .byte 45,0 ; -
    .word prim_subtract
    .byte 1,255
    .byte 42,0 ; *
    .word prim_multiply
    .byte 0,255
    .byte 113,117,111,116,105,101,110,116,0 ; quotient
    .word prim_quotient
    .byte 2,2
    .byte 116,114,117,110,99,97,116,101,45,113,117,111,116,105,101,110,116,0 ; truncate-quotient
    .word prim_quotient
    .byte 2,2
    .byte 114,101,109,97,105,110,100,101,114,0 ; remainder
    .word prim_remainder
    .byte 2,2
    .byte 116,114,117,110,99,97,116,101,45,114,101,109,97,105,110,100,101,114,0 ; truncate-remainder
    .word prim_remainder
    .byte 2,2
    .byte 109,111,100,117,108,111,0 ; modulo
    .word prim_modulo
    .byte 2,2
    .byte 61,0 ; =
    .word prim_num_equal
    .byte 2,255
    .byte 60,0 ; <
    .word prim_less
    .byte 2,255
    .byte 62,0 ; >
    .word prim_greater
    .byte 2,255
    .byte 60,61,0 ; <=
    .word prim_less_equal
    .byte 2,255
    .byte 62,61,0 ; >=
    .word prim_greater_equal
    .byte 2,255
    .byte 122,101,114,111,63,0 ; zero?
    .word prim_zero
    .byte 1,1
    .byte 112,111,115,105,116,105,118,101,63,0 ; positive?
    .word prim_positive
    .byte 1,1
    .byte 110,101,103,97,116,105,118,101,63,0 ; negative?
    .word prim_negative
    .byte 1,1
    .byte 111,100,100,63,0 ; odd?
    .word prim_odd
    .byte 1,1
    .byte 101,118,101,110,63,0 ; even?
    .word prim_even
    .byte 1,1
    .byte 97,98,115,0 ; abs
    .word prim_abs
    .byte 1,1
    .byte 109,105,110,0 ; min
    .word prim_min
    .byte 1,255
    .byte 109,97,120,0 ; max
    .word prim_max
    .byte 1,255
    .byte 110,117,109,98,101,114,63,0 ; number?
    .word prim_number
    .byte 1,1
    .byte 99,111,109,112,108,101,120,63,0 ; complex?
    .word prim_number
    .byte 1,1
    .byte 114,101,97,108,63,0 ; real?
    .word prim_number
    .byte 1,1
    .byte 114,97,116,105,111,110,97,108,63,0 ; rational?
    .word prim_number
    .byte 1,1
    .byte 105,110,116,101,103,101,114,63,0 ; integer?
    .word prim_integer
    .byte 1,1
    .byte 101,120,97,99,116,45,105,110,116,101,103,101,114,63,0 ; exact-integer?
    .word prim_integer
    .byte 1,1
    .byte 101,120,97,99,116,63,0 ; exact?
    .word prim_exact
    .byte 1,1
    .byte 105,110,101,120,97,99,116,63,0 ; inexact?
    .word prim_inexact
    .byte 1,1
    .byte 99,111,110,115,0 ; cons
    .word prim_cons
    .byte 2,2
    .byte 99,97,114,0 ; car
    .word prim_car
    .byte 1,1
    .byte 99,100,114,0 ; cdr
    .word prim_cdr
    .byte 1,1
    .byte 115,101,116,45,99,97,114,33,0 ; set-car!
    .word prim_set_car
    .byte 2,2
    .byte 115,101,116,45,99,100,114,33,0 ; set-cdr!
    .word prim_set_cdr
    .byte 2,2
    .byte 112,97,105,114,63,0 ; pair?
    .word prim_pair
    .byte 1,1
    .byte 110,117,108,108,63,0 ; null?
    .word prim_null
    .byte 1,1
    .byte 108,105,115,116,0 ; list
    .word prim_list
    .byte 0,255
    .byte 108,105,115,116,63,0 ; list?
    .word prim_list_p
    .byte 1,1
    .byte 108,101,110,103,116,104,0 ; length
    .word prim_length
    .byte 1,1
    .byte 114,101,118,101,114,115,101,0 ; reverse
    .word prim_reverse
    .byte 1,1
    .byte 97,112,112,101,110,100,0 ; append
    .word prim_append
    .byte 0,255
    .byte 108,105,115,116,45,116,97,105,108,0 ; list-tail
    .word prim_list_tail
    .byte 2,2
    .byte 108,105,115,116,45,114,101,102,0 ; list-ref
    .word prim_list_ref
    .byte 2,2
    .byte 110,111,116,0 ; not
    .word prim_not
    .byte 1,1
    .byte 98,111,111,108,101,97,110,63,0 ; boolean?
    .word prim_boolean
    .byte 1,1
    .byte 101,113,63,0 ; eq?
    .word prim_eq
    .byte 2,2
    .byte 101,113,118,63,0 ; eqv?
    .word prim_eqv
    .byte 2,2
    .byte 101,113,117,97,108,63,0 ; equal?
    .word prim_equal
    .byte 2,2
    .byte 115,121,109,98,111,108,63,0 ; symbol?
    .word prim_symbol
    .byte 1,1
    .byte 115,116,114,105,110,103,63,0 ; string?
    .word prim_string
    .byte 1,1
    .byte 99,104,97,114,63,0 ; char?
    .word prim_char
    .byte 1,1
    .byte 112,114,111,99,101,100,117,114,101,63,0 ; procedure?
    .word prim_procedure
    .byte 1,1
    .byte 101,111,102,45,111,98,106,101,99,116,63,0 ; eof-object?
    .word prim_eof
    .byte 1,1
    .byte 99,104,97,114,45,62,105,110,116,101,103,101,114,0 ; char->integer
    .word prim_char_to_integer
    .byte 1,1
    .byte 105,110,116,101,103,101,114,45,62,99,104,97,114,0 ; integer->char
    .word prim_integer_to_char
    .byte 1,1
    .byte 99,104,97,114,61,63,0 ; char=?
    .word prim_char_equal
    .byte 2,255
    .byte 99,104,97,114,60,63,0 ; char<?
    .word prim_char_less
    .byte 2,255
    .byte 99,104,97,114,62,63,0 ; char>?
    .word prim_char_greater
    .byte 2,255
    .byte 99,104,97,114,60,61,63,0 ; char<=?
    .word prim_char_less_equal
    .byte 2,255
    .byte 99,104,97,114,62,61,63,0 ; char>=?
    .word prim_char_greater_equal
    .byte 2,255
    .byte 99,104,97,114,45,117,112,99,97,115,101,0 ; char-upcase
    .word prim_char_upcase
    .byte 1,1
    .byte 99,104,97,114,45,100,111,119,110,99,97,115,101,0 ; char-downcase
    .word prim_char_downcase
    .byte 1,1
    .byte 99,104,97,114,45,102,111,108,100,99,97,115,101,0 ; char-foldcase
    .word prim_char_downcase
    .byte 1,1
    .byte 115,116,114,105,110,103,45,108,101,110,103,116,104,0 ; string-length
    .word prim_string_length
    .byte 1,1
    .byte 115,116,114,105,110,103,45,114,101,102,0 ; string-ref
    .word prim_string_ref
    .byte 2,2
    .byte 115,116,114,105,110,103,45,115,101,116,33,0 ; string-set!
    .word prim_string_set
    .byte 3,3
    .byte 109,97,107,101,45,115,116,114,105,110,103,0 ; make-string
    .word prim_make_string
    .byte 1,2
    .byte 115,116,114,105,110,103,0 ; string
    .word prim_string_constructor
    .byte 0,255
    .byte 115,116,114,105,110,103,45,97,112,112,101,110,100,0 ; string-append
    .word prim_string_append
    .byte 0,255
    .byte 115,117,98,115,116,114,105,110,103,0 ; substring
    .word prim_substring
    .byte 3,3
    .byte 115,116,114,105,110,103,45,99,111,112,121,0 ; string-copy
    .word prim_string_copy
    .byte 1,3
    .byte 115,116,114,105,110,103,61,63,0 ; string=?
    .word prim_string_equal
    .byte 2,255
    .byte 115,121,109,98,111,108,45,62,115,116,114,105,110,103,0 ; symbol->string
    .word prim_symbol_to_string
    .byte 1,1
    .byte 115,116,114,105,110,103,45,62,115,121,109,98,111,108,0 ; string->symbol
    .word prim_string_to_symbol
    .byte 1,1
    .byte 119,114,105,116,101,0 ; write
    .word prim_write
    .byte 1,1
    .byte 100,105,115,112,108,97,121,0 ; display
    .word prim_display
    .byte 1,1
    .byte 110,101,119,108,105,110,101,0 ; newline
    .word prim_newline
    .byte 0,0
    .byte 119,114,105,116,101,45,99,104,97,114,0 ; write-char
    .word prim_write_char
    .byte 1,1
    .byte 103,99,0 ; gc
    .word prim_gc
    .byte 0,0
    .null "heap-total-cells"
    .word prim_heap_total_cells
    .byte 0,0
    .null "heap-free-cells"
    .word prim_heap_free_cells
    .byte 0,0
    .null "heap-used-cells"
    .word prim_heap_used_cells
    .byte 0,0
    .null "gc-count"
    .word prim_gc_count
    .byte 0,0
    .null "%heap-snapshot"
    .word prim_heap_snapshot
    .byte 0,0
    .null "%heap-profile"
    .word prim_heap_profile
    .byte 0,0
    .byte 97,112,112,108,121,0 ; apply
    .word prim_apply
    .byte 2,255
    .byte 101,118,97,108,0 ; eval
    .word prim_eval
    .byte 1,2
    .byte 101,114,114,111,114,0 ; error
    .word prim_error
    .byte 1,255
    .byte 114,101,117,45,98,97,110,107,45,99,111,117,110,116,0 ; reu-bank-count
    .word prim_reu_banks
    .byte 0,0
    .byte 114,101,117,45,117,56,45,114,101,102,0 ; reu-u8-ref
    .word prim_reu_ref
    .byte 2,2
    .byte 114,101,117,45,117,56,45,115,101,116,33,0 ; reu-u8-set!
    .word prim_reu_set
    .byte 3,3
    .byte 115,116,114,105,110,103,60,63,0 ; string<?
    .word prim_string_less
    .byte 2,255
    .byte 115,116,114,105,110,103,62,63,0 ; string>?
    .word prim_string_greater
    .byte 2,255
    .byte 115,116,114,105,110,103,60,61,63,0 ; string<=?
    .word prim_string_less_equal
    .byte 2,255
    .byte 115,116,114,105,110,103,62,61,63,0 ; string>=?
    .word prim_string_greater_equal
    .byte 2,255
    .byte 115,116,114,105,110,103,45,99,105,61,63,0 ; string-ci=?
    .word prim_string_ci_equal
    .byte 2,255
    .byte 115,116,114,105,110,103,45,99,105,60,63,0 ; string-ci<?
    .word prim_string_ci_less
    .byte 2,255
    .byte 115,116,114,105,110,103,45,99,105,62,63,0 ; string-ci>?
    .word prim_string_ci_greater
    .byte 2,255
    .byte 115,116,114,105,110,103,45,99,105,60,61,63,0 ; string-ci<=?
    .word prim_string_ci_less_equal
    .byte 2,255
    .byte 115,116,114,105,110,103,45,99,105,62,61,63,0 ; string-ci>=?
    .word prim_string_ci_greater_equal
    .byte 2,255
    .byte 110,117,109,98,101,114,45,62,115,116,114,105,110,103,0 ; number->string
    .word prim_number_to_string
    .byte 1,2
    .byte 115,116,114,105,110,103,45,62,110,117,109,98,101,114,0 ; string->number
    .word prim_string_to_number
    .byte 1,2
    .byte 0
