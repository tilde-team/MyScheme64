; 8192-entry direct-mapped frame-local cache in REU $F90000. A frame cannot
; gain a second binding for an existing identifier; updates preserve the
; binding cell. Clear at every GC before any frame handle can be reused.
lookup_cache_init:
    lda #<lookup_zero
    sta $df02
    lda #>lookup_zero
    sta $df03
    lda #0
    sta $df04
    sta $df05
    sta $df07
    sta $df08
    sta $df09
    lda #$f9
    sta $df06
    lda #$80
    sta $df0a
    lda #$90
    sta $df01
    rts
lookup_cached:
    jsr lookup_address
    lda #$91
    jsr lookup_dma
    lda lookup_buffer
    cmp ev4
    bne lookup_miss
    lda lookup_buffer+1
    cmp ev4+1
    bne lookup_miss
    lda lookup_buffer+2
    cmp obj
    bne lookup_miss
    lda lookup_buffer+3
    cmp obj+1
    bne lookup_miss
    lda lookup_buffer+4
    sta tmp
    lda lookup_buffer+5
    sta tmp+1
    sec
    rts
lookup_miss:
    clc
    rts
lookup_store:
    lda ev4
    sta lookup_buffer
    lda ev4+1
    sta lookup_buffer+1
    lda obj
    sta lookup_buffer+2
    lda obj+1
    sta lookup_buffer+3
    lda tmp
    sta lookup_buffer+4
    lda tmp+1
    sta lookup_buffer+5
    jsr lookup_address
    lda #$90
    jmp lookup_dma
lookup_address:
    ; Use the full reserved 64 KiB, rather than folding every frame and
    ; identifier into just 256 slots. Full tags still validate every hit.
    lda obj+1
    lsr a
    sta lookup_hash+1
    lda obj
    ror a
    eor obj+1
    eor ev4
    sta lookup_hash
    lda lookup_hash+1
    eor ev4+1
    sta lookup_hash+1
    asl lookup_hash
    rol lookup_hash+1
    asl lookup_hash
    rol lookup_hash+1
    asl lookup_hash
    rol lookup_hash+1
    lda lookup_hash
    sta lookup_low
    lda lookup_hash+1
    sta lookup_high
    rts
lookup_dma:
    sta lookup_command
    lda #<lookup_buffer
    sta $df02
    lda #>lookup_buffer
    sta $df03
    lda lookup_low
    sta $df04
    lda lookup_high
    sta $df05
    lda #$f9
    sta $df06
    lda #8
    sta $df07
    lda #0
    sta $df08
    sta $df09
    sta $df0a
    lda lookup_command
    sta $df01
    rts
lookup_zero: .byte 0
lookup_hash: .word 0
lookup_low: .byte 0
lookup_high: .byte 0
lookup_command: .byte 0
lookup_buffer: .fill 8,0
