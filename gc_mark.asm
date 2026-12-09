; REU-backed GC mark worklist. The 32767-cell heap can enqueue at most
; 32767 two-byte handles. The separate64KiB area $F80000..$F8FFFF therefore
; cannot overflow for a valid heap; no Scheme allocation occurs here.
gc_queue_init:
    lda #0
    sta gc_queue_offset
    sta gc_queue_offset+1
    sta gc_marked_count
    sta gc_marked_count+1
    rts

; Push rt_candidate, preserving rt_object and all public Scheme registers.
gc_queue_push:
    lda gc_queue_offset+1
    cmp #$ff
    bne gc_queue_room
    lda gc_queue_offset
    cmp #$fe
    bne gc_queue_room
    ; This can only occur for corrupt marks/heap metadata.
    lda #ERR_HEAP
    jmp sys_error
gc_queue_room:
    lda rt_candidate
    sta gc_queue_word
    lda rt_candidate+1
    sta gc_queue_word+1
    lda #$90
    jsr gc_queue_dma
    clc
    lda gc_queue_offset
    adc #2
    sta gc_queue_offset
    bcc gc_queue_push_count
    inc gc_queue_offset+1
gc_queue_push_count:
    inc gc_marked_count
    bne gc_queue_push_done
    inc gc_marked_count+1
gc_queue_push_done:
    rts

; Pop -> rt_object, carry clear. Carry set for an empty worklist.
gc_queue_pop:
    lda gc_queue_offset
    ora gc_queue_offset+1
    beq gc_queue_empty
    sec
    lda gc_queue_offset
    sbc #2
    sta gc_queue_offset
    bcs gc_queue_pop_fetch
    dec gc_queue_offset+1
gc_queue_pop_fetch:
    lda #$91
    jsr gc_queue_dma
    lda gc_queue_word
    sta rt_object
    lda gc_queue_word+1
    sta rt_object+1
    clc
    rts
gc_queue_empty:
    sec
    rts

; A=$90 stash/$91 fetch, length2, C64 queue-word <-> REU $F8:offset.
; This transfer leaves the independently cached heap page intact.
gc_queue_dma:
    sta gc_queue_command
    lda #<gc_queue_word
    sta $df02
    lda #>gc_queue_word
    sta $df03
    lda gc_queue_offset
    sta $df04
    lda gc_queue_offset+1
    sta $df05
    lda #$f8
    sta $df06
    lda #2
    sta $df07
    lda #0
    sta $df08
    sta $df09
    sta $df0a
    lda gc_queue_command
    sta $df01
    rts
gc_queue_offset: .word 0
gc_queue_word: .word 0
gc_queue_command: .byte 0
gc_marked_count: .word 0
