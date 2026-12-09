; MyScheme64: fixed-size objects, interning, and conservative mark/sweep GC.
; All object references are ordinary little-endian 16-bit addresses.

rt_work = $70
rt_scan = $72
rt_candidate = $74
rt_object = $76
rt_name = $78
rt_text_result = $7a
rt_symbol = $7c
rt_tail = $7e
rt_read = $80
rt_index = $82

runtime_init:
    lda #<HEAP_BASE
    sta free_head
    sta rt_work
    lda #>HEAP_BASE
    sta free_head+1
    sta rt_work+1
    lda #<nil_value
    sta intern_head
    lda #>nil_value
    sta intern_head+1
rt_init_loop:
    ldy #0
    lda #0
rt_init_zero:
    sta (rt_work),y
    iny
    cpy #8
    bne rt_init_zero
    clc
    lda rt_work
    adc #8
    sta rt_candidate
    lda rt_work+1
    adc #0
    sta rt_candidate+1
    cmp #>HEAP_END
    bcc rt_init_link
    lda #0
    sta rt_candidate
    sta rt_candidate+1
rt_init_link:
    ldy #2
    lda rt_candidate
    sta (rt_work),y
    iny
    lda rt_candidate+1
    sta (rt_work),y
    lda rt_candidate
    ora rt_candidate+1
    beq rt_init_done
    lda rt_candidate
    sta rt_work
    lda rt_candidate+1
    sta rt_work+1
    jmp rt_init_loop
rt_init_done:
    rts

; A=tag. Return fresh, zeroed cell in val. Preserve p, q, num, text_ptr.
alloc_cell:
    sta rt_alloc_tag
    lda free_head
    ora free_head+1
    bne rt_alloc_have
    jsr collect_garbage
    lda free_head
    ora free_head+1
    bne rt_alloc_have
    lda #ERR_HEAP
    jmp sys_error
rt_alloc_have:
    lda free_head
    sta rt_work
    sta val
    lda free_head+1
    sta rt_work+1
    sta val+1
    ldy #2
    lda (rt_work),y
    sta free_head
    iny
    lda (rt_work),y
    sta free_head+1
    ldy #7
    lda #0
rt_alloc_zero:
    sta (rt_work),y
    dey
    bpl rt_alloc_zero
    lda rt_alloc_tag
    ldy #0
    sta (rt_work),y
    rts

; p=car, q=cdr -> val=pair.
cons:
    lda #T_PAIR
    jsr alloc_cell
    ldy #2
    lda arg1
    sta (val),y
    iny
    lda arg1+1
    sta (val),y
    iny
    lda arg2
    sta (val),y
    iny
    lda arg2+1
    sta (val),y
    rts

; num=signed 16-bit integer -> val.
make_integer:
    lda #T_INT
    jsr alloc_cell
    ldy #2
    lda num
    sta (val),y
    iny
    lda num+1
    sta (val),y
    rts

; A=ASCII character -> val.
make_character:
    sta rt_character
    lda #T_CHAR
    jsr alloc_cell
    ldy #2
    lda rt_character
    sta (val),y
    rts

; A=T_STRING/T_SYMBOL, strptr/strlen -> val; four bytes per T_TEXT cell.
make_text:
    sta rt_text_tag
    lda #<nil_value
    sta rt_text_result
    sta rt_tail
    lda #>nil_value
    sta rt_text_result+1
    sta rt_tail+1
    lda #0
    sta rt_text_offset
rt_text_loop:
    lda rt_text_offset
    cmp strlen
    bcs rt_text_header
    lda #T_TEXT
    jsr alloc_cell
    ldy #2
    lda #<nil_value
    sta (val),y
    iny
    lda #>nil_value
    sta (val),y
    lda rt_text_result
    cmp #<nil_value
    bne rt_text_link
    lda rt_text_result+1
    cmp #>nil_value
    bne rt_text_link
    lda val
    sta rt_text_result
    lda val+1
    sta rt_text_result+1
    jmp rt_text_copy_start
rt_text_link:
    ldy #2
    lda val
    sta (rt_tail),y
    iny
    lda val+1
    sta (rt_tail),y
rt_text_copy_start:
    lda val
    sta rt_tail
    lda val+1
    sta rt_tail+1
    lda #4
    sta rt_text_field
rt_text_copy:
    ldy rt_text_offset
    cpy strlen
    bcs rt_text_header
    lda (strptr),y
    ldy rt_text_field
    sta (val),y
    inc rt_text_offset
    inc rt_text_field
    lda rt_text_field
    cmp #8
    bcc rt_text_copy
    jmp rt_text_loop
rt_text_header:
    lda rt_text_tag
    jsr alloc_cell
    ldy #2
    lda rt_text_result
    sta (val),y
    iny
    lda rt_text_result+1
    sta (val),y
    iny
    lda strlen
    sta (val),y
    rts

; obj=string/symbol, X=valid index -> A. Public ZP preserved.
text_ref:
    stx rt_index
    jsr rt_text_address
    lda (rt_read),y
    rts
text_set:
    sta rt_character
    stx rt_index
    jsr rt_text_address
    lda rt_character
    sta (rt_read),y
    rts
rt_text_address:
    ldy #2
    lda (obj),y
    sta rt_read
    iny
    lda (obj),y
    sta rt_read+1
rt_text_seek:
    lda rt_index
    cmp #4
    bcc rt_text_at
    sec
    sbc #4
    sta rt_index
    ldy #2
    lda (rt_read),y
    tax
    iny
    lda (rt_read),y
    sta rt_read+1
    stx rt_read
    jmp rt_text_seek
rt_text_at:
    clc
    adc #4
    tay
    rts

intern:
    lda intern_head
    sta rt_symbol
    lda intern_head+1
    sta rt_symbol+1
rt_intern_loop:
    lda rt_symbol
    cmp #<nil_value
    bne rt_intern_compare
    lda rt_symbol+1
    cmp #>nil_value
    beq rt_intern_new
rt_intern_compare:
    ldy #4
    lda (rt_symbol),y
    cmp strlen
    bne rt_intern_next
    ldy #2
    lda (rt_symbol),y
    sta rt_name
    iny
    lda (rt_symbol),y
    sta rt_name+1
    lda #0
    sta rt_text_offset
rt_intern_block:
    lda #4
    sta rt_text_field
rt_intern_chars:
    ldy rt_text_offset
    cpy strlen
    beq rt_intern_found
    lda (strptr),y
    ldy rt_text_field
    cmp (rt_name),y
    bne rt_intern_next
    inc rt_text_offset
    inc rt_text_field
    lda rt_text_field
    cmp #8
    bcc rt_intern_chars
    ldy #2
    lda (rt_name),y
    tax
    iny
    lda (rt_name),y
    sta rt_name+1
    stx rt_name
    jmp rt_intern_block
rt_intern_found:
    lda rt_symbol
    sta val
    lda rt_symbol+1
    sta val+1
    rts
rt_intern_next:
    ldy #6
    lda (rt_symbol),y
    tax
    iny
    lda (rt_symbol),y
    sta rt_symbol+1
    stx rt_symbol
    jmp rt_intern_loop
rt_intern_new:
    lda #T_SYMBOL
    jsr make_text
    ldy #6
    lda intern_head
    sta (val),y
    iny
    lda intern_head+1
    sta (val),y
    lda val
    sta intern_head
    lda val+1
    sta intern_head+1
    rts

stack_push:
    pha
    lda vsp+1
    cmp #>STACK_END
    bcc rt_stack_room
    pla
    lda #ERR_STACK
    jmp sys_error
rt_stack_room:
    pla
    ldy #0
    sta (vsp),y
    iny
    txa
    sta (vsp),y
    clc
    lda vsp
    adc #2
    sta vsp
    bcc rt_stack_push_done
    inc vsp+1
rt_stack_push_done:
    rts
stack_pop:
    sec
    lda vsp
    sbc #2
    sta vsp
    bcs rt_stack_pop_read
    dec vsp+1
rt_stack_pop_read:
    ldy #1
    lda (vsp),y
    tax
    dey
    lda (vsp),y
    rts

; Mark only aligned, live heap objects. No Scheme registers are overwritten.
rt_mark_candidate:
    lda rt_candidate
    and #7
    bne rt_mark_return
    lda rt_candidate+1
    cmp #>HEAP_BASE
    bcc rt_mark_return
    cmp #>HEAP_END
    bcs rt_mark_return
    ldy #0
    lda (rt_candidate),y
    beq rt_mark_return
    iny
    lda (rt_candidate),y
    bne rt_mark_return
    lda #1
    sta (rt_candidate),y
    sta rt_changed
rt_mark_return:
    rts

; Conservative roots: public/private ZP, live value stack, hardware stack,
; plus explicit reader/printer root arrays. Trace to a fixed point without a
; mark stack. Object +1 is reserved solely for the mark bit.
rt_mark_range:
    ldy #0
    lda (rt_scan),y
    sta rt_candidate
    iny
    lda (rt_scan),y
    sta rt_candidate+1
    jsr rt_mark_candidate
    inc rt_scan
    bne rt_mark_range_limit
    inc rt_scan+1
rt_mark_range_limit:
    lda rt_scan+1
    cmp rt_limit+1
    bne rt_mark_range
    lda rt_scan
    cmp rt_limit
    bne rt_mark_range
    rts
collect_garbage:
    inc gc_count
    bne rt_gc_count_done
    inc gc_count+1
rt_gc_count_done:
    lda #$20
    sta rt_scan
    lda #0
    sta rt_scan+1
    sta rt_limit+1
    lda #$c0
    sta rt_limit
    jsr rt_mark_range
    lda #0
    sta rt_scan
    sta rt_limit
    lda #1
    sta rt_scan+1
    lda #2
    sta rt_limit+1
    jsr rt_mark_range
    lda #<STACK_BASE
    sta rt_scan
    lda #>STACK_BASE
    sta rt_scan+1
    lda vsp
    sta rt_limit
    lda vsp+1
    sta rt_limit+1
    lda rt_scan
    cmp rt_limit
    bne rt_gc_value_roots
    lda rt_scan+1
    cmp rt_limit+1
    beq rt_gc_reader_roots
rt_gc_value_roots:
    jsr rt_mark_range
rt_gc_reader_roots:
    lda #<reader_roots_begin
    sta rt_scan
    lda #>reader_roots_begin
    sta rt_scan+1
    lda #<reader_roots_end
    sta rt_limit
    lda #>reader_roots_end
    sta rt_limit+1
    jsr rt_mark_range
    lda #<printer_roots_begin
    sta rt_scan
    lda #>printer_roots_begin
    sta rt_scan+1
    lda #<printer_roots_end
    sta rt_limit
    lda #>printer_roots_end
    sta rt_limit+1
    jsr rt_mark_range
    ; The previous top-level result survives allocations while the reader
    ; consumes trailing datum comments, even after val has become EOF.
    lda #<global_roots_begin
    sta rt_scan
    lda #>global_roots_begin
    sta rt_scan+1
    lda #<global_roots_end
    sta rt_limit
    lda #>global_roots_end
    sta rt_limit+1
    jsr rt_mark_range
    lda #<control_roots_begin
    sta rt_scan
    lda #>control_roots_begin
    sta rt_scan+1
    lda #<control_roots_end
    sta rt_limit
    lda #>control_roots_end
    sta rt_limit+1
    jsr rt_mark_range
rt_gc_pass:
    lda #0
    sta rt_changed
    lda rt_direction
    eor #1
    sta rt_direction
    beq rt_gc_start_forward
    lda #<(HEAP_END-8)
    sta rt_object
    lda #>(HEAP_END-8)
    sta rt_object+1
    jmp rt_gc_trace_loop
rt_gc_start_forward:
    lda #<HEAP_BASE
    sta rt_object
    lda #>HEAP_BASE
    sta rt_object+1
rt_gc_trace_loop:
    ldy #1
    lda (rt_object),y
    beq rt_gc_trace_next
    dey
    lda (rt_object),y
    cmp #T_PAIR
    beq rt_gc_trace_two
    cmp #T_ENV
    beq rt_gc_trace_two
    cmp #T_CONTINUATION
    beq rt_gc_trace_three
    cmp #T_VALUES
    beq rt_gc_trace_one
    cmp #T_PARAMETER
    beq rt_gc_trace_two
    cmp #T_ERROR
    beq rt_gc_trace_two
    cmp #T_WINDER
    beq rt_gc_trace_three
    cmp #T_CONTROL
    beq rt_gc_trace_two
    cmp #T_CLOSURE
    beq rt_gc_trace_three
    cmp #T_SYMBOL
    beq rt_gc_trace_symbol
    cmp #T_STRING
    beq rt_gc_trace_one
    cmp #T_TEXT
    beq rt_gc_trace_one
    jmp rt_gc_trace_next
rt_gc_trace_three:
    ldy #6
    jsr rt_gc_trace_field
rt_gc_trace_two:
    ldy #4
    jsr rt_gc_trace_field
rt_gc_trace_one:
    ldy #2
    jsr rt_gc_trace_field
    jmp rt_gc_trace_next
rt_gc_trace_symbol:
    ldy #6
    jsr rt_gc_trace_field
    jmp rt_gc_trace_one
rt_gc_trace_next:
    lda rt_direction
    beq rt_gc_trace_forward
    sec
    lda rt_object
    sbc #8
    sta rt_object
    lda rt_object+1
    sbc #0
    sta rt_object+1
    cmp #>HEAP_BASE
    bcs rt_gc_trace_loop
    jmp rt_gc_trace_finished
rt_gc_trace_forward:
    clc
    lda rt_object
    adc #8
    sta rt_object
    bcc rt_gc_trace_limit
    inc rt_object+1
rt_gc_trace_limit:
    lda rt_object+1
    cmp #>HEAP_END
    bcc rt_gc_trace_loop
rt_gc_trace_finished:
    lda rt_changed
    bne rt_gc_pass
    lda #0
    sta free_head
    sta free_head+1
    sta free_count
    sta free_count+1
    lda #<HEAP_BASE
    sta rt_object
    lda #>HEAP_BASE
    sta rt_object+1
rt_gc_sweep:
    ldy #1
    lda (rt_object),y
    beq rt_gc_reclaim
    lda #0
    sta (rt_object),y
    jmp rt_gc_sweep_next
rt_gc_reclaim:
    ldy #0
    lda #0
    sta (rt_object),y
    ldy #2
    lda free_head
    sta (rt_object),y
    iny
    lda free_head+1
    sta (rt_object),y
    lda rt_object
    sta free_head
    lda rt_object+1
    sta free_head+1
    inc free_count
    bne rt_gc_sweep_next
    inc free_count+1
rt_gc_sweep_next:
    clc
    lda rt_object
    adc #8
    sta rt_object
    bcc rt_gc_sweep_limit
    inc rt_object+1
rt_gc_sweep_limit:
    lda rt_object+1
    cmp #>HEAP_END
    bcc rt_gc_sweep
    rts
rt_gc_trace_field:
    lda (rt_object),y
    sta rt_candidate
    iny
    lda (rt_object),y
    sta rt_candidate+1
    jmp rt_mark_candidate

free_head: .word 0
gc_count: .word 0
free_count: .word 0
rt_alloc_tag: .byte 0
rt_character: .byte 0
rt_changed: .byte 0

rt_limit: .word 0
rt_text_tag: .byte 0
rt_text_offset: .byte 0
rt_text_field: .byte 0

rt_direction: .byte 0
