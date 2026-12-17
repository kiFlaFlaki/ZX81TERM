; ZMODEM with CRC-16, hex and binary headers, and 32-bit file positions.
; Advertise a 1K receive buffer and request acknowledgment on send blocks.
z_dle equ 24
z_rqinit equ 0
z_rinit equ 1
z_sinit equ 2
z_ack equ 3
z_file equ 4
z_skip equ 5
z_nak equ 6
z_abort equ 7
z_fin equ 8
z_rpos equ 9
z_data equ 10
z_eof equ 11
z_crce equ 104
z_crcg equ 105
z_crcq equ 106
z_crcw equ 107

zmodem_receive:
        xor a
        ld (z_receive_state),a
        call xf_retry_reset
z_rx_init:
        call z_send_init
        ret c
z_rx_header:
        call z_get_header
        jp c,z_rx_retry
        cp z_rqinit
        jr z,z_rx_init
        cp z_abort
        jp z,z_fail
        cp z_sinit
        jr z,z_rx_sinit
        cp z_file
        jr z,z_rx_file
        cp z_data
        jr z,z_rx_data
        cp z_eof
        jr z,z_rx_eof
        cp z_fin
        jp nz,z_rx_retry
        ld a,z_fin
        call z_send_zero
        ret c
        call z_raw
        call nc,z_raw
        ld a,(z_receive_state)
        cp 2
        jp nz,z_fail
        or a
        ret
z_rx_sinit:
        call z_read_packet
        jr c,z_rx_retry
        ld a,z_ack
        call z_send_zero
        ret c
        jr z_rx_header
z_rx_file:
        call z_read_packet
        jr c,z_rx_retry
        ld a,(z_receive_state)
        cp 2
        jr z,z_rx_skip
        ld a,1
        ld (z_receive_state),a
        jr z_rx_position
z_rx_skip:
        ld a,z_skip
        call z_send_zero
        ret c
        jr z_rx_header
z_rx_eof:
        ld a,(z_receive_state)
        cp 1
        jr nz,z_rx_init
        call z_match_position
        jr nz,z_rx_retry
        call xf_publish
        ret c
        ld a,2
        ld (z_receive_state),a
        call xf_retry_reset
        jr z_rx_init
z_rx_data:
        ld a,(z_receive_state)
        cp 1
        jr nz,z_rx_retry
        call z_match_position
        jr nz,z_rx_retry
z_rx_packet:
        call z_read_packet
        jr c,z_rx_retry
        call xf_write_packet
        ret c
        call xf_advance
        call xf_retry_reset
        ld a,(z_packet_end)
        cp z_crce
        jp z,z_rx_header
        cp z_crcg
        jr z,z_rx_packet
        ld a,z_ack
        call z_send_position
        ret c
        ld a,(z_packet_end)
        cp z_crcq
        jr z,z_rx_packet
        jp z_rx_header
z_rx_retry:
        call xf_retry
        ret c
        ld a,(z_receive_state)
        cp 1
        jp nz,z_rx_init
z_rx_position:
        ld a,z_rpos
        call z_send_position
        ret c
        jp z_rx_header
z_fail:
        scf
        ret

z_send_init:
        call z_clear_header
        ld a,xf_buffer_size/256
        ld (z_header+2),a
        ld a,z_rinit
        jp z_send_header

zmodem_send:
        call xf_retry_reset
z_tx_init:
        ld a,z_rqinit
        call z_send_zero
        ret c
        call z_get_header
        jr c,z_tx_init_retry
        cp z_rinit
        jr z,z_tx_ready
        cp z_abort
        jr z,z_fail
z_tx_init_retry:
        call xf_retry
        jr nc,z_tx_init
        ret
z_tx_ready:
        call z_make_metadata
        call xf_retry_reset
z_tx_file:
        call z_clear_header
        ld a,1                   ; ZCBIN
        ld (z_header+4),a
        ld a,z_file
        call z_send_header
        ret c
        call z_send_packet
        ret c
z_tx_file_reply:
        call z_get_header
        jr c,z_tx_file_retry
        cp z_rpos
        jr z,z_tx_seek
        cp z_skip
        jr z,z_fail
        cp z_abort
        jr z,z_fail
        cp z_rinit               ; an initial ZRINIT may already have been in flight
        jr nz,z_tx_file_retry
        call xf_retry
        jr nc,z_tx_file_reply
        ret
z_tx_file_retry:
        call xf_retry
        jr nc,z_tx_file
        ret
z_tx_seek:
        call z_seek
        ret c
z_tx_next:
        call xf_next_block
        ret c
        jr z,z_tx_eof
        call xf_retry_reset
z_tx_data:
        ld a,z_data
        call z_send_position
        ret c
        call z_send_packet
        ret c
        call z_get_header
        jr c,z_tx_data_retry
        cp z_rpos
        jr z,z_tx_restart
        cp z_abort
        jp z,z_fail
        cp z_ack
        jr nz,z_tx_data_retry
        call z_match_ack
        jr nz,z_tx_data_retry
        call xf_advance
        jr z_tx_next
z_tx_data_retry:
        call xf_retry
        jr nc,z_tx_data
        ret
z_tx_restart:
        call xf_retry
        ret c
        call z_seek
        ret c
        call xf_next_block
        ret c
        jr nz,z_tx_data
z_tx_eof:
        call xf_retry_reset
z_tx_eof_send:
        ld a,z_eof
        call z_send_position
        ret c
        call z_get_header
        jr c,z_tx_eof_retry
        cp z_rinit
        jr z,z_tx_finish
        cp z_rpos
        jr z,z_tx_restart
        cp z_abort
        jp z,z_fail
z_tx_eof_retry:
        call xf_retry
        jr nc,z_tx_eof_send
        ret
z_tx_finish:
        call xf_retry_reset
z_tx_finish_send:
        ld a,z_fin
        call z_send_zero
        ret c
        call z_get_header
        jr c,z_tx_finish_retry
        cp z_fin
        jr z,z_tx_double_o
z_tx_finish_retry:
        call xf_retry
        jr nc,z_tx_finish_send
        ret
z_tx_double_o:
        ld a,79
        call xf_put
        ret c
        ld a,79
        jp xf_put

; Size metadata is optional in ZMODEM. Supply it when sending a file.
z_make_metadata:
        ld hl,xf_name
        ld de,xf_buffer
z_name_copy:
        ld a,(hl)
        ldi
        or a
        jr nz,z_name_copy
        ld (z_size_text),de
        ld b,10
        ld a,48
z_init_decimal:
        ld (de),a
        inc de
        djnz z_init_decimal
        xor a
        ld (de),a
        ld hl,xf_size
        ld de,z_size_bits
        ld bc,4
        ldir
        ld c,32
z_decimal_bit:
        ld hl,z_size_bits
        sla (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        ld hl,(z_size_text)
        ld de,9
        push af
        add hl,de
        pop af
        ld b,10
z_decimal_digit:
        ld a,(hl)
        adc a,(hl)
        sub 48
        cp 58
        ccf
        jr nc,z_decimal_value
        sub 10
        scf
z_decimal_value:
        ld (hl),a
        dec hl
        djnz z_decimal_digit
        dec c
        jr nz,z_decimal_bit
        ld hl,(z_size_text)
        ld de,65536+11-xf_buffer
        add hl,de
        ld (xf_length),hl
        ret

z_seek:
        ld hl,(z_header+1)
        ld de,(xf_size)
        or a
        sbc hl,de
        ld hl,(z_header+3)
        ld de,(xf_size+2)
        sbc hl,de
        jr c,z_seek_valid
        call z_size_match
        jp nz,z_fail
z_seek_valid:
        call xf_sd_stage
        ret c
        ld hl,z_header+1
        ld bc,&4007
        ld e,4
z_seek_bytes:
        ld a,(hl)
        out (c),a
        inc hl
        dec e
        jr nz,z_seek_bytes
        ld a,&d0
        call xf_file_command
        ret c
        ld hl,(z_header+1)
        ld (xf_pos),hl
        ld hl,(z_header+3)
        ld (xf_pos+2),hl
        ret
z_size_match:
        ld hl,xf_size
        jr z_compare_position
z_match_position:
        ld hl,xf_pos
z_compare_position:
        ld de,z_header+1
        ld b,4
z_compare_byte:
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz z_compare_byte
        ret
z_match_ack:
        ld hl,(xf_pos)
        ld de,(xf_length)
        add hl,de
        ld de,(xf_pos+2)
        jr nc,z_ack_low
        inc de
z_ack_low:
        ld bc,(z_header+1)
        or a
        sbc hl,bc
        ret nz
        ex de,hl
        ld de,(z_header+3)
        or a
        sbc hl,de
        ret

; The wire CRC is big-endian CRC-16/XMODEM for both header and data.
z_clear_header:
        ld hl,0
        ld (z_header+1),hl
        ld (z_header+3),hl
        ret
z_send_zero:
        call z_clear_header
        jr z_send_header
z_send_position:
        ld hl,(xf_pos)
        ld (z_header+1),hl
        ld hl,(xf_pos+2)
        ld (z_header+3),hl
z_send_header:
        ld (z_header),a
        ld de,z_hex_prefix
        ld b,4
        call z_binary_header
        jr nz,z_send_prefix
        ld de,z_binary_prefix
        ld b,3
z_send_prefix:
        ld a,(de)
        inc de
        call xf_put
        ret c
        djnz z_send_prefix
        ld de,z_header
        ld hl,0
        ld b,5
z_send_header_byte:
        ld a,(de)
        inc de
        push af
        call xf_crc16
        pop af
        call z_put_header_byte
        ret c
        djnz z_send_header_byte
        ld a,h
        call z_put_header_byte
        ret c
        ld a,l
        call z_put_header_byte
        ret c
        ld a,(z_header)
        call z_binary_header
        ret z
        ld a,13
        call xf_put
        ret c
        ld a,10
        jp xf_put
z_put_header_byte:
        push af
        ld a,(z_header)
        call z_binary_header
        jr z,z_put_binary
        pop af
        jr z_put_hex
z_put_binary:
        pop af
        jp z_escape
z_binary_header:
        cp z_file
        ret z
        cp z_data
        ret
z_put_hex:
        push af
        rrca
        rrca
        rrca
        rrca
        call z_put_digit
        jr c,z_hex_error
        pop af
        jr z_put_digit
z_hex_error:
        pop af
        scf
        ret
z_put_digit:
        and 15
        add a,48
        cp 58
        jr c,z_hex_send
        add a,39
z_hex_send:
        jp xf_put

z_get_header:
        ld bc,2048
z_wait_pad:
        call z_raw
        ret c
        cp 42
        jr z,z_wait_dle
z_scan_more:
        dec bc
        ld a,b
        or c
        jr nz,z_wait_pad
        jp z_fail
z_wait_dle:
        dec bc
        ld a,b
        or c
        jp z,z_fail
        call z_raw
        ret c
        cp 42
        jr z,z_wait_dle
        cp z_dle
        jr nz,z_scan_more
        call z_raw
        ret c
        cp 65
        jr z,z_store_format
        cp 66
        jr nz,z_scan_more
z_store_format:
        ld (z_format),a
        ld de,z_header
        ld hl,0
        ld b,5
z_get_header_byte:
        call z_unpack_header
        ret c
        ld (de),a
        inc de
        call xf_crc16
        djnz z_get_header_byte
        call z_unpack_header
        ret c
        cp h
        jp nz,z_fail
        call z_unpack_header
        ret c
        cp l
        jp nz,z_fail
        ld a,(z_format)
        cp 66
        jr nz,z_header_ready
        call z_raw
        ret c
        and &7f
        cp 13
        jp nz,z_fail
        call z_raw
        ret c
        and &7f
        cp 10
        jp nz,z_fail
z_header_ready:
        ld a,(z_header)
        or a
        ret
z_unpack_header:
        ld a,(z_format)
        cp 65
        jp z,z_unescape
        call z_get_digit
        ret c
        rlca
        rlca
        rlca
        rlca
        ld c,a
        call z_get_digit
        ret c
        or c
        ret
z_get_digit:
        call z_raw
        ret c
        sub 48
        jp c,z_fail
        cp 10
        jr c,z_digit_ready
        and &df
        sub 17
        cp 6
        jp nc,z_fail
        add a,10
z_digit_ready:
        or a
        ret

z_send_packet:
        ld hl,0
        ld de,xf_buffer
        ld bc,(xf_length)
z_send_data_byte:
        ld a,b
        or c
        jr z,z_send_packet_end
        ld a,(de)
        inc de
        push af
        call xf_crc16
        pop af
        call z_escape
        ret c
        dec bc
        jr z_send_data_byte
z_send_packet_end:
        ld a,z_dle
        call xf_put
        ret c
        ld a,z_crcw
        call xf_put
        ret c
        ld a,z_crcw
        call xf_crc16
        ld a,h
        call z_escape
        ret c
        ld a,l
        jr z_escape
z_escape:
        push af
        and &60
        jr nz,z_escape_literal
        ld a,z_dle
        call xf_put
        jp c,z_hex_error
        pop af
        xor &40
        jp xf_put
z_escape_literal:
        pop af
        jp xf_put

z_read_packet:
        ld hl,0
        ld de,xf_buffer
z_receive_byte:
        call z_unescape
        jr c,z_receive_packet_end
        ld (de),a
        inc de
        call xf_crc16
        ld a,d
        cp (xf_buffer+xf_buffer_size)/256
        jr c,z_receive_byte
        call z_unescape            ; full buffer: next byte must be the end marker
        jp nc,z_fail
z_receive_packet_end:
        cp z_crce
        jp c,z_fail
        cp z_crcw+1
        jp nc,z_fail
        ld (z_packet_end),a
        call xf_crc16
        call z_unescape
        ret c
        cp h
        jp nz,z_fail
        call z_unescape
        ret c
        cp l
        jp nz,z_fail
        ex de,hl
        ld de,xf_buffer
        or a
        sbc hl,de
        ld (xf_length),hl
        ret

z_raw:
        call xf_get
        ret c
        cp &11
        jr z,z_raw
        cp &13
        jr z,z_raw
        cp &91
        jr z,z_raw
        cp &93
        jr z,z_raw
        or a
        ret
z_unescape:
        call z_raw
        ret c
        cp z_dle
        jr z,z_after_escape
        or a
        ret
z_after_escape:
        call z_raw
        ret c
        cp z_dle
        jr z,z_cancel_sequence
        cp 108
        jr z,z_rubout
        cp 109
        jr z,z_rubout_high
        cp z_crce
        jr c,z_check_quote
        cp z_crcw+1
        ret c                       ; frame terminator, distinguish from data
z_check_quote:
        push af
        and &60
        cp &40
        jr nz,z_bad_quote
        pop af
        xor &40
        ret
z_bad_quote:
        pop af
        xor a
        jp z_fail
z_rubout:
        ld a,127
        or a
        ret
z_rubout_high:
        ld a,255
        or a
        ret
z_cancel_sequence:
        ld b,3
z_cancel_count:
        call xf_get
        ret c
        cp z_dle
        jr nz,z_bad_cancel
        djnz z_cancel_count
        ld a,1
        ld (xf_cancelled),a
z_bad_cancel:
        xor a
        jp z_fail

z_hex_prefix: db 42,42,24,66
z_binary_prefix: db 42,24,65
z_header: defs 5
z_receive_state: db 0
z_format: db 0
z_packet_end: db 0
z_size_text: dw 0
z_size_bits: defs 4
