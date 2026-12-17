; XMODEM download accepts 128-byte and 1K packets. Uploads use 128 bytes.
x_soh equ 1
x_stx equ 2
x_eot equ 4
x_ack equ 6
x_nak equ 21
x_can equ 24

xmodem_receive:
        ld a,1
        ld (x_block),a
        ld (x_crc_mode),a
        xor a
        ld (x_started),a
        call xf_retry_reset
        ld a,67                   ; request CRC-16
x_rx_prompt:
        call xf_put
        ret c
        ld b,0
x_rx_wait:
        call xf_get
        jr c,x_rx_retry
        cp x_can
        jp z,x_abort
        cp x_eot
        jr z,x_rx_eot
        ld hl,128
        cp x_soh
        jr z,x_rx_packet
        ld hl,1024
        cp x_stx
        jr z,x_rx_packet
        djnz x_rx_wait
        jr x_rx_retry
x_rx_packet:
        ld (xf_length),hl
        call xf_get
        jr c,x_rx_retry
        ld (x_sequence),a
        ld b,a
        call xf_get
        jr c,x_rx_retry
        xor b
        inc a
        ld (x_bad_sequence),a
        call x_read_data
        jr c,x_rx_retry
        ld a,(x_bad_sequence)
        or a
        jr nz,x_rx_retry
        ld a,(x_sequence)
        ld hl,x_block
        cp (hl)
        jr z,x_rx_write
        inc a
        cp (hl)
        jr nz,x_rx_retry
        ld a,(x_started)
        or a
        jr z,x_rx_retry           ; block zero is not a data block
        jr x_rx_ack
x_rx_write:
        call xf_write_packet
        ret c
        call xf_advance
        ld hl,x_block
        inc (hl)
        ld a,1
        ld (x_started),a
x_rx_ack:
        call xf_retry_reset
        ld a,x_ack
        jr x_rx_prompt
x_rx_retry:
        call xf_retry
        ret c
        ld a,(x_started)
        or a
        ld a,x_nak
        jr nz,x_rx_prompt
        ld a,(xf_retries)
        cp xf_max_tries-3
        ld a,67
        jp nc,x_rx_prompt
        xor a
        ld (x_crc_mode),a
        ld a,x_nak
        jp x_rx_prompt
x_rx_eot:
        call xf_publish
        ret c
        ld a,x_ack
        jp xf_put

x_read_data:
        ld hl,0
        ld de,xf_buffer
        ld bc,(xf_length)
x_read_byte:
        call xf_get
        ret c
        ld (de),a
        inc de
        call x_accumulate
        dec bc
        ld a,b
        or c
        jr nz,x_read_byte
        ld a,(x_crc_mode)
        or a
        jr z,x_read_last
        call xf_get
        ret c
        xor h
        ld h,a
x_read_last:
        call xf_get
        ret c
        xor l
        or h
        ret z
        scf
        ret

x_accumulate:
        push af
        ld a,(x_crc_mode)
        or a
        jr nz,x_crc_byte
        pop af
        add a,l
        ld l,a
        ret
x_crc_byte:
        pop af
        jp xf_crc16

xmodem_send:
        ld a,1
        ld (x_block),a
        call xf_retry_reset
x_tx_start:
        call xf_get
        jr c,x_tx_start_retry
        cp x_can
        jr z,x_abort
        cp 67
        jr z,x_tx_crc
        cp x_nak
        jr z,x_tx_sum
x_tx_start_retry:
        call xf_retry
        jr nc,x_tx_start
        ret
x_tx_crc:
        ld a,1
        jr x_tx_mode
x_tx_sum:
        xor a
x_tx_mode:
        ld (x_crc_mode),a
x_tx_next:
        call xf_next_block
        ret c
        jr z,x_tx_end
        call xf_pad
        call xf_retry_reset
x_tx_packet:
        ld a,x_soh
        call xf_put
        ret c
        ld a,(x_block)
        call xf_put
        ret c
        ld a,(x_block)
        cpl
        call xf_put
        ret c
        ld de,xf_buffer
        ld bc,128
        ld hl,0
x_tx_byte:
        ld a,(de)
        inc de
        push af
        call xf_put
        jr c,x_tx_failed_pop
        pop af
        call x_accumulate
        dec bc
        ld a,b
        or c
        jr nz,x_tx_byte
        ld a,(x_crc_mode)
        or a
        jr z,x_tx_last
        ld a,h
        call xf_put
        ret c
x_tx_last:
        ld a,l
        call xf_put
        ret c
        call xf_get
        jr c,x_tx_retry
        cp x_can
        jr z,x_abort
        cp x_ack
        jr z,x_tx_confirm
x_tx_retry:
        call xf_retry
        jr nc,x_tx_packet
        ret
x_tx_confirm:
        call xf_advance
        ld hl,x_block
        inc (hl)
        jr x_tx_next
x_tx_failed_pop:
        pop af
x_abort:
        scf
        ret
x_tx_end:
        call xf_retry_reset
x_tx_eot:
        ld a,x_eot
        call xf_put
        ret c
        call xf_get
        jr c,x_tx_end_retry
        cp x_can
        jr z,x_abort
        cp x_ack
        ret z
x_tx_end_retry:
        call xf_retry
        jr nc,x_tx_eot
        ret

xf_pad:
        ld a,(xf_length)
        cp 128
        ret z
        ld e,a
        ld d,0
        ld hl,xf_buffer
        add hl,de
        ld a,128
        sub e
        ld b,a
        ld a,26
xf_pad_byte:
        ld (hl),a
        inc hl
        djnz xf_pad_byte
        ret
x_block: db 0
x_sequence: db 0
x_bad_sequence: db 0
x_started: db 0
x_crc_mode: db 0
