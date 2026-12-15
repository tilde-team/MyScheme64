; Heap measurements are captured before allocating their return values.
; Reading a statistic never explicitly collects; ordinary allocation may.
prim_heap_total_cells:
    lda #<HEAP_CELLS
    sta num
    lda #>HEAP_CELLS
    sta num+1
    jmp make_integer

prim_heap_free_cells:
    lda free_count
    sta num
    lda free_count+1
    sta num+1
    jmp make_integer

prim_heap_used_cells:
    sec
    lda #<HEAP_CELLS
    sbc free_count
    sta num
    lda #>HEAP_CELLS
    sbc free_count+1
    sta num+1
    jmp make_integer

prim_gc_count:
    lda gc_count
    sta num
    lda gc_count+1
    sta num+1
    jmp heap_unsigned_value

; Unsigned16 num -> exact integer when possible, otherwise BASIC32 inexact.
; All magnitudes 32768..65535 have bit15 set and need no normalization.
heap_unsigned_value:
    lda num+1
    bpl heap_signed_value
    and #$7f
    sta fp_right+1
    lda num
    sta fp_right+2
    lda #$90
    sta fp_right
    lda #0
    sta fp_right+3
    sta fp_right+4
    jmp fp_return_right
heap_signed_value:
    jmp make_integer

; Private coherent snapshot (total used free collections). The partial list
; stays in a GC-scanned primitive register while its cells are allocated.
prim_heap_snapshot:
    jsr heap_capture_summary
    lda #6
    bne heap_snapshot_build

; Coherent flat profile: summary followed by HEAP_TYPE_BINS counts, with
; bin 0 free, bins 1..34 object tags, and the final bin unknown/future tags.
; No allocation or collection occurs while scanning. Allocated but
; unreachable cells are included until the next ordinary garbage collection.
prim_heap_profile:
    jsr heap_capture_summary
    jsr heap_flush
    lda #0
    ldx #HEAP_TYPE_BINS*2-1
heap_profile_clear:
    sta heap_snapshot+8,x
    dex
    bpl heap_profile_clear
    sta rt_work
    sta $df02
    sta $df04
    sta $df07
    sta $df09
    sta $df0a
    lda #$c8
    sta $df03
    lda #1
    sta $df08
    lda #$fc
    sta rt_work+1
    ; The unused C800 page is scratch; C900 belongs to the source reader.
    ; Skip reserved handle zero in the first page, then count 32 cells/page.
    ldy #8
heap_profile_page:
    lda rt_work
    sta $df05
    lda rt_work+1
    sta $df06
    lda #$b1
    sta $df01
heap_profile_scan:
    lda $c800,y
    cmp #T_FLOAT+1
    bcc heap_profile_tag
    lda #T_FLOAT+1
heap_profile_tag:
    asl a
    tax
    inc heap_snapshot+8,x
    bne heap_profile_next
    inc heap_snapshot+9,x
heap_profile_next:
    tya
    clc
    adc #8
    tay
    bcc heap_profile_scan
    ldy #0
    inc rt_work
    bne heap_profile_page
    inc rt_work+1
    bne heap_profile_page
    lda #6+HEAP_TYPE_BINS*2
heap_snapshot_build:
    sta heap_snapshot_index
    lda #<nil_value
    sta pm_root
    lda #>nil_value
    sta pm_root+1
heap_snapshot_next:
    ldx heap_snapshot_index
    lda heap_snapshot,x
    sta num
    lda heap_snapshot+1,x
    sta num+1
    jsr heap_unsigned_value
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda pm_root
    sta arg2
    lda pm_root+1
    sta arg2+1
    jsr cons
    lda val
    sta pm_root
    lda val+1
    sta pm_root+1
    dec heap_snapshot_index
    dec heap_snapshot_index
    bpl heap_snapshot_next
    rts

heap_capture_summary:
    lda #<HEAP_CELLS
    sta heap_snapshot
    lda #>HEAP_CELLS
    sta heap_snapshot+1
    sec
    lda #<HEAP_CELLS
    sbc free_count
    sta heap_snapshot+2
    lda #>HEAP_CELLS
    sbc free_count+1
    sta heap_snapshot+3
    lda free_count
    sta heap_snapshot+4
    lda free_count+1
    sta heap_snapshot+5
    lda gc_count
    sta heap_snapshot+6
    lda gc_count+1
    sta heap_snapshot+7
    rts

heap_snapshot: .fill 8+HEAP_TYPE_BINS*2,0
heap_snapshot_index: .byte 0
