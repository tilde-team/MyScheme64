; Port-local lexical directives and string continuation lines.
rd_get_fold:
    lda ports_reader_active
    ora ports_reader_active+1
    beq rd_global_fold
    lda ports_reader_active
    sta obj
    lda ports_reader_active+1
    sta obj+1
    ldy #7
    #hlda obj
    and #$80
    rts
rd_global_fold:
    lda rd_fold_case
    rts
rd_set_fold:
    sta rd_fold_value
    lda ports_reader_active
    ora ports_reader_active+1
    beq rd_set_global_fold
    lda ports_reader_active
    sta obj
    lda ports_reader_active+1
    sta obj+1
    ldy #7
    #hlda obj
    and #$7f
    ora rd_fold_value
    #hsta obj
    rts
rd_set_global_fold:
    lda rd_fold_value
    sta rd_fold_case
    rts
rd_directive:
    jsr rd_get
    jsr rd_get
    lda #0
    sta rd_length
rd_directive_token:
    jsr rd_peek
    jsr rd_delimiter
    bcs rd_directive_done
    jsr rd_get
    ora #32
    jsr rd_token_add
    jmp rd_directive_token
rd_directive_done:
    lda #$80
    sta rd_fold_value
    ldx #0
    lda rd_length
    cmp #9
    beq rd_directive_compare
    cmp #12
    bne rd_syntax
    lda TOKEN_BUFFER
    cmp #'n'
    bne rd_syntax
    lda TOKEN_BUFFER+1
    cmp #'o'
    bne rd_syntax
    lda TOKEN_BUFFER+2
    cmp #'-'
    bne rd_syntax
    lda #0
    sta rd_fold_value
    ldx #3
rd_directive_compare:
    ldy #0
rd_directive_loop:
    lda TOKEN_BUFFER,x
    cmp rd_fold_name,y
    bne rd_syntax
    inx
    iny
    cpy #9
    bne rd_directive_loop
    lda rd_fold_value
    jsr rd_set_fold
    jmp rd_skip
rd_string_continue:
    jsr rd_get
    cmp #32
    beq rd_string_continue
    cmp #9
    beq rd_string_continue
    cmp #10
    beq rd_string_indent
    cmp #13
    bne rd_syntax
    jsr rd_peek
    cmp #10
    bne rd_string_indent
    jsr rd_get
rd_string_indent:
    jsr rd_peek
    cmp #32
    beq rd_string_indent_get
    cmp #9
    bne rd_string_loop
rd_string_indent_get:
    jsr rd_get
    jmp rd_string_indent
rd_fold_case: .byte 0
rd_stream_eof: .byte 0
rd_fold_value: .byte 0
rd_fold_name: .text "fold-case"
