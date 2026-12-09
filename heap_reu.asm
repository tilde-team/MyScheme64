; 32767 virtual 8-byte cells occupy the final 256 KiB of the 16 MiB REU.
; Nonzero even handles map to REU $FC0000 + handle*4; odd values are static.
heap_address = $02

heap_init:
    lda #0
    sta heap_valid
    sta heap_dirty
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
    lda #1
    sta heap_dirty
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
    lda heap_valid
    beq heap_miss
    lda heap_tag+1
    cmp heap_request+1
    bne heap_miss
    lda heap_request
    and #$c0
    cmp heap_tag
    beq heap_hit
heap_miss:
    jsr heap_flush
    lda heap_request
    and #$c0
    sta heap_tag
    lda heap_request+1
    sta heap_tag+1
    lda #$91
    jsr heap_dma
    lda #1
    sta heap_valid
heap_hit:
    lda heap_request
    and #$3f
    asl a
    asl a
    sta heap_address
    lda #>heap_cache
    sta heap_address+1
    rts
heap_static:
    lda heap_request
    sta heap_address
    lda heap_request+1
    sta heap_address+1
    rts
heap_flush:
    lda heap_dirty
    beq heap_flush_done
    lda #$90
    jsr heap_dma
    lda #0
    sta heap_dirty
heap_flush_done:
    rts
heap_dma:
    sta heap_command
    lda #<heap_cache
    sta $df02
    lda #>heap_cache
    sta $df03
    lda #$3f
    sta heap_dma_bank
    lda heap_tag
    asl a
    sta heap_dma_low
    lda heap_tag+1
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
heap_tag: .word 0
heap_valid: .byte 0
heap_dirty: .byte 0
heap_command: .byte 0
heap_x: .byte 0
heap_y: .byte 0
heap_write_byte: .byte 0
heap_read_byte: .byte 0
heap_operand_a: .byte 0
heap_operand_b: .byte 0
heap_cache = $c800
heap_dma_low: .byte 0
heap_dma_high: .byte 0
heap_dma_bank: .byte 0
.include "heap_stubs.inc"
