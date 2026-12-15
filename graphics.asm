; Native 320x200 binary hires canvas in private REU $f20000.
; Public coordinates are exact signed16 integers; drawing clips to the canvas.
; Presentation is explicit and blocking, leaving the interpreter RAM intact.

gfx_init:
    lda #0
    sta gfx_initialized
    sta gfx_enabled
    sta gfx_background
    sta gfx_cache_valid
    sta gfx_cache_dirty
    lda #1
    sta gfx_foreground
    rts
gfx_ensure:
    lda gfx_initialized
    bne gfx_ensure_done
    inc gfx_initialized
    lda #0
    sta gfx_fill_byte
    jsr gfx_bitmap_fill
    jsr gfx_palette_fill
gfx_ensure_done:
    rts
gfx_on:
    jsr gfx_ensure
    lda #1
    sta gfx_enabled
    jmp pm_unspecified
gfx_off:
    lda #0
    sta gfx_enabled
    jmp pm_unspecified
gfx_width:
    lda #$40
    sta num
    lda #1
    sta num+1
    jmp make_integer
gfx_height:
    lda #200
    sta num
    lda #0
    sta num+1
    jmp make_integer
gfx_word:
    jsr pm_next
    jmp pm_get_integer
gfx_xy:
    jsr gfx_word
    lda num
    sta gfx_x
    lda num+1
    sta gfx_x+1
    jsr gfx_word
    lda num
    sta gfx_y
    lda num+1
    sta gfx_y+1
    rts
gfx_xyxy:
    jsr gfx_xy
    lda gfx_x
    sta gfx_x0
    lda gfx_x+1
    sta gfx_x0+1
    lda gfx_y
    sta gfx_y0
    lda gfx_y+1
    sta gfx_y0+1
    jsr gfx_xy
    lda gfx_x
    sta gfx_x1
    lda gfx_x+1
    sta gfx_x1+1
    lda gfx_y
    sta gfx_y1
    lda gfx_y+1
    sta gfx_y1+1
    rts
gfx_paint_argument:
    lda #1
    sta gfx_paint
    jsr pm_nil_args
    beq gfx_paint_done
    jsr gfx_word
    lda num+1
    bne pm_range_error
    lda num
    cmp #2
    bcs pm_range_error
    sta gfx_paint
gfx_paint_done:
    rts
gfx_clear:
    jsr gfx_ensure
    lda #0
    sta gfx_paint
    jsr pm_nil_args
    beq gfx_clear_do
    jsr gfx_paint_argument
gfx_clear_do:
    lda #0
    ldx gfx_paint
    beq gfx_clear_byte
    lda #255
gfx_clear_byte:
    sta gfx_fill_byte
    jsr gfx_bitmap_fill
    jmp pm_unspecified
gfx_color:
    jsr gfx_ensure
    jsr gfx_word
    jsr gfx_color_check
    sta gfx_foreground
    jsr pm_nil_args
    beq gfx_color_do
    jsr gfx_word
    jsr gfx_color_check
    sta gfx_background
gfx_color_do:
    jsr gfx_palette_fill
    jmp pm_unspecified
gfx_color_check:
    lda num+1
    bne pm_range_error
    lda num
    cmp #16
    bcs pm_range_error
    rts
gfx_point:
    jsr gfx_xy
    jsr gfx_paint_argument
    jsr gfx_ensure
    jsr gfx_putpixel
    jmp gfx_finish
gfx_pixel:
    jsr gfx_xy
    jsr gfx_ensure
    jsr gfx_getpixel
    sta num
    lda #0
    sta num+1
    jmp make_integer

; Carry set if x,y are visible; address uses VIC bitmap character-row layout.
gfx_locate:
    lda gfx_y+1
    bne gfx_outside
    lda gfx_y
    cmp #200
    bcs gfx_outside
    lda gfx_x+1
    cmp #2
    bcs gfx_outside
    cmp #1
    bne gfx_locate_y
    lda gfx_x
    cmp #64
    bcs gfx_outside
gfx_locate_y:
    lda gfx_y
    lsr a
    lsr a
    lsr a
    sta gfx_row
    and #3
    asl a
    asl a
    asl a
    asl a
    asl a
    asl a
    sta gfx_address
    lda gfx_row
    lsr a
    lsr a
    clc
    adc gfx_row
    sta gfx_address+1
    lda gfx_x
    and #$f8
    clc
    adc gfx_address
    sta gfx_address
    lda gfx_x+1
    adc gfx_address+1
    sta gfx_address+1
    lda gfx_y
    and #7
    ora gfx_address
    sta gfx_address
    lda gfx_x
    and #7
    tax
    lda gfx_masks,x
    sta gfx_mask
    sec
    rts
gfx_outside:
    clc
    rts
gfx_getpixel:
    jsr gfx_locate
    bcc gfx_get_zero
    jsr gfx_byte_read
    lda gfx_byte
    and gfx_mask
    beq gfx_get_zero
    lda #1
    rts
gfx_get_zero:
    lda #0
    rts
gfx_putpixel:
    jsr gfx_locate
    bcc gfx_put_done
    jsr gfx_byte_read
    lda gfx_paint
    beq gfx_put_clear
    lda gfx_byte
    ora gfx_mask
    bne gfx_put_store
gfx_put_clear:
    lda gfx_mask
    eor #255
    and gfx_byte
gfx_put_store:
    sta gfx_byte
    lda #1
    sta gfx_cache_dirty
gfx_put_done:
    rts
; A single write-back byte coalesces adjacent pixels without transferring
; unused bitmap bytes. Public drawing calls commit it before returning.
gfx_byte_read:
    lda gfx_cache_valid
    beq gfx_cache_miss
    lda gfx_address
    cmp gfx_cache_address
    bne gfx_cache_miss
    lda gfx_address+1
    cmp gfx_cache_address+1
    beq gfx_put_done
gfx_cache_miss:
    jsr gfx_cache_flush
    lda gfx_address
    sta gfx_cache_address
    lda gfx_address+1
    sta gfx_cache_address+1
    lda #1
    sta gfx_cache_valid
    lda #$91
    bne gfx_cache_transfer
gfx_finish:
    jsr gfx_cache_flush
    jmp pm_unspecified
gfx_cache_flush:
    lda gfx_cache_dirty
    beq gfx_put_done
    lda #0
    sta gfx_cache_dirty
    lda #$90
gfx_cache_transfer:
    sta gfx_dma_command
    lda #<gfx_byte
    sta gfx_dma_c64
    lda #>gfx_byte
    sta gfx_dma_c64+1
    lda gfx_cache_address
    sta gfx_dma_reu
    lda gfx_cache_address+1
    sta gfx_dma_reu+1
    lda #$f2
    sta gfx_dma_bank
    lda #1
    sta gfx_dma_length
    lda #0
    sta gfx_dma_length+1
    sta gfx_dma_control
    jmp gfx_dma
gfx_bitmap_fill:
    lda #0
    sta gfx_cache_valid
    sta gfx_cache_dirty
    sta gfx_dma_reu
    sta gfx_dma_reu+1
    sta gfx_dma_length
    lda #$20
    sta gfx_dma_length+1
    jmp gfx_constant_fill
gfx_palette_fill:
    lda gfx_foreground
    asl a
    asl a
    asl a
    asl a
    ora gfx_background
    sta gfx_fill_byte
    lda #0
    sta gfx_dma_reu
    sta gfx_dma_length
    lda #$20
    sta gfx_dma_reu+1
    lda #4
    sta gfx_dma_length+1
gfx_constant_fill:
    lda #<gfx_fill_byte
    sta gfx_dma_c64
    lda #>gfx_fill_byte
    sta gfx_dma_c64+1
    lda #$f2
    sta gfx_dma_bank
    lda #$80
    sta gfx_dma_control
    lda #$90
    sta gfx_dma_command
    jmp gfx_dma
gfx_dma:
    lda gfx_dma_c64
    sta $df02
    lda gfx_dma_c64+1
    sta $df03
    lda gfx_dma_reu
    sta $df04
    lda gfx_dma_reu+1
    sta $df05
    lda gfx_dma_bank
    sta $df06
    lda gfx_dma_length
    sta $df07
    lda gfx_dma_length+1
    sta $df08
    lda #0
    sta $df09
    lda gfx_dma_control
    sta $df0a
    lda gfx_dma_command
    sta $df01
    and #$10
    bne gfx_dma_done
    ; FF00-triggered DMA accesses RAM underneath I/O as well as ROM.
    lda #$34
    sta $01
    lda $ff00
    sta $ff00
    lda #$35
    sta $01
gfx_dma_done:
    rts

; Bresenham uses signed24 error and unsigned16 deltas, so even endpoints at
; opposite signed16 extremes are handled without wrapped visible pixels.
gfx_line:
    jsr gfx_xyxy
    jsr gfx_paint_argument
    jsr gfx_ensure
    jsr gfx_line_core
    jmp gfx_finish
gfx_line_core:
    lda gfx_y0
    cmp gfx_y1
    bne gfx_line_sloped
    lda gfx_y0+1
    cmp gfx_y1+1
    bne gfx_line_sloped
    jsr gfx_clip_rectangle
    bcc gfx_line_done
    lda gfx_y0
    sta gfx_y
    lda #0
    sta gfx_y+1
    jmp gfx_hspan
gfx_line_sloped:
    lda gfx_x0
    sta gfx_x
    lda gfx_x0+1
    sta gfx_x+1
    lda gfx_y0
    sta gfx_y
    lda gfx_y0+1
    sta gfx_y+1
    lda gfx_x1+1
    eor #$80
    sta gfx_compare
    lda gfx_x0+1
    eor #$80
    cmp gfx_compare
    bcc gfx_line_x_positive
    bne gfx_line_x_negative
    lda gfx_x0
    cmp gfx_x1
    bcc gfx_line_x_positive
    beq gfx_line_x_positive
gfx_line_x_negative:
    lda #255
    sta gfx_sx
    sec
    lda gfx_x0
    sbc gfx_x1
    sta gfx_dx
    lda gfx_x0+1
    sbc gfx_x1+1
    sta gfx_dx+1
    jmp gfx_line_y_delta
gfx_line_x_positive:
    lda #1
    sta gfx_sx
    sec
    lda gfx_x1
    sbc gfx_x0
    sta gfx_dx
    lda gfx_x1+1
    sbc gfx_x0+1
    sta gfx_dx+1
gfx_line_y_delta:
    lda gfx_y1+1
    eor #$80
    sta gfx_compare
    lda gfx_y0+1
    eor #$80
    cmp gfx_compare
    bcc gfx_line_y_positive
    bne gfx_line_y_negative
    lda gfx_y0
    cmp gfx_y1
    bcc gfx_line_y_positive
    beq gfx_line_y_positive
gfx_line_y_negative:
    lda #255
    sta gfx_sy
    sec
    lda gfx_y0
    sbc gfx_y1
    sta gfx_dy
    lda gfx_y0+1
    sbc gfx_y1+1
    sta gfx_dy+1
    jmp gfx_line_errors
gfx_line_y_positive:
    lda #1
    sta gfx_sy
    sec
    lda gfx_y1
    sbc gfx_y0
    sta gfx_dy
    lda gfx_y1+1
    sbc gfx_y0+1
    sta gfx_dy+1
gfx_line_errors:
    sec
    lda gfx_dx
    sbc gfx_dy
    sta gfx_error
    lda gfx_dx+1
    sbc gfx_dy+1
    sta gfx_error+1
    lda #0
    sbc #0
    sta gfx_error+2
    sec
    lda #0
    sbc gfx_dy
    sta gfx_negative_dy
    lda #0
    sbc gfx_dy+1
    sta gfx_negative_dy+1
    lda #0
    sbc #0
    sta gfx_negative_dy+2
gfx_line_loop:
    jsr gfx_putpixel
    lda gfx_x
    cmp gfx_x1
    bne gfx_line_continue
    lda gfx_x+1
    cmp gfx_x1+1
    bne gfx_line_continue
    lda gfx_y
    cmp gfx_y1
    bne gfx_line_continue
    lda gfx_y+1
    cmp gfx_y1+1
    beq gfx_line_done
gfx_line_continue:
    lda gfx_error
    asl a
    sta gfx_twice_error
    lda gfx_error+1
    rol a
    sta gfx_twice_error+1
    lda gfx_error+2
    rol a
    sta gfx_twice_error+2
    jsr gfx_line_test_x
    bcc gfx_line_test_y_next
    sec
    lda gfx_error
    sbc gfx_dy
    sta gfx_error
    lda gfx_error+1
    sbc gfx_dy+1
    sta gfx_error+1
    lda gfx_error+2
    sbc #0
    sta gfx_error+2
    lda gfx_sx
    bmi gfx_line_dec_x
    inc gfx_x
    bne gfx_line_test_y_next
    inc gfx_x+1
    jmp gfx_line_test_y_next
gfx_line_dec_x:
    lda gfx_x
    bne gfx_line_dec_x_low
    dec gfx_x+1
gfx_line_dec_x_low:
    dec gfx_x
gfx_line_test_y_next:
    jsr gfx_line_test_y
    bcc gfx_line_loop
    clc
    lda gfx_error
    adc gfx_dx
    sta gfx_error
    lda gfx_error+1
    adc gfx_dx+1
    sta gfx_error+1
    lda gfx_error+2
    adc #0
    sta gfx_error+2
    lda gfx_sy
    bmi gfx_line_dec_y
    inc gfx_y
    bne gfx_line_loop
    inc gfx_y+1
    jmp gfx_line_loop
gfx_line_dec_y:
    lda gfx_y
    bne gfx_line_dec_y_low
    dec gfx_y+1
gfx_line_dec_y_low:
    dec gfx_y
    jmp gfx_line_loop
gfx_line_done:
    rts
gfx_line_test_x:
    lda gfx_negative_dy+2
    eor #$80
    sta gfx_compare
    lda gfx_twice_error+2
    eor #$80
    cmp gfx_compare
    bne gfx_line_compare_done
    lda gfx_twice_error+1
    cmp gfx_negative_dy+1
    bne gfx_line_compare_done
    lda gfx_twice_error
    cmp gfx_negative_dy
gfx_line_compare_done:
    rts
gfx_line_test_y:
    lda gfx_twice_error+2
    eor #$80
    sta gfx_compare
    lda #$80
    cmp gfx_compare
    bne gfx_line_compare_done
    lda gfx_dx+1
    cmp gfx_twice_error+1
    bne gfx_line_compare_done
    lda gfx_dx
    cmp gfx_twice_error
    rts

gfx_fill_rectangle:
    jsr gfx_xyxy
    jsr gfx_paint_argument
    jsr gfx_ensure
    jsr gfx_clip_rectangle
    bcc gfx_fill_rectangle_done
    lda gfx_y0
    sta gfx_y
    lda #0
    sta gfx_y+1
gfx_fill_rectangle_row:
    jsr gfx_hspan
    lda gfx_y
    cmp gfx_y1
    beq gfx_fill_rectangle_done
    inc gfx_y
    jmp gfx_fill_rectangle_row
gfx_fill_rectangle_done:
    jmp gfx_finish
; Ordered, clipped inclusive span x0..x1 at y. Does not change endpoints/y.
gfx_hspan:
    lda gfx_x1
    sta gfx_x
    lda gfx_x1+1
    sta gfx_x+1
    jsr gfx_locate
    lda gfx_address
    sta gfx_span_end
    lda gfx_address+1
    sta gfx_span_end+1
    lda #0
    sec
    sbc gfx_mask
    sta gfx_span_right
    lda gfx_x0
    sta gfx_x
    lda gfx_x0+1
    sta gfx_x+1
    jsr gfx_locate
    lda gfx_mask
    asl a
    sec
    sbc #1
    sta gfx_span_mask
gfx_hspan_loop:
    lda #0
    sta gfx_span_last
    lda gfx_address
    cmp gfx_span_end
    bne gfx_hspan_byte
    lda gfx_address+1
    cmp gfx_span_end+1
    bne gfx_hspan_byte
    inc gfx_span_last
    lda gfx_span_mask
    and gfx_span_right
    sta gfx_span_mask
gfx_hspan_byte:
    jsr gfx_byte_read
    lda gfx_paint
    beq gfx_hspan_clear
    lda gfx_byte
    ora gfx_span_mask
    bne gfx_hspan_store
gfx_hspan_clear:
    lda gfx_span_mask
    eor #255
    and gfx_byte
gfx_hspan_store:
    sta gfx_byte
    lda #1
    sta gfx_cache_dirty
    lda gfx_span_last
    bne gfx_hspan_done
gfx_hspan_step:
    clc
    lda gfx_address
    adc #8
    sta gfx_address
    bcc gfx_hspan_full
    inc gfx_address+1
gfx_hspan_full:
    lda #255
    sta gfx_span_mask
    jmp gfx_hspan_loop
gfx_hspan_done:
    rts
gfx_clip_rectangle:
    jsr gfx_order_x
    jsr gfx_order_y
    lda gfx_x1+1
    bmi gfx_clip_empty
    lda gfx_y1+1
    bmi gfx_clip_empty
    lda gfx_x0+1
    bmi gfx_clip_x0_zero
    cmp #2
    bcs gfx_clip_empty
    cmp #1
    bne gfx_clip_x1
    lda gfx_x0
    cmp #64
    bcs gfx_clip_empty
    jmp gfx_clip_x1
gfx_clip_x0_zero:
    lda #0
    sta gfx_x0
    sta gfx_x0+1
gfx_clip_x1:
    lda gfx_x1+1
    cmp #1
    bcc gfx_clip_y0
    bne gfx_clip_x1_last
    lda gfx_x1
    cmp #64
    bcc gfx_clip_y0
gfx_clip_x1_last:
    lda #63
    sta gfx_x1
    lda #1
    sta gfx_x1+1
gfx_clip_y0:
    lda gfx_y0+1
    bmi gfx_clip_y0_zero
    bne gfx_clip_empty
    lda gfx_y0
    cmp #200
    bcs gfx_clip_empty
    jmp gfx_clip_y1
gfx_clip_y0_zero:
    lda #0
    sta gfx_y0
    sta gfx_y0+1
gfx_clip_y1:
    lda gfx_y1+1
    bne gfx_clip_y1_last
    lda gfx_y1
    cmp #200
    bcc gfx_clip_valid
gfx_clip_y1_last:
    lda #199
    sta gfx_y1
    lda #0
    sta gfx_y1+1
gfx_clip_valid:
    sec
    rts
gfx_clip_empty:
    clc
    rts
gfx_order_x:
    lda gfx_x1+1
    eor #$80
    sta gfx_compare
    lda gfx_x0+1
    eor #$80
    cmp gfx_compare
    bcc gfx_order_done
    bne gfx_order_swap_x
    lda gfx_x0
    cmp gfx_x1
    bcc gfx_order_done
gfx_order_swap_x:
    ldx #1
gfx_order_swap_x_loop:
    lda gfx_x0,x
    pha
    lda gfx_x1,x
    sta gfx_x0,x
    pla
    sta gfx_x1,x
    dex
    bpl gfx_order_swap_x_loop
gfx_order_done:
    rts
gfx_order_y:
    lda gfx_y1+1
    eor #$80
    sta gfx_compare
    lda gfx_y0+1
    eor #$80
    cmp gfx_compare
    bcc gfx_order_done
    bne gfx_order_swap_y
    lda gfx_y0
    cmp gfx_y1
    bcc gfx_order_done
gfx_order_swap_y:
    ldx #1
gfx_order_swap_y_loop:
    lda gfx_y0,x
    pha
    lda gfx_y1,x
    sta gfx_y0,x
    pla
    sta gfx_y1,x
    dex
    bpl gfx_order_swap_y_loop
    rts

; Bounded inclusive triangle raster. Signed24 edge functions permit either
; winding. Three zero edges imply a degenerate triangle, which draws nothing.
gfx_fill_triangle:
    lda #0
    sta gfx_tri_argument
gfx_tri_read:
    jsr gfx_word
    ldx gfx_tri_argument
    txa
    and #2
    bne gfx_tri_check_y
    lda num+1
    cmp #2
    bcs pm_range_error
    cmp #1
    bne gfx_tri_store
    lda num
    cmp #64
    bcs pm_range_error
    bcc gfx_tri_store
gfx_tri_check_y:
    lda num+1
    bne pm_range_error
    lda num
    cmp #200
    bcs pm_range_error
gfx_tri_store:
    lda num
    sta gfx_tri_vertices,x
    lda num+1
    sta gfx_tri_vertices+1,x
    inx
    inx
    stx gfx_tri_argument
    cpx #12
    bne gfx_tri_read
    lda #4
    sta gfx_tri_shade
    jsr pm_nil_args
    beq gfx_tri_start
    jsr gfx_word
    lda num+1
    bne pm_range_error
    lda num
    cmp #5
    bcs pm_range_error
    sta gfx_tri_shade
gfx_tri_start:
    jsr gfx_ensure
    lda #255
    sta gfx_tri_min_x
    sta gfx_tri_min_x+1
    sta gfx_tri_min_y
    lda #0
    sta gfx_tri_max_x
    sta gfx_tri_max_x+1
    sta gfx_tri_max_y
    ldx #0
gfx_tri_bounds:
    lda gfx_tri_vertices+1,x
    cmp gfx_tri_min_x+1
    bcc gfx_tri_minimum_x
    bne gfx_tri_maximum_x_test
    lda gfx_tri_vertices,x
    cmp gfx_tri_min_x
    bcs gfx_tri_maximum_x_test
gfx_tri_minimum_x:
    lda gfx_tri_vertices,x
    sta gfx_tri_min_x
    lda gfx_tri_vertices+1,x
    sta gfx_tri_min_x+1
gfx_tri_maximum_x_test:
    lda gfx_tri_vertices+1,x
    cmp gfx_tri_max_x+1
    bcc gfx_tri_bounds_y
    bne gfx_tri_maximum_x
    lda gfx_tri_vertices,x
    cmp gfx_tri_max_x
    bcc gfx_tri_bounds_y
gfx_tri_maximum_x:
    lda gfx_tri_vertices,x
    sta gfx_tri_max_x
    lda gfx_tri_vertices+1,x
    sta gfx_tri_max_x+1
gfx_tri_bounds_y:
    lda gfx_tri_vertices+2,x
    cmp gfx_tri_min_y
    bcs gfx_tri_maximum_y_test
    sta gfx_tri_min_y
gfx_tri_maximum_y_test:
    cmp gfx_tri_max_y
    bcc gfx_tri_bounds_next
    sta gfx_tri_max_y
gfx_tri_bounds_next:
    txa
    clc
    adc #4
    tax
    cpx #12
    bne gfx_tri_bounds
    lda #0
    sta gfx_tri_number
    ldx #8
gfx_tri_zero_edges:
    sta gfx_tri_row,x
    dex
    bpl gfx_tri_zero_edges
gfx_tri_edge_init:
    lda gfx_tri_number
    asl a
    adc gfx_tri_number
    sta gfx_tri_edge
    tay
    lda gfx_tri_number
    asl a
    asl a
    sta gfx_tri_vertex
    clc
    adc #4
    cmp #12
    bcc gfx_tri_next_vertex
    lda #0
gfx_tri_next_vertex:
    tax
    lda gfx_tri_vertices,x
    sta gfx_tri_next_x
    lda gfx_tri_vertices+1,x
    sta gfx_tri_next_x+1
    lda gfx_tri_vertices+2,x
    sta gfx_tri_next_y
    ldx gfx_tri_vertex
    sec
    lda gfx_tri_next_x
    sbc gfx_tri_vertices,x
    sta gfx_tri_step_y,y
    lda gfx_tri_next_x+1
    sbc gfx_tri_vertices+1,x
    sta gfx_tri_step_y+1,y
    lda #0
    bcs gfx_tri_dx_sign
    lda #255
gfx_tri_dx_sign:
    sta gfx_tri_step_y+2,y
    sec
    lda gfx_tri_vertices+2,x
    sbc gfx_tri_next_y
    sta gfx_tri_step_x,y
    lda #0
    sbc #0
    sta gfx_tri_step_x+1,y
    sta gfx_tri_step_x+2,y
    sec
    lda gfx_tri_vertices,x
    sbc gfx_tri_min_x
    sta gfx_tri_count
    lda gfx_tri_vertices+1,x
    sbc gfx_tri_min_x+1
    sta gfx_tri_count+1
    lda #<gfx_tri_step_x
    sta gfx_tri_subtract+1
    lda #>gfx_tri_step_x
    sta gfx_tri_subtract+2
    jsr gfx_tri_repeat
    ldx gfx_tri_vertex
    sec
    lda gfx_tri_vertices+2,x
    sbc gfx_tri_min_y
    sta gfx_tri_count
    lda #0
    sta gfx_tri_count+1
    lda #<gfx_tri_step_y
    sta gfx_tri_subtract+1
    lda #>gfx_tri_step_y
    sta gfx_tri_subtract+2
    jsr gfx_tri_repeat
    inc gfx_tri_number
    lda gfx_tri_number
    cmp #3
    bne gfx_tri_edge_init
    lda gfx_tri_min_y
    sta gfx_y
    lda #0
    sta gfx_y+1
gfx_tri_row_start:
    ldx #8
gfx_tri_copy_row:
    lda gfx_tri_row,x
    sta gfx_tri_work,x
    dex
    bpl gfx_tri_copy_row
    lda gfx_tri_min_x
    sta gfx_x
    lda gfx_tri_min_x+1
    sta gfx_x+1
    lda #0
    sta gfx_tri_found
gfx_tri_scan:
    sta gfx_tri_flags
    ldx #0
gfx_tri_signs:
    lda gfx_tri_work,x
    ora gfx_tri_work+1,x
    ora gfx_tri_work+2,x
    beq gfx_tri_sign_next
    lda gfx_tri_work+2,x
    bmi gfx_tri_sign_negative
    lda #1
    bne gfx_tri_sign_store
gfx_tri_sign_negative:
    lda #$80
gfx_tri_sign_store:
    ora gfx_tri_flags
    sta gfx_tri_flags
gfx_tri_sign_next:
    inx
    inx
    inx
    cpx #9
    bne gfx_tri_signs
    lda gfx_tri_flags
    beq gfx_tri_outside
    cmp #$81
    beq gfx_tri_outside
    lda gfx_tri_found
    bne gfx_tri_right
    inc gfx_tri_found
    lda gfx_x
    sta gfx_x0
    lda gfx_x+1
    sta gfx_x0+1
gfx_tri_right:
    lda gfx_x
    sta gfx_x1
    lda gfx_x+1
    sta gfx_x1+1
    jmp gfx_tri_advance_x
gfx_tri_outside:
    lda gfx_tri_found
    bne gfx_tri_span
gfx_tri_advance_x:
    lda gfx_x
    cmp gfx_tri_max_x
    bne gfx_tri_step
    lda gfx_x+1
    cmp gfx_tri_max_x+1
    beq gfx_tri_span
gfx_tri_step:
    ldx #0
gfx_tri_add_x_edge:
    clc
    ldy #3
gfx_tri_add_x_byte:
    lda gfx_tri_work,x
    adc gfx_tri_step_x,x
    sta gfx_tri_work,x
    inx
    dey
    bne gfx_tri_add_x_byte
    cpx #9
    bne gfx_tri_add_x_edge
    inc gfx_x
    bne gfx_tri_scan_zero
    inc gfx_x+1
gfx_tri_scan_zero:
    lda #0
    jmp gfx_tri_scan
gfx_tri_span:
    lda gfx_tri_found
    beq gfx_tri_next_row
    lda gfx_y
    and #3
    tax
    ldy gfx_tri_shade
    lda gfx_tri_patterns,y
    and gfx_masks+4,x
    beq gfx_tri_ink
    lda #1
gfx_tri_ink:
    sta gfx_paint
    jsr gfx_hspan
gfx_tri_next_row:
    lda gfx_y
    cmp gfx_tri_max_y
    beq gfx_tri_done
    ldx #0
gfx_tri_add_y_edge:
    clc
    ldy #3
gfx_tri_add_y_byte:
    lda gfx_tri_row,x
    adc gfx_tri_step_y,x
    sta gfx_tri_row,x
    inx
    dey
    bne gfx_tri_add_y_byte
    cpx #9
    bne gfx_tri_add_y_edge
    inc gfx_y
    jmp gfx_tri_row_start
gfx_tri_done:
    jmp gfx_finish
gfx_tri_repeat:
    lda gfx_tri_count
    ora gfx_tri_count+1
    beq gfx_tri_repeat_done
    ldy gfx_tri_edge
    ldx #3
    sec
gfx_tri_subtract_byte:
    lda gfx_tri_row,y
gfx_tri_subtract:
    sbc gfx_tri_step_x,y
    sta gfx_tri_row,y
    iny
    dex
    bne gfx_tri_subtract_byte
    lda gfx_tri_count
    bne gfx_tri_count_low
    dec gfx_tri_count+1
gfx_tri_count_low:
    dec gfx_tri_count
    jmp gfx_tri_repeat
gfx_tri_repeat_done:
    rts

; Four-connected scanline fill. Each original run is painted before enqueuing
; its boundaries. At most 160 runs/row * 200 rows * 4 bytes = 128000 bytes.
gfx_flood_fill:
    jsr gfx_xy
    jsr gfx_paint_argument
    jsr gfx_ensure
    jsr gfx_locate
    bcc gfx_flood_done
    jsr gfx_getpixel
    cmp gfx_paint
    beq gfx_flood_done
    sta gfx_flood_target
    lda #0
    sta gfx_flood_pointer
    sta gfx_flood_pointer+1
    lda #$f3
    sta gfx_flood_pointer+2
    jsr gfx_flood_add
gfx_flood_pop:
    lda gfx_flood_pointer
    ora gfx_flood_pointer+1
    bne gfx_flood_have_span
    lda gfx_flood_pointer+2
    cmp #$f3
    beq gfx_flood_done
gfx_flood_have_span:
    sec
    lda gfx_flood_pointer
    sbc #4
    sta gfx_flood_pointer
    lda gfx_flood_pointer+1
    sbc #0
    sta gfx_flood_pointer+1
    lda gfx_flood_pointer+2
    sbc #0
    sta gfx_flood_pointer+2
    lda #$91
    jsr gfx_flood_dma
    lda gfx_flood_entry
    sta gfx_flood_parent_left
    lda gfx_flood_entry+1
    sta gfx_flood_parent_right
    lda gfx_flood_entry+2
    sta gfx_flood_parent_y
    lda gfx_flood_entry+3
    and #1
    sta gfx_flood_parent_left+1
    lda gfx_flood_entry+3
    lsr a
    and #1
    sta gfx_flood_parent_right+1
    lda gfx_flood_parent_y
    beq gfx_flood_below
    sec
    sbc #1
    sta gfx_flood_scan_y
    jsr gfx_flood_scan
gfx_flood_below:
    lda gfx_flood_parent_y
    cmp #199
    beq gfx_flood_pop
    clc
    adc #1
    sta gfx_flood_scan_y
    jsr gfx_flood_scan
    jmp gfx_flood_pop
gfx_flood_done:
    jmp gfx_finish
gfx_flood_scan:
    lda gfx_flood_parent_left
    sta gfx_flood_scan_x
    lda gfx_flood_parent_left+1
    sta gfx_flood_scan_x+1
gfx_flood_scan_loop:
    lda gfx_flood_scan_x+1
    cmp gfx_flood_parent_right+1
    bcc gfx_flood_scan_pixel
    bne gfx_flood_scan_done
    lda gfx_flood_scan_x
    cmp gfx_flood_parent_right
    bcc gfx_flood_scan_pixel
    bne gfx_flood_scan_done
gfx_flood_scan_pixel:
    lda gfx_flood_scan_x
    sta gfx_x
    lda gfx_flood_scan_x+1
    sta gfx_x+1
    lda gfx_flood_scan_y
    sta gfx_y
    lda #0
    sta gfx_y+1
    jsr gfx_getpixel
    cmp gfx_flood_target
    bne gfx_flood_scan_next
    jsr gfx_flood_add
    lda gfx_x1
    sta gfx_flood_scan_x
    lda gfx_x1+1
    sta gfx_flood_scan_x+1
gfx_flood_scan_next:
    inc gfx_flood_scan_x
    bne gfx_flood_scan_loop
    inc gfx_flood_scan_x+1
    jmp gfx_flood_scan_loop
gfx_flood_scan_done:
    rts
gfx_flood_add:
    lda gfx_x
    sta gfx_x0
    sta gfx_x1
    lda gfx_x+1
    sta gfx_x0+1
    sta gfx_x1+1
gfx_flood_left:
    lda gfx_x
    ora gfx_x+1
    beq gfx_flood_right_start
    lda gfx_x
    bne gfx_flood_left_low
    dec gfx_x+1
gfx_flood_left_low:
    dec gfx_x
    jsr gfx_getpixel
    cmp gfx_flood_target
    bne gfx_flood_right_start
    lda gfx_x
    sta gfx_x0
    lda gfx_x+1
    sta gfx_x0+1
    jmp gfx_flood_left
gfx_flood_right_start:
    lda gfx_x1
    sta gfx_x
    lda gfx_x1+1
    sta gfx_x+1
gfx_flood_right:
    lda gfx_x+1
    beq gfx_flood_right_step
    lda gfx_x
    cmp #63
    beq gfx_flood_paint
gfx_flood_right_step:
    inc gfx_x
    bne gfx_flood_right_pixel
    inc gfx_x+1
gfx_flood_right_pixel:
    jsr gfx_getpixel
    cmp gfx_flood_target
    bne gfx_flood_paint
    lda gfx_x
    sta gfx_x1
    lda gfx_x+1
    sta gfx_x1+1
    jmp gfx_flood_right
gfx_flood_paint:
    lda gfx_x0
    sta gfx_flood_entry
    lda gfx_x1
    sta gfx_flood_entry+1
    lda gfx_y
    sta gfx_flood_entry+2
    lda gfx_x1+1
    asl a
    ora gfx_x0+1
    sta gfx_flood_entry+3
    jsr gfx_hspan
    lda gfx_flood_pointer+2
    cmp #$f5
    bcs gfx_flood_stack_error
    lda #$90
    jsr gfx_flood_dma
    clc
    lda gfx_flood_pointer
    adc #4
    sta gfx_flood_pointer
    lda gfx_flood_pointer+1
    adc #0
    sta gfx_flood_pointer+1
    lda gfx_flood_pointer+2
    adc #0
    sta gfx_flood_pointer+2
    rts
gfx_flood_stack_error:
    lda #ERR_STACK
    jmp sys_error
gfx_flood_dma:
    sta gfx_dma_command
    lda #<gfx_flood_entry
    sta gfx_dma_c64
    lda #>gfx_flood_entry
    sta gfx_dma_c64+1
    lda gfx_flood_pointer
    sta gfx_dma_reu
    lda gfx_flood_pointer+1
    sta gfx_dma_reu+1
    lda gfx_flood_pointer+2
    sta gfx_dma_bank
    lda #4
    sta gfx_dma_length
    lda #0
    sta gfx_dma_length+1
    sta gfx_dma_control
    jmp gfx_dma

gfx_text:
    jsr gfx_xy
    lda gfx_x
    sta gfx_text_x
    sta gfx_text_start
    lda gfx_x+1
    sta gfx_text_x+1
    sta gfx_text_start+1
    lda gfx_y
    sta gfx_text_y
    lda gfx_y+1
    sta gfx_text_y+1
    jsr pm_next
    jsr pm_require_string
    lda obj
    sta pm_root
    lda obj+1
    sta pm_root+1
    ldy #4
    #hlda obj
    sta gfx_text_length
    jsr gfx_paint_argument
    jsr gfx_ensure
    lda #0
    sta gfx_text_index
gfx_text_loop:
    lda gfx_text_index
    cmp gfx_text_length
    beq gfx_text_done
    tax
    lda pm_root
    sta obj
    lda pm_root+1
    sta obj+1
    jsr text_ref
    cmp #10
    beq gfx_text_newline
    cmp #13
    beq gfx_text_next
    jsr gfx_font_glyph
    lda #0
    sta gfx_text_row
gfx_text_glyph_row:
    lda #0
    sta gfx_text_column
gfx_text_glyph_column:
    ldx gfx_text_column
    lda gfx_masks,x
    ldx gfx_text_row
    and gfx_glyph,x
    beq gfx_text_glyph_next
    clc
    lda gfx_text_x
    adc gfx_text_column
    sta gfx_x
    lda gfx_text_x+1
    adc #0
    sta gfx_x+1
    clc
    lda gfx_text_y
    adc gfx_text_row
    sta gfx_y
    lda gfx_text_y+1
    adc #0
    sta gfx_y+1
    jsr gfx_putpixel
gfx_text_glyph_next:
    inc gfx_text_column
    lda gfx_text_column
    cmp #8
    bne gfx_text_glyph_column
    inc gfx_text_row
    lda gfx_text_row
    cmp #8
    bne gfx_text_glyph_row
    clc
    lda gfx_text_x
    adc #8
    sta gfx_text_x
    bcc gfx_text_next
    inc gfx_text_x+1
    jmp gfx_text_next
gfx_text_newline:
    lda gfx_text_start
    sta gfx_text_x
    lda gfx_text_start+1
    sta gfx_text_x+1
    clc
    lda gfx_text_y
    adc #8
    sta gfx_text_y
    bcc gfx_text_next
    inc gfx_text_y+1
gfx_text_next:
    inc gfx_text_index
    jmp gfx_text_loop
gfx_text_done:
    jmp gfx_finish
; ROM lower/upper-case character set, supplemented for ASCII punctuation.
gfx_font_glyph:
    cmp #32
    bcc gfx_font_blank
    cmp #127
    bcs gfx_font_blank
    ldx #7
gfx_font_custom_find:
    cmp gfx_custom_codes,x
    beq gfx_font_custom
    dex
    bpl gfx_font_custom_find
    cmp #97
    bcc gfx_font_not_lower
    and #31
    jmp gfx_font_address
gfx_font_not_lower:
    cmp #64
    bne gfx_font_not_at
    lda #0
    beq gfx_font_address
gfx_font_not_at:
    cmp #91
    beq gfx_font_bracket
    cmp #93
    bne gfx_font_address
gfx_font_bracket:
    sec
    sbc #64
gfx_font_address:
    sta gfx_font_code
    asl a
    asl a
    asl a
    sta gfx_font_load+1
    lda gfx_font_code
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    clc
    adc #$d8
    sta gfx_font_load+2
    lda $01
    sta gfx_font_port
    lda #$31
    sta $01
    ldy #0
gfx_font_load:
    lda $d800,y
    sta gfx_glyph,y
    iny
    cpy #8
    bne gfx_font_load
    lda gfx_font_port
    sta $01
    rts
gfx_font_custom:
    txa
    asl a
    asl a
    asl a
    tax
    ldy #0
gfx_font_custom_copy:
    lda gfx_custom_glyphs,x
    sta gfx_glyph,y
    inx
    iny
    cpy #8
    bne gfx_font_custom_copy
    rts
gfx_font_blank:
    lda #0
    ldx #7
gfx_font_blank_loop:
    sta gfx_glyph,x
    dex
    bpl gfx_font_blank_loop
    rts

; Explicit blocking presentation. All high RAM is restored before evaluating
; Scheme again, including the live Scheme value stack and source buffer.
gfx_show:
    jsr gfx_ensure
    jsr gfx_cache_flush
    lda $01
    sta gfx_saved_port
    lda $d011
    sta gfx_saved_vic
    lda $d016
    sta gfx_saved_vic+1
    lda $d018
    sta gfx_saved_vic+2
    lda $d015
    sta gfx_saved_vic+3
    lda $d020
    sta gfx_saved_vic+4
    lda $d021
    sta gfx_saved_vic+5
    lda $dd00
    sta gfx_saved_cia
    lda $dd02
    sta gfx_saved_cia+1
    lda #$80
    jsr gfx_high_ram_dma
    lda #0
    sta gfx_dma_reu
    sta gfx_dma_reu+1
    sta gfx_dma_c64
    sta gfx_dma_length
    sta gfx_dma_control
    lda #$e0
    sta gfx_dma_c64+1
    lda #$20
    sta gfx_dma_length+1
    lda #$f2
    sta gfx_dma_bank
    lda #$91
    sta gfx_dma_command
    jsr gfx_dma
    lda #$cc
    sta gfx_dma_c64+1
    lda #$20
    sta gfx_dma_reu+1
    lda #4
    sta gfx_dma_length+1
    jsr gfx_dma
    lda gfx_saved_cia+1
    ora #3
    sta $dd02
    lda gfx_saved_cia
    and #$fc
    sta $dd00
    lda #$38
    sta $d018
    lda gfx_saved_vic+1
    and #$e7
    ora #8
    sta $d016
    lda gfx_saved_vic
    and #7
    ora #$38
    sta $d011
    lda #0
    sta $d015
    lda gfx_background
    sta $d020
    sta $d021
gfx_show_wait:
    lda #$e4
    sta io_vector
    lda #$ff
    sta io_vector+1
    jsr kernal_call
    cmp #0
    beq gfx_show_wait
    lda #$81
    jsr gfx_high_ram_dma
    lda gfx_saved_cia
    sta $dd00
    lda gfx_saved_cia+1
    sta $dd02
    lda gfx_saved_vic
    sta $d011
    lda gfx_saved_vic+1
    sta $d016
    lda gfx_saved_vic+2
    sta $d018
    lda gfx_saved_vic+3
    sta $d015
    lda gfx_saved_vic+4
    sta $d020
    lda gfx_saved_vic+5
    sta $d021
    lda gfx_saved_port
    sta $01
gfx_show_restored:
    jmp pm_unspecified
gfx_high_ram_dma:
    sta gfx_dma_command
    lda #0
    sta gfx_dma_c64
    sta gfx_dma_reu
    sta gfx_dma_length
    sta gfx_dma_control
    lda #$cc
    sta gfx_dma_c64+1
    lda #$40
    sta gfx_dma_reu+1
    lda #$34
    sta gfx_dma_length+1
    lda #$f2
    sta gfx_dma_bank
    jmp gfx_dma

; Opt-in Ultimate turbo. Ordinary VICE/C64 reads $ff and is never written.
gfx_turbo_probe:
    lda $d031
    cmp #$ff
    beq gfx_turbo_absent
    and #$70
    bne gfx_turbo_absent
    sec
    rts
gfx_turbo_absent:
    clc
    rts
gfx_turbo_supported:
    jsr gfx_turbo_probe
    bcc gfx_turbo_false
    jmp pm_true
gfx_turbo_false:
    jmp pm_false
gfx_turbo_mode:
    jsr gfx_turbo_probe
    bcc gfx_turbo_false
    lda $d031
    and #15
    sta num
    lda #0
    sta num+1
    jmp make_integer
gfx_turbo:
    jsr gfx_word
    jsr gfx_color_check
    sta gfx_turbo_value
    jsr pm_nil_args
    beq gfx_turbo_apply
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_BOOL
    bne pm_type_error
    ldy #2
    #hlda obj
    bne gfx_turbo_apply
    lda gfx_turbo_value
    ora #$80
    sta gfx_turbo_value
gfx_turbo_apply:
    jsr gfx_turbo_probe
    bcc gfx_turbo_false
    lda gfx_turbo_value
    sta $d031
    lda $d031
    and #$8f
    cmp gfx_turbo_value
    bne gfx_turbo_false
    jmp pm_true
gfx_turbo_enable:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_BOOL
    bne pm_type_error
    ldy #2
    #hlda obj
    sta gfx_turbo_value
    jsr gfx_turbo_probe
    bcc gfx_turbo_false
    lda $d030
    cmp #$ff
    beq gfx_turbo_false
    lda gfx_turbo_value
    sta $d030
    lda $d030
    and #1
    cmp gfx_turbo_value
    bne gfx_turbo_false
    jmp pm_true

gfx_initialized: .byte 0
gfx_enabled: .byte 0
gfx_foreground: .byte 1
gfx_background: .byte 0
gfx_paint: .byte 1
gfx_fill_byte: .byte 0
gfx_byte: .byte 0
gfx_cache_valid: .byte 0
gfx_cache_dirty: .byte 0
gfx_cache_address: .word 0
gfx_span_end: .word 0
gfx_span_right: .byte 0
gfx_span_mask: .byte 0
gfx_span_last: .byte 0
gfx_mask: .byte 0
gfx_row: .byte 0
gfx_compare: .byte 0
gfx_x: .word 0
gfx_y: .word 0
gfx_x0: .word 0
gfx_y0: .word 0
gfx_x1: .word 0
gfx_y1: .word 0
gfx_address: .word 0
gfx_dx: .word 0
gfx_dy: .word 0
gfx_sx: .byte 1
gfx_sy: .byte 1
gfx_error: .fill 3,0
gfx_twice_error: .fill 3,0
gfx_negative_dy: .fill 3,0
gfx_dma_c64: .word 0
gfx_dma_reu: .word 0
gfx_dma_bank: .byte 0
gfx_dma_length: .word 0
gfx_dma_control: .byte 0
gfx_dma_command: .byte 0
gfx_flood_target: .byte 0
gfx_flood_pointer: .fill 3,0
gfx_flood_entry: .fill 4,0
gfx_flood_parent_left: .word 0
gfx_flood_parent_right: .word 0
gfx_flood_parent_y: .byte 0
gfx_flood_scan_x: .word 0
gfx_flood_scan_y: .byte 0
gfx_text_x: .word 0
gfx_text_y: .word 0
gfx_text_start: .word 0
gfx_text_length: .byte 0
gfx_text_index: .byte 0
gfx_text_row: .byte 0
gfx_text_column: .byte 0
gfx_font_code: .byte 0
gfx_font_port: .byte 0
gfx_glyph: .fill 8,0
gfx_saved_port: .byte 0
gfx_saved_vic: .fill 6,0
gfx_saved_cia: .fill 2,0
gfx_turbo_value: .byte 0
gfx_tri_vertices: .fill 12,0
gfx_tri_min_x: .word 0
gfx_tri_max_x: .word 0
gfx_tri_min_y: .byte 0
gfx_tri_max_y: .byte 0
gfx_tri_row: .fill 9,0
gfx_tri_work: .fill 9,0
gfx_tri_step_x: .fill 9,0
gfx_tri_step_y: .fill 9,0
gfx_tri_argument: .byte 0
gfx_tri_shade: .byte 4
gfx_tri_number: .byte 0
gfx_tri_edge: .byte 0
gfx_tri_vertex: .byte 0
gfx_tri_next_x: .word 0
gfx_tri_next_y: .byte 0
gfx_tri_count: .word 0
gfx_tri_flags: .byte 0
gfx_tri_found: .byte 0
gfx_tri_patterns: .byte 0,8,10,7,15
gfx_masks: .byte $80,$40,$20,$10,$08,$04,$02,$01
gfx_custom_codes: .byte 92,94,95,96,123,124,125,126
gfx_custom_glyphs:
    .byte $80,$40,$20,$10,$08,$04,$02,$01
    .byte $00,$18,$24,$42,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$00,$00,$00,$7e
    .byte $20,$10,$08,$00,$00,$00,$00,$00
    .byte $0c,$10,$10,$20,$10,$10,$0c,$00
    .byte $18,$18,$18,$18,$18,$18,$18,$18
    .byte $30,$08,$08,$04,$08,$08,$30,$00
    .byte $00,$00,$32,$4c,$00,$00,$00,$00

gfx_primitive_table:
    .null "graphics-on!"
    .word gfx_on
    .byte 0,0
    .null "graphics-open"
    .word gfx_on
    .byte 0,0
    .null "graphics-off!"
    .word gfx_off
    .byte 0,0
    .null "graphics-close"
    .word gfx_off
    .byte 0,0
    .null "graphics-show!"
    .word gfx_show
    .byte 0,0
    .null "graphics-clear!"
    .word gfx_clear
    .byte 0,1
    .null "graphics-clear"
    .word gfx_clear
    .byte 0,1
    .null "graphics-color!"
    .word gfx_color
    .byte 1,2
    .null "graphics-width"
    .word gfx_width
    .byte 0,0
    .null "graphics-height"
    .word gfx_height
    .byte 0,0
    .null "graphics-pixel"
    .word gfx_pixel
    .byte 2,2
    .null "draw-point!"
    .word gfx_point
    .byte 2,3
    .null "graphics-point"
    .word gfx_point
    .byte 2,3
    .null "draw-line!"
    .word gfx_line
    .byte 4,5
    .null "graphics-line"
    .word gfx_line
    .byte 4,5
    .null "fill-rectangle!"
    .word gfx_fill_rectangle
    .byte 4,5
    .null "graphics-fill-rectangle"
    .word gfx_fill_rectangle
    .byte 4,5
    .null "graphics-fill-triangle!"
    .word gfx_fill_triangle
    .byte 6,7
    .null "fill-triangle!"
    .word gfx_fill_triangle
    .byte 6,7
    .null "flood-fill!"
    .word gfx_flood_fill
    .byte 2,3
    .null "graphics-text!"
    .word gfx_text
    .byte 3,4
    .null "graphics-text"
    .word gfx_text
    .byte 3,4
    .null "turbo-supported?"
    .word gfx_turbo_supported
    .byte 0,0
    .null "turbo-mode"
    .word gfx_turbo_mode
    .byte 0,0
    .null "turbo!"
    .word gfx_turbo
    .byte 1,2
    .null "turbo-enable!"
    .word gfx_turbo_enable
    .byte 1,1
    .null "ultimate-turbo-supported?"
    .word gfx_turbo_supported
    .byte 0,0
    .null "ultimate-turbo!"
    .word gfx_turbo
    .byte 1,2
    .byte 0
