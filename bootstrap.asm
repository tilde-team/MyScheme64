; Install syntax as actual lexical bindings, so imports and shadowing work.
init_core_bindings:
    lda #0
    sta boot_core_phase
    lda #<syntax_dispatch
    sta boot_core_ptr
    lda #>syntax_dispatch
    sta boot_core_ptr+1
boot_core_next:
    lda boot_core_ptr
    sta strptr
    lda boot_core_ptr+1
    sta strptr+1
    ldy #0
    lda (strptr),y
    sta tmp
    iny
    lda (strptr),y
    sta tmp+1
    ora tmp
    beq boot_core_done
    ldy #0
    lda (tmp),y
    sta ev1
    iny
    lda (tmp),y
    sta ev1+1
    ldy #2
    lda (strptr),y
    sta ev2
    iny
    lda (strptr),y
    sta ev2+1
    lda #T_CORE
    jsr alloc_cell
    ldy #2
    lda ev2
    #hsta val
    iny
    lda ev2+1
    #hsta val
    iny
    lda ev1
    #hsta val
    iny
    lda ev1+1
    #hsta val
    lda ev1
    sta obj
    lda ev1+1
    sta obj+1
    jsr bind_define
    clc
    lda boot_core_ptr
    adc #4
    sta boot_core_ptr
    bcc boot_core_next
    inc boot_core_ptr+1
    jmp boot_core_next
boot_core_done:
    lda boot_core_phase
    bne boot_all_core_done
    inc boot_core_phase
    lda #<macro_syntax_dispatch
    sta boot_core_ptr
    lda #>macro_syntax_dispatch
    sta boot_core_ptr+1
    jmp boot_core_next
boot_all_core_done:
    rts
boot_core_ptr: .word 0
boot_core_phase: .byte 0

; obj=identifier,arg1=canonical auxiliary keyword; respect lexical binding.
syntax_aux_match:
    ldy #0
    #hlda obj
    cmp #T_SYMBOL
    beq aux_identifier
    cmp #T_IDENTIFIER
    beq aux_identifier
    lda #0
    cmp #1
    rts
aux_identifier:
    lda obj
    pha
    lda obj+1
    pha
    lda tmp
    pha
    lda tmp+1
    pha
    lda tmp2
    pha
    lda tmp2+1
    pha
    lda ev4
    pha
    lda ev4+1
    pha
    lda ev5
    pha
    lda ev5+1
    pha
    lda #0
    sta aux_result
    jsr find_binding
    bcs aux_restore
    ldy #4
    #hlda tmp
    sta tmp2
    iny
    #hlda tmp
    sta tmp2+1
    ldy #0
    #hlda tmp2
    cmp #T_CORE
    bne aux_restore
    ldy #4
    #hlda tmp2
    cmp arg1
    bne aux_restore
    iny
    #hlda tmp2
    cmp arg1+1
    bne aux_restore
    inc aux_result
aux_restore:
    pla
    sta ev5+1
    pla
    sta ev5
    pla
    sta ev4+1
    pla
    sta ev4
    pla
    sta tmp2+1
    pla
    sta tmp2
    pla
    sta tmp+1
    pla
    sta tmp
    pla
    sta obj+1
    pla
    sta obj
    lda aux_result
    cmp #1
    rts
aux_result: .byte 0
