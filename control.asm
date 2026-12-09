; First-class control, multiple values, dynamic extent and exception handlers.
; Every Scheme call below is a tail jump through ev_apply. All state which
; survives a call lives in the Scheme continuation stack or traced objects.
; T_CONTINUATION: +2 immutable stack-word list, +4 winders, +6 handlers.
; T_VALUES: +2 values list. T_PARAMETER: +2 value, +4 converter.
; T_ERROR: +2 message string, +4 irritants. T_CONTROL: +2 target,+4 values.
; T_WINDER: +2 before,+4 after,+6 surrounding exception-handler chain.

ctl_init:
    lda #<nil_value
    sta ctl_winders
    sta ctl_handlers
    sta ctl_work_packet
    sta ctl_target
    sta ctl_received
    sta ctl_snapshot
    sta ctl_cursor
    sta ctl_common
    sta ctl_node
    sta ctl_probe
    sta ctl_message
    lda #>nil_value
    sta ctl_winders+1
    sta ctl_handlers+1
    sta ctl_work_packet+1
    sta ctl_target+1
    sta ctl_received+1
    sta ctl_snapshot+1
    sta ctl_cursor+1
    sta ctl_common+1
    sta ctl_node+1
    sta ctl_probe+1
    sta ctl_message+1
    lda #0
    sta ctl_signaling
    sta ctl_error_category
    lda #1
    sta ctl_initialized
    rts

; Root inserts this dispatch before ev_builtin_dispatch, after loading tmp.
ctl_primitive_dispatch:
    ldx #0
ctl_dispatch_loop:
    lda ctl_dispatch_table,x
    ora ctl_dispatch_table+1,x
    beq ctl_dispatch_fallback
    lda ctl_dispatch_table,x
    cmp tmp
    bne ctl_dispatch_next
    lda ctl_dispatch_table+1,x
    cmp tmp+1
    bne ctl_dispatch_next
    lda ctl_dispatch_table+2,x
    sta cont
    lda ctl_dispatch_table+3,x
    sta cont+1
    jmp (cont)
ctl_dispatch_next:
    inx
    inx
    inx
    inx
    bne ctl_dispatch_loop
ctl_dispatch_fallback:
    jmp ev_builtin_dispatch
ctl_dispatch_table:
    .word prim_callcc,ctl_callcc
    .word prim_call_with_values,ctl_call_with_values
    .word prim_dynamic_wind,ctl_dynamic_wind
    .word prim_with_exception_handler,ctl_with_exception_handler
    .word prim_raise,ctl_raise
    .word prim_raise_continuable,ctl_raise_continuable
    .word prim_make_parameter,ctl_make_parameter
    .word prim_parameter_convert,ctl_parameter_convert
    .word prim_error_new,ctl_error
    .word 0

; Entry tokens are intercepted before native primitive JSR dispatch.
prim_callcc:
    rts
prim_call_with_values:
    rts
prim_dynamic_wind:
    rts
prim_with_exception_handler:
    rts
prim_raise:
    rts
prim_raise_continuable:
    rts
prim_make_parameter:
    rts
prim_parameter_convert:
    rts
prim_error_new:
    rts

; Pack the evaluated args as an ordinary single value or a values object.
; A single value is represented directly so ordinary return paths stay cheap.
prim_values:
ctl_pack_values:
    lda args
    cmp #<nil_value
    bne ctl_values_nonempty
    lda args+1
    cmp #>nil_value
    beq ctl_values_many
ctl_values_nonempty:
    ldy #4
    #hlda args
    cmp #<nil_value
    bne ctl_values_many
    iny
    #hlda args
    cmp #>nil_value
    bne ctl_values_many
    ldy #2
    #hlda args
    sta val
    iny
    #hlda args
    sta val+1
    rts
ctl_values_many:
    lda #T_VALUES
    jsr alloc_cell
    ldy #2
    lda args
    #hsta val
    iny
    lda args+1
    #hsta val
    rts

; val -> args, unpacking multiple values and wrapping an ordinary result.
ctl_unpack_values:
    ldy #0
    #hlda val
    cmp #T_VALUES
    beq ctl_unpack_many
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    lda val
    sta args
    lda val+1
    sta args+1
    rts
ctl_unpack_many:
    ldy #2
    #hlda val
    sta args
    iny
    #hlda val
    sta args+1
    rts

ctl_call_with_values:
    jsr ev_take
    lda expr
    sta ev6
    lda expr+1
    sta ev6+1
    jsr ev_one
    lda expr
    ldx expr+1
    jsr stack_push
    lda #<ctl_values_return
    ldx #>ctl_values_return
    jsr stack_push
    lda ev6
    sta proc
    lda ev6+1
    sta proc+1
    lda #<nil_value
    sta args
    lda #>nil_value
    sta args+1
    jmp ev_apply
ctl_values_return:
    jsr stack_pop
    sta proc
    stx proc+1
    jsr ctl_unpack_values
    jmp ev_apply

ctl_callcc:
    jsr ev_one
    lda expr
    sta ev6
    lda expr+1
    sta ev6+1
    ; Build a bottom-first immutable list from top-down raw stack words.
    lda vsp
    sta ctl_stack_position
    lda vsp+1
    sta ctl_stack_position+1
    lda #<nil_value
    sta ctl_snapshot
    lda #>nil_value
    sta ctl_snapshot+1
ctl_capture_loop:
    lda ctl_stack_position
    cmp #<STACK_BASE
    bne ctl_capture_word
    lda ctl_stack_position+1
    cmp #>STACK_BASE
    beq ctl_capture_finish
ctl_capture_word:
    sec
    lda ctl_stack_position
    sbc #2
    sta ctl_stack_position
    lda ctl_stack_position+1
    sbc #0
    sta ctl_stack_position+1
    jsr ctl_stack_read
    lda ctl_snapshot
    sta arg2
    lda ctl_snapshot+1
    sta arg2+1
    jsr cons
    lda val
    sta ctl_snapshot
    lda val+1
    sta ctl_snapshot+1
    jmp ctl_capture_loop
ctl_capture_finish:
    lda #T_CONTINUATION
    jsr alloc_cell
    ldy #2
    lda ctl_snapshot
    #hsta val
    iny
    lda ctl_snapshot+1
    #hsta val
    iny
    lda ctl_winders
    #hsta val
    iny
    lda ctl_winders+1
    #hsta val
    iny
    lda ctl_handlers
    #hsta val
    iny
    lda ctl_handlers+1
    #hsta val
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    lda val
    sta args
    lda val+1
    sta args+1
    lda ev6
    sta proc
    lda ev6+1
    sta proc+1
    jmp ev_apply

; This is a RAW RAM read, deliberately absolute/self-modified so automatic
; object-access rewriting does not treat a native stack address as an object.
ctl_stack_read:
    lda ctl_stack_position
    sta ctl_stack_load_lo+1
    clc
    adc #1
    sta ctl_stack_load_hi+1
    lda ctl_stack_position+1
    sta ctl_stack_load_lo+2
    adc #0
    sta ctl_stack_load_hi+2
ctl_stack_load_lo:
    lda $ffff
    sta arg1
ctl_stack_load_hi:
    lda $ffff
    sta arg1+1
    rts

; Continuation application can supply zero, one, or many values.
ctl_apply_continuation:
    lda proc
    sta ctl_target
    lda proc+1
    sta ctl_target+1
    jsr ctl_pack_values
    lda val
    sta ctl_received
    lda val+1
    sta ctl_received+1
    lda #T_CONTROL
    jsr alloc_cell
    ldy #2
    lda ctl_target
    #hsta val
    iny
    lda ctl_target+1
    #hsta val
    iny
    lda ctl_received
    #hsta val
    iny
    lda ctl_received+1
    #hsta val
    lda val
    sta ctl_work_packet
    lda val+1
    sta ctl_work_packet+1
    jmp ctl_transfer

; Recompute the common winder at every resumed transition. Wind thunks may
; capture/reenter continuations, so the packet is saved on the Scheme stack.
ctl_transfer:
    lda ctl_work_packet
    sta obj
    lda ctl_work_packet+1
    sta obj+1
    ldy #2
    #hlda obj
    sta ctl_target
    iny
    #hlda obj
    sta ctl_target+1
    lda ctl_target
    sta obj
    lda ctl_target+1
    sta obj+1
    ldy #4
    #hlda obj
    sta ctl_node
    iny
    #hlda obj
    sta ctl_node+1
    lda ctl_winders
    sta ctl_common
    lda ctl_winders+1
    sta ctl_common+1
ctl_find_common_outer:
    lda ctl_node
    sta ctl_probe
    lda ctl_node+1
    sta ctl_probe+1
ctl_find_common_inner:
    lda ctl_probe
    cmp ctl_common
    bne ctl_find_common_next
    lda ctl_probe+1
    cmp ctl_common+1
    beq ctl_common_found
ctl_find_common_next:
    lda ctl_probe
    cmp #<nil_value
    bne ctl_find_probe_parent
    lda ctl_probe+1
    cmp #>nil_value
    beq ctl_find_common_parent
ctl_find_probe_parent:
    lda ctl_probe
    sta obj
    lda ctl_probe+1
    sta obj+1
    ldy #4
    #hlda obj
    sta ctl_probe
    iny
    #hlda obj
    sta ctl_probe+1
    jmp ctl_find_common_inner
ctl_find_common_parent:
    lda ctl_common
    sta obj
    lda ctl_common+1
    sta obj+1
    ldy #4
    #hlda obj
    sta ctl_common
    iny
    #hlda obj
    sta ctl_common+1
    jmp ctl_find_common_outer
ctl_common_found:
    lda ctl_winders
    cmp ctl_common
    bne ctl_transfer_exit
    lda ctl_winders+1
    cmp ctl_common+1
    bne ctl_transfer_exit
    lda ctl_node
    cmp ctl_winders
    bne ctl_transfer_enter
    lda ctl_node+1
    cmp ctl_winders+1
    beq ctl_transfer_restore
    jmp ctl_transfer_enter
ctl_transfer_exit:
    lda ctl_winders
    sta obj
    lda ctl_winders+1
    sta obj+1
    ; Leave this dynamic extent before executing its after thunk.
    ldy #4
    #hlda obj
    sta ctl_winders
    iny
    #hlda obj
    sta ctl_winders+1
    ldy #2
    #hlda obj
    sta tmp
    iny
    #hlda obj
    sta tmp+1
    jsr ctl_winder_handlers
    ldy #4
    #hlda tmp
    sta proc
    iny
    #hlda tmp
    sta proc+1
    lda ctl_work_packet
    ldx ctl_work_packet+1
    jsr stack_push
    lda #<ctl_transfer_resume
    ldx #>ctl_transfer_resume
    jsr stack_push
    jmp ctl_call_zero
ctl_transfer_resume:
    jsr stack_pop
    sta ctl_work_packet
    stx ctl_work_packet+1
    jmp ctl_transfer
ctl_transfer_enter:
    ; Select the outermost not-yet-entered node on the target's chain.
    lda ctl_node
    sta obj
    lda ctl_node+1
    sta obj+1
ctl_enter_search:
    ldy #4
    #hlda obj
    sta tmp
    iny
    #hlda obj
    sta tmp+1
    lda tmp
    cmp ctl_winders
    bne ctl_enter_parent
    lda tmp+1
    cmp ctl_winders+1
    beq ctl_enter_selected
ctl_enter_parent:
    lda tmp
    sta obj
    lda tmp+1
    sta obj+1
    jmp ctl_enter_search
ctl_enter_selected:
    lda ctl_work_packet
    ldx ctl_work_packet+1
    jsr stack_push
    lda obj
    ldx obj+1
    jsr stack_push
    ldy #2
    #hlda obj
    sta tmp
    iny
    #hlda obj
    sta tmp+1
    jsr ctl_winder_handlers
    ldy #2
    #hlda tmp
    sta proc
    iny
    #hlda tmp
    sta proc+1
    lda #<ctl_enter_return
    ldx #>ctl_enter_return
    jsr stack_push
    jmp ctl_call_zero
ctl_enter_return:
    jsr stack_pop
    sta ctl_winders
    stx ctl_winders+1
    jsr stack_pop
    sta ctl_work_packet
    stx ctl_work_packet+1
    jmp ctl_transfer
ctl_transfer_restore:
    lda ctl_work_packet
    sta obj
    lda ctl_work_packet+1
    sta obj+1
    ldy #4
    #hlda obj
    sta ctl_received
    iny
    #hlda obj
    sta ctl_received+1
    lda ctl_target
    sta obj
    lda ctl_target+1
    sta obj+1
    ldy #6
    #hlda obj
    sta ctl_handlers
    iny
    #hlda obj
    sta ctl_handlers+1
    ldy #2
    #hlda obj
    sta ctl_cursor
    iny
    #hlda obj
    sta ctl_cursor+1
    lda #<STACK_BASE
    sta vsp
    lda #>STACK_BASE
    sta vsp+1
ctl_restore_words:
    lda ctl_cursor
    cmp #<nil_value
    bne ctl_restore_word
    lda ctl_cursor+1
    cmp #>nil_value
    beq ctl_restore_done
ctl_restore_word:
    lda ctl_cursor
    sta obj
    lda ctl_cursor+1
    sta obj+1
    ldy #2
    #hlda obj
    pha
    iny
    #hlda obj
    tax
    pla
    jsr stack_push
    ldy #4
    #hlda obj
    sta ctl_cursor
    iny
    #hlda obj
    sta ctl_cursor+1
    jmp ctl_restore_words
ctl_restore_done:
    lda ctl_received
    sta val
    lda ctl_received+1
    sta val+1
    jmp ev_return

ctl_dynamic_wind:
    jsr ev_take
    lda expr
    sta ev1
    lda expr+1
    sta ev1+1
    jsr ev_take
    lda expr
    sta ev2
    lda expr+1
    sta ev2+1
    jsr ev_one
    lda #T_WINDER
    jsr alloc_cell
    ldy #2
    lda ev1
    #hsta val
    iny
    lda ev1+1
    #hsta val
    iny
    lda expr
    #hsta val
    iny
    lda expr+1
    #hsta val
    iny
    lda ctl_handlers
    #hsta val
    iny
    lda ctl_handlers+1
    #hsta val
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda ctl_winders
    sta arg2
    lda ctl_winders+1
    sta arg2+1
    jsr cons
    lda val
    ldx val+1
    jsr stack_push
    lda ev2
    ldx ev2+1
    jsr stack_push
    lda #<ctl_wind_before_return
    ldx #>ctl_wind_before_return
    jsr stack_push
    lda ev1
    sta proc
    lda ev1+1
    sta proc+1
    jmp ctl_call_zero
ctl_wind_before_return:
    jsr stack_pop
    sta proc
    stx proc+1
    jsr stack_pop
    sta ctl_winders
    stx ctl_winders+1
    lda ctl_winders
    sta obj
    lda ctl_winders+1
    sta obj+1
    ldy #2
    #hlda obj
    sta tmp
    iny
    #hlda obj
    sta tmp+1
    jsr ctl_winder_handlers
    lda ctl_winders
    ldx ctl_winders+1
    jsr stack_push
    lda #<ctl_wind_body_return
    ldx #>ctl_wind_body_return
    jsr stack_push
    jmp ctl_call_zero
ctl_wind_body_return:
    jsr stack_pop
    sta obj
    stx obj+1
    lda val
    ldx val+1
    jsr stack_push
    ldy #4
    #hlda obj
    sta ctl_winders
    iny
    #hlda obj
    sta ctl_winders+1
    ldy #2
    #hlda obj
    sta tmp
    iny
    #hlda obj
    sta tmp+1
    jsr ctl_winder_handlers
    ldy #4
    #hlda tmp
    sta proc
    iny
    #hlda tmp
    sta proc+1
    lda #<ctl_wind_after_return
    ldx #>ctl_wind_after_return
    jsr stack_push
    jmp ctl_call_zero
ctl_wind_after_return:
    jsr stack_pop
    sta val
    stx val+1
    jmp ev_return
ctl_winder_handlers:
    ldy #6
    #hlda tmp
    sta ctl_handlers
    iny
    #hlda tmp
    sta ctl_handlers+1
    rts
ctl_call_zero:
    lda #<nil_value
    sta args
    lda #>nil_value
    sta args+1
    jmp ev_apply

ctl_with_exception_handler:
    jsr ev_take
    lda expr
    sta arg1
    lda expr+1
    sta arg1+1
    lda ctl_handlers
    sta arg2
    lda ctl_handlers+1
    sta arg2+1
    jsr cons
    lda val
    sta ev6
    lda val+1
    sta ev6+1
    jsr ev_one
    lda ctl_handlers
    ldx ctl_handlers+1
    jsr stack_push
    lda #<ctl_handler_return
    ldx #>ctl_handler_return
    jsr stack_push
    lda ev6
    sta ctl_handlers
    lda ev6+1
    sta ctl_handlers+1
    lda expr
    sta proc
    lda expr+1
    sta proc+1
    jmp ctl_call_zero
ctl_handler_return:
    jsr stack_pop
    sta ctl_handlers
    stx ctl_handlers+1
    jmp ev_return

ctl_raise:
    lda #0
    sta ctl_signal_code
    jsr ev_one
    lda expr
    sta val
    lda expr+1
    sta val+1
    lda #0
    sta ctl_raise_mode
    jmp ctl_raise_value
ctl_raise_continuable:
    lda #0
    sta ctl_signal_code
    jsr ev_one
    lda expr
    sta val
    lda expr+1
    sta val+1
    lda #1
    sta ctl_raise_mode
ctl_raise_value:
    lda ctl_handlers
    cmp #<nil_value
    bne ctl_raise_handler
    lda ctl_handlers+1
    cmp #>nil_value
    beq ctl_unhandled
ctl_raise_handler:
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    lda val
    sta args
    lda val+1
    sta args+1
    lda ctl_handlers
    ldx ctl_handlers+1
    jsr stack_push
    lda ctl_raise_mode
    ldx #0
    jsr stack_push
    lda #<ctl_raise_return
    ldx #>ctl_raise_return
    jsr stack_push
    lda ctl_handlers
    sta obj
    lda ctl_handlers+1
    sta obj+1
    ldy #2
    #hlda obj
    sta proc
    iny
    #hlda obj
    sta proc+1
    iny
    #hlda obj
    sta ctl_handlers
    iny
    #hlda obj
    sta ctl_handlers+1
    ; Preparation is complete: Scheme handlers may signal a distinct error
    ; in the parent handler context without inheriting our construction guard.
    lda #0
    sta ctl_signaling
    jmp ev_apply
ctl_raise_return:
    jsr stack_pop
    sta ctl_raise_mode
    jsr stack_pop
    sta obj
    stx obj+1
    lda ctl_raise_mode
    beq ctl_noncontinuable_return
    lda obj
    sta ctl_handlers
    lda obj+1
    sta ctl_handlers+1
    jmp ev_return
ctl_noncontinuable_return:
    ; Returning from a non-continuable handler raises a fresh error in the
    ; parent handler context, as required by R7RS 6.11.
    lda #ERR_UNSUPPORTED
    jmp ctl_signal_error
ctl_unhandled:
    lda ctl_signal_code
    bne ctl_unhandled_code
    lda #ERR_UNSUPPORTED
ctl_unhandled_code:
    jmp sys_error_fallback

; Hook from sys_error(A=implementation error code). Never returns through
; native helper frames; restore the hardware stack to evaluate's base first.
ctl_signal_error:
    sta ctl_signal_code
    ; Port adapters may have routed a reader/printer operation when it
    ; signaled. Clear that abandoned routing before invoking Scheme code.
    ; ports_reset preserves ctl_error_category for the error object below.
    jsr ports_reset
    jsr rd_reset
    jsr pr_reset
    ; A storage restriction can prevent construction of either the error
    ; object or the handler frame. Do not recursively try to allocate/push it.
    lda ctl_signal_code
    cmp #ERR_HEAP
    beq ctl_signal_fallback
    cmp #ERR_STACK
    beq ctl_signal_fallback
    lda ctl_initialized
    beq ctl_signal_fallback
    lda ctl_signaling
    bne ctl_signal_fallback
    lda ctl_handlers
    cmp #<nil_value
    bne ctl_signal_has_handler
    lda ctl_handlers+1
    cmp #>nil_value
    beq ctl_signal_fallback
ctl_signal_has_handler:
    ldx error_saved_sp
    dex
    dex
    txs
    lda #1
    sta ctl_signaling
    lda #<ctl_default_error_message
    sta strptr
    lda #>ctl_default_error_message
    sta strptr+1
    lda #20
    sta strlen
    lda #T_STRING
    jsr make_text
    lda val
    sta ctl_message
    lda val+1
    sta ctl_message+1
    lda #T_ERROR
    jsr alloc_cell
    ldy #2
    lda ctl_message
    #hsta val
    iny
    lda ctl_message+1
    #hsta val
    iny
    lda #<nil_value
    #hsta val
    iny
    lda #>nil_value
    #hsta val
    iny
    lda ctl_error_category
    #hsta val
    lda #0
    sta ctl_error_category
    sta ctl_raise_mode
    jmp ctl_raise_value
ctl_signal_fallback:
    lda #0
    sta ctl_error_category
    sta ctl_signaling
    lda ctl_signal_code
    jmp sys_error_fallback

ctl_error:
    jsr prim_make_error_object
    lda #0
    sta ctl_raise_mode
    lda #ERR_UNSUPPORTED
    sta ctl_signal_code
    jmp ctl_raise_value
prim_make_error_object:
    jsr ev_take
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    ldy #0
    #hlda obj
    cmp #T_STRING
    bne ev_type_error
    lda #T_ERROR
    jsr alloc_cell
    ldy #2
    lda expr
    #hsta val
    iny
    lda expr+1
    #hsta val
    iny
    lda args
    #hsta val
    iny
    lda args+1
    #hsta val
    rts
prim_error_object_p:
    jsr ev_one
    ldy #0
    #hlda expr
    cmp #T_ERROR
    beq ctl_predicate_true
ctl_predicate_false:
    lda #<false_value
    sta val
    lda #>false_value
    sta val+1
    rts
ctl_predicate_true:
    lda #<true_value
    sta val
    lda #>true_value
    sta val+1
    rts
prim_read_error_p:
    lda #1
    bne ctl_error_kind_p
prim_file_error_p:
    lda #2
ctl_error_kind_p:
    sta ctl_field
    jsr ev_one
    ldy #0
    #hlda expr
    cmp #T_ERROR
    bne ctl_predicate_false
    ldy #6
    #hlda expr
    cmp ctl_field
    beq ctl_predicate_true
    jmp ctl_predicate_false
prim_error_message:
    lda #2
    bne ctl_error_field
prim_error_irritants:
    lda #4
ctl_error_field:
    sta ctl_field
    jsr ev_one
    ldy #0
    #hlda expr
    cmp #T_ERROR
    bne ev_type_error
    ldy ctl_field
    #hlda expr
    sta val
    iny
    #hlda expr
    sta val+1
    rts

ctl_make_parameter:
    jsr ev_take
    lda expr
    sta ev1
    lda expr+1
    sta ev1+1
    lda #<nil_value
    sta ev2
    lda #>nil_value
    sta ev2+1
    lda args
    cmp #<nil_value
    bne ctl_parameter_converter
    lda args+1
    cmp #>nil_value
    beq ctl_parameter_allocate
ctl_parameter_converter:
    jsr ev_one
    lda expr
    sta ev2
    lda expr+1
    sta ev2+1
ctl_parameter_allocate:
    lda #T_PARAMETER
    jsr alloc_cell
    ldy #2
    lda ev1
    #hsta val
    iny
    lda ev1+1
    #hsta val
    iny
    lda ev2
    #hsta val
    iny
    lda ev2+1
    #hsta val
    lda ev2
    cmp #<nil_value
    bne ctl_parameter_convert_initial
    lda ev2+1
    cmp #>nil_value
    beq ctl_parameter_make_done
ctl_parameter_convert_initial:
    lda val
    ldx val+1
    jsr stack_push
    lda #<ctl_parameter_initial_return
    ldx #>ctl_parameter_initial_return
    jsr stack_push
    lda ev2
    sta proc
    lda ev2+1
    sta proc+1
    lda ev1
    sta arg1
    lda ev1+1
    sta arg1+1
    jsr ctl_single_argument
    jmp ev_apply
ctl_parameter_initial_return:
    jsr stack_pop
    sta obj
    stx obj+1
    ldy #2
    lda val
    #hsta obj
    iny
    lda val+1
    #hsta obj
    lda obj
    sta val
    lda obj+1
    sta val+1
ctl_parameter_make_done:
    jmp ev_return

ctl_apply_parameter:
    lda args
    cmp #<nil_value
    bne ctl_parameter_set
    lda args+1
    cmp #>nil_value
    bne ctl_parameter_set
    ldy #2
    #hlda proc
    sta val
    iny
    #hlda proc
    sta val+1
    jmp ev_return
ctl_parameter_set:
    jsr ev_one
    lda proc
    ldx proc+1
    jsr stack_push
    lda #<ctl_parameter_set_return
    ldx #>ctl_parameter_set_return
    jsr stack_push
    lda proc
    sta obj
    lda proc+1
    sta obj+1
    lda expr
    sta val
    lda expr+1
    sta val+1
    jmp ctl_convert_parameter
ctl_parameter_set_return:
    jsr stack_pop
    sta obj
    stx obj+1
    ldy #2
    lda val
    #hsta obj
    iny
    lda val+1
    #hsta obj
    jmp ev_unspecified

; Internal parameterize helpers: conversion once, raw set on wind in/out.
ctl_parameter_convert:
    jsr ev_take
    lda expr
    sta ev6
    lda expr+1
    sta ev6+1
    jsr ev_one
    lda ev6
    sta obj
    lda ev6+1
    sta obj+1
    lda expr
    sta val
    lda expr+1
    sta val+1
ctl_convert_parameter:
    ldy #0
    #hlda obj
    cmp #T_PARAMETER
    bne ev_type_error
    ldy #4
    #hlda obj
    sta proc
    iny
    #hlda obj
    sta proc+1
    lda proc
    cmp #<nil_value
    bne ctl_convert_call
    lda proc+1
    cmp #>nil_value
    beq ctl_convert_identity
ctl_convert_call:
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    jsr ctl_single_argument
    jmp ev_apply
ctl_convert_identity:
    jmp ev_return
prim_parameter_set_raw:
    jsr ev_take
    lda expr
    sta ev6
    lda expr+1
    sta ev6+1
    jsr ev_one
    lda ev6
    sta obj
    lda ev6+1
    sta obj+1
    ldy #0
    #hlda obj
    cmp #T_PARAMETER
    bne ev_type_error
    ldy #2
    lda expr
    #hsta obj
    iny
    lda expr+1
    #hsta obj
    lda #<unspecified_value
    sta val
    lda #>unspecified_value
    sta val+1
    rts
ctl_single_argument:
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    lda val
    sta args
    lda val+1
    sta args+1
    rts

control_roots_begin:
ctl_winders: .word nil_value
ctl_handlers: .word nil_value
ctl_work_packet: .word nil_value
ctl_target: .word nil_value
ctl_received: .word nil_value
ctl_snapshot: .word nil_value
ctl_cursor: .word nil_value
ctl_common: .word nil_value
ctl_node: .word nil_value
ctl_probe: .word nil_value
ctl_message: .word nil_value
control_roots_end:
ctl_stack_position: .word 0
ctl_raise_mode: .byte 0
ctl_signal_code: .byte 0
ctl_signaling: .byte 0
ctl_initialized: .byte 0
ctl_field: .byte 0
; Reader/file-port wrappers set this while signaling their own errors.
ctl_error_category: .byte 0
ctl_default_error_message: .text "implementation error"

; Root registers this alongside the existing native primitive table.
control_primitive_table:
    .null "call/cc"
    .word prim_callcc
    .byte 1,1
    .null "call-with-current-continuation"
    .word prim_callcc
    .byte 1,1
    .null "values"
    .word prim_values
    .byte 0,255
    .null "call-with-values"
    .word prim_call_with_values
    .byte 2,2
    .null "dynamic-wind"
    .word prim_dynamic_wind
    .byte 3,3
    .null "with-exception-handler"
    .word prim_with_exception_handler
    .byte 2,2
    .null "raise"
    .word prim_raise
    .byte 1,1
    .null "raise-continuable"
    .word prim_raise_continuable
    .byte 1,1
    .null "make-parameter"
    .word prim_make_parameter
    .byte 1,2
    .null "%parameter-convert"
    .word prim_parameter_convert
    .byte 2,2
    .null "%parameter-set!"
    .word prim_parameter_set_raw
    .byte 2,2
    .null "error"
    .word prim_error_new
    .byte 1,255
    .null "error-object?"
    .word prim_error_object_p
    .byte 1,1
    .null "error-object-message"
    .word prim_error_message
    .byte 1,1
    .null "error-object-irritants"
    .word prim_error_irritants
    .byte 1,1
    .null "read-error?"
    .word prim_read_error_p
    .byte 1,1
    .null "file-error?"
    .word prim_file_error_p
    .byte 1,1
    .byte 0
