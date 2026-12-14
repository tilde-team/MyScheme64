; Exact bindings for the retained bootstrap root frame. Native-loader
; packed data in REU F60000 is no longer needed when this table is cleared.
; Each ordinary symbol's even handle directly addresses a two-byte binding.
; Positive entries refer to root bindings, which retain their symbol keys.
; Zero entries remain valid when an unbound symbol handle is reclaimed.
bootstrap_index_init:
    lda env
    sta bootstrap_index_root
    lda env+1
    sta bootstrap_index_root+1
    lda #<bootstrap_index_zero
    sta $df02
    lda #>bootstrap_index_zero
    sta $df03
    lda #0
    sta $df04
    sta $df05
    sta $df07
    sta $df08
    sta $df09
    lda #$f6
    sta $df06
    lda #$80
    sta $df0a
    lda #$90
    sta $df01
    rts
; ev4 frame, obj identifier. Carry set only for this complete index.
bootstrap_index_test:
    lda ev4
    cmp bootstrap_index_root
    bne bootstrap_index_no
    lda ev4+1
    cmp bootstrap_index_root+1
    bne bootstrap_index_no
    lda obj
    and #1
    bne bootstrap_index_no
    lda obj
    ora obj+1
    beq bootstrap_index_no
    ldy #0
    #hlda obj
    cmp #T_SYMBOL
    bne bootstrap_index_no
    sec
    rts
bootstrap_index_no:
    clc
    rts
bootstrap_index_lookup:
    jsr bootstrap_index_test
    bcc bootstrap_index_no
    lda #$91
    jsr bootstrap_index_dma
    lda bootstrap_index_word
    sta tmp
    lda bootstrap_index_word+1
    sta tmp+1
    sec
    rts
; env current frame, arg1 freshly installed binding, obj identifier.
bootstrap_index_store:
    lda env
    sta ev4
    lda env+1
    sta ev4+1
    jsr bootstrap_index_test
    bcc bootstrap_index_no
    lda arg1
    sta bootstrap_index_word
    lda arg1+1
    sta bootstrap_index_word+1
    lda #$90
    jmp bootstrap_index_dma
bootstrap_index_dma:
    sta bootstrap_index_command
    lda #<bootstrap_index_word
    sta $df02
    lda #>bootstrap_index_word
    sta $df03
    lda obj
    sta $df04
    lda obj+1
    sta $df05
    lda #$f6
    sta $df06
    lda #2
    sta $df07
    lda #0
    sta $df08
    sta $df09
    sta $df0a
    lda bootstrap_index_command
    sta $df01
    rts
bootstrap_index_root: .word 0
bootstrap_index_zero: .byte 0
bootstrap_index_word: .word 0
bootstrap_index_command: .byte 0
