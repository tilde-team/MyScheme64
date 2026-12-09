; Visited pair combinations for cyclic equality: 16384 open-addressed records
; in REU $F70000. Zero first handle denotes an empty record.
equal_seen_init:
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
    lda #$f7
    sta $df06
    lda #$80
    sta $df0a
    lda #$90
    sta $df01
    rts
equal_seen:
    lda pm_a
    lsr a
    eor pm_b+1
    and #$fc
    sta equal_offset
    lda pm_b
    lsr a
    eor pm_a+1
    sta equal_offset+1
    lda #0
    sta equal_probes
    sta equal_probes+1
equal_probe:
    lda #$91
    jsr equal_dma
    lda equal_buffer
    ora equal_buffer+1
    beq equal_insert
    lda equal_buffer
    cmp pm_a
    bne equal_collision
    lda equal_buffer+1
    cmp pm_a+1
    bne equal_collision
    lda equal_buffer+2
    cmp pm_b
    bne equal_collision
    lda equal_buffer+3
    cmp pm_b+1
    bne equal_collision
    sec
    rts
equal_collision:
    clc
    lda equal_offset
    adc #4
    sta equal_offset
    bcc equal_probe_count
    inc equal_offset+1
equal_probe_count:
    inc equal_probes
    bne equal_probe
    inc equal_probes+1
    lda equal_probes+1
    cmp #$40
    bcc equal_probe
    lda #ERR_HEAP
    jmp sys_error
equal_insert:
    lda pm_a
    sta equal_buffer
    lda pm_a+1
    sta equal_buffer+1
    lda pm_b
    sta equal_buffer+2
    lda pm_b+1
    sta equal_buffer+3
    lda #$90
    jsr equal_dma
    clc
    rts
equal_dma:
    sta equal_command
    lda #<equal_buffer
    sta $df02
    lda #>equal_buffer
    sta $df03
    lda equal_offset
    sta $df04
    lda equal_offset+1
    sta $df05
    lda #$f7
    sta $df06
    lda #4
    sta $df07
    lda #0
    sta $df08
    sta $df09
    sta $df0a
    lda equal_command
    sta $df01
    rts
equal_buffer: .fill 4,0
equal_offset: .word 0
equal_probes: .word 0
equal_command: .byte 0
