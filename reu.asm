; 16 MB REU: 512 banks of 32768 bytes, native $DFxx DMA registers.
; The extension uses exact16 bank/offset arguments to address all 24 REU bits.
prim_reu_banks:
    lda #<REU_USER_BANKS
    sta num
    lda #>REU_USER_BANKS
    sta num+1
    jmp make_integer
prim_reu_ref:
    jsr reu_arguments
    lda #$91
    jsr reu_dma
    lda reu_byte
    sta num
    lda #0
    sta num+1
    jmp make_integer
prim_reu_set:
    jsr reu_arguments
    jsr ev_take
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    ldy #0
    #hlda obj
    cmp #T_INT
    bne reu_type_error
    ldy #3
    #hlda obj
    bne reu_range_error
    dey
    #hlda obj
    sta reu_byte
    lda #$90
    jsr reu_dma
    lda #<unspecified_value
    sta val
    lda #>unspecified_value
    sta val+1
    rts
reu_arguments:
    jsr ev_take
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    ldy #0
    #hlda obj
    cmp #T_INT
    bne reu_type_error
    ldy #3
    #hlda obj
    cmp #2
    bcs reu_range_error
    sta reu_bank+1
    dey
    #hlda obj
    sta reu_bank
    lda reu_bank+1
    cmp #>REU_USER_BANKS
    bcc reu_bank_ok
    bne reu_range_error
    lda reu_bank
    cmp #<REU_USER_BANKS
    bcs reu_range_error
reu_bank_ok:
    jsr ev_take
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    ldy #0
    #hlda obj
    cmp #T_INT
    bne reu_type_error
    ldy #2
    #hlda obj
    sta reu_address
    iny
    #hlda obj
    bmi reu_range_error
    sta reu_address+1
    ; Address = bank*32768 + offset; 9 bank bits cover all 16 MiB.
    lda reu_bank+1
    lsr a
    lda reu_bank
    ror a
    sta reu_address+2
    bcc reu_arguments_done
    lda reu_address+1
    ora #$80
    sta reu_address+1
reu_arguments_done:
    rts
reu_type_error:
    lda #ERR_TYPE
    jmp sys_error
reu_range_error:
    lda #ERR_RANGE
    jmp sys_error
reu_dma:
    sta reu_command
    lda #<reu_byte
    sta $df02
    lda #>reu_byte
    sta $df03
    lda reu_address
    sta $df04
    lda reu_address+1
    sta $df05
    lda reu_address+2
    sta $df06
    lda #1
    sta $df07
    lda #0
    sta $df08
    sta $df09
    sta $df0a
    lda reu_command
    sta $df01
    rts
reu_address: .fill 3,0
reu_bank: .word 0
reu_byte: .byte 0
reu_command: .byte 0
