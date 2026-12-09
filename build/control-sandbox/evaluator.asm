; Explicit continuation stack: every tail expression jumps to ev_eval.
; No hardware call frame survives a Scheme procedure call.
evaluate:
    lda #<ev_done
    ldx #>ev_done
    jsr stack_push
    jmp ev_eval
ev_done:
    rts
ev_return:
    jsr stack_pop
    sta cont
    stx cont+1
    jmp (cont)
ev_eval:
    lda expr
    sta val
    lda expr+1
    sta val+1
    ldy #0
    lda (expr),y
    cmp #T_SYMBOL
    beq ev_symbol
    cmp #T_PAIR
    bne ev_return
    ldy #2
    lda (expr),y
    sta proc
    iny
    lda (expr),y
    sta proc+1
    iny
    lda (expr),y
    sta args
    iny
    lda (expr),y
    sta args+1
    ; Interning gives identifier identity; syntax is dispatched before operator evaluation.
    ldx #0
ev_syntax_loop:
    lda syntax_dispatch,x
    ora syntax_dispatch+1,x
    beq ev_application
    lda syntax_dispatch,x
    sta tmp
    lda syntax_dispatch+1,x
    sta tmp+1
    ldy #0
    lda (tmp),y
    cmp proc
    bne ev_syntax_next
    iny
    lda (tmp),y
    cmp proc+1
    bne ev_syntax_next
    lda syntax_dispatch+2,x
    sta tmp
    lda syntax_dispatch+3,x
    sta tmp+1
    jmp (tmp)
ev_syntax_next:
    inx
    inx
    inx
    inx
    bne ev_syntax_loop
ev_symbol:
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    jsr find_binding
    bcs ev_unbound
    ldy #4
    lda (tmp),y
    sta val
    iny
    lda (tmp),y
    sta val+1
    jmp ev_return
ev_unbound:
    lda #ERR_UNBOUND
    jmp sys_error
ev_syntax_error:
    lda #ERR_SYNTAX
    jmp sys_error
ev_type_error:
    lda #ERR_TYPE
    jmp sys_error
ev_arity_error:
    lda #ERR_ARITY
    jmp sys_error

; Validate args as exactly one item and return its car in expr.
ev_one:
    jsr ev_take
    jsr ev_require_end
    rts
ev_take:
    ldy #0
    lda (args),y
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #2
    lda (args),y
    sta expr
    iny
    lda (args),y
    sta expr+1
    iny
    lda (args),y
    tax
    iny
    lda (args),y
    sta args+1
    stx args
    rts
ev_require_end:
    lda args
    cmp #<nil_value
    bne ev_syntax_error
    lda args+1
    cmp #>nil_value
    bne ev_syntax_error
    rts
ev_quote:
    jsr ev_one
    lda expr
    sta val
    lda expr+1
    sta val+1
    jmp ev_return
ev_if:
    jsr ev_take
    lda env
    ldx env+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda #<ev_if_return
    ldx #>ev_if_return
    jsr stack_push
    jmp ev_eval
ev_if_return:
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta env
    stx env+1
    jsr ev_is_false
    php
    jsr ev_take
    plp
    bne ev_if_true
    lda args
    cmp #<nil_value
    bne ev_if_else
    lda args+1
    cmp #>nil_value
    beq ev_unspecified
ev_if_else:
    jsr ev_one
    jmp ev_eval
ev_if_true:
    ; Optional alternate must be zero or one forms.
    lda expr
    sta ev1
    lda expr+1
    sta ev1+1
    lda args
    cmp #<nil_value
    bne ev_if_validate
    lda args+1
    cmp #>nil_value
    beq ev_eval
ev_if_validate:
    jsr ev_one
    lda ev1
    sta expr
    lda ev1+1
    sta expr+1
    jmp ev_eval
ev_is_false:
    lda val
    cmp #<false_value
    bne ev_false_done
    lda val+1
    cmp #>false_value
ev_false_done:
    rts
ev_unspecified:
    lda #<unspecified_value
    sta val
    lda #>unspecified_value
    sta val+1
    jmp ev_return
ev_begin:
ev_sequence:
    lda args
    cmp #<nil_value
    bne ev_sequence_next
    lda args+1
    cmp #>nil_value
    beq ev_unspecified
ev_sequence_next:
    jsr ev_take
    lda args
    cmp #<nil_value
    bne ev_sequence_save
    lda args+1
    cmp #>nil_value
    beq ev_eval
ev_sequence_save:
    lda env
    ldx env+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda #<ev_sequence_return
    ldx #>ev_sequence_return
    jsr stack_push
    jmp ev_eval
ev_sequence_return:
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta env
    stx env+1
    jmp ev_sequence
ev_lambda:
    jsr ev_take
    ; expr=params, args=body, env=captured environment.
ev_make_closure:
    lda args
    cmp #<nil_value
    bne ev_closure_alloc
    lda args+1
    cmp #>nil_value
    beq ev_syntax_error
ev_closure_alloc:
    lda #T_CLOSURE
    jsr alloc_cell
    ldy #2
    lda expr
    sta (val),y
    iny
    lda expr+1
    sta (val),y
    iny
    lda args
    sta (val),y
    iny
    lda args+1
    sta (val),y
    iny
    lda env
    sta (val),y
    iny
    lda env+1
    sta (val),y
    rts
ev_lambda_dispatch:
    jsr ev_lambda
    jmp ev_return
ev_define:
    jsr ev_take
    ldy #0
    lda (expr),y
    cmp #T_PAIR
    beq ev_define_function
    cmp #T_SYMBOL
    bne ev_syntax_error
    lda expr
    ldx expr+1
    jsr stack_push
    lda env
    ldx env+1
    jsr stack_push
    jsr ev_one
    lda #<ev_define_return
    ldx #>ev_define_return
    jsr stack_push
    jmp ev_eval
ev_define_function:
    ldy #2
    lda (expr),y
    sta ev6
    iny
    lda (expr),y
    sta ev6+1
    iny
    lda (expr),y
    tax
    iny
    lda (expr),y
    sta expr+1
    stx expr
    jsr ev_make_closure
    lda ev6
    sta obj
    lda ev6+1
    sta obj+1
    jsr bind_define
    jmp ev_unspecified
ev_define_return:
    jsr stack_pop
    sta env
    stx env+1
    jsr stack_pop
    sta obj
    stx obj+1
    jsr bind_define
    jmp ev_unspecified
ev_set:
    jsr ev_take
    ldy #0
    lda (expr),y
    cmp #T_SYMBOL
    bne ev_syntax_error
    lda expr
    ldx expr+1
    jsr stack_push
    lda env
    ldx env+1
    jsr stack_push
    jsr ev_one
    lda #<ev_set_return
    ldx #>ev_set_return
    jsr stack_push
    jmp ev_eval
ev_set_return:
    jsr stack_pop
    sta env
    stx env+1
    jsr stack_pop
    sta obj
    stx obj+1
    jsr find_binding
    bcs ev_unbound
    ldy #4
    lda val
    sta (tmp),y
    iny
    lda val+1
    sta (tmp),y
    jmp ev_unspecified

; obj=symbol, env=current, tmp=binding pair or carry=set.
find_binding:
    lda env
    sta ev4
    lda env+1
    sta ev4+1
find_env:
    lda ev4
    cmp #<nil_value
    bne find_frame
    lda ev4+1
    cmp #>nil_value
    beq find_missing
find_frame:
    ldy #2
    lda (ev4),y
    sta ev5
    iny
    lda (ev4),y
    sta ev5+1
find_entry:
    lda ev5
    cmp #<nil_value
    bne find_entry_pair
    lda ev5+1
    cmp #>nil_value
    beq find_parent
find_entry_pair:
    ldy #2
    lda (ev5),y
    sta tmp
    iny
    lda (ev5),y
    sta tmp+1
    ldy #2
    lda (tmp),y
    cmp obj
    bne find_next
    iny
    lda (tmp),y
    cmp obj+1
    bne find_next
    clc
    rts
find_next:
    ldy #4
    lda (ev5),y
    tax
    iny
    lda (ev5),y
    sta ev5+1
    stx ev5
    jmp find_entry
find_parent:
    ldy #4
    lda (ev4),y
    tax
    iny
    lda (ev4),y
    sta ev4+1
    stx ev4
    jmp find_env
find_missing:
    sec
    rts

; Define/update only the current frame. Preserves ev1..ev3/ev6, env.
bind_define:
    ldy #0
    lda (obj),y
    cmp #T_SYMBOL
    bne ev_syntax_error
    lda val
    sta ev3
    lda val+1
    sta ev3+1
    ldy #2
    lda (env),y
    sta ev5
    iny
    lda (env),y
    sta ev5+1
bind_search:
    lda ev5
    cmp #<nil_value
    bne bind_check
    lda ev5+1
    cmp #>nil_value
    beq bind_new
bind_check:
    ldy #2
    lda (ev5),y
    sta tmp
    iny
    lda (ev5),y
    sta tmp+1
    ldy #2
    lda (tmp),y
    cmp obj
    bne bind_next
    iny
    lda (tmp),y
    cmp obj+1
    beq bind_update
bind_next:
    ldy #4
    lda (ev5),y
    tax
    iny
    lda (ev5),y
    sta ev5+1
    stx ev5
    jmp bind_search
bind_update:
    ldy #4
    lda val
    sta (tmp),y
    iny
    lda val+1
    sta (tmp),y
    rts
bind_new:
    lda obj
    sta arg1
    lda obj+1
    sta arg1+1
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    jsr cons
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    ldy #2
    lda (env),y
    sta arg2
    iny
    lda (env),y
    sta arg2+1
    jsr cons
    ldy #2
    lda val
    sta (env),y
    iny
    lda val+1
    sta (env),y
    lda ev3
    sta val
    lda ev3+1
    sta val+1
    rts

; Evaluate operator, then operands from left to right.
ev_application:
    lda env
    ldx env+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda #<ev_operator_return
    ldx #>ev_operator_return
    jsr stack_push
    lda proc
    sta expr
    lda proc+1
    sta expr+1
    jmp ev_eval
ev_operator_return:
    lda val
    sta proc
    lda val+1
    sta proc+1
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta env
    stx env+1
    lda #<nil_value
    sta ev1
    lda #>nil_value
    sta ev1+1
ev_operands:
    lda args
    cmp #<nil_value
    bne ev_operand_next
    lda args+1
    cmp #>nil_value
    beq ev_operands_done
ev_operand_next:
    jsr ev_take
    lda proc
    ldx proc+1
    jsr stack_push
    lda env
    ldx env+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda ev1
    ldx ev1+1
    jsr stack_push
    lda #<ev_operand_return
    ldx #>ev_operand_return
    jsr stack_push
    jmp ev_eval
ev_operand_return:
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    jsr stack_pop
    sta arg2
    stx arg2+1
    jsr cons
    lda val
    sta ev1
    lda val+1
    sta ev1+1
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta env
    stx env+1
    jsr stack_pop
    sta proc
    stx proc+1
    jmp ev_operands
ev_operands_done:
    lda ev1
    sta arg1
    lda ev1+1
    sta arg1+1
    jsr ev_reverse
    lda val
    sta args
    lda val+1
    sta args+1
ev_apply:
    jsr ev_validate_arguments
    ldy #0
    lda (proc),y
    cmp #T_CONTINUATION
    beq ctl_apply_continuation
    cmp #T_PARAMETER
    beq ctl_apply_parameter
    cmp #T_CLOSURE
    beq ev_apply_closure
    cmp #T_PRIM
    bne ev_type_error
    lda args
    sta ev1
    lda args+1
    sta ev1+1
    ldx #0
ev_count_args:
    lda ev1
    cmp #<nil_value
    bne ev_count_next
    lda ev1+1
    cmp #>nil_value
    beq ev_count_done
ev_count_next:
    inx
    beq ev_arity_error
    ldy #4
    lda (ev1),y
    pha
    iny
    lda (ev1),y
    sta ev1+1
    pla
    sta ev1
    jmp ev_count_args
ev_count_done:
    txa
    ldy #4
    cmp (proc),y
    bcc ev_arity_error
    iny
    lda (proc),y
    cmp #255
    beq ev_primitive
    sta ev2
    txa
    cmp ev2
    beq ev_primitive
    bcs ev_arity_error
ev_primitive:
    ldy #2
    lda (proc),y
    sta tmp
    iny
    lda (proc),y
    sta tmp+1
    jmp ctl_primitive_dispatch
ev_builtin_dispatch:
    lda tmp
    cmp #<prim_apply
    bne ev_not_apply
    lda tmp+1
    cmp #>prim_apply
    beq ev_apply_builtin
ev_not_apply:
    lda tmp
    cmp #<prim_eval
    bne ev_regular_primitive
    lda tmp+1
    cmp #>prim_eval
    beq ev_eval_builtin
ev_regular_primitive:
    jsr ev_primitive_call
    jmp ev_return
ev_primitive_call:
    jmp (tmp)
; In particular APPLY must reject dotted/cyclic final argument lists.
ev_validate_arguments:
    lda args
    sta ev1
    lda args+1
    sta ev1+1
    ldx #0
ev_validate_loop:
    lda ev1
    cmp #<nil_value
    bne ev_validate_pair
    lda ev1+1
    cmp #>nil_value
    beq ev_validate_done
ev_validate_pair:
    inx
    beq ev_arity_error
    ldy #0
    lda (ev1),y
    cmp #T_PAIR
    bne ev_type_error
    ldy #4
    lda (ev1),y
    pha
    iny
    lda (ev1),y
    sta ev1+1
    pla
    sta ev1
    jmp ev_validate_loop
ev_validate_done:
    rts
ev_apply_closure:
    ldy #6
    lda (proc),y
    sta ev2
    iny
    lda (proc),y
    sta ev2+1
    lda #T_ENV
    jsr alloc_cell
    lda val
    sta env
    lda val+1
    sta env+1
    ldy #2
    lda #<nil_value
    sta (env),y
    iny
    lda #>nil_value
    sta (env),y
    iny
    lda ev2
    sta (env),y
    iny
    lda ev2+1
    sta (env),y
    ldy #2
    lda (proc),y
    sta ev1
    iny
    lda (proc),y
    sta ev1+1
ev_bind_params:
    lda ev1
    cmp #<nil_value
    bne ev_bind_param
    lda ev1+1
    cmp #>nil_value
    beq ev_bind_finished
ev_bind_param:
    ldy #0
    lda (ev1),y
    cmp #T_SYMBOL
    beq ev_bind_rest
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #0
    lda (args),y
    cmp #T_PAIR
    bne ev_arity_error
    ldy #2
    lda (ev1),y
    sta obj
    lda (args),y
    sta val
    iny
    lda (ev1),y
    sta obj+1
    lda (args),y
    sta val+1
    jsr bind_define
    ldy #4
    lda (ev1),y
    tax
    iny
    lda (ev1),y
    sta ev1+1
    stx ev1
    ldy #4
    lda (args),y
    tax
    iny
    lda (args),y
    sta args+1
    stx args
    jmp ev_bind_params
ev_bind_rest:
    lda ev1
    sta obj
    lda ev1+1
    sta obj+1
    lda args
    sta val
    lda args+1
    sta val+1
    jsr bind_define
    lda #<nil_value
    sta args
    lda #>nil_value
    sta args+1
ev_bind_finished:
    lda args
    cmp #<nil_value
    bne ev_arity_error
    lda args+1
    cmp #>nil_value
    bne ev_arity_error
    ldy #4
    lda (proc),y
    sta args
    iny
    lda (proc),y
    sta args+1
    jmp ev_sequence

; Non-destructive reverse, arg1=list -> val. Preserves ev1..ev6.
ev_reverse:
    lda arg1
    sta obj
    lda arg1+1
    sta obj+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
ev_reverse_loop:
    lda obj
    cmp #<nil_value
    bne ev_reverse_pair
    lda obj+1
    cmp #>nil_value
    beq ev_reverse_done
ev_reverse_pair:
    ldy #0
    lda (obj),y
    cmp #T_PAIR
    bne ev_type_error
    ldy #2
    lda (obj),y
    sta arg1
    iny
    lda (obj),y
    sta arg1+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    ldy #4
    lda (obj),y
    tax
    iny
    lda (obj),y
    sta obj+1
    stx obj
    jmp ev_reverse_loop
ev_reverse_done:
    lda arg2
    sta val
    lda arg2+1
    sta val+1
    rts

ev_and:
    lda #0
    sta ev6
    jmp ev_boolean
ev_or:
    lda #1
    sta ev6
ev_boolean:
    lda args
    cmp #<nil_value
    bne ev_boolean_next
    lda args+1
    cmp #>nil_value
    bne ev_boolean_next
    lda ev6
    beq ev_return_true
    lda #<false_value
    sta val
    lda #>false_value
    sta val+1
    jmp ev_return
ev_return_true:
    lda #<true_value
    sta val
    lda #>true_value
    sta val+1
    jmp ev_return
ev_boolean_next:
    jsr ev_take
    lda args
    cmp #<nil_value
    bne ev_boolean_save
    lda args+1
    cmp #>nil_value
    beq ev_eval
ev_boolean_save:
    lda env
    ldx env+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda ev6
    ldx #0
    jsr stack_push
    lda #<ev_boolean_return
    ldx #>ev_boolean_return
    jsr stack_push
    jmp ev_eval
ev_boolean_return:
    jsr stack_pop
    sta ev6
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta env
    stx env+1
    jsr ev_is_false
    bne ev_boolean_truthy
    lda ev6
    beq ev_return
    jmp ev_boolean
ev_boolean_truthy:
    lda ev6
    bne ev_return
    jmp ev_boolean

; LET is lowered to direct closure application, retaining tail position.
ev_let:
    jsr ev_take
    lda #<nil_value
    sta ev6
    lda #>nil_value
    sta ev6+1
    ldy #0
    lda (expr),y
    cmp #T_SYMBOL
    bne ev_let_bindings
    lda expr
    sta ev6
    lda expr+1
    sta ev6+1
    jsr ev_take
ev_let_bindings:
    lda expr
    sta ev4
    lda expr+1
    sta ev4+1
    lda args
    sta ev5
    lda args+1
    sta ev5+1
    lda #<nil_value
    sta ev1
    sta ev2
    lda #>nil_value
    sta ev1+1
    sta ev2+1
ev_let_loop:
    lda ev4
    cmp #<nil_value
    bne ev_let_entry
    lda ev4+1
    cmp #>nil_value
    beq ev_let_finish
ev_let_entry:
    ldy #0
    lda (ev4),y
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #2
    lda (ev4),y
    sta args
    iny
    lda (ev4),y
    sta args+1
    jsr ev_take
    ldy #0
    lda (expr),y
    cmp #T_SYMBOL
    bne ev_syntax_error
    lda expr
    sta arg1
    lda expr+1
    sta arg1+1
    lda ev1
    sta arg2
    lda ev1+1
    sta arg2+1
    jsr cons
    lda val
    sta ev1
    lda val+1
    sta ev1+1
    jsr ev_one
    lda expr
    sta arg1
    lda expr+1
    sta arg1+1
    lda ev2
    sta arg2
    lda ev2+1
    sta arg2+1
    jsr cons
    lda val
    sta ev2
    lda val+1
    sta ev2+1
    ldy #4
    lda (ev4),y
    tax
    iny
    lda (ev4),y
    sta ev4+1
    stx ev4
    jmp ev_let_loop
ev_let_finish:
    lda ev1
    sta arg1
    lda ev1+1
    sta arg1+1
    jsr ev_reverse
    lda val
    sta expr
    lda val+1
    sta expr+1
    lda ev5
    sta args
    lda ev5+1
    sta args+1
    ; Named let gets a private recursive binding frame.
    lda ev6
    cmp #<nil_value
    bne ev_let_named
    lda ev6+1
    cmp #>nil_value
    beq ev_let_closure
ev_let_named:
    lda env
    ldx env+1
    jsr stack_push
    lda #T_ENV
    jsr alloc_cell
    ldy #2
    lda #<nil_value
    sta (val),y
    iny
    lda #>nil_value
    sta (val),y
    iny
    lda env
    sta (val),y
    iny
    lda env+1
    sta (val),y
    lda val
    sta env
    lda val+1
    sta env+1
    jsr ev_make_closure
    lda ev6
    sta obj
    lda ev6+1
    sta obj+1
    ; bind_define clobbers ev3..ev5 but retains ev2 and resulting val.
    jsr bind_define
    jsr stack_pop
    sta env
    stx env+1
    jmp ev_let_application
ev_let_closure:
    jsr ev_make_closure
ev_let_application:
    lda val
    sta ev1
    lda val+1
    sta ev1+1
    lda ev2
    sta arg1
    lda ev2+1
    sta arg1+1
    jsr ev_reverse
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    lda ev1
    sta arg1
    lda ev1+1
    sta arg1+1
    jsr cons
    lda val
    sta expr
    lda val+1
    sta expr+1
    jmp ev_eval

ev_apply_builtin:
    jsr ev_take
    lda expr
    sta proc
    lda expr+1
    sta proc+1
    lda #<nil_value
    sta ev1
    lda #>nil_value
    sta ev1+1
ev_apply_splice:
    jsr ev_take
    lda args
    cmp #<nil_value
    bne ev_apply_prefix
    lda args+1
    cmp #>nil_value
    beq ev_apply_last
ev_apply_prefix:
    lda expr
    sta arg1
    lda expr+1
    sta arg1+1
    lda ev1
    sta arg2
    lda ev1+1
    sta arg2+1
    jsr cons
    lda val
    sta ev1
    lda val+1
    sta ev1+1
    jmp ev_apply_splice
ev_apply_last:
    ; expr=final list, ev1=reversed fixed arguments. Copy prefix onto final list.
    lda expr
    sta arg2
    lda expr+1
    sta arg2+1
ev_apply_prepend:
    lda ev1
    cmp #<nil_value
    bne ev_apply_prepend_one
    lda ev1+1
    cmp #>nil_value
    beq ev_apply_ready
ev_apply_prepend_one:
    ldy #2
    lda (ev1),y
    sta arg1
    iny
    lda (ev1),y
    sta arg1+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    ldy #4
    lda (ev1),y
    tax
    iny
    lda (ev1),y
    sta ev1+1
    stx ev1
    jmp ev_apply_prepend
ev_apply_ready:
    lda arg2
    sta args
    lda arg2+1
    sta args+1
    jmp ev_apply
ev_eval_builtin:
    jsr ev_take
    lda global_env
    sta env
    lda global_env+1
    sta env+1
    jmp ev_eval
prim_apply:
prim_eval:
    rts
prim_error:
    lda #ERR_UNSUPPORTED
    jmp sys_error
ev_unsupported:
    lda #ERR_UNSUPPORTED
    jmp sys_error

sym_quote: .word 0
sym_if: .word 0
sym_begin: .word 0
sym_lambda: .word 0
sym_define: .word 0
sym_set: .word 0
sym_and: .word 0
sym_or: .word 0
sym_let: .word 0
sym_letstar: .word 0
sym_letrec: .word 0
sym_cond: .word 0
sym_import: .word 0
sym_quasiquote: .word 0
syntax_names:
.null "quote"
.word sym_quote
.null "if"
.word sym_if
.null "begin"
.word sym_begin
.null "lambda"
.word sym_lambda
.null "define"
.word sym_define
.null "set!"
.word sym_set
.null "and"
.word sym_and
.null "or"
.word sym_or
.null "let"
.word sym_let
.null "let*"
.word sym_letstar
.null "letrec"
.word sym_letrec
.null "cond"
.word sym_cond
.null "import"
.word sym_import
.null "quasiquote"
.word sym_quasiquote
.null "else"
.word sym_else
.null "=>"
.word sym_arrow
.null "when"
.word sym_when
.null "unless"
.word sym_unless
.null "unquote"
.word sym_unquote
.null "unquote-splicing"
.word sym_unquote_splicing
.byte 0
syntax_dispatch:
.word sym_quote,ev_quote, sym_if,ev_if, sym_begin,ev_begin
.word sym_lambda,ev_lambda_dispatch, sym_define,ev_define, sym_set,ev_set
.word sym_and,ev_and, sym_or,ev_or, sym_let,ev_let
.word sym_letstar,ev_letstar, sym_letrec,ev_letrec, sym_cond,ev_cond
.word sym_when,ev_when,sym_unless,ev_unless
.word sym_import,ev_unsupported, sym_quasiquote,ev_quasiquote
.word 0
