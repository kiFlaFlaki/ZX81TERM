; ANSI/DEC controls used by text BBSes, on the 24-row terminal body.
ansi_max_params equ 8

ansi_init:
        xor a
        ld (escape_state),a
        ld (ansi_rendition),a
        ld (ansi_saved_rendition),a
        ld (ansi_saved_row),a
        ld (ansi_saved_col),a
        ld (ansi_graphics),a
        ld (ansi_app_cursor),a
        inc a
        ld (cursor_visible),a
        ld (ansi_autowrap),a
        ld (ansi_newline_mode),a
        jp ansi_update_inverse

ansi_begin_csi:
        xor a
        ld (ansi_private),a
        ld (ansi_params),a
        inc a
        ld (ansi_param_count),a
        ld a,2
        jp rx_state

ansi_csi:
        cp 64
        jr nc,ansi_dispatch
        cp 59                   ; semicolon
        jr z,ansi_next_param
        cp 63                   ; DEC private prefix
        jr z,ansi_set_private
        sub 48
        cp 10
        jr nc,ansi_ignore_csi
        ld b,a
        call ansi_param_slot
        ld a,(hl)
        cp 26
        jr nc,ansi_saturate
        add a,a
        ld c,a
        add a,a
        add a,a
        add a,c
        add a,b
        jr nc,ansi_save_param
ansi_saturate:
        ld a,255
ansi_save_param:
        ld (hl),a
        ret

ansi_next_param:
        ld a,(ansi_param_count)
        cp ansi_max_params
        jr z,ansi_ignore_csi
        inc a
        ld (ansi_param_count),a
        call ansi_param_slot
        ld (hl),0
        ret

ansi_set_private:
        ld a,(ansi_param_count)
        cp 1
        jr nz,ansi_ignore_csi
        ld a,(ansi_params)
        or a
        jr nz,ansi_ignore_csi
        ld a,1
        ld (ansi_private),a
        ret

ansi_ignore_csi:
        ld a,5
        jp rx_state

ansi_param_slot:
        ld a,(ansi_param_count)
        dec a
        ld e,a
        ld d,0
        ld hl,ansi_params
        add hl,de
        ret

ansi_dispatch:
        ld c,a
        xor a
        ld (escape_state),a
        ld a,(ansi_private)
        or a
        ld a,c
        jr nz,ansi_private_command
        sub 64
        cp 54                   ; through u
        ret nc
        add a,a
        ld e,a
        ld d,0
        ld hl,ansi_commands
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        jp (hl)
ansi_private_command:
        cp 104
        jp z,ansi_set_mode
        cp 108
        jp z,ansi_reset_mode
ansi_noop:
        ret

ansi_commands:
        ; @ A B C D E F G
        dw ansi_noop,ansi_up,ansi_down,ansi_right,ansi_left
        dw ansi_next_line,ansi_prev_line,ansi_column
        ; H I J K L M N O
        dw ansi_position,ansi_noop,ansi_erase_display,ansi_erase_line
        dw ansi_noop,ansi_noop,ansi_noop,ansi_noop
        ; P Q R S T U V W
        dw ansi_noop,ansi_noop,ansi_noop,ansi_noop
        dw ansi_noop,ansi_noop,ansi_noop,ansi_noop
        ; X Y Z [ \ ] ^ _
        dw ansi_erase_chars,ansi_noop,ansi_noop,ansi_noop
        dw ansi_noop,ansi_noop,ansi_noop,ansi_noop
        ; ` a b c d e f g
        dw ansi_column,ansi_right,ansi_noop,ansi_noop
        dw ansi_row,ansi_down,ansi_position,ansi_noop
        ; h i j k l m n o
        dw ansi_set_mode,ansi_noop,ansi_noop,ansi_noop
        dw ansi_reset_mode,ansi_sgr,ansi_report,ansi_noop
        ; p q r s t u
        dw ansi_noop,ansi_noop,ansi_noop,ansi_save,ansi_noop,ansi_restore

ansi_count:
        ld a,(ansi_params)
        or a
        ret nz
        inc a
        ret

ansi_up:
        call ansi_count
        ld b,a
        ld a,(rows_used)
        sub b
        jr nc,ansi_set_row
        xor a
        jr ansi_set_row
ansi_down:
        call ansi_count
        ld b,a
        ld a,(rows_used)
        add a,b
        jr nc,ansi_set_row
        ld a,text_rows-1
        jr ansi_set_row
ansi_right:
        call ansi_count
        ld b,a
        call ansi_current_col
        add a,b
        jr nc,ansi_set_col
        ld a,255
        jr ansi_set_col
ansi_left:
        call ansi_count
        ld b,a
        call ansi_current_col
        sub b
        jr nc,ansi_set_col
        xor a
        jr ansi_set_col
ansi_next_line:
        call ansi_down
        jp carriage_return
ansi_prev_line:
        call ansi_up
        jp carriage_return
ansi_position:
        call ansi_row
        ld a,(ansi_param_count)
        cp 2
        ld a,0
        jr c,ansi_set_col
        ld a,(ansi_params+1)
        jr ansi_column_one_based
ansi_column:
        ld a,(ansi_params)
ansi_column_one_based:
        or a
        jr z,ansi_set_col
        dec a
        jr ansi_set_col
ansi_row:
        call ansi_count
        dec a
ansi_set_row:
        cp text_rows
        jr c,ansi_row_valid
        ld a,text_rows-1
ansi_row_valid:
        ld (rows_used),a
        ld hl,(raster_base+1)
        add a,h
        cp mirror_page
        jr c,ansi_row_in_ring
        sub ring_rows
ansi_row_in_ring:
        ld h,a
        ld (row_bitmap),hl
        ret

ansi_set_col:
        ld hl,width
        cp (hl)
        jr c,ansi_col_valid
        ld a,(hl)
        dec a
ansi_col_valid:
        ld (column),a
        ret
ansi_current_col:
        ld a,(column)
        ld hl,width
        cp (hl)
        ret c
        ld a,(hl)
        dec a
        ret

ansi_linefeed:
        ld a,(ansi_newline_mode)
        or a
        jp nz,newline
ansi_index:
        call ansi_current_col
        push af
        call newline
        pop af
        jp ansi_set_col
ansi_reverse_index:
        ld a,(rows_used)
        or a
        jr z,ansi_scroll_down
        dec a
        jp ansi_set_row
ansi_scroll_down:
        ld hl,(raster_base+1)
        dec h
        bit 7,h
        jr nz,ansi_reverse_row_ready
        ld h,last_page
ansi_reverse_row_ready:
        call ansi_background_byte
        call fill_text_row
        ld (raster_base+1),hl
        ld (row_bitmap),hl
        jp reset_wrap_flag

ansi_save:
        call ansi_current_col
        ld (ansi_saved_col),a
        ld a,(rows_used)
        ld (ansi_saved_row),a
        ld a,(ansi_rendition)
        ld (ansi_saved_rendition),a
        ret
ansi_restore:
        ld a,(ansi_saved_row)
        call ansi_set_row
        ld a,(ansi_saved_col)
        call ansi_set_col
        ld a,(ansi_saved_rendition)
        ld (ansi_rendition),a
        jp ansi_update_inverse
ansi_reset_screen:
        call ansi_init
        jp clear_screen

ansi_set_mode:
        ld d,1
        jr ansi_apply_modes
ansi_reset_mode:
        ld d,0
ansi_apply_modes:
        ld a,(ansi_param_count)
        ld b,a
        ld hl,ansi_params
ansi_next_mode:
        ld a,(ansi_private)
        or a
        ld a,(hl)
        jr nz,ansi_dec_mode
        cp 20
        jr nz,ansi_mode_done
        ld a,d
        ld (ansi_newline_mode),a
        jr ansi_mode_done
ansi_dec_mode:
        cp 1
        jr nz,ansi_cursor_visibility
        ld a,d
        ld (ansi_app_cursor),a
        jr ansi_mode_done
ansi_cursor_visibility:
        cp 25
        jr nz,ansi_wrap_mode
        ld a,d
        ld (cursor_visible),a
        jr ansi_mode_done
ansi_wrap_mode:
        cp 7
        jr nz,ansi_mode_done
        ld a,d
        ld (ansi_autowrap),a
ansi_mode_done:
        inc hl
        djnz ansi_next_mode
        ret

ansi_report:
        ld a,(ansi_params)
        cp 5
        jr z,ansi_report_ready
        cp 6
        ret nz
        call ansi_send_csi
        ld a,(rows_used)
        inc a
        call ansi_send_number
        ld a,59
        call ansi_send_byte
        call ansi_current_col
        inc a
        call ansi_send_number
        ld a,82
        jr ansi_send_byte
ansi_report_ready:
        call ansi_send_csi
        ld a,48
        call ansi_send_byte
        ld a,110
        jr ansi_send_byte
ansi_send_csi:
        ld a,27
        call ansi_send_byte
        ld a,91
        jr ansi_send_byte
ansi_send_number:
        ld b,0
ansi_number_tens:
        sub 10
        jr c,ansi_number_ones
        inc b
        jr ansi_number_tens
ansi_number_ones:
        add a,58
        push af
        ld a,b
        or a
        jr z,ansi_only_ones
        add a,48
        call ansi_send_byte
ansi_only_ones:
        pop af
ansi_send_byte:
        call serial_send
        jp c,active_failed
        ret

; Erase operations preserve the cursor and operate within the text area.
ansi_erase_display:
        ld a,(ansi_params)
        cp 3
        ret nc
        call ansi_save_erase_cursor
        ld a,(ansi_params)
        cp 2
        jr z,ansi_erase_all
        or a
        jr nz,ansi_erase_before
        call ansi_erase_line_after
        ld a,(ansi_erase_row)
ansi_erase_later_rows:
        inc a
        cp text_rows
        jr nc,ansi_restore_erase_cursor
        push af
        call ansi_set_row
        call ansi_fill_current_row
        pop af
        jr ansi_erase_later_rows
ansi_erase_before:
        call ansi_erase_line_before
        ld a,(ansi_erase_row)
ansi_erase_earlier_rows:
        or a
        jr z,ansi_restore_erase_cursor
        dec a
        push af
        call ansi_set_row
        call ansi_fill_current_row
        pop af
        jr ansi_erase_earlier_rows
ansi_erase_all:
        call ansi_background_byte
        call blank_text_screen
ansi_restore_erase_cursor:
        ld a,(ansi_erase_row)
        call ansi_set_row
        ld a,(ansi_erase_col)
        jp ansi_set_col
ansi_save_erase_cursor:
        call ansi_current_col
        ld (ansi_erase_col),a
        ld a,(rows_used)
        ld (ansi_erase_row),a
        ret

ansi_erase_line:
        ld a,(ansi_params)
        cp 2
        jr z,ansi_fill_current_row
        cp 1
        jr z,ansi_erase_line_before
        or a
        ret nz
ansi_erase_line_after:
        call ansi_current_col
        ld b,a
        ld a,(width)
        jr ansi_erase_span
ansi_erase_line_before:
        call ansi_current_col
        inc a
        ld b,0
        jr ansi_erase_span
ansi_erase_chars:
        call ansi_count
        ld e,a
        call ansi_current_col
        ld b,a
        add a,e
        jr nc,ansi_erase_span
        ld a,255
ansi_erase_span:
        ; B = first column, A = exclusive end.
        ld hl,width
        cp (hl)
        jr c,ansi_span_end_ready
        ld a,(hl)
ansi_span_end_ready:
        ld (ansi_erase_end),a
        ld a,(column)
        push af
        ld a,b
        ld (column),a
ansi_erase_cell:
        ld a,32
        call plot_char
        call maybe_service_print
        ld a,(ansi_erase_end)
        ld hl,column
        cp (hl)
        jr nz,ansi_erase_cell
        pop af
        ld (column),a
        ret
ansi_fill_current_row:
        ld hl,(row_bitmap)
        call ansi_background_byte
        call fill_text_row
        call reset_wrap_flag
        jp service_display_receive

; Map the ANSI dark background to the terminal's default paper.
; Light backgrounds and reverse video select the opposite polarity.
; Extended colours are consumed as a group so their numbers cannot be SGRs.
ansi_sgr:
        ld a,(ansi_param_count)
        ld b,a
        ld hl,ansi_params
ansi_sgr_next:
        ld a,(hl)
        ld de,ansi_rendition
        or a
        jr nz,ansi_sgr_nonzero
        ld (de),a
        jr ansi_sgr_done
ansi_sgr_nonzero:
        cp 38
        jr z,ansi_sgr_extended
        cp 48
        jr z,ansi_sgr_extended
        push hl
        ex de,hl
        cp 7
        jr nz,ansi_sgr_reverse_off
        set 0,(hl)
        jr ansi_sgr_restore
ansi_sgr_reverse_off:
        cp 27
        jr nz,ansi_sgr_background
        res 0,(hl)
        jr ansi_sgr_restore
ansi_sgr_background:
        cp 40
        jr c,ansi_sgr_restore
        cp 47
        jr c,ansi_sgr_default_paper
        jr z,ansi_sgr_inverse_paper
        cp 49
        jr z,ansi_sgr_default_paper
        cp 100
        jr c,ansi_sgr_restore
        jr z,ansi_sgr_default_paper
        cp 108
        jr nc,ansi_sgr_restore
ansi_sgr_inverse_paper:
        set 1,(hl)
        jr ansi_sgr_restore
ansi_sgr_default_paper:
        res 1,(hl)
ansi_sgr_restore:
        pop hl
ansi_sgr_done:
        inc hl
        djnz ansi_sgr_next
        jr ansi_update_inverse
ansi_sgr_extended:
        dec b
        jr z,ansi_update_inverse
        inc hl
        ld a,(hl)
        cp 5
        jr z,ansi_sgr_palette
        cp 2
        jr nz,ansi_sgr_done
        ld c,3
        jr ansi_sgr_skip
ansi_sgr_palette:
        ld c,1
ansi_sgr_skip:
        dec b
        jr z,ansi_update_inverse
        inc hl
        dec c
        jr nz,ansi_sgr_skip
        jr ansi_sgr_done

ansi_background_byte:
        ld a,(ansi_rendition)
        rrca
        ld b,a
        rlca
        xor b
        and 1
        ret z
        ld a,&ff
        ret
ansi_update_inverse:
        call ansi_background_byte
        jr z,ansi_set_inverse
        ld a,(width)
        cp 40
        ld a,&fc
        jr z,ansi_set_inverse
        ld a,(width)
        cp 64
        ld a,&f0
        jr z,ansi_set_inverse
        ld a,&e0
ansi_set_inverse:
        ld (glyph_inverse+1),a
        ret

; DEC line drawing maps onto the corresponding CP437 graphics.
ansi_graphic_char:
        cp 127
        ret z
        jr c,ansi_dec_graphic
        cp 176
        ret c
        cp 224
        ret nc
        jp display_printable
ansi_dec_graphic:
        ld b,a
        ld a,(ansi_graphics)
        or a
        ld a,b
        jp z,display_char
        cp 96
        jp c,display_char
        sub 96
        ld e,a
        ld d,0
        ld hl,ansi_dec_chars
        add hl,de
        ld a,(hl)
        cp 176
        jp nc,display_printable
        jp display_char

ansi_plot_graphic:
        sub 176
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(width)
        cp 40
        ld de,graphics40
        jp z,font_chosen
        cp 64
        ld de,graphics64
        jp z,font_chosen
        ld de,graphics80
        jp font_chosen

ansi_dec_chars: db "*",176,"????????",217,191,218,192,197
                db 196,196,196,196,196,195,180,193,194,179,"<>P!$."
ansi_param_count: db 0
ansi_private:     db 0
ansi_params:      defs ansi_max_params
ansi_rendition:   db 0
ansi_saved_rendition: db 0
ansi_saved_row:  db 0
ansi_saved_col:  db 0
ansi_erase_row:  db 0
ansi_erase_col:  db 0
ansi_erase_end:  db 0
ansi_graphics:   db 0
ansi_app_cursor: db 0
cursor_visible:  db 1
ansi_autowrap:   db 1
ansi_newline_mode: db 1

; CP437 shading, box drawing and blocks (bytes B0 through DF).
; Single and double rules share a one-pixel stroke at ZX81 resolution.
graphics40:
        db &a8,&00,&a8,&00,&a8,&00,&a8,&00 ; B0 light shade
        db &a8,&54,&a8,&54,&a8,&54,&a8,&54 ; B1 medium shade
        db &fc,&54,&fc,&54,&fc,&54,&fc,&54 ; B2 dark shade
        db &20,&20,&20,&20,&20,&20,&20,&20 ; B3 box drawings light vertical
        db &20,&20,&20,&e0,&20,&20,&20,&20 ; B4 box drawings light vertical and left
        db &20,&20,&20,&e0,&20,&20,&20,&20 ; B5 box drawings vertical single and left double
        db &20,&20,&20,&e0,&20,&20,&20,&20 ; B6 box drawings vertical double and left single
        db &00,&00,&00,&e0,&20,&20,&20,&20 ; B7 box drawings down double and left single
        db &00,&00,&00,&e0,&20,&20,&20,&20 ; B8 box drawings down single and left double
        db &20,&20,&20,&e0,&20,&20,&20,&20 ; B9 box drawings double vertical and left
        db &20,&20,&20,&20,&20,&20,&20,&20 ; BA box drawings double vertical
        db &00,&00,&00,&e0,&20,&20,&20,&20 ; BB box drawings double down and left
        db &20,&20,&20,&e0,&00,&00,&00,&00 ; BC box drawings double up and left
        db &20,&20,&20,&e0,&00,&00,&00,&00 ; BD box drawings up double and left single
        db &20,&20,&20,&e0,&00,&00,&00,&00 ; BE box drawings up single and left double
        db &00,&00,&00,&e0,&20,&20,&20,&20 ; BF box drawings light down and left
        db &20,&20,&20,&3c,&00,&00,&00,&00 ; C0 box drawings light up and right
        db &20,&20,&20,&fc,&00,&00,&00,&00 ; C1 box drawings light up and horizontal
        db &00,&00,&00,&fc,&20,&20,&20,&20 ; C2 box drawings light down and horizontal
        db &20,&20,&20,&3c,&20,&20,&20,&20 ; C3 box drawings light vertical and right
        db &00,&00,&00,&fc,&00,&00,&00,&00 ; C4 box drawings light horizontal
        db &20,&20,&20,&fc,&20,&20,&20,&20 ; C5 box drawings light vertical and horizontal
        db &20,&20,&20,&3c,&20,&20,&20,&20 ; C6 box drawings vertical single and right double
        db &20,&20,&20,&3c,&20,&20,&20,&20 ; C7 box drawings vertical double and right single
        db &20,&20,&20,&3c,&00,&00,&00,&00 ; C8 box drawings double up and right
        db &00,&00,&00,&3c,&20,&20,&20,&20 ; C9 box drawings double down and right
        db &20,&20,&20,&fc,&00,&00,&00,&00 ; CA box drawings double up and horizontal
        db &00,&00,&00,&fc,&20,&20,&20,&20 ; CB box drawings double down and horizontal
        db &20,&20,&20,&3c,&20,&20,&20,&20 ; CC box drawings double vertical and right
        db &00,&00,&00,&fc,&00,&00,&00,&00 ; CD box drawings double horizontal
        db &20,&20,&20,&fc,&20,&20,&20,&20 ; CE box drawings double vertical and horizontal
        db &20,&20,&20,&fc,&00,&00,&00,&00 ; CF box drawings up single and horizontal double
        db &20,&20,&20,&fc,&00,&00,&00,&00 ; D0 box drawings up double and horizontal single
        db &00,&00,&00,&fc,&20,&20,&20,&20 ; D1 box drawings down single and horizontal double
        db &00,&00,&00,&fc,&20,&20,&20,&20 ; D2 box drawings down double and horizontal single
        db &20,&20,&20,&3c,&00,&00,&00,&00 ; D3 box drawings up double and right single
        db &20,&20,&20,&3c,&00,&00,&00,&00 ; D4 box drawings up single and right double
        db &00,&00,&00,&3c,&20,&20,&20,&20 ; D5 box drawings down single and right double
        db &00,&00,&00,&3c,&20,&20,&20,&20 ; D6 box drawings down double and right single
        db &20,&20,&20,&fc,&20,&20,&20,&20 ; D7 box drawings vertical double and horizontal single
        db &20,&20,&20,&fc,&20,&20,&20,&20 ; D8 box drawings vertical single and horizontal double
        db &20,&20,&20,&e0,&00,&00,&00,&00 ; D9 box drawings light up and left
        db &00,&00,&00,&3c,&20,&20,&20,&20 ; DA box drawings light down and right
        db &fc,&fc,&fc,&fc,&fc,&fc,&fc,&fc ; DB full block
        db &00,&00,&00,&00,&fc,&fc,&fc,&fc ; DC lower half block
        db &e0,&e0,&e0,&e0,&e0,&e0,&e0,&e0 ; DD left half block
        db &1c,&1c,&1c,&1c,&1c,&1c,&1c,&1c ; DE right half block
        db &fc,&fc,&fc,&fc,&00,&00,&00,&00 ; DF upper half block
graphics64:
        db &a0,&00,&a0,&00,&a0,&00,&a0,&00 ; B0 light shade
        db &a0,&50,&a0,&50,&a0,&50,&a0,&50 ; B1 medium shade
        db &f0,&50,&f0,&50,&f0,&50,&f0,&50 ; B2 dark shade
        db &40,&40,&40,&40,&40,&40,&40,&40 ; B3 box drawings light vertical
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B4 box drawings light vertical and left
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B5 box drawings vertical single and left double
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B6 box drawings vertical double and left single
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; B7 box drawings down double and left single
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; B8 box drawings down single and left double
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B9 box drawings double vertical and left
        db &40,&40,&40,&40,&40,&40,&40,&40 ; BA box drawings double vertical
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; BB box drawings double down and left
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; BC box drawings double up and left
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; BD box drawings up double and left single
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; BE box drawings up single and left double
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; BF box drawings light down and left
        db &40,&40,&40,&70,&00,&00,&00,&00 ; C0 box drawings light up and right
        db &40,&40,&40,&f0,&00,&00,&00,&00 ; C1 box drawings light up and horizontal
        db &00,&00,&00,&f0,&40,&40,&40,&40 ; C2 box drawings light down and horizontal
        db &40,&40,&40,&70,&40,&40,&40,&40 ; C3 box drawings light vertical and right
        db &00,&00,&00,&f0,&00,&00,&00,&00 ; C4 box drawings light horizontal
        db &40,&40,&40,&f0,&40,&40,&40,&40 ; C5 box drawings light vertical and horizontal
        db &40,&40,&40,&70,&40,&40,&40,&40 ; C6 box drawings vertical single and right double
        db &40,&40,&40,&70,&40,&40,&40,&40 ; C7 box drawings vertical double and right single
        db &40,&40,&40,&70,&00,&00,&00,&00 ; C8 box drawings double up and right
        db &00,&00,&00,&70,&40,&40,&40,&40 ; C9 box drawings double down and right
        db &40,&40,&40,&f0,&00,&00,&00,&00 ; CA box drawings double up and horizontal
        db &00,&00,&00,&f0,&40,&40,&40,&40 ; CB box drawings double down and horizontal
        db &40,&40,&40,&70,&40,&40,&40,&40 ; CC box drawings double vertical and right
        db &00,&00,&00,&f0,&00,&00,&00,&00 ; CD box drawings double horizontal
        db &40,&40,&40,&f0,&40,&40,&40,&40 ; CE box drawings double vertical and horizontal
        db &40,&40,&40,&f0,&00,&00,&00,&00 ; CF box drawings up single and horizontal double
        db &40,&40,&40,&f0,&00,&00,&00,&00 ; D0 box drawings up double and horizontal single
        db &00,&00,&00,&f0,&40,&40,&40,&40 ; D1 box drawings down single and horizontal double
        db &00,&00,&00,&f0,&40,&40,&40,&40 ; D2 box drawings down double and horizontal single
        db &40,&40,&40,&70,&00,&00,&00,&00 ; D3 box drawings up double and right single
        db &40,&40,&40,&70,&00,&00,&00,&00 ; D4 box drawings up single and right double
        db &00,&00,&00,&70,&40,&40,&40,&40 ; D5 box drawings down single and right double
        db &00,&00,&00,&70,&40,&40,&40,&40 ; D6 box drawings down double and right single
        db &40,&40,&40,&f0,&40,&40,&40,&40 ; D7 box drawings vertical double and horizontal single
        db &40,&40,&40,&f0,&40,&40,&40,&40 ; D8 box drawings vertical single and horizontal double
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; D9 box drawings light up and left
        db &00,&00,&00,&70,&40,&40,&40,&40 ; DA box drawings light down and right
        db &f0,&f0,&f0,&f0,&f0,&f0,&f0,&f0 ; DB full block
        db &00,&00,&00,&00,&f0,&f0,&f0,&f0 ; DC lower half block
        db &c0,&c0,&c0,&c0,&c0,&c0,&c0,&c0 ; DD left half block
        db &30,&30,&30,&30,&30,&30,&30,&30 ; DE right half block
        db &f0,&f0,&f0,&f0,&00,&00,&00,&00 ; DF upper half block
graphics80:
        db &a0,&00,&a0,&00,&a0,&00,&a0,&00 ; B0 light shade
        db &a0,&40,&a0,&40,&a0,&40,&a0,&40 ; B1 medium shade
        db &e0,&40,&e0,&40,&e0,&40,&e0,&40 ; B2 dark shade
        db &40,&40,&40,&40,&40,&40,&40,&40 ; B3 box drawings light vertical
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B4 box drawings light vertical and left
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B5 box drawings vertical single and left double
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B6 box drawings vertical double and left single
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; B7 box drawings down double and left single
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; B8 box drawings down single and left double
        db &40,&40,&40,&c0,&40,&40,&40,&40 ; B9 box drawings double vertical and left
        db &40,&40,&40,&40,&40,&40,&40,&40 ; BA box drawings double vertical
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; BB box drawings double down and left
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; BC box drawings double up and left
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; BD box drawings up double and left single
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; BE box drawings up single and left double
        db &00,&00,&00,&c0,&40,&40,&40,&40 ; BF box drawings light down and left
        db &40,&40,&40,&60,&00,&00,&00,&00 ; C0 box drawings light up and right
        db &40,&40,&40,&e0,&00,&00,&00,&00 ; C1 box drawings light up and horizontal
        db &00,&00,&00,&e0,&40,&40,&40,&40 ; C2 box drawings light down and horizontal
        db &40,&40,&40,&60,&40,&40,&40,&40 ; C3 box drawings light vertical and right
        db &00,&00,&00,&e0,&00,&00,&00,&00 ; C4 box drawings light horizontal
        db &40,&40,&40,&e0,&40,&40,&40,&40 ; C5 box drawings light vertical and horizontal
        db &40,&40,&40,&60,&40,&40,&40,&40 ; C6 box drawings vertical single and right double
        db &40,&40,&40,&60,&40,&40,&40,&40 ; C7 box drawings vertical double and right single
        db &40,&40,&40,&60,&00,&00,&00,&00 ; C8 box drawings double up and right
        db &00,&00,&00,&60,&40,&40,&40,&40 ; C9 box drawings double down and right
        db &40,&40,&40,&e0,&00,&00,&00,&00 ; CA box drawings double up and horizontal
        db &00,&00,&00,&e0,&40,&40,&40,&40 ; CB box drawings double down and horizontal
        db &40,&40,&40,&60,&40,&40,&40,&40 ; CC box drawings double vertical and right
        db &00,&00,&00,&e0,&00,&00,&00,&00 ; CD box drawings double horizontal
        db &40,&40,&40,&e0,&40,&40,&40,&40 ; CE box drawings double vertical and horizontal
        db &40,&40,&40,&e0,&00,&00,&00,&00 ; CF box drawings up single and horizontal double
        db &40,&40,&40,&e0,&00,&00,&00,&00 ; D0 box drawings up double and horizontal single
        db &00,&00,&00,&e0,&40,&40,&40,&40 ; D1 box drawings down single and horizontal double
        db &00,&00,&00,&e0,&40,&40,&40,&40 ; D2 box drawings down double and horizontal single
        db &40,&40,&40,&60,&00,&00,&00,&00 ; D3 box drawings up double and right single
        db &40,&40,&40,&60,&00,&00,&00,&00 ; D4 box drawings up single and right double
        db &00,&00,&00,&60,&40,&40,&40,&40 ; D5 box drawings down single and right double
        db &00,&00,&00,&60,&40,&40,&40,&40 ; D6 box drawings down double and right single
        db &40,&40,&40,&e0,&40,&40,&40,&40 ; D7 box drawings vertical double and horizontal single
        db &40,&40,&40,&e0,&40,&40,&40,&40 ; D8 box drawings vertical single and horizontal double
        db &40,&40,&40,&c0,&00,&00,&00,&00 ; D9 box drawings light up and left
        db &00,&00,&00,&60,&40,&40,&40,&40 ; DA box drawings light down and right
        db &e0,&e0,&e0,&e0,&e0,&e0,&e0,&e0 ; DB full block
        db &00,&00,&00,&00,&e0,&e0,&e0,&e0 ; DC lower half block
        db &80,&80,&80,&80,&80,&80,&80,&80 ; DD left half block
        db &60,&60,&60,&60,&60,&60,&60,&60 ; DE right half block
        db &e0,&e0,&e0,&e0,&00,&00,&00,&00 ; DF upper half block
