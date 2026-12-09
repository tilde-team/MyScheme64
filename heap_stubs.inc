; Native entry stubs generated for the public/private pointer registers.
heap_read_val:
    php
    lda val
    sta heap_request
    lda val+1
    sta heap_request+1
    jmp heap_read_common
heap_write_val:
    php
    sta heap_write_byte
    lda val
    sta heap_request
    lda val+1
    sta heap_request+1
    jmp heap_write_common
heap_read_obj:
    php
    lda obj
    sta heap_request
    lda obj+1
    sta heap_request+1
    jmp heap_read_common
heap_write_obj:
    php
    sta heap_write_byte
    lda obj
    sta heap_request
    lda obj+1
    sta heap_request+1
    jmp heap_write_common
heap_read_arg1:
    php
    lda arg1
    sta heap_request
    lda arg1+1
    sta heap_request+1
    jmp heap_read_common
heap_write_arg1:
    php
    sta heap_write_byte
    lda arg1
    sta heap_request
    lda arg1+1
    sta heap_request+1
    jmp heap_write_common
heap_read_arg2:
    php
    lda arg2
    sta heap_request
    lda arg2+1
    sta heap_request+1
    jmp heap_read_common
heap_write_arg2:
    php
    sta heap_write_byte
    lda arg2
    sta heap_request
    lda arg2+1
    sta heap_request+1
    jmp heap_write_common
heap_read_tmp:
    php
    lda tmp
    sta heap_request
    lda tmp+1
    sta heap_request+1
    jmp heap_read_common
heap_write_tmp:
    php
    sta heap_write_byte
    lda tmp
    sta heap_request
    lda tmp+1
    sta heap_request+1
    jmp heap_write_common
heap_read_tmp2:
    php
    lda tmp2
    sta heap_request
    lda tmp2+1
    sta heap_request+1
    jmp heap_read_common
heap_write_tmp2:
    php
    sta heap_write_byte
    lda tmp2
    sta heap_request
    lda tmp2+1
    sta heap_request+1
    jmp heap_write_common
heap_read_expr:
    php
    lda expr
    sta heap_request
    lda expr+1
    sta heap_request+1
    jmp heap_read_common
heap_write_expr:
    php
    sta heap_write_byte
    lda expr
    sta heap_request
    lda expr+1
    sta heap_request+1
    jmp heap_write_common
heap_read_env:
    php
    lda env
    sta heap_request
    lda env+1
    sta heap_request+1
    jmp heap_read_common
heap_write_env:
    php
    sta heap_write_byte
    lda env
    sta heap_request
    lda env+1
    sta heap_request+1
    jmp heap_write_common
heap_read_args:
    php
    lda args
    sta heap_request
    lda args+1
    sta heap_request+1
    jmp heap_read_common
heap_write_args:
    php
    sta heap_write_byte
    lda args
    sta heap_request
    lda args+1
    sta heap_request+1
    jmp heap_write_common
heap_read_proc:
    php
    lda proc
    sta heap_request
    lda proc+1
    sta heap_request+1
    jmp heap_read_common
heap_write_proc:
    php
    sta heap_write_byte
    lda proc
    sta heap_request
    lda proc+1
    sta heap_request+1
    jmp heap_write_common
heap_read_ev1:
    php
    lda ev1
    sta heap_request
    lda ev1+1
    sta heap_request+1
    jmp heap_read_common
heap_write_ev1:
    php
    sta heap_write_byte
    lda ev1
    sta heap_request
    lda ev1+1
    sta heap_request+1
    jmp heap_write_common
heap_read_ev2:
    php
    lda ev2
    sta heap_request
    lda ev2+1
    sta heap_request+1
    jmp heap_read_common
heap_write_ev2:
    php
    sta heap_write_byte
    lda ev2
    sta heap_request
    lda ev2+1
    sta heap_request+1
    jmp heap_write_common
heap_read_ev3:
    php
    lda ev3
    sta heap_request
    lda ev3+1
    sta heap_request+1
    jmp heap_read_common
heap_write_ev3:
    php
    sta heap_write_byte
    lda ev3
    sta heap_request
    lda ev3+1
    sta heap_request+1
    jmp heap_write_common
heap_read_ev4:
    php
    lda ev4
    sta heap_request
    lda ev4+1
    sta heap_request+1
    jmp heap_read_common
heap_write_ev4:
    php
    sta heap_write_byte
    lda ev4
    sta heap_request
    lda ev4+1
    sta heap_request+1
    jmp heap_write_common
heap_read_ev5:
    php
    lda ev5
    sta heap_request
    lda ev5+1
    sta heap_request+1
    jmp heap_read_common
heap_write_ev5:
    php
    sta heap_write_byte
    lda ev5
    sta heap_request
    lda ev5+1
    sta heap_request+1
    jmp heap_write_common
heap_read_ev6:
    php
    lda ev6
    sta heap_request
    lda ev6+1
    sta heap_request+1
    jmp heap_read_common
heap_write_ev6:
    php
    sta heap_write_byte
    lda ev6
    sta heap_request
    lda ev6+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rd_ptr:
    php
    lda rd_ptr
    sta heap_request
    lda rd_ptr+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rd_ptr:
    php
    sta heap_write_byte
    lda rd_ptr
    sta heap_request
    lda rd_ptr+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pr_ptr:
    php
    lda pr_ptr
    sta heap_request
    lda pr_ptr+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pr_ptr:
    php
    sta heap_write_byte
    lda pr_ptr
    sta heap_request
    lda pr_ptr+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rt_work:
    php
    lda rt_work
    sta heap_request
    lda rt_work+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rt_work:
    php
    sta heap_write_byte
    lda rt_work
    sta heap_request
    lda rt_work+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rt_candidate:
    php
    lda rt_candidate
    sta heap_request
    lda rt_candidate+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rt_candidate:
    php
    sta heap_write_byte
    lda rt_candidate
    sta heap_request
    lda rt_candidate+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rt_object:
    php
    lda rt_object
    sta heap_request
    lda rt_object+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rt_object:
    php
    sta heap_write_byte
    lda rt_object
    sta heap_request
    lda rt_object+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rt_name:
    php
    lda rt_name
    sta heap_request
    lda rt_name+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rt_name:
    php
    sta heap_write_byte
    lda rt_name
    sta heap_request
    lda rt_name+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rt_symbol:
    php
    lda rt_symbol
    sta heap_request
    lda rt_symbol+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rt_symbol:
    php
    sta heap_write_byte
    lda rt_symbol
    sta heap_request
    lda rt_symbol+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rt_tail:
    php
    lda rt_tail
    sta heap_request
    lda rt_tail+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rt_tail:
    php
    sta heap_write_byte
    lda rt_tail
    sta heap_request
    lda rt_tail+1
    sta heap_request+1
    jmp heap_write_common
heap_read_rt_read:
    php
    lda rt_read
    sta heap_request
    lda rt_read+1
    sta heap_request+1
    jmp heap_read_common
heap_write_rt_read:
    php
    sta heap_write_byte
    lda rt_read
    sta heap_request
    lda rt_read+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_a:
    php
    lda pm_a
    sta heap_request
    lda pm_a+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_a:
    php
    sta heap_write_byte
    lda pm_a
    sta heap_request
    lda pm_a+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_b:
    php
    lda pm_b
    sta heap_request
    lda pm_b+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_b:
    php
    sta heap_write_byte
    lda pm_b
    sta heap_request
    lda pm_b+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_c:
    php
    lda pm_c
    sta heap_request
    lda pm_c+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_c:
    php
    sta heap_write_byte
    lda pm_c
    sta heap_request
    lda pm_c+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_d:
    php
    lda pm_d
    sta heap_request
    lda pm_d+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_d:
    php
    sta heap_write_byte
    lda pm_d
    sta heap_request
    lda pm_d+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_list:
    php
    lda pm_list
    sta heap_request
    lda pm_list+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_list:
    php
    sta heap_write_byte
    lda pm_list
    sta heap_request
    lda pm_list+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_tail:
    php
    lda pm_tail
    sta heap_request
    lda pm_tail+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_tail:
    php
    sta heap_write_byte
    lda pm_tail
    sta heap_request
    lda pm_tail+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_root:
    php
    lda pm_root
    sta heap_request
    lda pm_root+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_root:
    php
    sta heap_write_byte
    lda pm_root
    sta heap_request
    lda pm_root+1
    sta heap_request+1
    jmp heap_write_common
heap_read_pm_tmp:
    php
    lda pm_tmp
    sta heap_request
    lda pm_tmp+1
    sta heap_request+1
    jmp heap_read_common
heap_write_pm_tmp:
    php
    sta heap_write_byte
    lda pm_tmp
    sta heap_request
    lda pm_tmp+1
    sta heap_request+1
    jmp heap_write_common
