; Datum labels have the scope of one outer datum. Placeholder cells preserve
; identity while a list/vector which refers to itself is being read.
RD_LABEL_TABLE = $cc00
RD_LABEL_STATES = $cd00
RD_LABEL_MAX = 64
rd_labels_reset:
    lda #0
    sta rd_label_count
    sta rd_label_base
    ldx #0
rd_labels_clear:
    sta RD_LABEL_TABLE,x
    inx
    bne rd_labels_clear
    rts
rd_label_find:
    ldy rd_label_base
    tya
    asl a
    asl a
    tax
rd_label_find_loop:
    cpy rd_label_count
    beq rd_label_missing
    lda RD_LABEL_TABLE,x
    cmp rd_label_number
    bne rd_label_find_next
    lda RD_LABEL_TABLE+1,x
    cmp rd_label_number+1
    beq rd_label_found
rd_label_find_next:
    inx
    inx
    inx
    inx
    iny
    bne rd_label_find_loop
rd_label_found:
    sec
    rts
rd_label_missing:
    clc
    rts
rd_label:
    jsr rd_get
    lda #0
    sta rd_length
rd_label_digits:
    jsr rd_peek
    cmp #'0'
    bcc rd_label_end_digits
    cmp #'9'+1
    bcs rd_label_end_digits
    jsr rd_get
    jsr rd_token_add
    jmp rd_label_digits
rd_label_end_digits:
    sta rd_label_kind
    cmp #'='
    beq rd_label_parse_number
    cmp #'#'
    bne rd_syntax
rd_label_parse_number:
    jsr rd_token_finish
    jsr rd_try_number
    bcc rd_syntax
    ldy #2
    #hlda val
    sta rd_label_number
    iny
    #hlda val
    sta rd_label_number+1
    jsr rd_label_find
    lda rd_label_kind
    cmp #'='
    beq rd_label_define
    ; CMP changed carry: re-check the reference explicitly.
    jsr rd_label_find
    bcc rd_syntax
    jsr rd_get
    lda RD_LABEL_TABLE+2,x
    sta val
    lda RD_LABEL_TABLE+3,x
    sta val+1
    rts
rd_label_define:
    jsr rd_label_find
    bcs rd_syntax
    lda rd_label_count
    cmp #RD_LABEL_MAX
    bcs rd_stack_error
    inc rd_label_count
    stx rd_label_slot
    lda rd_label_number
    sta RD_LABEL_TABLE,x
    lda rd_label_number+1
    sta RD_LABEL_TABLE+1,x
    lda #T_UNSPEC
    jsr alloc_cell
    ldx rd_label_slot
    lda val
    sta RD_LABEL_TABLE+2,x
    lda val+1
    sta RD_LABEL_TABLE+3,x
    txa
    pha
    jsr rd_get
    jsr rd_enter
    jsr rd_read
    dec rd_depth
    pla
    tax
    lda RD_LABEL_TABLE+2,x
    sta obj
    lda RD_LABEL_TABLE+3,x
    sta obj+1
    lda val
    cmp obj
    bne rd_label_value
    lda val+1
    cmp obj+1
    beq rd_syntax
rd_label_value:
    ldy #0
    #hlda val
    cmp #T_EOF
    beq rd_syntax
    cmp #T_PAIR
    beq rd_label_copy
    cmp #T_VECTOR
    beq rd_label_copy
    lda val
    sta RD_LABEL_TABLE+2,x
    lda val+1
    sta RD_LABEL_TABLE+3,x
    rts
rd_label_copy:
    ldy #0
rd_label_copy_loop:
    #hlda val
    #hsta obj
    iny
    cpy #8
    bne rd_label_copy_loop
    lda obj
    sta val
    lda obj+1
    sta val+1
    rts

; Datum comments create an isolated label scope, without losing outer labels.
rd_label_comment_begin:
    lda rd_label_base
    ldx rd_label_count
    jsr stack_push
    lda rd_label_count
    sta rd_label_base
    rts
rd_label_comment_end:
    jsr stack_pop
    sta rd_label_base
    stx rd_label_old_count
rd_label_comment_clear:
    lda rd_label_count
    cmp rd_label_old_count
    beq rd_label_comment_done
    dec rd_label_count
    lda rd_label_count
    asl a
    asl a
    tax
    lda #0
    sta RD_LABEL_TABLE,x
    sta RD_LABEL_TABLE+1,x
    sta RD_LABEL_TABLE+2,x
    sta RD_LABEL_TABLE+3,x
    jmp rd_label_comment_clear
rd_label_comment_done:
    rts
rd_label_count: .byte 0
rd_label_base: .byte 0
rd_label_number: .word 0
rd_label_kind: .byte 0
rd_label_slot: .byte 0
rd_label_old_count: .byte 0
