; Native elapsed/TAI clocks. CIA2 TOD runs while Scheme masks CPU IRQs and
; is independent of CPU turbo. This module owns CIA2 TOD, not its timers.
; TOD is sampled at evaluator boundaries so midnight advances the epoch.

time_init:
    lda #0
    ldx #3
time_init_clear:
    sta time_ticks,x
    sta time_last_raw,x
    dex
    bpl time_init_clear
    sta time_previous
    sta time_previous+1
    sta time_previous+2
    sta time_clock_set
    sta time_exhausted
    lda $dd0e
    and #$7f
    ldx $02a6
    beq time_init_frequency
    ora #$80
time_init_frequency:
    sta $dd0e
    lda $dd0f
    pha
    and #$7f
    sta $dd0f
    lda #$12
    sta $dd0b
    lda #0
    sta $dd0a
    sta $dd09
    sta $dd08
    pla
    sta $dd0f
    lda #1
    sta time_active
    ; Some 6526 revisions toggle AM/PM when 12 is written to HOURS.
    ; Capture the actual hardware epoch instead of assuming the write reads
    ; back as midnight. The public elapsed counter still starts at zero.
    jsr time_poll
    lda #0
    ldx #3
time_init_epoch:
    sta time_ticks,x
    dex
    bpl time_init_epoch
    rts

; Preserve the complete public register ABI. No allocation or ROM calls.
time_poll:
    php
    sei
    pha
    txa
    pha
    tya
    pha
    lda time_active
    beq time_poll_done
    ; Reading hours latches a coherent snapshot; tenths releases the latch.
    lda $dd0b
    sta time_raw+3
    lda $dd0a
    sta time_raw+2
    lda $dd09
    sta time_raw+1
    lda $dd08
    sta time_raw
    ldx #3
time_poll_compare:
    lda time_raw,x
    cmp time_last_raw,x
    bne time_poll_changed
    dex
    bpl time_poll_compare
time_poll_done:
    pla
    tay
    pla
    tax
    pla
    plp
    rts
time_poll_changed:
    ldx #3
time_poll_remember:
    lda time_raw,x
    sta time_last_raw,x
    dex
    bpl time_poll_remember
    lda #0
    sta time_now+1
    sta time_now+2
    lda time_raw+3
    and #$1f
    jsr time_bcd
    cmp #12
    bne time_poll_hour
    lda #0
time_poll_hour:
    bit time_raw+3
    bpl time_poll_am
    clc
    adc #12
time_poll_am:
    sta time_now
    jsr time_mul_60
    lda time_raw+2
    jsr time_bcd
    jsr time_add_a
    jsr time_mul_60
    lda time_raw+1
    jsr time_bcd
    jsr time_add_a
    jsr time_save_now
    ldx #2
    jsr time_shift_now
    jsr time_add_saved
    ldx #1
    jsr time_shift_now
    lda time_raw
    jsr time_add_a
    sec
    ldx #0
    ldy #3
time_poll_subtract:
    lda time_now,x
    sbc time_previous,x
    sta time_delta,x
    inx
    dey
    bne time_poll_subtract
    bcs time_poll_accumulate
    ; Add one full 24-hour TOD period: 864000 tenths = $0d2f00.
    clc
    lda time_delta+1
    adc #$2f
    sta time_delta+1
    lda time_delta+2
    adc #$0d
    sta time_delta+2
time_poll_accumulate:
    clc
    ldx #0
    ldy #3
time_poll_add:
    lda time_ticks,x
    adc time_delta,x
    sta time_ticks,x
    lda time_now,x
    sta time_previous,x
    inx
    dey
    bne time_poll_add
    lda time_ticks+3
    adc #0
    sta time_ticks+3
    bcc time_poll_done
    lda #1
    sta time_exhausted
    jmp time_poll_done

; A packed BCD byte (hour already masked) -> binary A.
time_bcd:
    pha
    and #$0f
    sta time_digit
    pla
    and #$f0
    lsr a
    sta time_tens
    lsr a
    lsr a
    clc
    adc time_tens
    adc time_digit
    rts
time_add_a:
    clc
    adc time_now
    sta time_now
    bcc time_math_done
    inc time_now+1
    bne time_math_done
    inc time_now+2
time_math_done:
    rts
time_save_now:
    ldx #2
time_save_loop:
    lda time_now,x
    sta time_saved,x
    dex
    bpl time_save_loop
    rts
time_shift_now:
    asl time_now
    rol time_now+1
    rol time_now+2
    dex
    bne time_shift_now
    rts
time_add_saved:
    clc
    ldx #0
    ldy #3
time_add_saved_loop:
    lda time_now,x
    adc time_saved,x
    sta time_now,x
    inx
    dey
    bne time_add_saved_loop
    rts
time_mul_60:
    jsr time_save_now
    ldx #4
    jsr time_shift_now
    sec
    ldx #0
    ldy #3
time_mul_subtract:
    lda time_now,x
    sbc time_saved,x
    sta time_now,x
    inx
    dey
    bne time_mul_subtract
    ldx #2
    jmp time_shift_now

time_check:
    jsr time_poll
    lda time_exhausted
    beq time_math_done
time_restriction:
    lda #ERR_UNSUPPORTED
    jmp sys_error

time_current_jiffy:
    jsr time_check
    ldx #3
time_jiffy_copy:
    lda time_ticks,x
    sta time_quotient,x
    dex
    bpl time_jiffy_copy
    lda #0
    ldx #32
time_jiffy_divide:
    asl time_quotient
    rol time_quotient+1
    rol time_quotient+2
    rol time_quotient+3
    rol a
    cmp #10
    bcc time_jiffy_bit
    sbc #10
    inc time_quotient
time_jiffy_bit:
    dex
    bne time_jiffy_divide
    lda time_quotient+2
    ora time_quotient+3
    bne time_restriction
    lda time_quotient+1
    bmi time_restriction
    sta num+1
    lda time_quotient
    sta num
    jmp make_integer
time_jiffies_per_second:
    lda #1
    sta num
    lda #0
    sta num+1
    jmp make_integer

; Unsigned32 tenths -> fp_right finite seconds, without an intermediate heap
; value. Packed BASIC32 significands represent every unsigned32 integer.
time_uptime_right:
    jsr time_check
    lda #0
    sta fp_right
    ldx #3
time_uptime_copy:
    ; Use Y for the reversed byte index rather than changing public ZP.
    txa
    eor #3
    tay
    lda time_ticks,x
    sta fp_right+1,y
    dex
    bpl time_uptime_copy
    lda time_ticks
    ora time_ticks+1
    ora time_ticks+2
    ora time_ticks+3
    beq time_uptime_zero
    lda #160
    sta fp_right
time_uptime_normalize:
    lda fp_right+1
    bmi time_uptime_sign
    asl fp_right+4
    rol fp_right+3
    rol fp_right+2
    rol fp_right+1
    dec fp_right
    jmp time_uptime_normalize
time_uptime_sign:
    and #$7f
    sta fp_right+1
    jsr fp_right_to_left
    lda #$84
    sta fp_right
    lda #$20
    sta fp_right+1
    lda #0
    sta fp_right+2
    sta fp_right+3
    sta fp_right+4
    lda #FP_DIV
    sta fp_operation
    jsr fp_rom
    jmp fp_result_to_right
time_uptime_zero:
    rts
time_sample:
    jsr time_uptime_right
    jmp fp_return_right

time_current_second:
    lda time_clock_set
    beq time_restriction
    jsr time_uptime_right
    ldx #4
time_second_offset:
    lda time_offset,x
    sta fp_left,x
    dex
    bpl time_second_offset
    lda #FP_ADD
    sta fp_operation
    jsr fp_rom
    jsr fp_result_to_right
    jmp fp_return_right
time_set_current_second:
    jsr pm_next
    jsr fp_operand
    ldx #4
time_set_save:
    lda fp_right,x
    sta time_requested,x
    dex
    bpl time_set_save
    jsr time_uptime_right
    ldx #4
time_set_left:
    lda time_requested,x
    sta fp_left,x
    dex
    bpl time_set_left
    lda #FP_SUB
    sta fp_operation
    jsr fp_rom
    ldx #4
time_set_offset:
    lda fp_result,x
    sta time_offset,x
    dex
    bpl time_set_offset
    lda #1
    sta time_clock_set
    jmp pm_unspecified
time_clock_set_p:
    lda time_clock_set
    jmp pm_bool

time_active: .byte 0
time_clock_set: .byte 0
time_exhausted: .byte 0
time_ticks: .fill 4,0
time_previous: .fill 3,0
time_raw: .fill 4,0
time_last_raw: .fill 4,0
time_now: .fill 3,0
time_saved: .fill 3,0
time_delta: .fill 3,0
time_quotient: .fill 4,0
time_digit: .byte 0
time_tens: .byte 0
time_offset: .fill 5,0
time_requested: .fill 5,0
time_primitive_table:
    .null "current-jiffy"
    .word time_current_jiffy
    .byte 0,0
    .null "jiffies-per-second"
    .word time_jiffies_per_second
    .byte 0,0
    .null "current-second"
    .word time_current_second
    .byte 0,0
    .null "%time-sample"
    .word time_sample
    .byte 0,0
    .null "set-current-second!"
    .word time_set_current_second
    .byte 1,1
    .null "clock-set?"
    .word time_clock_set_p
    .byte 0,0
    .byte 0
