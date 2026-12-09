; R7RS textual/binary in-memory ports and C64 console ports.
; T_PORT: +2 source string/bytevector or reversed output byte list,
; +4 input position/output count (u16), +6 direction/kind/open flags.
PORT_IN = 1
PORT_OUT = 2
PORT_BINARY = 4
PORT_OPEN = 8
PORT_DEFAULT = 16
PORT_FILE = 32

ports_init:
    lda #0
    ldx #ports_roots_end-ports_roots_begin-1
ports_init_zero:
    sta ports_roots_begin,x
    dex
    cpx #$ff
    bne ports_init_zero
    sta ports_cache_count
    sta ports_file_mask
    sta ports_dos_open
    jsr ports_nil_source
    lda #PORT_IN+PORT_OPEN+PORT_DEFAULT
    jsr ports_new
    jsr ports_new_parameter
    lda val
    sta ports_input_parameter
    lda val+1
    sta ports_input_parameter+1
    lda #<ports_name_input
    sta strptr
    lda #>ports_name_input
    sta strptr+1
    lda #18
    sta strlen
    jsr ports_bind
    jsr ports_nil_source
    lda #PORT_OUT+PORT_OPEN+PORT_DEFAULT
    jsr ports_new
    jsr ports_new_parameter
    lda val
    sta ports_output_parameter
    lda val+1
    sta ports_output_parameter+1
    lda #<ports_name_output
    sta strptr
    lda #>ports_name_output
    sta strptr+1
    lda #19
    sta strlen
    jsr ports_bind
    jsr ports_nil_source
    lda #PORT_OUT+PORT_OPEN+PORT_DEFAULT
    jsr ports_new
    jsr ports_new_parameter
    lda val
    sta ports_error_parameter
    lda val+1
    sta ports_error_parameter+1
    lda #<ports_name_error
    sta strptr
    lda #>ports_name_error
    sta strptr+1
    lda #18
    sta strlen
    jmp ports_bind
ports_new_parameter:
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda #T_PARAMETER
    jsr alloc_cell
    ldy #2
    lda arg1
    #hsta val
    iny
    lda arg1+1
    #hsta val
    iny
    lda #<nil_value
    #hsta val
    iny
    lda #>nil_value
    #hsta val
    rts
ports_bind:
    lda val
    sta pm_root
    lda val+1
    sta pm_root+1
    jsr intern
    lda val
    sta obj
    lda val+1
    sta obj+1
    lda pm_root
    sta val
    lda pm_root+1
    sta val+1
    lda global_env
    sta env
    lda global_env+1
    sta env+1
    jmp bind_define
ports_nil_source:
    lda #<nil_value
    sta pm_a
    lda #>nil_value
    sta pm_a+1
    rts
ports_new:
    sta ports_flags
    lda #T_PORT
    jsr alloc_cell
    ldy #2
    lda pm_a
    #hsta val
    iny
    lda pm_a+1
    #hsta val
    ldy #6
    lda ports_flags
    #hsta val
    rts

ports_open_input_string:
    jsr pm_next
    jsr pm_require_string
    lda #PORT_IN+PORT_OPEN
    bne ports_open_source
ports_open_input_bytevector:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_BYTEVECTOR
    bne pm_type_error
    lda #PORT_IN+PORT_OPEN+PORT_BINARY
ports_open_source:
    pha
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    pla
    jmp ports_new
ports_open_output_string:
    jsr ports_nil_source
    lda #PORT_OUT+PORT_OPEN
    jmp ports_new
ports_open_output_bytevector:
    jsr ports_nil_source
    lda #PORT_OUT+PORT_OPEN+PORT_BINARY
    jmp ports_new
ports_require:
    ldy #0
    #hlda obj
    cmp #T_PORT
    bne pm_type_error
    rts
ports_port_p:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_PORT
    beq pm_true
    jmp pm_false
ports_input_p:
    lda #PORT_IN
    bne ports_flag_predicate
ports_output_p:
    lda #PORT_OUT
    bne ports_flag_predicate
ports_input_open_p:
    lda #PORT_IN+PORT_OPEN
    bne ports_flag_predicate
ports_output_open_p:
    lda #PORT_OUT+PORT_OPEN
ports_flag_predicate:
    sta ports_flags
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_PORT
    bne pm_false
    ldy #6
    #hlda obj
    and ports_flags
    cmp ports_flags
    beq pm_true
    jmp pm_false
ports_binary_p:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_PORT
    bne pm_false
    ldy #6
    #hlda obj
    and #PORT_BINARY
    bne pm_true
    jmp pm_false
ports_textual_p:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_PORT
    bne pm_false
    ldy #6
    #hlda obj
    and #PORT_BINARY
    beq pm_true
    jmp pm_false
ports_close_input:
    lda #PORT_IN
    bne ports_close_direction
ports_close_output:
    lda #PORT_OUT
    bne ports_close_direction
ports_close:
    lda #0
ports_close_direction:
    sta ports_flags
    jsr pm_next
    jsr ports_require
    ldy #6
    #hlda obj
    and ports_flags
    cmp ports_flags
    bne pm_type_error
    #hlda obj
    and #PORT_OPEN
    beq ports_close_finish
    #hlda obj
    and #PORT_FILE
    beq ports_close_finish
    jsr ports_file_close
ports_close_finish:
    ldy #6
    #hlda obj
    and #255-PORT_OPEN
    #hsta obj
    jmp pm_unspecified

ports_select_input:
    jsr pm_nil_args
    bne ports_input_explicit
    lda ports_input_parameter
    sta obj
    lda ports_input_parameter+1
    sta obj+1
    jsr ports_parameter_value
    jmp ports_validate_input
ports_input_explicit:
    jsr pm_next
ports_validate_input:
    jsr ports_require
    ldy #6
    #hlda obj
    and #PORT_IN+PORT_OPEN+PORT_BINARY
    eor #PORT_IN+PORT_OPEN
    cmp ports_binary
    bne pm_type_error
    rts
ports_select_output:
    jsr pm_nil_args
    bne ports_output_explicit
    lda ports_output_parameter
    sta obj
    lda ports_output_parameter+1
    sta obj+1
    jsr ports_parameter_value
    jmp ports_validate_output
ports_output_explicit:
    jsr pm_next
ports_validate_output:
    jsr ports_require
    ldy #6
    #hlda obj
    and #PORT_OUT+PORT_OPEN+PORT_BINARY
    eor #PORT_OUT+PORT_OPEN
    cmp ports_binary
    bne pm_type_error
    rts
ports_parameter_value:
    ldy #2
    #hlda obj
    tax
    iny
    #hlda obj
    sta obj+1
    stx obj
    rts
ports_read_char:
    lda #0
    sta ports_binary
    sta ports_peek_mode
    sta ports_offset
    jsr ports_select_input
    jsr ports_get_byte
    bcs ports_eof
    jmp make_character
ports_peek_char:
    lda #0
    sta ports_binary
    sta ports_offset
    lda #1
    sta ports_peek_mode
    jsr ports_select_input
    jsr ports_get_byte
    bcs ports_eof
    jmp make_character
ports_read_u8:
    lda #0
    sta ports_peek_mode
    sta ports_offset
    lda #PORT_BINARY
    sta ports_binary
    jsr ports_select_input
    jsr ports_get_byte
    bcs ports_eof
    sta num
    lda #0
    sta num+1
    jmp make_integer
ports_peek_u8:
    lda #1
    sta ports_peek_mode
    lda #0
    sta ports_offset
    lda #PORT_BINARY
    sta ports_binary
    jsr ports_select_input
    jsr ports_get_byte
    bcs ports_eof
    sta num
    lda #0
    sta num+1
    jmp make_integer
ports_eof:
    lda #<eof_value
    sta val
    lda #>eof_value
    sta val+1
    rts
ports_ready:
    lda #0
    sta ports_binary
    jsr ports_select_input
    jmp ports_ready_kind
ports_u8_ready:
    lda #PORT_BINARY
    sta ports_binary
    jsr ports_select_input
ports_ready_kind:
    ldy #6
    #hlda obj
    and #PORT_DEFAULT
    beq pm_true
    lda ports_cache_count
    bne pm_true
    lda $c6
    bne pm_true
    jmp pm_false

; Return byte in A,C clear, or C set for EOF. obj is the selected input port.
; May clobber primitive scratch; preserves reader/printer ZP and src/vsp.
ports_get_byte:
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    ldy #6
    #hlda obj
    and #PORT_DEFAULT
    bne ports_default_byte
    #hlda obj
    and #PORT_FILE
    bne ports_file_get_byte
    ldy #2
    #hlda obj
    sta pm_b
    iny
    #hlda obj
    sta pm_b+1
    iny
    clc
    #hlda obj
    adc ports_offset
    sta pm_n
    iny
    #hlda obj
    adc #0
    sta pm_n+1
    ldy #0
    #hlda pm_b
    cmp #T_STRING
    beq ports_string_byte
    ldy #5
    lda pm_n+1
    #hcmp pm_b
    bcc ports_bytevector_byte
    bne ports_byte_eof
    dey
    lda pm_n
    #hcmp pm_b
    bcs ports_byte_eof
ports_bytevector_byte:
    ldy #2
    #hlda pm_b
    sta obj
    iny
    #hlda pm_b
    sta obj+1
    jsr dp_seek_list
    ldy #2
    #hlda obj
    tax
    iny
    #hlda obj
    sta obj+1
    stx obj
    ldy #2
    #hlda obj
    jmp ports_byte_found
ports_string_byte:
    lda pm_n+1
    bne ports_byte_eof
    ldy #4
    lda pm_n
    #hcmp pm_b
    bcs ports_byte_eof
    tax
    lda pm_b
    sta obj
    lda pm_b+1
    sta obj+1
    jsr text_ref
ports_byte_found:
    sta ports_io_byte
    lda ports_peek_mode
    bne ports_byte_return
    ldy #4
    clc
    #hlda pm_a
    adc #1
    #hsta pm_a
    iny
    #hlda pm_a
    adc #0
    #hsta pm_a
ports_byte_return:
    lda ports_io_byte
    clc
    rts
ports_byte_eof:
    sec
    rts

; The single physical console input has two bytes of lookahead, rooted as
; integer objects. This is enough for the datum reader's # and dot lookahead.
ports_default_byte:
    lda ports_cache_count
    cmp ports_offset
    bcc ports_cache_fill
    beq ports_cache_fill
    jmp ports_cache_ready
ports_cache_fill:
    jsr get_console_char
    cmp #$c1
    bcc ports_console_lower
    cmp #$db
    bcs ports_console_lower
    and #$7f
    jmp ports_console_byte
ports_console_lower:
    cmp #$41
    bcc ports_console_byte
    cmp #$5b
    bcs ports_console_byte
    ora #$20
ports_console_byte:
    cmp #13
    bne ports_console_no_cr
    lda #10
ports_console_no_cr:
    sta num
    lda #0
    sta num+1
    jsr make_integer
    lda ports_cache_count
    asl a
    tax
    lda val
    sta ports_cache0,x
    lda val+1
    sta ports_cache0+1,x
    inc ports_cache_count
    jmp ports_default_byte
ports_cache_ready:
    lda ports_offset
    asl a
    tax
    lda ports_cache0,x
    sta obj
    lda ports_cache0+1,x
    sta obj+1
    ldy #2
    #hlda obj
    sta ports_io_byte
    lda ports_peek_mode
    bne ports_byte_return
    dec ports_cache_count
    lda ports_cache1
    sta ports_cache0
    lda ports_cache1+1
    sta ports_cache0+1
    lda #0
    sta ports_cache1
    sta ports_cache1+1
    jmp ports_byte_return

ports_read:
    lda #0
    sta ports_binary
    jsr ports_select_input
    lda obj
    sta ports_reader_active
    lda obj+1
    sta ports_reader_active+1
    lda #1
    sta ctl_error_category
    jsr rd_read
    lda #0
    sta ctl_error_category
    sta ports_reader_active
    sta ports_reader_active+1
    rts
ports_reader_peek:
    sty ports_offset
    lda #1
    bne ports_reader_stream
ports_reader_get:
    lda #0
    sta ports_offset
ports_reader_stream:
    sta ports_peek_mode
    txa
    pha
    tya
    pha
    jsr ports_save_zp
    lda ports_reader_active
    sta obj
    lda ports_reader_active+1
    sta obj+1
    jsr ports_get_byte
    sta ports_io_byte
    lda #0
    rol a
    sta rd_stream_eof
    beq ports_reader_byte
    lda #0
    sta ports_io_byte
ports_reader_byte:
    jsr ports_restore_zp
    pla
    tay
    pla
    tax
    lda ports_io_byte
    rts

ports_write:
    lda #0
    beq ports_print
ports_display:
    lda #1
ports_print:
    sta ports_print_mode
    jsr pm_next
    lda obj
    sta pm_root
    lda obj+1
    sta pm_root+1
    lda #0
    sta ports_binary
    jsr ports_select_output
    jsr ports_activate_output
    lda pm_root
    sta val
    lda pm_root+1
    sta val+1
    lda ports_print_mode
    sta outmode
    jsr pr_write
    jsr ports_deactivate_output
    jmp pm_unspecified
ports_newline:
    lda #10
    sta ports_pending_byte
    jmp ports_write_text_byte
ports_write_char:
    jsr pm_next
    jsr pm_require_char
    ldy #2
    #hlda obj
    sta ports_pending_byte
ports_write_text_byte:
    lda #0
    sta ports_binary
    jsr ports_select_output
    jsr ports_activate_output
    lda ports_pending_byte
    jsr putchar
    jsr ports_deactivate_output
    jmp pm_unspecified
ports_write_u8:
    jsr pm_next
    jsr dp_byte
    lda num
    sta ports_pending_byte
    lda #PORT_BINARY
    sta ports_binary
    jsr ports_select_output
    lda ports_pending_byte
    jsr ports_append_byte
    jmp pm_unspecified
ports_flush:
    ; Both in-memory buffers and the synchronous C64 CHROUT are unbuffered.
    jsr pm_nil_args
    beq ports_flush_default
    jsr pm_next
    jmp ports_flush_validate
ports_flush_default:
    lda ports_output_parameter
    sta obj
    lda ports_output_parameter+1
    sta obj+1
    jsr ports_parameter_value
ports_flush_validate:
    jsr ports_require
    ldy #6
    #hlda obj
    and #PORT_OUT+PORT_OPEN
    cmp #PORT_OUT+PORT_OPEN
    bne pm_type_error
    jmp pm_unspecified
ports_activate_output:
    lda obj
    sta ports_active_output
    lda obj+1
    sta ports_active_output+1
    rts
ports_deactivate_output:
    lda #0
    sta ports_active_output
    sta ports_active_output+1
    rts

; Root putchar calls here. Carry set means handled, clear means C64 ROM.
; Preserve all interpreter zero page and CPU registers, even across GC.
ports_putchar:
    sta ports_io_byte
    txa
    pha
    tya
    pha
    jsr ports_save_zp
    lda ports_active_output
    ora ports_active_output+1
    beq ports_putchar_current
    lda ports_active_output
    sta obj
    lda ports_active_output+1
    sta obj+1
    jmp ports_putchar_selected
ports_putchar_current:
    lda ports_output_parameter
    ora ports_output_parameter+1
    beq ports_putchar_rom
    lda ports_output_parameter
    sta obj
    lda ports_output_parameter+1
    sta obj+1
    jsr ports_parameter_value
ports_putchar_selected:
    lda #0
    sta ports_binary
    jsr ports_validate_output
    ldy #6
    #hlda obj
    and #PORT_DEFAULT
    bne ports_putchar_rom
    lda ports_io_byte
    jsr ports_append_byte
    lda #1
    sta ports_handled
    jmp ports_putchar_restore
ports_putchar_rom:
    lda #0
    sta ports_handled
ports_putchar_restore:
    jsr ports_restore_zp
    pla
    tay
    pla
    tax
    lda ports_handled
    cmp #1
    lda ports_io_byte
    rts
ports_save_zp:
    ldx #$9f
ports_save_loop:
    lda $20,x
    sta ports_saved_zp,x
    dex
    cpx #$ff
    bne ports_save_loop
    rts
ports_restore_zp:
    ldx #$9f
ports_restore_loop:
    lda ports_saved_zp,x
    sta $20,x
    lda #0
    sta ports_saved_zp,x
    dex
    cpx #$ff
    bne ports_restore_loop
    rts
ports_reset:
    lda #0
    sta ports_active_output
    sta ports_active_output+1
    sta ports_reader_active
    sta ports_reader_active+1
    ldx #$9f
ports_reset_saved:
    sta ports_saved_zp,x
    dex
    cpx #$ff
    bne ports_reset_saved
    rts

; obj=output port,A=byte -> append. May clobber primitive scratch only.
ports_append_byte:
    sta ports_pending_byte
    ldy #6
    #hlda obj
    and #PORT_FILE
    bne ports_file_put_byte
    lda ports_pending_byte
    sta num
    lda #0
    sta num+1
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr make_integer
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    ldy #2
    #hlda pm_a
    sta arg2
    iny
    #hlda pm_a
    sta arg2+1
    jsr cons
    ldy #2
    lda val
    #hsta pm_a
    iny
    lda val+1
    #hsta pm_a
    iny
    clc
    #hlda pm_a
    adc #1
    #hsta pm_a
    iny
    #hlda pm_a
    adc #0
    bmi pm_range_error
    #hsta pm_a
    rts
ports_get_output_string:
    lda #0
    beq ports_get_output
ports_get_output_bytevector:
    lda #PORT_BINARY
ports_get_output:
    sta ports_binary
    jsr pm_next
    jsr ports_require
    ldy #6
    #hlda obj
    and #PORT_OUT+PORT_BINARY+PORT_DEFAULT+PORT_FILE
    eor #PORT_OUT
    cmp ports_binary
    bne pm_type_error
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    ldy #2
    #hlda obj
    sta arg1
    iny
    #hlda obj
    sta arg1+1
    lda ports_binary
    beq ports_output_text
    jsr ev_reverse
    lda val
    sta obj
    lda val+1
    sta obj+1
    jmp data_list_to_bytevector
ports_output_text:
    ldy #5
    #hlda pm_a
    bne pm_range_error
    dey
    #hlda pm_a
    sta strlen
    sta ports_string_index
    lda arg1
    sta pm_list
    lda arg1+1
    sta pm_list+1
ports_output_text_loop:
    lda ports_string_index
    beq pm_make_buffer_string
    dec ports_string_index
    lda pm_list
    sta obj
    lda pm_list+1
    sta obj+1
    ldy #2
    #hlda obj
    sta pm_b
    iny
    #hlda obj
    sta pm_b+1
    ldy #2
    #hlda pm_b
    ldx ports_string_index
    sta TOKEN_BUFFER,x
    jsr pm_cdr_obj
    lda obj
    sta pm_list
    lda obj+1
    sta pm_list+1
    jmp ports_output_text_loop

; C64 DOS sequential files. Logical files8..15 map to DOS data channels2..9.
; A file port keeps a peeked integer in+2, pendingEOF in+4, channel in+7.
ports_open_input_file:
    lda #PORT_IN+PORT_OPEN+PORT_FILE
    bne ports_file_open
ports_open_binary_input_file:
    lda #PORT_IN+PORT_OPEN+PORT_BINARY+PORT_FILE
    bne ports_file_open
ports_open_output_file:
    lda #PORT_OUT+PORT_OPEN+PORT_FILE
    bne ports_file_open
ports_open_binary_output_file:
    lda #PORT_OUT+PORT_OPEN+PORT_BINARY+PORT_FILE
ports_file_open:
    sta ports_file_flags
    jsr pm_next
    jsr pm_require_string
    jsr ports_file_slot
    lda #1
    sta ports_file_bit
    ldx #0
ports_file_slot_mask:
    cpx ports_file_slot_index
    beq ports_file_slot_ready
    asl ports_file_bit
    inx
    bne ports_file_slot_mask
ports_file_slot_ready:
    lda ports_file_flags
    and #PORT_OUT
    beq ports_file_name_read
    lda #'W'
    bne ports_file_name_mode
ports_file_name_read:
    lda #'R'
ports_file_name_mode:
    sta ports_file_mode
    jsr ports_file_name
    lda #2
    sta ctl_error_category
    jsr ports_ensure_dos_channel
    bcs ports_file_error
    lda strlen
    ldx #<TOKEN_BUFFER
    ldy #>TOKEN_BUFFER
    jsr ports_rom_setnam
    lda ports_file_slot_index
    clc
    adc #8
    sta ports_file_channel
    lda ports_file_slot_index
    clc
    adc #2
    tay
    lda ports_file_channel
    ldx #8
    jsr ports_rom_setlfs
    jsr ports_rom_open
    bcs ports_file_error
    jsr ports_file_check_status
    bcc ports_file_open_success
    lda ports_file_channel
    jsr ports_rom_close
    jmp ports_file_error
ports_file_open_success:
    ldx ports_file_slot_index
    lda #255
    sta ports_file_tiny_left,x
    lda ports_file_flags
    and #PORT_IN
    beq ports_file_length_ready
    ; 1541 DOS overwrites initial EOF state after prefetching a tiny file.
    ; Its channel metadata distinguishes empty/one/two-byte files without
    ; consuming payload or confusing an empty file with a single NUL byte.
    txa
    clc
    adc #$2d                 ; LINTAB[$022b + secondary address 2..9]
    jsr ports_dos_mem_read
    and #$3f                 ; read/write flag bits precede logical index
    cmp #6
    bcs ports_file_metadata_error
    clc
    adc #$44                 ; LSTCHR[$0244 + logical index]
    jsr ports_dos_mem_read
    cmp #1
    bcc ports_file_length_ready ; zero means the first block is not the last
    cmp #4
    bcs ports_file_length_ready
    sec
    sbc #1                   ; final used offset 1..3 => 0..2 payload bytes
    ldx ports_file_slot_index
    sta ports_file_tiny_left,x
ports_file_length_ready:
    lda ports_file_mask
    ora ports_file_bit
    sta ports_file_mask
    lda #0
    sta ctl_error_category
    jsr ports_nil_source
    lda ports_file_flags
    jsr ports_new
    ldy #7
    lda ports_file_channel
    #hsta val
    rts
ports_file_slot:
    lda #1
    ldx #0
ports_file_slot_loop:
    sta ports_file_bit
    and ports_file_mask
    beq ports_file_slot_found
    lda ports_file_bit
    asl a
    inx
    cpx #8
    bcc ports_file_slot_loop
    jmp ports_file_error
ports_file_slot_found:
    stx ports_file_slot_index
    rts
ports_file_name:
    ldy #4
    #hlda obj
    beq ports_file_error
    cmp #251
    bcs pm_range_error
    sta strlen
    lda #0
    sta ports_file_name_index
ports_file_name_loop:
    lda ports_file_name_index
    cmp strlen
    beq ports_file_name_suffix
    tax
    jsr text_ref
    cmp #33
    bcc ports_file_error
    cmp #','
    beq ports_file_error
    cmp #'*'
    beq ports_file_error
    cmp #'?'
    beq ports_file_error
    cmp #97
    bcc ports_file_name_store
    cmp #123
    bcs ports_file_name_store
    and #$df
ports_file_name_store:
    ldx ports_file_name_index
    sta TOKEN_BUFFER,x
    inc ports_file_name_index
    jmp ports_file_name_loop
ports_file_name_suffix:
    ldx strlen
    lda #','
    sta TOKEN_BUFFER,x
    inx
    lda #'S'
    sta TOKEN_BUFFER,x
    inx
    lda #','
    sta TOKEN_BUFFER,x
    inx
    lda ports_file_mode
    sta TOKEN_BUFFER,x
    inx
    stx strlen
    rts
ports_file_close:
    ldy #7
    #hlda obj
    and #15
    sta ports_file_channel
    jsr ports_rom_close
    lda ports_file_channel
    sec
    sbc #8
    tax
    lda #1
ports_file_close_mask:
    cpx #0
    beq ports_file_close_release
    asl a
    dex
    bne ports_file_close_mask
ports_file_close_release:
    eor #255
    and ports_file_mask
    sta ports_file_mask
    rts
ports_file_get_byte:
    ; +5 is the number of queued lookahead bytes (at most two).
    ldy #5
    #hlda pm_a
    cmp ports_offset
    bcc ports_file_fill
    beq ports_file_fill
    jmp ports_file_cached
ports_file_fill:
    ldy #7
    #hlda pm_a
    and #15
    sec
    sbc #8
    tax
    lda ports_file_tiny_left,x
    cmp #255
    beq ports_file_fill_status
    cmp #0
    beq ports_byte_eof
    dec ports_file_tiny_left,x
ports_file_fill_status:
    ldy #4
    #hlda pm_a
    bne ports_byte_eof
    ldy #7
    #hlda pm_a
    and #15
    tax
    lda ctl_error_category
    sta ports_file_previous_category
    lda #2
    sta ctl_error_category
    jsr ports_rom_chkin
    bcs ports_file_error
    jsr ports_rom_chrin
    sta ports_io_byte
    jsr ports_rom_readst
    sta ports_file_status
    jsr ports_rom_clrchn
    lda ports_file_status
    and #$bf
    bne ports_file_error
    lda ports_file_status
    and #64
    beq ports_file_not_last
    ldy #4
    lda #1
    #hsta pm_a
ports_file_not_last:
    lda ports_file_previous_category
    sta ctl_error_category
    lda ports_io_byte
    sta num
    lda #0
    sta num+1
    jsr make_integer
    lda val
    sta arg1
    lda val+1
    sta arg1+1
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    ldy #5
    #hlda pm_a
    beq ports_file_queue_first
    ; The existing one-byte queue has exactly one pair.
    ldy #2
    #hlda pm_a
    sta pm_b
    iny
    #hlda pm_a
    sta pm_b+1
    ldy #4
    lda val
    #hsta pm_b
    iny
    lda val+1
    #hsta pm_b
    jmp ports_file_queue_count
ports_file_queue_first:
    ldy #2
    lda val
    #hsta pm_a
    iny
    lda val+1
    #hsta pm_a
ports_file_queue_count:
    ldy #5
    #hlda pm_a
    clc
    adc #1
    #hsta pm_a
    jmp ports_file_get_byte
ports_file_cached:
    ldy #2
    #hlda pm_a
    sta pm_b
    iny
    #hlda pm_a
    sta pm_b+1
    lda ports_offset
    beq ports_file_cached_pair
    ldy #4
    #hlda pm_b
    tax
    iny
    #hlda pm_b
    sta pm_b+1
    stx pm_b
ports_file_cached_pair:
    ldy #2
    #hlda pm_b
    sta obj
    iny
    #hlda pm_b
    sta obj+1
    ldy #2
    #hlda obj
    sta ports_io_byte
    lda ports_peek_mode
    bne ports_byte_return
    ldy #4
    #hlda pm_b
    tax
    iny
    #hlda pm_b
    ldy #3
    #hsta pm_a
    dey
    txa
    #hsta pm_a
    ldy #5
    #hlda pm_a
    sec
    sbc #1
    #hsta pm_a
    jmp ports_byte_return
ports_file_put_byte:
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    ldy #7
    #hlda obj
    and #15
    tax
    lda #2
    sta ctl_error_category
    jsr ports_rom_chkout
    bcs ports_file_error
    lda ports_pending_byte
    jsr ports_rom_chrout
    jsr ports_rom_readst
    sta ports_file_status
    jsr ports_rom_clrchn
    lda ports_file_status
    bne ports_file_error
    lda #0
    sta ctl_error_category
    rts
ports_file_error:
    jsr ports_rom_clrchn
    lda #2
    sta ctl_error_category
    lda #ERR_INPUT
    jmp sys_error
ports_file_check_status:
    ; DOS errors are reported on channel15 even when KERNAL OPEN succeeds.
    ; Keep that channel open: closing DOS channel15 closes other DOS files.
    jsr ports_ensure_dos_channel
    bcs ports_file_status_bad
    ldx #127
    jsr ports_rom_chkin
    bcs ports_file_status_bad
    jsr ports_rom_chrin
    sta ports_file_digit1
    jsr ports_rom_chrin
    sta ports_file_digit2
    lda #64
    sta ports_file_status_left
    lda #0
    sta ports_file_seen_commas
    sta ports_file_track_count
ports_file_status_rest:
    jsr ports_rom_chrin
    cmp #13
    beq ports_file_status_done
    cmp #','
    bne ports_file_status_track
    inc ports_file_seen_commas
    jmp ports_file_status_next
ports_file_status_track:
    ldx ports_file_seen_commas
    cpx #2
    bne ports_file_status_next
    ldx ports_file_track_count
    cpx #2
    bcs ports_file_status_next
    sta ports_file_track_digits,x
    inc ports_file_track_count
ports_file_status_next:
    dec ports_file_status_left
    bne ports_file_status_rest
ports_file_status_done:
    jsr ports_rom_clrchn
    lda ports_file_digit1
    cmp #'0'
    bne ports_file_status_bad
    lda ports_file_digit2
    cmp #'0'
    bne ports_file_status_bad
    clc
    rts
ports_ensure_dos_channel:
    lda ports_dos_open
    bne ports_dos_channel_ready
    lda #0
    ldx #<TOKEN_BUFFER
    ldy #>TOKEN_BUFFER
    jsr ports_rom_setnam
    lda #127
    ldx #8
    ldy #15
    jsr ports_rom_setlfs
    jsr ports_rom_open
    bcs ports_file_status_bad
    lda #1
    sta ports_dos_open
ports_dos_channel_ready:
    clc
    rts
ports_file_status_bad:
    sec
    rts
; Read one byte of 1541-compatible DOS RAM in page $02 through channel15.
; M-R is binary: consume exactly the requested byte, including NUL or CR.
ports_dos_mem_read:
    sta ports_mr_command+3
    ldx #127
    jsr ports_rom_chkout
    bcs ports_file_metadata_error
    lda #0
    sta ports_mr_index
ports_dos_mem_command:
    ldx ports_mr_index
    lda ports_mr_command,x
    jsr ports_rom_chrout
    inc ports_mr_index
    lda ports_mr_index
    cmp #6
    bne ports_dos_mem_command
    jsr ports_rom_clrchn
    jsr ports_rom_readst
    bne ports_file_metadata_error ; CHKIN clears write status on entry
    ldx #127
    jsr ports_rom_chkin
    bcs ports_file_metadata_error
    jsr ports_rom_chrin
    sta ports_mr_value
    jsr ports_rom_readst
    and #$bf
    bne ports_file_metadata_error
    jsr ports_rom_clrchn
    lda ports_mr_value
    rts
ports_file_metadata_error:
    lda ports_file_channel
    jsr ports_rom_close
    jmp ports_file_error
ports_delete_file:
    jsr pm_next
    jsr pm_require_string
    ldy #4
    #hlda obj
    beq ports_file_error
    cmp #251
    bcs ports_file_error
    sta ports_file_name_length
    lda #'S'
    sta TOKEN_BUFFER
    lda #':'
    sta TOKEN_BUFFER+1
    lda #0
    sta ports_file_name_index
ports_delete_name_loop:
    lda ports_file_name_index
    cmp ports_file_name_length
    beq ports_delete_command
    tax
    jsr text_ref
    cmp #33
    bcc ports_file_error
    cmp #','
    beq ports_file_error
    cmp #'*'
    beq ports_file_error
    cmp #'?'
    beq ports_file_error
    cmp #':'
    beq ports_file_error
    cmp #97
    bcc ports_delete_name_store
    cmp #123
    bcs ports_delete_name_store
    and #$df
ports_delete_name_store:
    ldx ports_file_name_index
    sta TOKEN_BUFFER+2,x
    inc ports_file_name_index
    jmp ports_delete_name_loop
ports_delete_command:
    lda ports_file_name_length
    clc
    adc #2
    sta ports_file_name_length
    lda #2
    sta ctl_error_category
    jsr ports_ensure_dos_channel
    bcs ports_file_error
    ldx #127
    jsr ports_rom_chkout
    bcs ports_file_error
    lda #0
    sta ports_file_name_index
ports_delete_send:
    ldx ports_file_name_index
    cpx ports_file_name_length
    beq ports_delete_send_cr
    lda TOKEN_BUFFER,x
    jsr ports_rom_chrout
    inc ports_file_name_index
    jmp ports_delete_send
ports_delete_send_cr:
    lda #13
    jsr ports_rom_chrout
    jsr ports_rom_clrchn
    jsr ports_file_check_status
    lda ports_file_digit1
    cmp #'0'
    bne ports_file_error
    lda ports_file_digit2
    cmp #'1'
    bne ports_file_error
    lda ports_file_track_count
    cmp #2
    bne ports_file_error
    lda ports_file_track_digits
    cmp #'0'
    bne ports_file_error
    lda ports_file_track_digits+1
    cmp #'1'
    bne ports_file_error
    lda #0
    sta ctl_error_category
    jmp pm_unspecified
ports_fold_case:
    jsr pm_next
    jsr ports_require
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_BOOL
    bne pm_type_error
    ldy #2
    #hlda obj
    beq ports_fold_case_off
    ldy #7
    #hlda pm_a
    ora #128
    #hsta pm_a
    jmp pm_unspecified
ports_fold_case_off:
    ldy #7
    #hlda pm_a
    and #127
    #hsta pm_a
    jmp pm_unspecified
; Shared root wrapper exchanges ROM/interpreter workspace and preserves ZP.
ports_rom_setnam:
    pha
    lda #$bd
    bne ports_rom_vector
ports_rom_setlfs:
    pha
    lda #$ba
    bne ports_rom_vector
ports_rom_open:
    pha
    lda #$c0
    bne ports_rom_vector
ports_rom_close:
    pha
    lda #$c3
    bne ports_rom_vector
ports_rom_chkin:
    pha
    lda #$c6
    bne ports_rom_vector
ports_rom_chkout:
    pha
    lda #$c9
    bne ports_rom_vector
ports_rom_clrchn:
    pha
    lda #$cc
    bne ports_rom_vector
ports_rom_chrin:
    pha
    lda #$cf
    bne ports_rom_vector
ports_rom_chrout:
    pha
    lda #$d2
    bne ports_rom_vector
ports_rom_readst:
    pha
    lda #$b7
ports_rom_vector:
    sta io_vector
    lda #$ff
    sta io_vector+1
    pla
    jmp kernal_call

ports_roots_begin:
ports_input_parameter: .word 0
ports_output_parameter: .word 0
ports_error_parameter: .word 0
ports_active_output: .word 0
ports_reader_active: .word 0
ports_cache0: .word 0
ports_cache1: .word 0
ports_saved_zp: .fill $a0,0
ports_roots_end:
ports_cache_count: .byte 0
ports_io_byte: .byte 0
ports_flags: .byte 0
ports_binary: .byte 0
ports_peek_mode: .byte 0
ports_offset: .byte 0
ports_handled: .byte 0
ports_pending_byte: .byte 0
ports_print_mode: .byte 0
ports_string_index: .byte 0
ports_file_mask: .byte 0
ports_file_bit: .byte 0
ports_file_slot_index: .byte 0
ports_file_channel: .byte 0
ports_file_flags: .byte 0
ports_file_mode: .byte 0
ports_file_name_index: .byte 0
ports_file_name_length: .byte 0
ports_file_status: .byte 0
ports_file_digit1: .byte 0
ports_file_digit2: .byte 0
ports_file_previous_category: .byte 0
ports_file_status_left: .byte 0
ports_dos_open: .byte 0
ports_file_seen_commas: .byte 0
ports_file_track_count: .byte 0
ports_file_track_digits: .fill 2,0
ports_file_tiny_left: .fill 8,255
ports_mr_command: .byte 'M','-','R',0,2,1
ports_mr_index: .byte 0
ports_mr_value: .byte 0
ports_name_input: .text "current-input-port"
ports_name_output: .text "current-output-port"
ports_name_error: .text "current-error-port"
ports_primitive_table:
    .null "port?"
    .word ports_port_p
    .byte 1,1
    .null "input-port?"
    .word ports_input_p
    .byte 1,1
    .null "output-port?"
    .word ports_output_p
    .byte 1,1
    .null "textual-port?"
    .word ports_textual_p
    .byte 1,1
    .null "binary-port?"
    .word ports_binary_p
    .byte 1,1
    .null "input-port-open?"
    .word ports_input_open_p
    .byte 1,1
    .null "output-port-open?"
    .word ports_output_open_p
    .byte 1,1
    .null "close-port"
    .word ports_close
    .byte 1,1
    .null "close-input-port"
    .word ports_close_input
    .byte 1,1
    .null "close-output-port"
    .word ports_close_output
    .byte 1,1
    .null "open-input-string"
    .word ports_open_input_string
    .byte 1,1
    .null "open-output-string"
    .word ports_open_output_string
    .byte 0,0
    .null "get-output-string"
    .word ports_get_output_string
    .byte 1,1
    .null "open-input-bytevector"
    .word ports_open_input_bytevector
    .byte 1,1
    .null "open-output-bytevector"
    .word ports_open_output_bytevector
    .byte 0,0
    .null "get-output-bytevector"
    .word ports_get_output_bytevector
    .byte 1,1
    .null "read-char"
    .word ports_read_char
    .byte 0,1
    .null "peek-char"
    .word ports_peek_char
    .byte 0,1
    .null "char-ready?"
    .word ports_ready
    .byte 0,1
    .null "read-u8"
    .word ports_read_u8
    .byte 0,1
    .null "peek-u8"
    .word ports_peek_u8
    .byte 0,1
    .null "u8-ready?"
    .word ports_u8_ready
    .byte 0,1
    .null "read"
    .word ports_read
    .byte 0,1
    .null "eof-object"
    .word ports_eof
    .byte 0,0
    .null "write"
    .word ports_write
    .byte 1,2
    .null "write-simple"
    .word graph_write_simple
    .byte 1,2
    .null "write-shared"
    .word graph_write_shared
    .byte 1,2
    .null "display"
    .word ports_display
    .byte 1,2
    .null "newline"
    .word ports_newline
    .byte 0,1
    .null "write-char"
    .word ports_write_char
    .byte 1,2
    .null "write-u8"
    .word ports_write_u8
    .byte 1,2
    .null "flush-output-port"
    .word ports_flush
    .byte 0,1
    .null "open-input-file"
    .word ports_open_input_file
    .byte 1,1
    .null "open-output-file"
    .word ports_open_output_file
    .byte 1,1
    .null "open-binary-input-file"
    .word ports_open_binary_input_file
    .byte 1,1
    .null "open-binary-output-file"
    .word ports_open_binary_output_file
    .byte 1,1
    .null "%port-fold-case!"
    .word ports_fold_case
    .byte 2,2
    .null "delete-file"
    .word ports_delete_file
    .byte 1,1
    .byte 0
