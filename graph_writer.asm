; Complete shared-data writer. Flags and label numbers are direct-indexed by
; heap handle in REU banks FA/FB, leaving CPU RAM for the evaluator.
graph_scan:
    lda #0
    sta graph_identifiers
    sta graph_has_cycle
    sta graph_next
    sta graph_next+1
    lda graph_simple
    bne graph_scan_done
    ; Clear 64 KiB of flag storage using one fixed-source DMA.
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
    lda #$fa
    sta $df06
    lda #$80
    sta $df0a
    lda #$90
    sta $df01
    lda vsp
    sta graph_base
    lda vsp+1
    sta graph_base+1
    lda val
    ldx val+1
    jsr stack_push
graph_scan_loop:
    lda vsp
    cmp graph_base
    bne graph_scan_pop
    lda vsp+1
    cmp graph_base+1
    beq graph_scan_done
graph_scan_pop:
    jsr stack_pop
    sta obj
    stx obj+1
    ora obj+1
    beq graph_finish_node
    jsr graph_type
    bcc graph_scan_loop
    jsr graph_flag_read
    beq graph_first_visit
    and #4
    beq graph_seen_not_active
    lda #1
    sta graph_has_cycle
graph_seen_not_active:
    lda graph_flags
    ora #2
    sta graph_flags
    jsr graph_flag_write
    jmp graph_scan_loop
graph_first_visit:
    lda #5
    sta graph_flags
    jsr graph_flag_write
    ldy #0
    #hlda obj
    cmp #T_STRING
    beq graph_leaf
    lda obj
    ldx obj+1
    jsr stack_push
    lda #0
    ldx #0
    jsr stack_push
    ldy #0
    #hlda obj
    cmp #T_PAIR
    bne graph_scan_first
    ldy #4
    #hlda obj
    pha
    iny
    #hlda obj
    tax
    pla
    jsr stack_push
graph_scan_first:
    ldy #2
    #hlda obj
    pha
    iny
    #hlda obj
    tax
    pla
    jsr stack_push
    jmp graph_scan_loop
graph_finish_node:
    jsr stack_pop
    sta obj
    stx obj+1
    jsr graph_flag_read
graph_leaf:
    lda graph_flags
    and #$fb
    sta graph_flags
    jsr graph_flag_write
    jmp graph_scan_loop
graph_scan_done:
    rts
graph_type:
    ldy #0
    #hlda obj
    cmp #T_IDENTIFIER
    bne graph_type_data
    lda #1
    sta graph_identifiers
    clc
    rts
graph_type_data:
    cmp #T_PAIR
    beq graph_yes
    cmp #T_STRING
    beq graph_yes
    cmp #T_VECTOR
    beq graph_yes
    cmp #T_BYTEVECTOR
    beq graph_yes
    clc
    rts
graph_yes:
    sec
    rts
graph_prefix:
    lda graph_simple
    bne graph_no_prefix
    lda graph_shared
    ora graph_has_cycle
    beq graph_no_prefix
    lda val
    sta obj
    lda val+1
    sta obj+1
    jsr graph_type
    bcc graph_no_prefix
    jsr graph_flag_read
    and #2
    beq graph_no_prefix
    lda graph_flags
    bmi graph_reference
    ora #$80
    sta graph_flags
    jsr graph_flag_write
    lda graph_next
    sta graph_number
    lda graph_next+1
    sta graph_number+1
    inc graph_next
    bne graph_number_ready
    inc graph_next+1
graph_number_ready:
    lda #$90
    jsr graph_label_io
    jsr graph_print_label
    lda #'='
    jsr putchar
graph_no_prefix:
    clc
    rts
graph_reference:
    lda #$91
    jsr graph_label_io
    jsr graph_print_label
    lda #'#'
    jsr putchar
    sec
    rts
graph_print_label:
    lda #'#'
    jsr putchar
    lda graph_number
    sta pr_number
    lda graph_number+1
    sta pr_number+1
    jmp pr_decimal
graph_flag_read:
    lda #$91
    jsr graph_flag_io
    lda graph_flags
    rts
graph_flag_write:
    lda #$90
graph_flag_io:
    sta graph_command
    lda #<graph_flags
    sta $df02
    lda #>graph_flags
    sta $df03
    lda #$fa
    sta $df06
    lda #1
    bne graph_dma_size
graph_label_io:
    sta graph_command
    lda #<graph_number
    sta $df02
    lda #>graph_number
    sta $df03
    lda #$fb
    sta $df06
    lda #2
graph_dma_size:
    sta $df07
    lda obj
    sta $df04
    lda obj+1
    sta $df05
    lda #0
    sta $df08
    sta $df09
    sta $df0a
    lda graph_command
    sta $df01
    rts
graph_write_simple:
    lda #1
    sta graph_simple
    jsr ports_write
    lda #0
    sta graph_simple
    rts
graph_write_shared:
    lda #1
    sta graph_shared
    jsr ports_write
    lda #0
    sta graph_shared
    rts
graph_next: .word 0
graph_number: .word 0
graph_base: .word 0
graph_flags: .byte 0
graph_command: .byte 0
graph_simple: .byte 0
graph_identifiers: .byte 0
graph_has_cycle: .byte 0
graph_shared: .byte 0
