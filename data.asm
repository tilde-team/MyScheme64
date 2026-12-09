; R7RS vectors, bytevectors and generative record storage.
; Vector headers: +2 proper backing list, +4 length. Records: +2 type,
; +4 field list,+6 length. All references are ordinary shared-ABI objects.
dp_require:
    ldy #0
    #hlda obj
    cmp dp_tag
    bne pm_type_error
    rts
dp_byte:
    jsr pm_get_integer
    lda num+1
    bne pm_range_error
    rts
dp_vector_p:
    lda #T_VECTOR
    bne dp_predicate
dp_bytevector_p:
    lda #T_BYTEVECTOR
dp_predicate:
    sta dp_tag
    jsr pm_next
    ldy #0
    #hlda obj
    cmp dp_tag
    beq pm_true
    jmp pm_false
dp_vector:
    lda args
    sta obj
    lda args+1
    sta obj+1
data_list_to_vector:
    lda #T_VECTOR
    bne dp_construct
dp_bytevector:
    lda args
    sta obj
    lda args+1
    sta obj+1
data_list_to_bytevector:
    lda #T_BYTEVECTOR
    bne dp_construct
dp_list_vector:
    jsr pm_next
    jmp data_list_to_vector
dp_list_bytevector:
    jsr pm_next
    jmp data_list_to_bytevector
dp_construct:
    sta dp_tag
    jsr dp_copy_list
    lda dp_tag
    jsr alloc_cell
    ldy #2
    lda pm_root
    #hsta val
    iny
    lda pm_root+1
    #hsta val
    iny
    lda pm_n
    #hsta val
    iny
    lda pm_n+1
    #hsta val
    rts
; Copy a proper list, validating byte elements for a bytevector constructor.
dp_copy_list:
    lda obj
    sta pm_list
    lda obj+1
    sta pm_list+1
    lda #<nil_value
    sta pm_root
    sta pm_tail
    lda #>nil_value
    sta pm_root+1
    sta pm_tail+1
    lda #0
    sta pm_n
    sta pm_n+1
dp_copy_loop:
    lda pm_list
    sta obj
    lda pm_list+1
    sta obj+1
    jsr pm_obj_nil
    beq dp_copy_done
    jsr pm_require_pair
    ldy #2
    #hlda obj
    sta arg1
    iny
    #hlda obj
    sta arg1+1
    lda dp_tag
    cmp #T_BYTEVECTOR
    bne dp_copy_cons
    lda arg1
    sta obj
    lda arg1+1
    sta obj+1
    jsr dp_byte
dp_copy_cons:
    lda #<nil_value
    sta arg2
    lda #>nil_value
    sta arg2+1
    jsr cons
    jsr pm_append_node
    inc pm_n
    bne dp_copy_advance
    inc pm_n+1
    bmi pm_range_error
dp_copy_advance:
    lda pm_list
    sta obj
    lda pm_list+1
    sta obj+1
    jsr pm_cdr_obj
    lda obj
    sta pm_list
    lda obj+1
    sta pm_list+1
    jmp dp_copy_loop
dp_copy_done:
    rts
dp_vector_length:
    lda #T_VECTOR
    bne dp_length
dp_bytevector_length:
    lda #T_BYTEVECTOR
dp_length:
    sta dp_tag
    jsr pm_next
    jsr dp_require
    ldy #4
    #hlda obj
    sta num
    iny
    #hlda obj
    sta num+1
    jmp make_integer
dp_vector_ref:
    lda #T_VECTOR
    bne dp_index_read
dp_bytevector_ref:
    lda #T_BYTEVECTOR
dp_index_read:
    sta dp_tag
    lda #0
    beq dp_index
dp_vector_set:
    lda #T_VECTOR
    bne dp_index_write
dp_bytevector_set:
    lda #T_BYTEVECTOR
dp_index_write:
    sta dp_tag
    lda #1
dp_index:
    sta dp_mode
    jsr pm_next
    jsr dp_require
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bmi pm_range_error
    ldy #5
    lda num+1
    #hcmp pm_a
    bcc dp_index_valid
    bne pm_range_error
    dey
    lda num
    #hcmp pm_a
    bcs pm_range_error
dp_index_valid:
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    ldy #2
    #hlda pm_a
    sta obj
    iny
    #hlda pm_a
    sta obj+1
    jsr dp_seek_list
    lda dp_mode
    bne dp_index_store
    ldy #2
    jmp pm_word_to_val
dp_index_store:
    lda obj
    sta pm_b
    lda obj+1
    sta pm_b+1
    jsr pm_next
    lda dp_tag
    cmp #T_BYTEVECTOR
    bne dp_index_store_value
    jsr dp_byte
dp_index_store_value:
    ldy #2
    lda obj
    #hsta pm_b
    iny
    lda obj+1
    #hsta pm_b
    jmp pm_unspecified
; obj=list, pm_n=nonnegative index -> obj=selected pair.
dp_seek_list:
    lda pm_n
    ora pm_n+1
    beq dp_seek_done
    jsr pm_cdr_obj
    sec
    lda pm_n
    sbc #1
    sta pm_n
    bcs dp_seek_list
    dec pm_n+1
    jmp dp_seek_list
dp_seek_done:
    jsr pm_require_pair
    rts

dp_record_type:
    jsr pm_next
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    lda #T_VECTOR
    sta dp_tag
    jsr dp_copy_list
    lda #T_RECORDTYPE
    jsr alloc_cell
    jmp dp_record_header
dp_record_make:
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_RECORDTYPE
    bne pm_type_error
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    lda #T_VECTOR
    sta dp_tag
    jsr dp_copy_list
    ldy #6
    #hlda pm_a
    cmp pm_n
    bne pm_arity_error
    iny
    #hlda pm_a
    cmp pm_n+1
    bne pm_arity_error
    lda #T_RECORD
    jsr alloc_cell
dp_record_header:
    ldy #2
    lda pm_a
    #hsta val
    iny
    lda pm_a+1
    #hsta val
    iny
    lda pm_root
    #hsta val
    iny
    lda pm_root+1
    #hsta val
    iny
    lda pm_n
    #hsta val
    iny
    lda pm_n+1
    #hsta val
    rts
dp_record_p:
    jsr pm_next
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_RECORDTYPE
    bne pm_type_error
    #hlda pm_a
    cmp #T_RECORD
    bne pm_false
    ldy #2
    #hlda pm_a
    cmp obj
    bne pm_false
    iny
    #hlda pm_a
    cmp obj+1
    bne pm_false
    jmp pm_true
dp_record_ref:
    lda #0
    beq dp_record_index
dp_record_set:
    lda #1
dp_record_index:
    sta dp_mode
    lda #T_VECTOR
    sta dp_tag
    jsr pm_next
    lda obj
    sta pm_a
    lda obj+1
    sta pm_a+1
    ldy #0
    #hlda obj
    cmp #T_RECORD
    bne pm_type_error
    jsr pm_next
    ldy #0
    #hlda obj
    cmp #T_RECORDTYPE
    bne pm_type_error
    ldy #2
    #hlda pm_a
    cmp obj
    bne pm_type_error
    iny
    #hlda pm_a
    cmp obj+1
    bne pm_type_error
    jsr pm_next
    jsr pm_get_integer
    lda num+1
    bmi pm_range_error
    ldy #7
    lda num+1
    #hcmp pm_a
    bcc dp_record_index_ok
    bne pm_range_error
    dey
    lda num
    #hcmp pm_a
    bcs pm_range_error
dp_record_index_ok:
    lda num
    sta pm_n
    lda num+1
    sta pm_n+1
    ldy #4
    #hlda pm_a
    sta obj
    iny
    #hlda pm_a
    sta obj+1
    jsr dp_seek_list
    lda dp_mode
    bne dp_index_store
    ldy #2
    jmp pm_word_to_val

dp_tag: .byte 0
dp_mode: .byte 0
data_primitive_table:
    .null "vector?"
    .word dp_vector_p
    .byte 1,1
    .null "vector"
    .word dp_vector
    .byte 0,255
    .null "list->vector"
    .word dp_list_vector
    .byte 1,1
    .null "vector-length"
    .word dp_vector_length
    .byte 1,1
    .null "vector-ref"
    .word dp_vector_ref
    .byte 2,2
    .null "vector-set!"
    .word dp_vector_set
    .byte 3,3
    .null "bytevector?"
    .word dp_bytevector_p
    .byte 1,1
    .null "bytevector"
    .word dp_bytevector
    .byte 0,255
    .null "%list->bytevector"
    .word dp_list_bytevector
    .byte 1,1
    .null "bytevector-length"
    .word dp_bytevector_length
    .byte 1,1
    .null "bytevector-u8-ref"
    .word dp_bytevector_ref
    .byte 2,2
    .null "bytevector-u8-set!"
    .word dp_bytevector_set
    .byte 3,3
    .null "%make-record-type"
    .word dp_record_type
    .byte 2,2
    .null "%make-record"
    .word dp_record_make
    .byte 2,2
    .null "%record?"
    .word dp_record_p
    .byte 2,2
    .null "%record-ref"
    .word dp_record_ref
    .byte 3,3
    .null "%record-set!"
    .word dp_record_set
    .byte 4,4
    .byte 0
