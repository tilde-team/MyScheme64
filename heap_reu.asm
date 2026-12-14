; 32767 virtual 8-byte cells occupy the final 256 KiB of the 16 MiB REU.
; Nonzero even handles map to REU $FC0000 + handle*4; odd values are static.
; Eight direct-mapped 256-byte pages occupy otherwise unused RAM $B800..BFFF.
; Check the last selected page first: adjacent fields usually share a page.
heap_address = $02
HEAP_CACHE_PAGES = 8

heap_init:
    lda #0
    sta heap_slot
    ldx #HEAP_CACHE_PAGES-1
heap_init_page:
    sta heap_valid,x
    sta heap_dirty,x
    dex
    bpl heap_init_page
    rts
heap_read_common:
    stx heap_x
    sty heap_y
    jsr heap_select
    ldy heap_y
    lda (heap_address),y
    sta heap_read_byte
    ldx heap_x
    ldy heap_y
    plp
    lda heap_read_byte
    rts
heap_write_common:
    stx heap_x
    sty heap_y
    jsr heap_select
    ldy heap_y
    lda heap_write_byte
    sta (heap_address),y
    lda heap_request
    and #1
    bne heap_write_static
    lda heap_request
    ora heap_request+1
    beq heap_write_static
    ldx heap_slot
    lda #1
    sta heap_dirty,x
heap_write_static:
    ldx heap_x
    ldy heap_y
    lda heap_write_byte
    plp
    rts
heap_select:
    lda heap_request
    and #1
    bne heap_static
    lda heap_request
    ora heap_request+1
    beq heap_static
    ldx heap_slot
    lda heap_valid,x
    beq heap_index
    lda heap_tag_high,x
    cmp heap_request+1
    bne heap_index
    lda heap_request
    and #$c0
    cmp heap_tag_low,x
    beq heap_hit
heap_index:
    ; Slot = (handle >> 6) & 7, the low bits of the REU page number.
    lda heap_request+1
    lsr a
    lda heap_request
    ror a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    tax
    stx heap_slot
    lda heap_valid,x
    beq heap_miss
    lda heap_tag_high,x
    cmp heap_request+1
    bne heap_miss
    lda heap_request
    and #$c0
    cmp heap_tag_low,x
    beq heap_hit
heap_miss:
    jsr heap_flush_slot
    lda heap_request
    and #$c0
    sta heap_tag_low,x
    lda heap_request+1
    sta heap_tag_high,x
    lda #$91
    jsr heap_dma
    lda #1
    sta heap_valid,x
heap_hit:
    lda heap_request
    and #$3f
    asl a
    asl a
    sta heap_address
    txa
    clc
    adc #>heap_cache
    sta heap_address+1
    rts
heap_static:
    lda heap_request
    sta heap_address
    lda heap_request+1
    sta heap_address+1
    rts
heap_flush:
    ; Public flush writes every dirty line, not only the most recent page.
    txa
    pha
    ldx #HEAP_CACHE_PAGES-1
heap_flush_all:
    jsr heap_flush_slot
    dex
    bpl heap_flush_all
    pla
    tax
    rts
heap_flush_slot:
    lda heap_dirty,x
    beq heap_flush_done
    lda #$90
    jsr heap_dma
    lda #0
    sta heap_dirty,x
heap_flush_done:
    rts
heap_dma:
    sta heap_command
    lda #<heap_cache
    sta $df02
    txa
    clc
    adc #>heap_cache
    sta $df03
    lda #$3f
    sta heap_dma_bank
    lda heap_tag_low,x
    asl a
    sta heap_dma_low
    lda heap_tag_high,x
    rol a
    sta heap_dma_high
    rol heap_dma_bank
    asl heap_dma_low
    rol heap_dma_high
    rol heap_dma_bank
    lda heap_dma_low
    sta $df04
    lda heap_dma_high
    sta $df05
    lda heap_dma_bank
    sta $df06
    lda #0
    sta $df07
    lda #1
    sta $df08
    lda #0
    sta $df09
    sta $df0a
    lda heap_command
    sta $df01
    rts
heap_request: .word 0
heap_tag_low: .fill HEAP_CACHE_PAGES,0
heap_tag_high: .fill HEAP_CACHE_PAGES,0
heap_valid: .fill HEAP_CACHE_PAGES,0
heap_dirty: .fill HEAP_CACHE_PAGES,0
heap_slot: .byte 0
heap_command: .byte 0
heap_x: .byte 0
heap_y: .byte 0
heap_write_byte: .byte 0
heap_read_byte: .byte 0
heap_operand_a: .byte 0
heap_operand_b: .byte 0
heap_cache = $b800
heap_dma_low: .byte 0
heap_dma_high: .byte 0
heap_dma_bank: .byte 0
.include "heap_stubs.inc"
