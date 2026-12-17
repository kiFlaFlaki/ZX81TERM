; Binary transfers share the terminal's serial port and the ZXpand file API.
; The high-memory buffer is separate from the terminal receive queue.
xf_buffer equ bottom_bar+256
xf_buffer_size equ 1024
xf_max_tries equ 10
xf_sd_ok equ &40
xf_sd_missing equ &44

transfer_menu:
        ld a,(modem_wait)
        or a
        jp nz,main_loop
        ld hl,xf_menu_text
        call xf_print
xf_choose:
        call sound_tick
        call service_display_receive
        call keyboard
        cp &84
        jp z,main_loop
        sub 49
        cp 4
        jr nc,xf_choose
        ld (xf_mode),a
        ld hl,xf_name_text
        call xf_print
        xor a
        ld (xf_name_len),a
xf_name_key:
        call service_display_receive
        call keyboard
        cp &84
        jp z,main_loop
        cp 13
        jr z,xf_name_enter
        cp 8
        jr z,xf_name_delete
        cp 97
        jr c,xf_name_upper
        sub 32
xf_name_upper:
        cp 46
        jr z,xf_name_store
        cp 45
        jr z,xf_name_store
        cp 48
        jr c,xf_name_key
        cp 58
        jr c,xf_name_store
        cp 65
        jr c,xf_name_key
        cp 91
        jr nc,xf_name_key
xf_name_store:
        ld b,a
        ld a,(xf_name_len)
        cp 12
        jr nc,xf_name_key
        ld e,a
        ld d,0
        ld hl,xf_name
        add hl,de
        ld (hl),b
        inc a
        ld (xf_name_len),a
        ld a,b
        call xf_echo
        jr xf_name_key
xf_name_delete:
        ld hl,xf_name_len
        ld a,(hl)
        or a
        jr z,xf_name_key
        dec (hl)
        ld a,8
        call xf_echo
        jr xf_name_key

xf_name_enter:
        call xf_check_name
        ld hl,xf_bad_name
        jp c,xf_result
        call xf_check_ram
        ld hl,xf_bad_ram
        jp c,xf_result
        ld hl,xf_wait_text
        call xf_print
        call flow_resume
        jp c,active_failed
        xor a
        ld (xf_cancelled),a
        ld (xf_pending),a
        ld (xf_open),a
        ld (xf_temp),a
        ld hl,0
        ld (xf_pos),hl
        ld (xf_pos+2),hl
        ld a,(xf_mode)
        and 1
        call z,xf_open_download
        ld a,(xf_mode)
        bit 0,a
        call nz,xf_open_upload
        ld a,(xf_open)
        or a
        jr z,xf_disk_error
        ld a,(xf_mode)
        ld l,a
        ld h,0
        add hl,hl
        ld de,xf_handlers
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,xf_protocol_done
        push hl
        push de
        ret
xf_protocol_done:
        jr c,xf_protocol_failed
        call xf_close
        jr c,xf_disk_error
        ld hl,xf_done_text
        jr xf_cleanup
xf_protocol_failed:
        call xf_abort_peer
        ld hl,xf_failed_text
        jr xf_cleanup
xf_disk_error:
        ld hl,xf_sd_error
xf_cleanup:
        push hl
        call xf_close
        call xf_remove_temp
        xor a
        ld (escape_state),a
        ld (response_len),a
        ld (xf_pending),a
        pop hl
xf_result:
        call xf_print
        jp main_loop

xf_handlers:
        dw xmodem_receive,xmodem_send,zmodem_receive,zmodem_send

xf_print:
        push hl
        call toggle_cursor
        call newline
        pop hl
        call print_string
        jp toggle_cursor
xf_echo:
        push af
        call toggle_cursor
        pop af
        call display_char
        jp toggle_cursor

; An explicit 8.3 name keeps disk commands in the current directory and
; prevents the firmware from appending a default extension.
xf_check_name:
        ld hl,xf_name
        ld de,xf_sd_name
        ld a,(xf_name_len)
        ld b,a
        xor a
        ld c,a
        ld a,b
        or a
        jr z,xf_invalid
xf_name_base:
        ld a,(hl)
        cp 46
        jr z,xf_name_dot
        inc c
        ld a,c
        cp 9
        jr nc,xf_invalid
        call xf_name_encode
        djnz xf_name_base
        jr xf_invalid
xf_name_dot:
        ld a,c
        or a
        jr z,xf_invalid
        ld a,b
        cp 2
        jr c,xf_invalid
        cp 5
        jr nc,xf_invalid
        call xf_name_encode
        dec b
xf_name_extension:
        ld a,(hl)
        cp 46
        jr z,xf_invalid
        call xf_name_encode
        djnz xf_name_extension
        xor a
        ld (hl),a
        ld (de),a
        ret
xf_invalid:
        scf
        ret
xf_name_encode:
        ld a,(hl)
        cp 65
        jr c,xf_encoded_punctuation
        sub 65-38
        jr xf_encoded_letter
xf_encoded_punctuation:
        cp 48
        jr nc,xf_encoded_digit
        sub 46-27
        cp 27
        jr z,xf_encoded_letter
        ld a,22
        jr xf_encoded_letter
xf_encoded_digit:
        sub 48-28
xf_encoded_letter:
        ld (de),a
        inc de
        inc hl
        ret

xf_check_ram:
        ld hl,xf_buffer
        ld de,xf_buffer+xf_buffer_size-1
        ld b,(hl)
        ld a,(de)
        ld c,a
        ld (hl),&a5
        ld a,&5a
        ld (de),a
        cp (hl)
        jr z,xf_ram_missing
        ld a,(de)
        cp &5a
        jr nz,xf_ram_missing
        ld a,(hl)
        cp &a5
        jr nz,xf_ram_missing
        ld a,c
        ld (de),a
        ld (hl),b
        or a
        ret
xf_ram_missing:
        ld a,c
        ld (de),a
        ld (hl),b
        scf
        ret

; The serial commands and file commands share the ZXpand data buffer.
; No serial command may interrupt a staged SD transaction.
xf_disk_command:
        out (c),a
        call serial_wait
        ret c
        in a,(c)
        cp xf_sd_ok
        ret z
        scf
        ret
xf_file_command:
        ld bc,&8007
        jp xf_disk_command
xf_sd_stage:
        ld bc,&0007
        ld a,&ff
        out (c),a
        jp serial_wait
xf_stage_name:
        call xf_sd_stage
        ret c
        ld bc,&4007
xf_name_out:
        ld a,(de)
        out (c),a
        call serial_wait
        ret c
        ld a,(de)
        or a
        ret z
        inc de
        jr xf_name_out
xf_read_setup:
        ld bc,&0007
        xor a
        out (c),a
        jp serial_wait

xf_open_download:
        ld de,xf_sd_name
        ld hl,xf_temp_name
        ld b,13
xf_reserved_name:
        ld a,(de)
        cp (hl)
        jr nz,xf_check_destination
        inc de
        inc hl
        djnz xf_reserved_name
        scf
        ret
xf_check_destination:
        ld de,xf_sd_name
        call xf_name_absent
        ret c
        ld de,xf_temp_name
        call xf_name_absent
        ret c
        ld de,xf_temp_name
        call xf_stage_name
        ret c
        ld a,1
        call xf_file_command
        ret c
        ld a,1
        ld (xf_temp),a
        ld (xf_open),a
        ret
xf_name_absent:
        call xf_stage_name
        ret c
        xor a
        call xf_file_command
        jr nc,xf_name_taken
        cp xf_sd_missing
        ret z
        scf
        ret
xf_name_taken:
        ld a,&80
        call xf_file_command
        scf
        ret

xf_open_upload:
        ld de,xf_sd_name
xf_open_source:
        call xf_stage_name
        ret c
        xor a
        call xf_file_command
        ret c
        ld a,1
        ld (xf_open),a
        call xf_read_setup
        jr c,xf_open_read_failed
        ld hl,xf_file_info
        ld e,10
        call xf_read_data
        ld hl,(xf_file_info+6)
        ld de,(xf_file_info+8)
        ld a,h
        or l
        or d
        or e
        jr nz,xf_size_known
        ld hl,(xf_file_info)
xf_size_known:
        ld (xf_size),hl
        ld (xf_size+2),de
        ret
xf_open_read_failed:
        call xf_close
        scf
        ret

xf_close:
        ld a,(xf_open)
        or a
        ret z
        xor a
        ld (xf_open),a
        ld a,&80
        jp xf_file_command
xf_remove_temp:
        ld a,(xf_temp)
        or a
        ret z
        ld de,xf_temp_name
        call xf_stage_name
        ret c
        ld a,&f0
        call xf_file_command
        ret c
        xor a
        ld (xf_temp),a
        ret

; Rename only after the file has been completely written and closed.
xf_publish:
        call xf_close
        ret c
        ld de,xf_temp_name
        call xf_open_source
        ret c
        ld hl,(xf_size)
        ld de,(xf_pos)
        or a
        sbc hl,de
        scf
        ret nz
        ld hl,(xf_size+2)
        ld de,(xf_pos+2)
        or a
        sbc hl,de
        scf
        ret nz
        call xf_close
        ret c
        call xf_sd_stage
        ret c
        ld de,xf_temp_name
        ld bc,&4007
xf_rename_source:
        ld a,(de)
        or a
        jr z,xf_rename_target
        out (c),a
        call serial_wait
        ret c
        inc de
        jr xf_rename_source
xf_rename_target:
        ld a,25                   ; ZX81 semicolon
        out (c),a
        call serial_wait
        ret c
        ld de,xf_sd_name
        call xf_name_out
        ret c
        ld a,&e0
        call xf_file_command
        ret c
        xor a
        ld (xf_temp),a
        ret

; A is the length of one disk operation. Zero means 256 bytes.
xf_read_chunk:
        ld (xf_chunk),a
        ld bc,&a007
        call xf_disk_command
        ret c
        call xf_read_setup
        ret c
        ld hl,xf_buffer
        ld a,(xf_chunk)
        ld e,a
xf_read_data:
        ld bc,&0007
xf_read_byte:
        in a,(c)
        ld (hl),a
        inc hl
        dec e
        jr nz,xf_read_byte
        or a
        ret
xf_write_packet:
        ld hl,xf_buffer
        ld bc,(xf_length)
xf_write_more:
        ld a,b
        or c
        ret z
        ld a,c
        dec b
        jp m,xf_last_chunk
        xor a
        jr xf_write_chunk
xf_last_chunk:
        ld c,0
        ld b,0
xf_write_chunk:
        ld (xf_chunk),a
        push bc
        push hl
        call xf_sd_stage
        pop hl
        jr c,xf_write_return
        ld a,(xf_chunk)
        ld e,a
        ld bc,&4007
xf_write_byte:
        ld a,(hl)
        out (c),a
        inc hl
        dec e
        jr nz,xf_write_byte
        push hl
        ld a,(xf_chunk)
        ld bc,&c007
        call xf_disk_command
        pop hl
xf_write_return:
        pop bc
        ret c
        jr xf_write_more

; Return min(128, file size - position) and set xf_length.
xf_next_block:
        ld hl,(xf_size)
        ld de,(xf_pos)
        or a
        sbc hl,de
        ld a,l
        ld c,h
        ld hl,(xf_size+2)
        ld de,(xf_pos+2)
        sbc hl,de
        ld d,a
        ld a,h
        or l
        or c
        jr nz,xf_full_block
        ld a,d
        cp 128
        jr c,xf_block_length
xf_full_block:
        ld a,128
xf_block_length:
        ld l,a
        ld h,0
        ld (xf_length),hl
        or a
        ret z
        call xf_read_chunk
        ret c
        ld a,(xf_chunk)
        or a
        ret

xf_advance:
        ld hl,(xf_pos)
        ld de,(xf_length)
        add hl,de
        ld (xf_pos),hl
        ret nc
        ld hl,(xf_pos+2)
        inc hl
        ld (xf_pos+2),hl
        ret

; Raw serial I/O preserves BC, DE and HL for the protocol loops.
xf_put:
        push bc
        push de
        push hl
        call serial_send
        jp xf_serial_return
xf_get:
        push bc
        push de
        push hl
        ld a,(xf_pending)
        or a
        jr nz,xf_get_device
        ld hl,(rx_tail)
        ld de,(rx_head)
        or a
        sbc hl,de
        jr nz,xf_get_queue
        ld a,(rom_frames)
        ld (xf_rx_start),a
xf_get_wait:
        ld a,(xf_cancelled)
        or a
        jr nz,xf_get_error
        call keyboard
        cp &84
        jr z,xf_set_cancel
        call sound_tick
        call serial_count
        jr c,xf_set_cancel
        ld (xf_pending),a
        or a
        jr nz,xf_get_first
        ld a,(rom_frames)
        ld hl,xf_rx_start
        ld b,a
        ld a,(hl)
        sub b
        cp 180
        jr c,xf_get_wait
xf_get_error:
        scf
        jr xf_serial_return
xf_get_first:
        ld (rx_poll_count),a
        ld hl,xf_pending
        dec (hl)
        call serial_read
        jr c,xf_set_cancel
        ld (rx_data),a
        call check_receive_progress
        jr c,xf_set_cancel
        ld a,(rx_data)
        jr xf_serial_return
xf_get_device:
        ld hl,xf_pending
        dec (hl)
        call serial_read
        jr nc,xf_serial_return
xf_set_cancel:
        ld a,1
        ld (xf_cancelled),a
        jr xf_get_error
xf_get_queue:
        ld hl,(rx_tail)
        ld a,(hl)
        inc hl
        ld b,a
        ld a,h
        cp (rx_queue+rx_queue_size)/256
        jr nz,xf_get_queue_end
        ld h,rx_queue/256
xf_get_queue_end:
        ld (rx_tail),hl
        ld a,b
        or a
xf_serial_return:
        pop hl
        pop de
        pop bc
        ret

xf_abort_peer:
        ld b,8
xf_send_can:
        ld a,24
        call xf_put
        ret c
        djnz xf_send_can
        ret

xf_retry_reset:
        ld a,xf_max_tries
        ld (xf_retries),a
        ret
xf_retry:
        ld a,(xf_cancelled)
        or a
        jr nz,xf_retry_stop
        ld hl,xf_retries
        dec (hl)
        ret nz
xf_retry_stop:
        scf
        ret

; CRC-16/XMODEM, initial value zero. A = next byte, HL = CRC.
xf_crc16:
        push bc
        xor h
        ld b,a
        rrca
        rrca
        rrca
        rrca
        and &0f
        xor b                    ; x = (data ^ CRC high) ^ ((data ^ CRC high) >> 4)
        ld b,a
        and &0f
        rlca
        rlca
        rlca
        rlca
        xor l
        ld h,a
        ld a,b
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        xor b
        ld l,a
        ld a,b
        rrca
        rrca
        rrca
        and &1f
        xor h
        ld h,a
        pop bc
        ret

xf_menu_text: db "1 XMODEM RECEIVE   2 XMODEM SEND",13,10
              db "3 ZMODEM RECEIVE   4 ZMODEM SEND",13,10
              db "SHIFT+SPACE CANCELS",0
xf_name_text: db "SD NAME (8.3): ",0
xf_wait_text: db "FILE TRANSFER - SHIFT+SPACE CANCELS",0
xf_bad_name: db "USE AN 8.3 NAME, E.G. FILE.BIN",0
xf_bad_ram: db "TRANSFER NEEDS HIGH RAM TO B7FF",0
xf_sd_error: db "SD OPEN OR CLOSE FAILED",0
xf_failed_text: db "FILE TRANSFER FAILED OR CANCELLED",0
xf_done_text: db "FILE TRANSFER COMPLETE",0
xf_temp_name: db 63,61,36,29,57,42,55,50,27,57,50,53,0 ; ZX81TERM.TMP
xf_mode: db 0
xf_name_len: db 0
xf_name: defs 13
xf_sd_name: defs 13
xf_file_info: defs 10
xf_size: defs 4
xf_pos: defs 4
xf_length: dw 0
xf_chunk: db 0
xf_cancelled: db 0
xf_open: db 0
xf_temp: db 0
xf_pending: db 0
xf_rx_start: db 0
xf_retries: db 0
