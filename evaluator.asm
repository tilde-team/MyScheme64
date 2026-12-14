; Explicit continuation stack: every tail expression jumps to ev_eval.
; No hardware call frame survives a Scheme procedure call.
evaluate:
    lda #<ev_done
    ldx #>ev_done
    jsr stack_push
    jmp ev_eval
; A source program is one continuation sequence. Capturing a continuation
; preserves its remaining top-level commands rather than a mutable cursor.
evaluate_program:
    lda #<ev_done
    ldx #>ev_done
    jsr stack_push
ev_program_sequence:
    jsr ev_take
    lda args
    cmp #<nil_value
    bne ev_program_save
    lda args+1
    cmp #>nil_value
    beq ev_eval
ev_program_save:
    lda env
    ldx env+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda #<ev_program_after
    ldx #>ev_program_after
    jsr stack_push
    jmp ev_eval
ev_program_after:
    jsr run_record_result
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta env
    stx env+1
    jmp ev_program_sequence
ev_done:
    rts
ev_return:
    jsr stack_pop
    sta cont
    stx cont+1
    jmp (cont)
ev_eval:
    jsr time_poll
    lda expr
    sta val
    lda expr+1
    sta val+1
    ldy #0
    #hlda expr
    cmp #T_SYMBOL
    beq ev_symbol
    cmp #T_IDENTIFIER
    beq ev_symbol
    cmp #T_VECTOR
    beq ev_quote_compound
    cmp #T_PAIR
    bne ev_return
    ldy #2
    #hlda expr
    sta proc
    iny
    #hlda expr
    sta proc+1
    iny
    #hlda expr
    sta args
    iny
    #hlda expr
    sta args+1
    ldy #0
    #hlda proc
    cmp #T_SYMBOL
    beq ev_find_syntax
    cmp #T_IDENTIFIER
    bne ev_application
ev_find_syntax:
    lda proc
    sta obj
    lda proc+1
    sta obj+1
    jsr find_binding
    bcs ev_application
    ldy #4
    #hlda tmp
    sta tmp2
    iny
    #hlda tmp
    sta tmp2+1
    ldy #0
    #hlda tmp2
    cmp #T_CORE
    beq ev_core_syntax
    cmp #T_SYNTAX
    bne ev_application
    lda tmp2
    sta proc
    lda tmp2+1
    sta proc+1
    jmp mx_expand
ev_core_syntax:
    ldy #2
    #hlda tmp2
    sta tmp
    iny
    #hlda tmp2
    sta tmp+1
    jmp (tmp)
ev_symbol:
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    jsr find_binding
    bcs ev_unbound
    ldy #4
    #hlda tmp
    sta val
    iny
    #hlda tmp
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
    #hlda args
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #2
    #hlda args
    sta expr
    iny
    #hlda args
    sta expr+1
    iny
    #hlda args
    tax
    iny
    #hlda args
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
    ldy #0
    #hlda val
    cmp #T_IDENTIFIER
    beq ev_quote_identifier
    cmp #T_PAIR
    beq ev_quote_compound
    cmp #T_VECTOR
    bne ev_return
ev_quote_compound:
    lda bootstrap_source_active
    bne ev_return
    jsr graph_scan
    lda graph_identifiers
    beq ev_return
    lda quote_normalizer_name
    sta obj
    lda quote_normalizer_name+1
    sta obj+1
    jsr find_binding
    bcs ev_return
    ldy #4
    #hlda tmp
    sta proc
    iny
    #hlda tmp
    sta proc+1
    lda expr
    sta arg1
    lda expr+1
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
    jmp ev_apply
ev_quote_identifier:
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    jsr mx_identifier_symbol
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
    iny
    lda env
    #hsta val
    iny
    lda env+1
    #hsta val
    rts
ev_lambda_dispatch:
    jsr ev_lambda
    jmp ev_return
ev_define:
    jsr ev_take
    ldy #0
    #hlda expr
    cmp #T_PAIR
    beq ev_define_function
    cmp #T_SYMBOL
    beq ev_define_identifier
    cmp #T_IDENTIFIER
    bne ev_syntax_error
ev_define_identifier:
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
    #hlda expr
    sta ev6
    iny
    #hlda expr
    sta ev6+1
    iny
    #hlda expr
    tax
    iny
    #hlda expr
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
    #hlda expr
    cmp #T_SYMBOL
    beq ev_set_identifier
    cmp #T_IDENTIFIER
    bne ev_syntax_error
ev_set_identifier:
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
    lda binding_readonly
    bne ev_syntax_error
    ldy #4
    lda val
    #hsta tmp
    iny
    lda val+1
    #hsta tmp
    jmp ev_unspecified

; obj=symbol, env=current, tmp=binding pair or carry=set.
find_binding:
    lda #0
    sta binding_readonly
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
    jsr bootstrap_index_lookup
    bcc find_frame_normal
    lda tmp
    ora tmp+1
    beq find_parent
    jmp find_follow_alias
find_frame_normal:
    jsr lookup_cached
    bcs find_follow_alias
    ldy #2
    #hlda ev4
    sta ev5
    iny
    #hlda ev4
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
    #hlda ev5
    sta tmp
    iny
    #hlda ev5
    sta tmp+1
    ldy #2
    #hlda tmp
    cmp obj
    bne find_next
    iny
    #hlda tmp
    cmp obj+1
    bne find_next
    jsr lookup_store
find_follow_alias:
    ldy #4
    #hlda tmp
    sta tmp2
    iny
    #hlda tmp
    sta tmp2+1
    ldy #0
    #hlda tmp2
    cmp #T_LOCATION
    bne find_success
    inc binding_readonly
    ldy #2
    #hlda tmp2
    sta tmp
    iny
    #hlda tmp2
    sta tmp+1
    jmp find_follow_alias
find_success:
    clc
    rts
find_next:
    ldy #4
    #hlda ev5
    tax
    iny
    #hlda ev5
    sta ev5+1
    stx ev5
    jmp find_entry
find_parent:
    ldy #4
    #hlda ev4
    tax
    iny
    #hlda ev4
    sta ev4+1
    stx ev4
    jmp find_env
find_missing:
    ldy #0
    #hlda obj
    cmp #T_IDENTIFIER
    bne find_really_missing
    ldy #4
    #hlda obj
    sta ev4
    iny
    #hlda obj
    sta ev4+1
    ldy #2
    #hlda obj
    tax
    iny
    #hlda obj
    sta obj+1
    stx obj
    jmp find_env
find_really_missing:
    sec
    rts

; Define/update only the current frame. Preserves ev1..ev3/ev6, env.
bind_define:
    ldy #0
    #hlda obj
    cmp #T_SYMBOL
    beq bind_identifier_ok
    cmp #T_IDENTIFIER
    bne ev_syntax_error
bind_identifier_ok:
    lda val
    sta ev3
    lda val+1
    sta ev3+1
    lda env
    sta ev4
    lda env+1
    sta ev4+1
    jsr bootstrap_index_lookup
    bcc bind_normal
    lda tmp
    ora tmp+1
    beq bind_new
    jmp bind_update
bind_normal:
    ldy #2
    #hlda env
    sta ev5
    iny
    #hlda env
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
    #hlda ev5
    sta tmp
    iny
    #hlda ev5
    sta tmp+1
    ldy #2
    #hlda tmp
    cmp obj
    bne bind_next
    iny
    #hlda tmp
    cmp obj+1
    beq bind_update
bind_next:
    ldy #4
    #hlda ev5
    tax
    iny
    #hlda ev5
    sta ev5+1
    stx ev5
    jmp bind_search
bind_update:
    ldy #4
    lda val
    #hsta tmp
    iny
    lda val+1
    #hsta tmp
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
    #hlda env
    sta arg2
    iny
    #hlda env
    sta arg2+1
    jsr cons
    ldy #2
    lda val
    #hsta env
    iny
    lda val+1
    #hsta env
    jsr bootstrap_index_store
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
    #hlda proc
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
    #hlda ev1
    pha
    iny
    #hlda ev1
    sta ev1+1
    pla
    sta ev1
    jmp ev_count_args
ev_count_done:
    txa
    ldy #4
    #hcmp proc
    bcc ev_arity_error
    iny
    #hlda proc
    cmp #255
    beq ev_primitive
    sta ev2
    txa
    cmp ev2
    beq ev_primitive
    bcs ev_arity_error
ev_primitive:
    ldy #2
    #hlda proc
    sta tmp
    iny
    #hlda proc
    sta tmp+1
    jmp ctl_primitive_dispatch
ev_builtin_dispatch:
    lda tmp
    cmp #<prim_eval_in
    bne ev_not_eval_in
    lda tmp+1
    cmp #>prim_eval_in
    beq ev_eval_in_builtin
ev_not_eval_in:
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
    #hlda ev1
    cmp #T_PAIR
    bne ev_type_error
    ldy #4
    #hlda ev1
    pha
    iny
    #hlda ev1
    sta ev1+1
    pla
    sta ev1
    jmp ev_validate_loop
ev_validate_done:
    rts
ev_apply_closure:
    ldy #6
    #hlda proc
    sta ev2
    iny
    #hlda proc
    sta ev2+1
    lda #T_ENV
    jsr alloc_cell
    lda val
    sta env
    lda val+1
    sta env+1
    ldy #2
    lda #<nil_value
    #hsta env
    iny
    lda #>nil_value
    #hsta env
    iny
    lda ev2
    #hsta env
    iny
    lda ev2+1
    #hsta env
    ldy #2
    #hlda proc
    sta ev1
    iny
    #hlda proc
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
    #hlda ev1
    cmp #T_SYMBOL
    beq ev_bind_rest
    cmp #T_IDENTIFIER
    beq ev_bind_rest
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #0
    #hlda args
    cmp #T_PAIR
    bne ev_arity_error
    ldy #2
    #hlda ev1
    sta obj
    #hlda args
    sta val
    iny
    #hlda ev1
    sta obj+1
    #hlda args
    sta val+1
    jsr bind_define
    ldy #4
    #hlda ev1
    tax
    iny
    #hlda ev1
    sta ev1+1
    stx ev1
    ldy #4
    #hlda args
    tax
    iny
    #hlda args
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
    #hlda proc
    sta args
    iny
    #hlda proc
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
    #hlda obj
    cmp #T_PAIR
    bne ev_type_error
    ldy #2
    #hlda obj
    sta arg1
    iny
    #hlda obj
    sta arg1+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    ldy #4
    #hlda obj
    tax
    iny
    #hlda obj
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
    #hlda expr
    cmp #T_SYMBOL
    beq ev_let_name
    cmp #T_IDENTIFIER
    bne ev_let_bindings
ev_let_name:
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
    #hlda ev4
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #2
    #hlda ev4
    sta args
    iny
    #hlda ev4
    sta args+1
    jsr ev_take
    ldy #0
    #hlda expr
    cmp #T_SYMBOL
    beq ev_let_id_ok
    cmp #T_IDENTIFIER
    bne ev_syntax_error
ev_let_id_ok:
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
    #hlda ev4
    tax
    iny
    #hlda ev4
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
    #hsta val
    iny
    lda #>nil_value
    #hsta val
    iny
    lda env
    #hsta val
    iny
    lda env+1
    #hsta val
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
    #hlda ev1
    sta arg1
    iny
    #hlda ev1
    sta arg1+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    ldy #4
    #hlda ev1
    tax
    iny
    #hlda ev1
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
    lda args
    cmp #<nil_value
    bne ev_eval_in_environment
    lda args+1
    cmp #>nil_value
    bne ev_eval_in_environment
    lda global_env
    sta env
    lda global_env+1
    sta env+1
    jmp ev_eval
ev_eval_in_builtin:
    jsr ev_take
ev_eval_in_environment:
    lda expr
    sta ev6
    lda expr+1
    sta ev6+1
    jsr ev_one
    ldy #0
    #hlda expr
    cmp #T_ENV
    bne ev_type_error
    lda expr
    sta env
    lda expr+1
    sta env+1
    lda ev6
    sta expr
    lda ev6+1
    sta expr+1
    jmp ev_eval
prim_apply:
    rts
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
sym_ellipsis: .word 0
sym_underscore: .word 0
sym_syntax_error: .word 0
quote_normalizer_name: .word 0
binding_readonly: .byte 0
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
.null "..."
.word sym_ellipsis
.null "_"
.word sym_underscore
.null "syntax-error"
.word sym_syntax_error
.null "%syntax->datum"
.word quote_normalizer_name
.byte 0
syntax_dispatch:
.word sym_quote,ev_quote, sym_if,ev_if, sym_begin,ev_begin
.word sym_lambda,ev_lambda_dispatch, sym_define,ev_define, sym_set,ev_set
.word sym_and,ev_and, sym_or,ev_or, sym_let,ev_let
.word sym_letstar,ev_letstar, sym_letrec,ev_letrec, sym_cond,ev_cond
.word sym_when,ev_when,sym_unless,ev_unless
.word sym_import,ev_unsupported, sym_quasiquote,ev_quasiquote
.word sym_else,ev_syntax_error,sym_arrow,ev_syntax_error,sym_unquote,ev_syntax_error
.word sym_unquote_splicing,ev_syntax_error,sym_ellipsis,ev_syntax_error
.word sym_underscore,ev_syntax_error,sym_syntax_error,ev_syntax_error
.word 0
