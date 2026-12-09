; LZSS decoder: literal 0..127 => n+1 bytes; match 128..255 => n-125
; bytes at a circular distance 1..8192 (two distance bytes).
; History occupies RAM $E000..$FFFF before the Scheme stack is used.
BOOT_WINDOW = $c900
bootstrap_unpack:
    lda #<library_source
    sta strptr
    lda #>library_source
    sta strptr+1
    lda #0
    sta bs_output_index
    sta bs_output_page
    lda #<PRELUDE_SIZE
    sta bs_remaining
    lda #>PRELUDE_SIZE
    sta bs_remaining+1
bs_token:
    jsr bs_input
    bmi bs_match
    clc
    adc #1
    sta bs_count
bs_literal_loop:
    jsr bs_input
    jsr bs_output
    dec bs_count
    bne bs_literal_loop
    jmp bs_next_token
bs_match:
    and #127
    clc
    adc #3
    sta bs_count
    jsr bs_input
    sta bs_distance
    jsr bs_input
    sta bs_distance_high
bs_match_loop:
    sec
    lda bs_output_index
    sbc bs_distance
    sta bs_match_load+1
    lda bs_output_page
    and #31
    sbc bs_distance_high
    and #31
    ora #$e0
    sta bs_match_load+2
bs_match_load:
    lda $e000
    jsr bs_output
    dec bs_count
    bne bs_match_loop
bs_next_token:
    lda bs_remaining
    ora bs_remaining+1
    bne bs_token
    lda bs_output_index
    beq bs_unpack_done
    sta bs_dma_length
    lda #0
    sta bs_dma_length+1
    jsr bs_store_page
bs_unpack_done:
    lda #0
    sta bs_position
    sta bs_position+1
    lda #$ff
    sta bs_cached_page
    lda #1
    sta bootstrap_source_active
    rts
bs_input:
    ldy #0
    lda (strptr),y
    inc strptr
    bne bs_input_done
    inc strptr+1
bs_input_done:
    ora #0
    rts
bs_output:
    sta bs_byte
    lda bs_output_page
    and #31
    ora #$e0
    sta bs_output_store+2
    ldy bs_output_index
    lda bs_byte
bs_output_store:
    sta $e000,y
    lda bs_remaining
    bne bs_remaining_low
    dec bs_remaining+1
bs_remaining_low:
    dec bs_remaining
    inc bs_output_index
    bne bs_output_done
    lda #0
    sta bs_dma_length
    lda #1
    sta bs_dma_length+1
    jsr bs_store_page
    inc bs_output_page
bs_output_done:
    rts
bs_store_page:
    lda bs_output_page
    sta bs_dma_page
    and #31
    ora #$e0
    sta bs_dma_c64_high
    lda #$90
    jmp bs_dma

bootstrap_reader_peek:
    sty bs_lookahead
    txa
    pha
    tya
    pha
    clc
    lda bs_position
    adc bs_lookahead
    sta bs_index
    lda bs_position+1
    adc #0
    cmp bs_cached_page
    beq bs_page_ready
    sta bs_cached_page
    sta bs_dma_page
    lda #0
    sta bs_dma_length
    lda #1
    sta bs_dma_length+1
    lda #$91
    ldx #>BOOT_WINDOW
    stx bs_dma_c64_high
    jsr bs_dma
bs_page_ready:
    ldy bs_index
    lda BOOT_WINDOW,y
    sta bs_byte
    pla
    tay
    pla
    tax
    lda #0
    sta rd_stream_eof
    lda bs_byte
    bne bs_peek_value
    inc rd_stream_eof
    lda bs_byte
bs_peek_value:
    rts
bootstrap_reader_get:
    ldy #0
    jsr bootstrap_reader_peek
    beq bs_get_done
    inc bs_position
    bne bs_get_done
    inc bs_position+1
bs_get_done:
    rts
bs_dma:
    sta bs_command
    lda #<BOOT_WINDOW
    sta $df02
    lda bs_dma_c64_high
    sta $df03
    lda #0
    sta $df04
    sta $df06
    sta $df09
    sta $df0a
    lda bs_dma_page
    sta $df05
    lda bs_dma_length
    sta $df07
    lda bs_dma_length+1
    sta $df08
    lda bs_command
    sta $df01
    rts
bootstrap_source_active: .byte 0
bs_output_index: .byte 0
bs_output_page: .byte 0
bs_count: .byte 0
bs_distance: .byte 0
bs_distance_high: .byte 0
bs_remaining: .word 0
bs_dma_length: .word 0
bs_dma_page: .byte 0
bs_dma_c64_high: .byte 0
bs_command: .byte 0
bs_position: .word 0
bs_cached_page: .byte $ff
bs_index: .byte 0
bs_lookahead: .byte 0
bs_byte: .byte 0
