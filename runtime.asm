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
    ; Start with no cached page: this routine builds the entire REU heap by
    ; DMA, rather than performing eight virtual writes for every free cell.
    jsr heap_init
    lda #0
    ldx #0
rt_hash_clear:
    sta INTERN_BUCKETS,x
    sta INTERN_BUCKETS+$100,x
    inx
    bne rt_hash_clear
    lda #<nil_value
    sta intern_head
    lda #>nil_value
    sta intern_head+1

    ; All cells have zero tag/data and a little-endian next handle at +2.
    ; Handles advance by two; 32 eight-byte cells therefore fill each page.
    ; C900 is startup scratch, reused later by the bootstrap stream reader.
    lda #0
    tay
rt_init_zero_page:
    sta $c900,y
    iny
    bne rt_init_zero_page
    sta rt_work
    sta rt_candidate+1
    sta $df02
    sta $df04
    sta $df07
    sta $df09
    sta $df0a
    lda #$c9
    sta $df03
    lda #1
    sta $df08
    lda #$fc
    sta rt_work+1
    lda #HEAP_STEP
    sta rt_candidate

rt_init_page:
    ldy #2
rt_init_page_link:
    lda rt_candidate
    sta $c900,y
    iny
    lda rt_candidate+1
    sta $c900,y
    clc
    lda rt_candidate
    adc #HEAP_STEP
    sta rt_candidate
    lda rt_candidate+1
    adc #0
    sta rt_candidate+1
    tya
    clc
    adc #7
    tay
    bcc rt_init_page_link

    ; Handle zero is never a virtual cell. Keep its reserved eight bytes
    ; zero, while the free list begins at handle two in the next cell.
    lda rt_work+1
    cmp #$fc
    bne rt_init_copy_page
    lda rt_work
    bne rt_init_copy_page
    sta $c902
    sta $c903
rt_init_copy_page:
    lda rt_work
    sta $df05
    lda rt_work+1
    sta $df06
    ; AUTOLOAD restores the page buffer address and length after each DMA.
    lda #$b0
    sta $df01
    inc rt_work
    bne rt_init_page
    inc rt_work+1
    bne rt_init_page
    lda #<HEAP_BASE
    sta free_head
    lda #>HEAP_BASE
    sta free_head+1
    lda #<HEAP_CELLS
    sta free_count
    lda #>HEAP_CELLS
    sta free_count+1
    lda #0
    sta gc_count
    sta gc_count+1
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
    #hlda rt_work
    sta free_head
    iny
    #hlda rt_work
    sta free_head+1
    lda free_count
    bne rt_alloc_count_low
    dec free_count+1
rt_alloc_count_low:
    dec free_count
    ldy #7
    lda #0
rt_alloc_zero:
    #hsta rt_work
    dey
    bpl rt_alloc_zero
    lda rt_alloc_tag
    ldy #0
    #hsta rt_work
    rts

; p=car, q=cdr -> val=pair.
cons:
    lda #T_PAIR
    jsr alloc_cell
    ldy #2
    lda arg1
    #hsta val
    iny
    lda arg1+1
    #hsta val
    iny
    lda arg2
    #hsta val
    iny
    lda arg2+1
    #hsta val
    rts

; num=signed 16-bit integer -> val.
make_integer:
    lda #T_INT
    jsr alloc_cell
    ldy #2
    lda num
    #hsta val
    iny
    lda num+1
    #hsta val
    rts

; A=ASCII character -> val.
make_character:
    sta rt_character
    lda #T_CHAR
    jsr alloc_cell
    ldy #2
    lda rt_character
    #hsta val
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
    #hsta val
    iny
    lda #>nil_value
    #hsta val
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
    #hsta rt_tail
    iny
    lda val+1
    #hsta rt_tail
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
    #hsta val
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
    #hsta val
    iny
    lda rt_text_result+1
    #hsta val
    iny
    lda strlen
    #hsta val
    rts

; obj=string/symbol, X=valid index -> A. Public ZP preserved.
text_ref:
    stx rt_index
    jsr rt_text_address
    #hlda rt_read
    rts
text_set:
    sta rt_character
    stx rt_index
    jsr rt_text_address
    lda rt_character
    #hsta rt_read
    rts
rt_text_address:
    ldy #2
    #hlda obj
    sta rt_read
    iny
    #hlda obj
    sta rt_read+1
rt_text_seek:
    lda rt_index
    cmp #4
    bcc rt_text_at
    sec
    sbc #4
    sta rt_index
    ldy #2
    #hlda rt_read
    tax
    iny
    #hlda rt_read
    sta rt_read+1
    stx rt_read
    jmp rt_text_seek
rt_text_at:
    clc
    adc #4
    tay
    rts

intern:
    lda #0
    sta rt_hash
    ldy #0
rt_intern_hash:
    cpy strlen
    beq rt_intern_bucket
    lda rt_hash
    asl a
    adc #0
    eor (strptr),y
    sta rt_hash
    iny
    bne rt_intern_hash
rt_intern_bucket:
    lda rt_hash
    asl a
    sta rt_index
    lda #>INTERN_BUCKETS
    adc #0
    sta rt_index+1
    ldy #0
    lda (rt_index),y ; RAW bucket
    sta rt_read
    iny
    lda (rt_index),y ; RAW bucket
    sta rt_read+1
rt_intern_loop:
    lda rt_read
    ora rt_read+1
    beq rt_intern_new
    ldy #2
    #hlda rt_read
    sta rt_symbol
    iny
    #hlda rt_read
    sta rt_symbol+1
rt_intern_compare:
    ldy #4
    #hlda rt_symbol
    cmp strlen
    bne rt_intern_next
    ldy #2
    #hlda rt_symbol
    sta rt_name
    iny
    #hlda rt_symbol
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
    #hcmp rt_name
    bne rt_intern_next
    inc rt_text_offset
    inc rt_text_field
    lda rt_text_field
    cmp #8
    bcc rt_intern_chars
    ldy #2
    #hlda rt_name
    tax
    iny
    #hlda rt_name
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
    ldy #4
    #hlda rt_read
    tax
    iny
    #hlda rt_read
    sta rt_read+1
    stx rt_read
    jmp rt_intern_loop
rt_intern_new:
    lda #T_SYMBOL
    jsr make_text
    ldy #6
    lda intern_head
    #hsta val
    iny
    lda intern_head+1
    #hsta val
    lda val
    sta intern_head
    lda val+1
    sta intern_head+1
    lda val
    sta rt_symbol
    lda val+1
    sta rt_symbol+1
    lda #T_PAIR
    jsr alloc_cell
    ldy #2
    lda rt_symbol
    #hsta val
    iny
    lda rt_symbol+1
    #hsta val
    ldy #0
    lda (rt_index),y ; RAW bucket
    ldy #4
    #hsta val
    ldy #1
    lda (rt_index),y ; RAW bucket
    ldy #5
    #hsta val
    ldy #0
    lda val
    sta (rt_index),y ; RAW bucket
    iny
    lda val+1
    sta (rt_index),y ; RAW bucket
    lda rt_symbol
    sta val
    lda rt_symbol+1
    sta val+1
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
    and #1
    bne rt_mark_return
    lda rt_candidate+1
    ora rt_candidate
    beq rt_mark_return
    ldy #0
    #hlda rt_candidate
    beq rt_mark_return
    iny
    #hlda rt_candidate
    bne rt_mark_return
    lda #1
    #hsta rt_candidate
    jsr gc_queue_push
rt_mark_return:
    rts

; Conservative roots: public/private ZP, live value stack, hardware stack,
; plus explicit reader/printer root arrays. Newly marked objects enter the
; REU worklist, and their typed fields are traversed exactly once.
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
    jsr gc_queue_init
    jsr lookup_cache_init
    ; A saturated counter remains useful; silently wrapping would mislead
    ; memory reports after a long-running session.
    lda gc_count
    and gc_count+1
    cmp #$ff
    beq rt_gc_count_done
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
    lda #<ports_roots_begin
    sta rt_scan
    lda #>ports_roots_begin
    sta rt_scan+1
    lda #<ports_roots_end
    sta rt_limit
    lda #>ports_roots_end
    sta rt_limit+1
    jsr rt_mark_range
    lda #<INTERN_BUCKETS
    sta rt_scan
    lda #>INTERN_BUCKETS
    sta rt_scan+1
    lda #<(INTERN_BUCKETS+$200)
    sta rt_limit
    lda #>(INTERN_BUCKETS+$200)
    sta rt_limit+1
    jsr rt_mark_range
    lda #<RD_LABEL_TABLE
    sta rt_scan
    lda #>RD_LABEL_TABLE
    sta rt_scan+1
    lda #<(RD_LABEL_TABLE+$100)
    sta rt_limit
    lda #>(RD_LABEL_TABLE+$100)
    sta rt_limit+1
    jsr rt_mark_range
rt_gc_pass:
rt_gc_trace_next:
    jsr gc_queue_pop
    bcs rt_gc_trace_finished
rt_gc_trace_loop:
    ldy #0
    #hlda rt_object
    cmp #T_PAIR
    beq rt_gc_trace_two
    cmp #T_ENV
    beq rt_gc_trace_two
    cmp #T_CLOSURE
    beq rt_gc_trace_three
    cmp #T_SYMBOL
    beq rt_gc_trace_symbol
    cmp #T_STRING
    beq rt_gc_trace_one
    cmp #T_TEXT
    beq rt_gc_trace_one
    cmp #T_CONTINUATION
    bcc rt_gc_trace_next
    cmp #T_VECTOR
    bcc rt_gc_trace_three
    cmp #T_RECORD
    bcc rt_gc_trace_one
    cmp #T_RECORDTYPE+1
    bcc rt_gc_trace_two
    cmp #T_SYNTAX
    bcc rt_gc_trace_next
    cmp #T_CORE
    bcc rt_gc_trace_three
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
rt_gc_trace_finished:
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
    #hlda rt_object
    beq rt_gc_reclaim
    lda #0
    #hsta rt_object
    jmp rt_gc_sweep_next
rt_gc_reclaim:
    ldy #0
    lda #0
    #hsta rt_object
    ldy #2
    lda free_head
    #hsta rt_object
    iny
    lda free_head+1
    #hsta rt_object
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
    adc #HEAP_STEP
    sta rt_object
    bcc rt_gc_sweep_limit
    inc rt_object+1
rt_gc_sweep_limit:
    lda rt_object+1
    ora rt_object
    bne rt_gc_sweep
    rts
rt_gc_trace_field:
    #hlda rt_object
    sta rt_candidate
    iny
    #hlda rt_object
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
.include "gc_mark.asm"
rt_hash: .byte 0
