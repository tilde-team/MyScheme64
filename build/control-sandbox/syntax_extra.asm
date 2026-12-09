; Additional core syntax, using the evaluator's explicit continuation stack.
; All selected bodies are entered by jump, preserving Scheme tail position.

; Add an empty lexical frame whose parent is env; return the new frame in env.
ex_new_environment:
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
    rts

; LET*: each binding receives its own fresh location/frame, so a closure
; created before a later binding continues to see the earlier location.
ev_letstar:
    jsr ev_take
    jsr ex_require_body
    lda expr
    sta ev1
    lda expr+1
    sta ev1+1
    lda args
    sta ev2
    lda args+1
    sta ev2+1
ex_letstar_loop:
    lda ev1
    cmp #<nil_value
    bne ex_letstar_binding
    lda ev1+1
    cmp #>nil_value
    bne ex_letstar_binding
    ; An empty frame also scopes internal definitions in the body.
    jsr ex_new_environment
    lda ev2
    sta args
    lda ev2+1
    sta args+1
    jmp ev_sequence
ex_letstar_binding:
    ldy #0
    lda (ev1),y
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #2
    lda (ev1),y
    sta args
    iny
    lda (ev1),y
    sta args+1
    jsr ev_take
    ldy #0
    lda (expr),y
    cmp #T_SYMBOL
    bne ev_syntax_error
    lda env
    ldx env+1
    jsr stack_push
    ldy #4
    lda (ev1),y
    pha
    iny
    lda (ev1),y
    tax
    pla
    jsr stack_push
    lda ev2
    ldx ev2+1
    jsr stack_push
    lda expr
    ldx expr+1
    jsr stack_push
    jsr ev_one
    lda #<ex_letstar_return
    ldx #>ex_letstar_return
    jsr stack_push
    jmp ev_eval
ex_letstar_return:
    lda val
    sta ev6
    lda val+1
    sta ev6+1
    jsr stack_pop
    sta obj
    stx obj+1
    jsr stack_pop
    sta ev2
    stx ev2+1
    jsr stack_pop
    sta ev1
    stx ev1+1
    jsr stack_pop
    sta env
    stx env+1
    jsr ex_new_environment
    lda ev6
    sta val
    lda ev6+1
    sta val+1
    jsr bind_define
    jmp ex_letstar_loop

; LETREC creates all locations first, evaluates every initializer in that
; shared environment, then assigns the saved values before entering its body.
ev_letrec:
    jsr ev_take
    jsr ex_require_body
    lda expr
    sta ev1
    sta ev6
    lda expr+1
    sta ev1+1
    sta ev6+1
    lda args
    sta ev2
    lda args+1
    sta ev2+1
    jsr ex_new_environment
ex_letrec_placeholder_loop:
    lda ev1
    cmp #<nil_value
    bne ex_letrec_placeholder
    lda ev1+1
    cmp #>nil_value
    beq ex_letrec_initializers
ex_letrec_placeholder:
    ldy #0
    lda (ev1),y
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #2
    lda (ev1),y
    sta args
    iny
    lda (ev1),y
    sta args+1
    jsr ev_take
    lda expr
    sta obj
    lda expr+1
    sta obj+1
    jsr ev_one
    lda #<unspecified_value
    sta val
    lda #>unspecified_value
    sta val+1
    jsr bind_define
    ldy #4
    lda (ev1),y
    tax
    iny
    lda (ev1),y
    sta ev1+1
    stx ev1
    jmp ex_letrec_placeholder_loop
ex_letrec_initializers:
    lda ev6
    sta ev1
    ldx ev6+1
    stx ev1+1
    jsr stack_push
    lda #<nil_value
    sta ev6
    lda #>nil_value
    sta ev6+1
ex_letrec_evaluate_loop:
    lda ev1
    cmp #<nil_value
    bne ex_letrec_evaluate
    lda ev1+1
    cmp #>nil_value
    beq ex_letrec_assign_prepare
ex_letrec_evaluate:
    ldy #2
    lda (ev1),y
    sta args
    iny
    lda (ev1),y
    sta args+1
    jsr ev_take
    jsr ev_one
    lda env
    ldx env+1
    jsr stack_push
    ldy #4
    lda (ev1),y
    pha
    iny
    lda (ev1),y
    tax
    pla
    jsr stack_push
    lda ev2
    ldx ev2+1
    jsr stack_push
    lda ev6
    ldx ev6+1
    jsr stack_push
    lda #<ex_letrec_initializer_return
    ldx #>ex_letrec_initializer_return
    jsr stack_push
    jmp ev_eval
ex_letrec_initializer_return:
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    jsr stack_pop
    sta arg2
    stx arg2+1
    jsr cons
    lda val
    sta ev6
    lda val+1
    sta ev6+1
    jsr stack_pop
    sta ev2
    stx ev2+1
    jsr stack_pop
    sta ev1
    stx ev1+1
    jsr stack_pop
    sta env
    stx env+1
    jmp ex_letrec_evaluate_loop
ex_letrec_assign_prepare:
    lda ev6
    sta arg1
    lda ev6+1
    sta arg1+1
    jsr ev_reverse
    lda val
    sta ev6
    lda val+1
    sta ev6+1
    jsr stack_pop
    sta ev1
    stx ev1+1
ex_letrec_assign_loop:
    lda ev1
    cmp #<nil_value
    bne ex_letrec_assign
    lda ev1+1
    cmp #>nil_value
    beq ex_letrec_body
ex_letrec_assign:
    ldy #2
    lda (ev1),y
    sta tmp2
    iny
    lda (ev1),y
    sta tmp2+1
    ldy #2
    lda (tmp2),y
    sta obj
    iny
    lda (tmp2),y
    sta obj+1
    ldy #2
    lda (ev6),y
    sta val
    iny
    lda (ev6),y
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
    lda (ev6),y
    tax
    iny
    lda (ev6),y
    sta ev6+1
    stx ev6
    jmp ex_letrec_assign_loop
ex_letrec_body:
    lda ev2
    sta args
    lda ev2+1
    sta args+1
    jmp ev_sequence

ex_require_body:
    ldy #0
    lda (args),y
    cmp #T_PAIR
    bne ev_syntax_error
    rts

; COND supports test-only clauses, ELSE, and the => recipient syntax.
ev_cond:
    lda args
    cmp #<nil_value
    bne ex_cond_clause
    lda args+1
    cmp #>nil_value
    beq ev_unspecified
ex_cond_clause:
    jsr ev_take
    lda args
    sta ev1
    lda args+1
    sta ev1+1
    lda expr
    sta args
    lda expr+1
    sta args+1
    jsr ev_take
    lda expr
    cmp sym_else
    bne ex_cond_test
    lda expr+1
    cmp sym_else+1
    bne ex_cond_test
    lda ev1
    cmp #<nil_value
    bne ev_syntax_error
    lda ev1+1
    cmp #>nil_value
    bne ev_syntax_error
    lda args
    cmp #<nil_value
    bne ev_sequence
    lda args+1
    cmp #>nil_value
    beq ev_syntax_error
    jmp ev_sequence
ex_cond_test:
    lda env
    ldx env+1
    jsr stack_push
    lda ev1
    ldx ev1+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda #<ex_cond_test_return
    ldx #>ex_cond_test_return
    jsr stack_push
    jmp ev_eval
ex_cond_test_return:
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta ev1
    stx ev1+1
    jsr stack_pop
    sta env
    stx env+1
    jsr ev_is_false
    beq ex_cond_continue
    lda args
    cmp #<nil_value
    bne ex_cond_actions
    lda args+1
    cmp #>nil_value
    beq ev_return
ex_cond_actions:
    ldy #0
    lda (args),y
    cmp #T_PAIR
    bne ev_syntax_error
    ldy #2
    lda (args),y
    cmp sym_arrow
    bne ev_sequence
    iny
    lda (args),y
    cmp sym_arrow+1
    bne ev_sequence
    lda val
    ldx val+1
    jsr stack_push
    jsr ev_take
    jsr ev_one
    lda #<ex_cond_arrow_return
    ldx #>ex_cond_arrow_return
    jsr stack_push
    jmp ev_eval
ex_cond_arrow_return:
    lda val
    sta proc
    lda val+1
    sta proc+1
    jsr stack_pop
    sta arg1
    stx arg1+1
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
ex_cond_continue:
    lda ev1
    sta args
    lda ev1+1
    sta args+1
    jmp ev_cond

ev_when:
    lda #0
    beq ex_when_start
ev_unless:
    lda #1
ex_when_start:
    sta ev6
    jsr ev_take
    lda env
    ldx env+1
    jsr stack_push
    lda args
    ldx args+1
    jsr stack_push
    lda ev6
    ldx #0
    jsr stack_push
    lda #<ex_when_return
    ldx #>ex_when_return
    jsr stack_push
    jmp ev_eval
ex_when_return:
    jsr stack_pop
    sta ev6
    jsr stack_pop
    sta args
    stx args+1
    jsr stack_pop
    sta env
    stx env+1
    jsr ev_is_false
    beq ex_when_false
    lda ev6
    beq ev_sequence
    jmp ev_unspecified
ex_when_false:
    lda ev6
    bne ev_sequence
    jmp ev_unspecified

; QUASIQUOTE walks the datum directly rather than emitting calls to Scheme's
; CONS/APPEND bindings, so locally shadowing those procedures is harmless.
ev_quasiquote:
    jsr ev_one
    lda #1
    sta ev6
    lda #0
    sta ev6+1
ex_qq:
    ldy #0
    lda (expr),y
    cmp #T_PAIR
    beq ex_qq_pair
    lda expr
    sta val
    lda expr+1
    sta val+1
    jmp ev_return
ex_qq_pair:
    ldy #2
    lda (expr),y
    sta ev1
    iny
    lda (expr),y
    sta ev1+1
    lda ev1
    cmp sym_unquote
    bne ex_qq_check_nested
    lda ev1+1
    cmp sym_unquote+1
    beq ex_qq_unquote
ex_qq_check_nested:
    lda ev1
    cmp sym_quasiquote
    bne ex_qq_check_splice
    lda ev1+1
    cmp sym_quasiquote+1
    beq ex_qq_nested
ex_qq_check_splice:
    lda ev1
    cmp sym_unquote_splicing
    bne ex_qq_ordinary
    lda ev1+1
    cmp sym_unquote_splicing+1
    bne ex_qq_ordinary
    lda ev6
    cmp #1
    beq ev_syntax_error
    jmp ex_qq_unquote_nested
ex_qq_unquote:
    lda ev6
    cmp #1
    bne ex_qq_unquote_nested
    jsr ex_qq_extract
    jmp ev_eval
ex_qq_unquote_nested:
    dec ev6
    jmp ex_qq_keyword
ex_qq_nested:
    inc ev6
    beq ex_qq_depth_error
ex_qq_keyword:
    jsr ex_qq_extract
    lda ev1
    ldx ev1+1
    jsr stack_push
    lda #<ex_qq_keyword_return
    ldx #>ex_qq_keyword_return
    jsr stack_push
    jmp ex_qq
ex_qq_keyword_return:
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
    sta arg2
    lda val+1
    sta arg2+1
    jsr stack_pop
    sta arg1
    stx arg1+1
    jsr cons
    jmp ev_return
ex_qq_depth_error:
    lda #ERR_STACK
    jmp sys_error
ex_qq_extract:
    ldy #4
    lda (expr),y
    sta args
    iny
    lda (expr),y
    sta args+1
    jmp ev_one

ex_qq_ordinary:
    lda ev6
    cmp #1
    bne ex_qq_car
    ldy #0
    lda (ev1),y
    cmp #T_PAIR
    bne ex_qq_car
    ldy #2
    lda (ev1),y
    cmp sym_unquote_splicing
    bne ex_qq_car
    iny
    lda (ev1),y
    cmp sym_unquote_splicing+1
    beq ex_qq_splice
ex_qq_car:
    jsr ex_qq_save_pair
    lda ev1
    sta expr
    lda ev1+1
    sta expr+1
    lda #<ex_qq_car_return
    ldx #>ex_qq_car_return
    jsr stack_push
    jmp ex_qq
ex_qq_car_return:
    jsr ex_qq_restore_pair
    lda val
    ldx val+1
    jsr stack_push
    lda #<ex_qq_cdr_return
    ldx #>ex_qq_cdr_return
    jsr stack_push
    jmp ex_qq
ex_qq_cdr_return:
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    jsr stack_pop
    sta arg1
    stx arg1+1
    jsr cons
    jmp ev_return

ex_qq_save_pair:
    lda env
    ldx env+1
    jsr stack_push
    lda ev6
    ldx #0
    jsr stack_push
    ldy #4
    lda (expr),y
    pha
    iny
    lda (expr),y
    tax
    pla
    jmp stack_push
ex_qq_restore_pair:
    jsr stack_pop
    sta expr
    stx expr+1
    jsr stack_pop
    sta ev6
    stx ev6+1
    jsr stack_pop
    sta env
    stx env+1
    rts

ex_qq_splice:
    jsr ex_qq_save_pair
    lda ev1
    sta expr
    lda ev1+1
    sta expr+1
    jsr ex_qq_extract
    lda #<ex_qq_splice_return
    ldx #>ex_qq_splice_return
    jsr stack_push
    jmp ev_eval
ex_qq_splice_return:
    jsr ex_qq_restore_pair
    lda val
    ldx val+1
    jsr stack_push
    lda #<ex_qq_splice_tail_return
    ldx #>ex_qq_splice_tail_return
    jsr stack_push
    jmp ex_qq
ex_qq_splice_tail_return:
    lda val
    sta ev2
    lda val+1
    sta ev2+1
    jsr stack_pop
    sta args
    stx args+1
    ; Share the evaluator's finite/proper-list and 255-element bound check.
    jsr ev_validate_arguments
    lda args
    sta arg1
    lda args+1
    sta arg1+1
    jsr ev_reverse
    lda val
    sta ev1
    lda val+1
    sta ev1+1
    lda ev2
    sta arg2
    lda ev2+1
    sta arg2+1
ex_qq_append:
    lda ev1
    cmp #<nil_value
    bne ex_qq_append_pair
    lda ev1+1
    cmp #>nil_value
    beq ex_qq_append_done
ex_qq_append_pair:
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
    jmp ex_qq_append
ex_qq_append_done:
    lda arg2
    sta val
    lda arg2+1
    sta val+1
    jmp ev_return

; Add syntax_extra_names to initialization, and dispatch WHEN/UNLESS as below.
sym_else: .word 0
sym_arrow: .word 0
sym_when: .word 0
sym_unless: .word 0
sym_unquote: .word 0
sym_unquote_splicing: .word 0
syntax_extra_names:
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
