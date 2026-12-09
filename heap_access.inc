; Generated REU object access macros. Public registers/flags obey the replaced instruction.
hlda .macro pointer
    .if \pointer == val
        jsr heap_read_val
    .elsif \pointer == obj
        jsr heap_read_obj
    .elsif \pointer == arg1
        jsr heap_read_arg1
    .elsif \pointer == arg2
        jsr heap_read_arg2
    .elsif \pointer == tmp
        jsr heap_read_tmp
    .elsif \pointer == tmp2
        jsr heap_read_tmp2
    .elsif \pointer == expr
        jsr heap_read_expr
    .elsif \pointer == env
        jsr heap_read_env
    .elsif \pointer == args
        jsr heap_read_args
    .elsif \pointer == proc
        jsr heap_read_proc
    .elsif \pointer == ev1
        jsr heap_read_ev1
    .elsif \pointer == ev2
        jsr heap_read_ev2
    .elsif \pointer == ev3
        jsr heap_read_ev3
    .elsif \pointer == ev4
        jsr heap_read_ev4
    .elsif \pointer == ev5
        jsr heap_read_ev5
    .elsif \pointer == ev6
        jsr heap_read_ev6
    .elsif \pointer == rd_ptr
        jsr heap_read_rd_ptr
    .elsif \pointer == pr_ptr
        jsr heap_read_pr_ptr
    .elsif \pointer == rt_work
        jsr heap_read_rt_work
    .elsif \pointer == rt_candidate
        jsr heap_read_rt_candidate
    .elsif \pointer == rt_object
        jsr heap_read_rt_object
    .elsif \pointer == rt_name
        jsr heap_read_rt_name
    .elsif \pointer == rt_symbol
        jsr heap_read_rt_symbol
    .elsif \pointer == rt_tail
        jsr heap_read_rt_tail
    .elsif \pointer == rt_read
        jsr heap_read_rt_read
    .elsif \pointer == pm_a
        jsr heap_read_pm_a
    .elsif \pointer == pm_b
        jsr heap_read_pm_b
    .elsif \pointer == pm_c
        jsr heap_read_pm_c
    .elsif \pointer == pm_d
        jsr heap_read_pm_d
    .elsif \pointer == pm_list
        jsr heap_read_pm_list
    .elsif \pointer == pm_tail
        jsr heap_read_pm_tail
    .elsif \pointer == pm_root
        jsr heap_read_pm_root
    .elsif \pointer == pm_tmp
        jsr heap_read_pm_tmp
    .else
        .error "Unsupported REU pointer register"
    .endif
.endmacro
hsta .macro pointer
    .if \pointer == val
        jsr heap_write_val
    .elsif \pointer == obj
        jsr heap_write_obj
    .elsif \pointer == arg1
        jsr heap_write_arg1
    .elsif \pointer == arg2
        jsr heap_write_arg2
    .elsif \pointer == tmp
        jsr heap_write_tmp
    .elsif \pointer == tmp2
        jsr heap_write_tmp2
    .elsif \pointer == expr
        jsr heap_write_expr
    .elsif \pointer == env
        jsr heap_write_env
    .elsif \pointer == args
        jsr heap_write_args
    .elsif \pointer == proc
        jsr heap_write_proc
    .elsif \pointer == ev1
        jsr heap_write_ev1
    .elsif \pointer == ev2
        jsr heap_write_ev2
    .elsif \pointer == ev3
        jsr heap_write_ev3
    .elsif \pointer == ev4
        jsr heap_write_ev4
    .elsif \pointer == ev5
        jsr heap_write_ev5
    .elsif \pointer == ev6
        jsr heap_write_ev6
    .elsif \pointer == rd_ptr
        jsr heap_write_rd_ptr
    .elsif \pointer == pr_ptr
        jsr heap_write_pr_ptr
    .elsif \pointer == rt_work
        jsr heap_write_rt_work
    .elsif \pointer == rt_candidate
        jsr heap_write_rt_candidate
    .elsif \pointer == rt_object
        jsr heap_write_rt_object
    .elsif \pointer == rt_name
        jsr heap_write_rt_name
    .elsif \pointer == rt_symbol
        jsr heap_write_rt_symbol
    .elsif \pointer == rt_tail
        jsr heap_write_rt_tail
    .elsif \pointer == rt_read
        jsr heap_write_rt_read
    .elsif \pointer == pm_a
        jsr heap_write_pm_a
    .elsif \pointer == pm_b
        jsr heap_write_pm_b
    .elsif \pointer == pm_c
        jsr heap_write_pm_c
    .elsif \pointer == pm_d
        jsr heap_write_pm_d
    .elsif \pointer == pm_list
        jsr heap_write_pm_list
    .elsif \pointer == pm_tail
        jsr heap_write_pm_tail
    .elsif \pointer == pm_root
        jsr heap_write_pm_root
    .elsif \pointer == pm_tmp
        jsr heap_write_pm_tmp
    .else
        .error "Unsupported REU pointer register"
    .endif
.endmacro
hcmp .macro pointer
    sta heap_operand_a
    #hlda \pointer
    sta heap_operand_b
    lda heap_operand_a
    cmp heap_operand_b
.endmacro
hadc .macro pointer
    sta heap_operand_a
    #hlda \pointer
    sta heap_operand_b
    lda heap_operand_a
    adc heap_operand_b
.endmacro
hsbc .macro pointer
    sta heap_operand_a
    #hlda \pointer
    sta heap_operand_b
    lda heap_operand_a
    sbc heap_operand_b
.endmacro
hand .macro pointer
    sta heap_operand_a
    #hlda \pointer
    sta heap_operand_b
    lda heap_operand_a
    and heap_operand_b
.endmacro
hora .macro pointer
    sta heap_operand_a
    #hlda \pointer
    sta heap_operand_b
    lda heap_operand_a
    ora heap_operand_b
.endmacro
heor .macro pointer
    sta heap_operand_a
    #hlda \pointer
    sta heap_operand_b
    lda heap_operand_a
    eor heap_operand_b
.endmacro
