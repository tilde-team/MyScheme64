; Copy both packed assets to the REU, then expand native code over the PRG.
* = $0801
.word loader_basic_end
.word 10
.byte $9e
.text "2064"
.byte 0
loader_basic_end: .word 0
.text "MS2"
* = $0810
loader_start:
    sei
    cld
    lda #$35
    sta $01
    lda #<packed_native
    sta $df02
    lda #>packed_native
    sta $df03
    lda #<PACKED_NATIVE_SIZE
    sta $df07
    lda #>PACKED_NATIVE_SIZE
    sta $df08
    lda #$f6
    jsr loader_stage
    lda #<packed_scheme
    sta $df02
    lda #>packed_scheme
    sta $df03
    lda #<PACKED_SCHEME_SIZE
    sta $df07
    lda #>PACKED_SCHEME_SIZE
    sta $df08
    lda #$f5
    jsr loader_stage
    lda #<relocated_stub
    sta $fb
    lda #>relocated_stub
    sta $fc
    lda #0
    sta $fd
    lda #>native_decoder
    sta $fe
    lda #<(relocated_stub_end-relocated_stub)
    sta loader_copy_left
    lda #>(relocated_stub_end-relocated_stub)
    sta loader_copy_left+1
loader_copy:
    ldy #0
    lda ($fb),y
    sta ($fd),y
    inc $fb
    bne loader_copy_source
    inc $fc
loader_copy_source:
    inc $fd
    bne loader_copy_dest
    inc $fe
loader_copy_dest:
    lda loader_copy_left
    bne loader_copy_count
    dec loader_copy_left+1
loader_copy_count:
    dec loader_copy_left
    lda loader_copy_left
    ora loader_copy_left+1
    bne loader_copy
    jmp native_decoder
loader_stage:
    sta $df06
    lda #0
    sta $df04
    sta $df05
    sta $df09
    sta $df0a
    lda #$90
    sta $df01
    rts
loader_copy_left: .word 0
relocated_stub = *
; Both assets are in REU before relocation, so their former RAM may be reused.
.logical $cd00
native_decoder:
.if ULTIMATE_TURBO_INDEX >= 0
    jsr loader_turbo_request
.endif
    lda #<NATIVE_LOAD
    sta $fb
    lda #>NATIVE_LOAD
    sta $fc
    lda #<NATIVE_SIZE
    sta nd_remaining
    lda #>NATIVE_SIZE
    sta nd_remaining+1
    lda #0
    sta nd_position+1
    lda #2
    sta nd_position
    lda #$ff
    sta nd_cached_page
    jsr native_huffman.init
nd_token:
    jsr nd_input
    bmi nd_match
    clc
    adc #1
    sta nd_count
nd_literal:
    jsr nd_input
    jsr nd_output
    dec nd_count
    bne nd_literal
    jmp nd_next
nd_match:
    and #127
    clc
    adc #3
    sta nd_count
    jsr nd_input
    sta nd_distance
    jsr nd_input
    sta nd_distance+1
    sec
    lda $fb
    sbc nd_distance
    sta $fd
    lda $fc
    sbc nd_distance+1
    sta $fe
nd_match_byte:
    ldy #0
    lda ($fd),y
    jsr nd_output
    inc $fd
    bne nd_match_advance
    inc $fe
nd_match_advance:
    dec nd_count
    bne nd_match_byte
nd_next:
    lda nd_remaining
    ora nd_remaining+1
    bne nd_token
.if ULTIMATE_TURBO_INDEX >= 0
    ; Firmware can reset the clock while a freshly loaded PRG is unpacking.
    jsr loader_turbo_request
.endif
    jmp NATIVE_START
nd_output:
    ldy #0
    sta ($fb),y
    inc $fb
    bne nd_output_count
    inc $fc
nd_output_count:
    lda nd_remaining
    bne nd_output_low
    dec nd_remaining+1
nd_output_low:
    dec nd_remaining
    rts
nd_input:
    jmp native_huffman.read_byte
nd_raw_input:
    lda nd_position+1
    cmp nd_cached_page
    beq nd_input_ready
    sta nd_cached_page
    sta $df05
    lda #0
    sta $df02
    sta $df04
    sta $df07
    sta $df09
    sta $df0a
    lda #$c9
    sta $df03
    lda #$f6
    sta $df06
    lda #1
    sta $df08
    lda #$91
    sta $df01
nd_input_ready:
    ldy nd_position
    lda $c900,y
    sta nd_byte
    inc nd_position
    bne nd_input_done
    inc nd_position+1
nd_input_done:
    lda nd_byte
    rts
nd_position: .word 0
nd_cached_page: .byte 0
nd_count: .byte 0
nd_remaining: .word 0
nd_distance: .word 0
nd_byte: .byte 0
native_huffman: .block
huffman_raw = nd_raw_input
.include "huffman.asm"
.bend
.if ULTIMATE_TURBO_INDEX >= 0
; One executable serves the Ultimate and ordinary C64/VICE. Only exposed
; Ultimate software-control registers are written. A separate $D030 gate
; is used in Turbo Enable Bit mode; its unused high bits are not specified.
; Firmware may briefly ignore requests after reset. Retry at short intervals
; for about 2.7 million CPU cycles at most, then continue at the current speed.
; C=1 means that the request was verified. Clobbers A, X, Y.
loader_turbo_request:
    lda #0
    sta loader_turbo_verified
    sta loader_turbo_retries
    lda $d031
    cmp #$ff
    beq loader_turbo_unavailable
    and #$70
    bne loader_turbo_unavailable
loader_turbo_retry:
    lda $d030
    cmp #$ff
    beq loader_turbo_speed
    and #1
    bne loader_turbo_speed
    lda #1
    sta $d030
loader_turbo_speed:
    lda #ULTIMATE_TURBO_INDEX
    sta $d031
    lda $d031
    cmp #ULTIMATE_TURBO_INDEX
    bne loader_turbo_wait
    lda $d030
    cmp #$ff
    beq loader_turbo_success
    and #1
    beq loader_turbo_wait
loader_turbo_success:
    lda #1
    sta loader_turbo_verified
    sec
    rts
loader_turbo_wait:
    ldy #8
loader_turbo_delay_page:
    ldx #0
loader_turbo_delay:
    dex
    bne loader_turbo_delay
    dey
    bne loader_turbo_delay_page
    dec loader_turbo_retries
    bne loader_turbo_retry
loader_turbo_unavailable:
    clc
    rts
loader_turbo_verified: .byte 0
loader_turbo_retries: .byte 0
.endif
.cerror * > $d000, "Native decoder exceeds its temporary RAM reservation"
.here
relocated_stub_end = *
