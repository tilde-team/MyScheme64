; Scoped Huffman reader. Parent defines huffman_raw (byte source). Input
; begins after its two-byte length header. Tree records occupy C000..C3FF.
; Uses free scratch $F7/$F8; preserves X except for init/tree construction.
init:
    lda #0
    sta bits_left
    sta allocation
    sta allocation+1
    jmp build_tree
read_byte:
    lda #0
    sta $f7
    lda #$c0
    sta $f8
walk:
    jsr read_bit
    lda #0
    rol a
    asl a
    tay
    lda ($f7),y
    sta child
    iny
    lda ($f7),y
    bmi leaf
    ora #$c0
    sta $f8
    lda child
    sta $f7
    jmp walk
leaf:
    lda child
    rts
read_bit:
    lda bits_left
    bne bit_ready
    jsr huffman_raw
    sta bits
    lda #8
    sta bits_left
bit_ready:
    asl bits
    dec bits_left
    rts
build_tree:
    jsr read_bit
    bcc branch
    lda #0
    sta child
    ldx #8
leaf_bits:
    jsr read_bit
    rol child
    dex
    bne leaf_bits
    lda child
    ldx #$80
    rts
branch:
    lda allocation+1
    pha
    lda allocation
    pha
    clc
    adc #4
    sta allocation
    bcc allocated
    inc allocation+1
allocated:
    jsr build_tree
    sta child
    stx child+1
    pla
    sta $f7
    pla
    ora #$c0
    sta $f8
    ldy #0
    lda child
    sta ($f7),y
    iny
    lda child+1
    sta ($f7),y
    lda $f8
    and #3
    pha
    lda $f7
    pha
    jsr build_tree
    sta child
    stx child+1
    pla
    sta $f7
    pla
    ora #$c0
    sta $f8
    ldy #2
    lda child
    sta ($f7),y
    iny
    lda child+1
    sta ($f7),y
    lda $f8
    and #3
    tax
    lda $f7
    rts
bits_left: .byte 0
bits: .byte 0
allocation: .word 0
child: .word 0
