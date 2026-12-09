; Streaming LZSS bootstrap. Packed bytes live at REU $F50000, expanded
; source at $F00000..$F1FFFF. Already-written REU output supplies a full
; 65535-byte history window; $E000 caches history and $E100 buffers output.
BOOT_WINDOW = $c900
bootstrap_unpack:
    lda #0
    sta bootstrap_source_active
    sta bs_output_index
    sta bs_output_page
    sta bs_output_page+1
    sta bs_packed_position+1
    lda #2
    sta bs_packed_position
    lda #$ff
    sta bs_packed_page
    sta bs_history_cached
    sta bs_history_cached+1
    lda #<PRELUDE_SIZE
    sta bs_remaining
    lda #>PRELUDE_SIZE
    sta bs_remaining+1
    lda #`PRELUDE_SIZE
    sta bs_remaining+2
    jsr bs_huffman.init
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
    sta bs_history_index
    lda bs_output_page
    sbc bs_distance_high
    sta bs_history_page
    lda bs_output_page+1
    sbc #0
    sta bs_history_page+1
    cmp bs_output_page+1
    bne bs_history_old
    lda bs_history_page
    cmp bs_output_page
    bne bs_history_old
    ; Overlapping matches can read the current, not-yet-flushed page.
    ldy bs_history_index
    lda $e100,y
    jmp bs_history_ready
bs_history_old:
    lda bs_history_page+1
    cmp bs_history_cached+1
    bne bs_history_load
    lda bs_history_page
    cmp bs_history_cached
    beq bs_history_read
bs_history_load:
    lda bs_history_page
    sta bs_history_cached
    sta bs_dma_page
    lda bs_history_page+1
    sta bs_history_cached+1
    clc
    adc #BOOT_SOURCE_BANK
    sta bs_dma_bank
    lda #0
    sta bs_dma_length
    lda #1
    sta bs_dma_length+1
    lda #$e0
    sta bs_dma_c64_high
    lda #$91
    jsr bs_dma
bs_history_read:
    ldy bs_history_index
    lda $e000,y
bs_history_ready:
    jsr bs_output
    dec bs_count
    bne bs_match_loop
bs_next_token:
    lda bs_remaining
    ora bs_remaining+1
    ora bs_remaining+2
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
    sta bs_position+2
    lda #$ff
    sta bs_cached_page
    sta bs_cached_page+1
    lda #1
    sta bootstrap_source_active
    rts
bs_input:
    jmp bs_huffman.read_byte
bs_raw_input:
    lda bs_packed_position+1
    cmp bs_packed_page
    beq bs_input_ready
    sta bs_packed_page
    sta bs_dma_page
    lda #BOOT_PACKED_BANK
    sta bs_dma_bank
    lda #0
    sta bs_dma_length
    lda #1
    sta bs_dma_length+1
    lda #>BOOT_WINDOW
    sta bs_dma_c64_high
    lda #$91
    jsr bs_dma
bs_input_ready:
    ldy bs_packed_position
    lda BOOT_WINDOW,y
    sta bs_byte
    inc bs_packed_position
    bne bs_input_done
    inc bs_packed_position+1
bs_input_done:
    lda bs_byte
    rts
bs_output:
    sta bs_byte
    ldy bs_output_index
    lda bs_byte
    sta $e100,y
    lda bs_remaining
    bne bs_remaining_low
    lda bs_remaining+1
    bne bs_remaining_mid
    dec bs_remaining+2
bs_remaining_mid:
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
    bne bs_output_done
    inc bs_output_page+1
bs_output_done:
    rts
bs_store_page:
    lda bs_output_page
    sta bs_dma_page
    lda #$e1
    sta bs_dma_c64_high
    lda bs_output_page+1
    clc
    adc #BOOT_SOURCE_BANK
    sta bs_dma_bank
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
    sta bs_reader_page
    lda bs_position+2
    adc #0
    sta bs_reader_page+1
    cmp bs_cached_page+1
    bne bs_read_page
    lda bs_reader_page
    cmp bs_cached_page
    beq bs_page_ready
bs_read_page:
    lda bs_reader_page
    sta bs_cached_page
    sta bs_dma_page
    lda bs_reader_page+1
    sta bs_cached_page+1
    clc
    adc #BOOT_SOURCE_BANK
    sta bs_dma_bank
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
    bne bs_get_done
    inc bs_position+2
bs_get_done:
    rts
bs_dma:
    sta bs_command
    lda #0
    sta $df02
    lda bs_dma_c64_high
    sta $df03
    lda #0
    sta $df04
    sta $df09
    sta $df0a
    lda bs_dma_bank
    sta $df06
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
bs_output_page: .word 0
bs_count: .byte 0
bs_distance: .byte 0
bs_distance_high: .byte 0
bs_remaining: .byte 0,0,0
bs_dma_length: .word 0
bs_dma_page: .byte 0
bs_dma_bank: .byte 0
bs_dma_c64_high: .byte 0
bs_command: .byte 0
bs_position: .byte 0,0,0
bs_cached_page: .word $ffff
bs_reader_page: .word 0
bs_packed_position: .word 0
bs_packed_page: .byte $ff
bs_index: .byte 0
bs_lookahead: .byte 0
bs_byte: .byte 0
bs_history_index: .byte 0
bs_history_page: .word 0
bs_history_cached: .word $ffff
bs_huffman: .block
huffman_raw = bs_raw_input
.include "huffman.asm"
.bend
