; Syntax objects and internal environment operations used by the hygienic
; syntax-rules expander. T_IDENTIFIER retains definition-site context.

prim_identifier_p:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_SYMBOL
    beq pm_true
    cmp #T_IDENTIFIER
    beq pm_true
    jmp pm_false

prim_identifier_symbol:
    jsr pm_next
mx_identifier_symbol:
    ldy #0
    #hlda obj
    cmp #T_SYMBOL
    beq mx_identifier_symbol_done
    cmp #T_IDENTIFIER
    bne pm_type_error
    ldy #2
    #hlda obj
    tax
    iny
    #hlda obj
    sta obj+1
    stx obj
    jmp mx_identifier_symbol
mx_identifier_symbol_done:
    lda obj
    sta val
    lda obj+1
    sta val+1
    rts

prim_make_identifier:
    jsr pm_next
    lda obj
    sta arg1
    lda obj+1
    sta arg1+1
    ldy #0
    #hlda obj
    cmp #T_SYMBOL
    beq mx_identifier_valid
    cmp #T_IDENTIFIER
    bne pm_type_error
mx_identifier_valid:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_ENV
    bne pm_type_error
    lda obj
    sta arg2
    lda obj+1
    sta arg2+1
    lda #T_IDENTIFIER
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

prim_current_environment:
    lda env
    sta val
    lda env+1
    sta val+1
    rts

prim_interaction_environment:
    lda global_env
    sta val
    lda global_env+1
    sta val+1
    rts

prim_new_environment:
    jsr pm_next
    lda obj
    cmp #<false_value
    bne mx_new_env_parent
    lda obj+1
    cmp #>false_value
    bne mx_new_env_parent
    lda #<nil_value
    sta obj
    lda #>nil_value
    sta obj+1
    jmp mx_new_env_alloc
mx_new_env_parent:
    ldy #0
    #hlda obj
    cmp #T_ENV
    bne pm_type_error
mx_new_env_alloc:
    lda #T_ENV
    jsr alloc_cell
    ldy #2
    lda #<nil_value
    #hsta val
    iny
    lda #>nil_value
    #hsta val
    iny
    lda obj
    #hsta val
    iny
    lda obj+1
    #hsta val
    rts

prim_environment_bindings:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_ENV
    bne pm_type_error
    ldy #2
    jmp pm_word_to_val

prim_binding:
    jsr pm_next
    lda env
    ldx env+1
    jsr stack_push
    lda obj
    sta env
    lda obj+1
    sta env+1
    jsr pm_next
    jsr find_binding
    bcs mx_binding_missing
    lda tmp
    sta val
    lda tmp+1
    sta val+1
    jmp mx_binding_restore
mx_binding_missing:
    lda #<false_value
    sta val
    lda #>false_value
    sta val+1
mx_binding_restore:
    jsr stack_pop
    sta env
    stx env+1
    rts

prim_bind_in:
    jsr pm_next
    lda obj
    ldx obj+1
    jsr stack_push
    jsr pm_next
    lda obj
    ldx obj+1
    jsr stack_push
    jsr pm_next
    lda env
    ldx env+1
    jsr stack_push
    lda obj
    sta env
    lda obj+1
    sta env+1
    ; Restore operands while keeping the caller environment rooted.
    jsr stack_pop
    sta ev6
    stx ev6+1
    jsr stack_pop
    sta val
    stx val+1
    jsr stack_pop
    sta obj
    stx obj+1
    lda ev6
    ldx ev6+1
    jsr stack_push
    jsr bind_define
    jsr stack_pop
    sta env
    stx env+1
    jmp pm_unspecified

; Install an alias to a location rather than a copy of its current value.
prim_alias_in:
    jsr pm_next
    lda obj
    ldx obj+1
    jsr stack_push
    jsr pm_next
    lda obj
    sta arg1
    lda obj+1
    sta arg1+1
    ldy #0
    #hlda obj
    cmp #T_PAIR
    bne pm_type_error
    lda #T_LOCATION
    jsr alloc_cell
    ldy #2
    lda arg1
    #hsta val
    iny
    lda arg1+1
    #hsta val
    lda val
    ldx val+1
    jsr stack_push
    jsr pm_next
    lda env
    sta ev6
    lda env+1
    sta ev6+1
    lda obj
    sta env
    lda obj+1
    sta env+1
    jsr stack_pop
    sta val
    stx val+1
    jsr stack_pop
    sta obj
    stx obj+1
    lda ev6
    ldx ev6+1
    jsr stack_push
    jsr bind_define
    jsr stack_pop
    sta env
    stx env+1
    jmp pm_unspecified

; Import a complete set without constructing Scheme call frames per export.
; Each entry is (external-identifier . shared-binding-location).
prim_import_bindings:
    jsr pm_next
    lda obj
    sta ev1
    lda obj+1
    sta ev1+1
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_ENV
    bne pm_type_error
    lda env
    ldx env+1
    jsr stack_push
    lda obj
    sta env
    lda obj+1
    sta env+1
mx_import_loop:
    lda ev1
    cmp #<nil_value
    bne mx_import_entry
    lda ev1+1
    cmp #>nil_value
    beq mx_import_done
mx_import_entry:
    ldy #0
    #hlda ev1
    cmp #T_PAIR
    bne pm_type_error
    ldy #2
    #hlda ev1
    sta ev6
    iny
    #hlda ev1
    sta ev6+1
    ldy #0
    #hlda ev6
    cmp #T_PAIR
    bne pm_type_error
    ldy #2
    #hlda ev6
    sta proc
    sta obj
    iny
    #hlda ev6
    sta proc+1
    sta obj+1
    iny
    #hlda ev6
    sta arg1
    iny
    #hlda ev6
    sta arg1+1
    ldy #0
    #hlda arg1
    cmp #T_PAIR
    bne pm_type_error
    jsr find_binding
    bcs mx_import_install
    ; The interactive child inherits implementation bindings that have not
    ; been imported into this environment. Only local collisions conflict.
    lda ev4
    cmp env
    bne mx_import_install
    lda ev4+1
    cmp env+1
    bne mx_import_install
    lda tmp
    cmp arg1
    bne ev_syntax_error
    lda tmp+1
    cmp arg1+1
    bne ev_syntax_error
mx_import_install:
    lda #T_LOCATION
    jsr alloc_cell
    ldy #2
    lda arg1
    #hsta val
    iny
    lda arg1+1
    #hsta val
    lda proc
    sta obj
    lda proc+1
    sta obj+1
    jsr bind_define
    ldy #4
    #hlda ev1
    tax
    iny
    #hlda ev1
    sta ev1+1
    stx ev1
    jmp mx_import_loop
mx_import_done:
    jsr stack_pop
    sta env
    stx env+1
    jmp pm_unspecified

prim_gensym:
    lda #<mx_gensym_text
    sta strptr
    lda #>mx_gensym_text
    sta strptr+1
    lda #1
    sta strlen
    lda #T_SYMBOL
    jmp make_text
mx_gensym_text: .byte 103

; SYNTAX-RULES operands are retained as syntax, never evaluated.
ev_syntax_rules:
    lda #T_SYNTAX
    jsr alloc_cell
    ldy #2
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
    jmp ev_return

ev_define_syntax:
    jsr ev_take
    lda expr
    ldx expr+1
    jsr stack_push
    lda env
    ldx env+1
    jsr stack_push
    jsr ev_one
    lda #<mx_define_syntax_return
    ldx #>mx_define_syntax_return
    jsr stack_push
    jmp ev_eval
mx_define_syntax_return:
    ldy #0
    #hlda val
    cmp #T_SYNTAX
    bne ev_syntax_error
    jmp ev_define_return

; LET-SYNTAX/LETREC-SYNTAX use the existing binding evaluators. The
; transformer expressions evaluate to opaque syntax objects.
ev_let_syntax:
    jmp ev_let
ev_letrec_syntax:
    jmp ev_letrec

; Macro expansion is a normal Scheme call, with its result evaluated in the
; original use environment. Root dispatch enters with proc=syntax object,
; expr=complete original form, env=use environment.
mx_expand:
    lda env
    ldx env+1
    jsr stack_push
    lda #<mx_expanded_return
    ldx #>mx_expanded_return
    jsr stack_push
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    ldy #4
    #hlda proc
    sta arg1
    iny
    #hlda proc
    sta arg1+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    lda env
    sta arg1
    lda env+1
    sta arg1+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    lda expr
    sta arg1
    lda expr+1
    sta arg1+1
    jsr cons
    lda val
    sta arg2
    lda val+1
    sta arg2+1
    ldy #2
    #hlda proc
    sta arg1
    iny
    #hlda proc
    sta arg1+1
    jsr cons
    lda val
    sta args
    lda val+1
    sta args+1
    lda mx_expander_name
    sta obj
    lda mx_expander_name+1
    sta obj+1
    jmp mx_call_global

; Other derived forms are transformed by the bootstrap transformer.
mx_derived:
    lda env
    ldx env+1
    jsr stack_push
    lda #<mx_expanded_return
    ldx #>mx_expanded_return
    jsr stack_push
    lda env
    sta arg1
    lda env+1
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
    lda expr
    sta arg1
    lda expr+1
    sta arg1+1
    jsr cons
    lda val
    sta args
    lda val+1
    sta args+1
    lda mx_derived_name
    sta obj
    lda mx_derived_name+1
    sta obj+1
mx_call_global:
    lda global_env
    sta env
    lda global_env+1
    sta env+1
    jsr find_binding
    bcs ev_unbound
    ldy #4
    #hlda tmp
    sta proc
    iny
    #hlda tmp
    sta proc+1
    jmp ev_apply
mx_expanded_return:
    lda val
    sta expr
    lda val+1
    sta expr+1
    jsr stack_pop
    sta env
    stx env+1
    jmp ev_eval

; Root evaluator recognizes this primitive and tail-enters expression/env.
prim_eval_in:
    rts

mx_expander_name: .word 0
mx_derived_name: .word 0
sym_syntax_rules: .word 0
sym_define_syntax: .word 0
sym_let_syntax: .word 0
sym_letrec_syntax: .word 0
sym_case: .word 0
sym_do: .word 0
sym_letrec_star: .word 0
sym_define_values: .word 0
sym_let_values: .word 0
sym_let_star_values: .word 0
sym_guard: .word 0
sym_parameterize: .word 0
sym_define_record_type: .word 0
sym_define_library: .word 0
sym_cond_expand: .word 0
mx_sym_include: .word 0
mx_sym_include_ci: .word 0
mx_sym_syntax_error: .word 0

macro_syntax_names:
    .null "%macro-expand"
    .word mx_expander_name
    .null "%derived-expand"
    .word mx_derived_name
    .null "syntax-rules"
    .word sym_syntax_rules
    .null "define-syntax"
    .word sym_define_syntax
    .null "let-syntax"
    .word sym_let_syntax
    .null "letrec-syntax"
    .word sym_letrec_syntax
    .null "case"
    .word sym_case
    .null "do"
    .word sym_do
    .null "letrec*"
    .word sym_letrec_star
    .null "define-values"
    .word sym_define_values
    .null "let-values"
    .word sym_let_values
    .null "let*-values"
    .word sym_let_star_values
    .null "guard"
    .word sym_guard
    .null "parameterize"
    .word sym_parameterize
    .null "define-record-type"
    .word sym_define_record_type
    .null "define-library"
    .word sym_define_library
    .null "cond-expand"
    .word sym_cond_expand
    .null "include"
    .word mx_sym_include
    .null "include-ci"
    .word mx_sym_include_ci
    .null "syntax-error"
    .word mx_sym_syntax_error
    .byte 0

macro_syntax_dispatch:
    .word sym_syntax_rules,ev_syntax_rules
    .word sym_define_syntax,ev_define_syntax
    .word sym_let_syntax,ev_let_syntax
    .word sym_letrec_syntax,ev_letrec_syntax
    .word sym_case,mx_derived
    .word sym_do,mx_derived
    .word sym_letrec_star,mx_derived
    .word sym_define_values,mx_derived
    .word sym_let_values,mx_derived
    .word sym_let_star_values,mx_derived
    .word sym_guard,mx_derived
    .word sym_parameterize,mx_derived
    .word sym_define_record_type,mx_derived
    .word sym_define_library,mx_derived
    .word sym_cond_expand,mx_derived
    .word sym_import,mx_derived
    .word mx_sym_include,mx_derived
    .word mx_sym_include_ci,mx_derived
    .word mx_sym_syntax_error,ev_syntax_error
    .word 0

macro_primitive_table:
    .null "%identifier?"
    .word prim_identifier_p
    .byte 1,1
    .null "%identifier-symbol"
    .word prim_identifier_symbol
    .byte 1,1
    .null "%identifier"
    .word prim_make_identifier
    .byte 2,2
    .null "%current-environment"
    .word prim_current_environment
    .byte 0,0
    .null "%interaction-environment"
    .word prim_interaction_environment
    .byte 0,0
    .null "%new-environment"
    .word prim_new_environment
    .byte 1,1
    .null "%environment-bindings"
    .word prim_environment_bindings
    .byte 1,1
    .null "%binding"
    .word prim_binding
    .byte 2,2
    .null "%bind-in!"
    .word prim_bind_in
    .byte 3,3
    .null "%alias-in!"
    .word prim_alias_in
    .byte 3,3
    .null "%import-bindings!"
    .word prim_import_bindings
    .byte 2,2
    .null "%gensym"
    .word prim_gensym
    .byte 0,0
    .null "%eval-in"
    .word prim_eval_in
    .byte 2,2
    .byte 0
