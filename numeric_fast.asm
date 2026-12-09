; Numeric predicates and extrema avoid intermediate lists/closures in plotting.
; All comparisons operate directly on the finite packed-real representation.
nf_min:
    lda #2 ; replace the current minimum when left > right
    bne nf_extreme
nf_max:
    lda #1 ; replace the current maximum when left < right
nf_extreme:
    sta nf_replace
    lda #0
    sta nf_inexact
    jsr pm_next
    jsr nf_note_type
    jsr fp_operand
    jsr nf_remember
nf_extreme_loop:
    jsr pm_nil_args
    beq nf_extreme_done
    jsr pm_next
    jsr nf_note_type
    jsr fp_operand
    jsr fp_compare
    cmp nf_replace
    bne nf_extreme_loop
    jsr nf_remember
    jmp nf_extreme_loop
nf_extreme_done:
    lda nf_best
    sta obj
    sta val
    lda nf_best+1
    sta obj+1
    sta val+1
    lda nf_inexact
    beq nf_return
    ldy #0
    #hlda obj
    cmp #T_FLOAT
    beq nf_return
    jsr fp_operand
    jmp fp_return_right
nf_return:
    rts
nf_note_type:
    ldy #0
    #hlda obj
    cmp #T_FLOAT
    bne nf_return
    lda #1
    sta nf_inexact
    rts
nf_remember:
    lda obj
    sta nf_best
    lda obj+1
    sta nf_best+1
    jmp fp_right_to_left

nf_zero:
    jsr pm_next
    jsr fp_operand
    lda fp_right
    beq nf_true
    jmp pm_false
nf_positive:
    jsr pm_next
    jsr fp_operand
    lda fp_right
    beq nf_false
    lda fp_right+1
    bmi nf_false
nf_true:
    jmp pm_true
nf_negative:
    jsr pm_next
    jsr fp_operand
    lda fp_right
    beq nf_false
    lda fp_right+1
    bmi nf_true
nf_false:
    jmp pm_false

nf_best: .word 0
nf_replace: .byte 0
nf_inexact: .byte 0
numeric_fast_primitive_table:
    .null "min"
    .word nf_min
    .byte 1,255
    .null "max"
    .word nf_max
    .byte 1,255
    .null "zero?"
    .word nf_zero
    .byte 1,1
    .null "positive?"
    .word nf_positive
    .byte 1,1
    .null "negative?"
    .word nf_negative
    .byte 1,1
    .byte 0
