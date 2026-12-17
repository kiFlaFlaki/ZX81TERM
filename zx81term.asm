; ZX81TERM for Sinclair ZX81 and ZXpand Super Serial
; Assemble with ABASM (see README). The output is a ZX81 .P image.
        org &4009

bitmap      equ &8000
text_rows   equ 24
display_rows equ text_rows+2    ; top and bottom status bars
ring_rows   equ text_rows+1     ; extra row for off-screen clearing
screen_size equ ring_rows*256
mirror      equ bitmap+screen_size
mirror_page equ mirror/256
last_page   equ mirror_page-1
top_bar     equ mirror+screen_size
bottom_bar  equ top_bar+256
text_lines  equ text_rows*8
raster_lines equ display_rows*8
extra_lines equ raster_lines-192
rx_batch    equ 16
rx_fast_batch equ 8
rx_pause_at equ 48
rx_resume_at equ 8
rx_queue_size equ 1024
rx_queue_pause_at equ 64
modem_wait_seconds equ 20
response_limit equ 13
rom_fast    equ &02e7
rom_slow    equ &0f2b
rom_display equ &0281
rom_margin  equ &4028           ; reset by the ROM keyboard scan each frame
rom_frames  equ &4034           ; ROM frame counter counts down
ay_select   equ &cf
ay_write    equ &0f
ay_tone_a   equ &3e             ; tone A only, both I/O ports input

        macro store_glyph_pixels
        ld (hl),a
        ld b,a
        ld a,h
        cp mirror_page
        jr nc,!done
        add a,ring_rows
        ld h,a
        ld (hl),b
        sub ring_rows
        ld h,a
!done:
        endm

; ZX81 saved system variables
        db 0
        dw 0,display_file,display_file+1,variables,0
        dw variables+1,image_end-1,0,image_end,image_end
        db 0
        dw membot
        db 0,2
        dw 0,&ffff
        db &ff,55
        dw run_line,0
        db 0
        dw 0,&0c8d,0,&ffff,0
        db &bc,33,24,&40
        defs 32
        db &76
membot:
        defs 32

        db 0,1                  ; 1 REM <machine code>
        dw rem_end-entry+1
        db &ea
entry:                          ; 16514
        ld (session_sp),sp
        ld hl,bitmap
        ld de,bottom_bar+255
        ld b,(hl)
        ld a,(de)
        ld c,a
        ld (hl),&a5
        ld a,&5a
        ld (de),a
        cp (hl)                 ; mirrored addresses would both read &5a
        jp z,ram_failed
        ld a,(de)
        cp &5a
        jp nz,ram_failed
        ld a,(hl)
        cp &a5
        jp nz,ram_failed
        ld a,c
        ld (de),a
        ld (hl),b

        xor a
        ld (lowercase),a
        ld (local_echo),a
        ld (last_key),a
        ld (key_candidate),a
        ld (escape_state),a
        ld (shortcut_pending),a
        ld (baud_factor),a
        ld (sound_active),a
        ld (connected),a
        ld (response_len),a
        ld (carrier_match),a
        ld (status_dirty),a
        ld (flow_paused),a
        ld (active_baud),a
        ld (modem_wait),a
        call reset_connection_time
        ld bc,&fffe
        in a,(c)
        and &40
        ld a,50
        jr nz,frame_rate_ready
        ld a,60
frame_rate_ready:
        ld (frames_per_second),a
        ld a,(rom_frames)
        inc a
        ld (key_frame),a
        ld a,40
        ld (width),a
        call ansi_init
        call normal_video
        call clear_screen
        ld hl,top_bar
        xor a
        call fill_page
        ld hl,bottom_bar
        call fill_page
        call rom_slow
        ld ix,raster
        call baud_menu
        jp c,exit_terminal
        call draw_status_bars
        call toggle_cursor
        call begin_modem_wait
apply_baud:
        xor a
        ld (escape_state),a
        ld (response_len),a
        call mark_disconnected
        ld a,(baud_factor)
        ld (active_baud),a
        call serial_init
        jp c,active_failed
        call reset_receive_queue
        call flow_resume
        jp c,active_failed
        call capture_serial_id
        jp c,active_failed
        call refresh_baud_status
main_loop:
        call sound_tick
        ld a,(active_baud)
        cp 2
        jp nc,fast_receive_cycle
        call serial_count
        jp c,active_failed
        or a
        jr z,poll_keyboard
        cp rx_batch+1
        jr c,batch_ready
        ld a,rx_batch
batch_ready:
        ld (rx_remaining),a
        ld (rx_draw_count),a
        ld de,rx_data
read_batch:
        call serial_read
        jp c,active_failed
        ld (de),a
        inc de
        ld hl,rx_remaining
        dec (hl)
        jr nz,read_batch
        call toggle_cursor
        ld hl,rx_data
receive_batch:
        ld a,(hl)
        inc hl
        push hl
        call receive_char
        ld hl,rx_draw_count
        dec (hl)
        pop hl
        jr nz,receive_batch
        call toggle_cursor
poll_keyboard:
        call update_status
        call keyboard
        or a
        jp z,check_shortcut_hold
        cp &80
        jr nc,local_key
send_key:
        ld b,a
        ld a,(modem_wait)
        or a
        jp nz,main_loop
        ld a,b
        push af
        call serial_send
        jr c,send_failed
        call sound_key_click
        pop af
        ld b,a
        ld a,(local_echo)
        or a
        jp z,main_loop
        ld a,b
        push af
        call toggle_cursor
        pop af
        push af
        call display_char
        pop af
        cp 13
        call z,newline          ; local Enter shows CR+LF
        call toggle_cursor
        jp main_loop
send_failed:
        pop af
        jp active_failed

local_key:
        cp &82
        jr z,change_echo
        cp &84
        jr nz,start_shortcut_hold
exit_terminal:
        call flow_resume
        call stop_display
        ld bc,0
        ret

change_case:
        ld hl,lowercase
        jr toggle_flag
change_echo:
        ld hl,local_echo
toggle_flag:
        ld a,(hl)
        xor 1
        ld (hl),a
        jp main_loop

change_width:
        ld a,(width)
        cp 40
        ld a,64
        jr z,set_width
        ld a,(width)
        cp 64
        ld a,80
        jr z,set_width
        ld a,40
set_width:
        ld (width),a
        call flow_pause
        jp c,active_failed
        call draw_status_bars
        jr clear_terminal_text
clear_key:
        call flow_pause
        jp c,active_failed
clear_terminal_text:
        call clear_screen
        call toggle_cursor
        jp main_loop

start_shortcut_hold:
        ld (shortcut_pending),a
        ld a,(rom_frames)
        ld (shortcut_pressed),a
        jp main_loop

check_shortcut_hold:
        ld a,(shortcut_pending)
        or a
        jp z,main_loop
        sub &80
        ld e,a
        ld d,0
        ld hl,shortcut_keys
        add hl,de
        ld b,(hl)
        ld a,(last_key)
        cp b
        jr nz,tap_shortcut
        ld a,(rom_frames)
        ld b,a
        ld a,(shortcut_pressed)
        sub b
        cp 30                   ; about half a second on either TV standard
        jp c,main_loop
        ld a,(shortcut_pending)
        ld b,a
        xor a
        ld (shortcut_pending),a
        ld a,b
        cp &89
        jp z,transfer_menu
        cp &85
        jr nc,held_arrow
        cp &80
        jp z,toggle_video_key
        cp &83
        jp z,open_help
        ld a,(connected)
        or a
        call nz,flow_pause     ; while idle the modem may already be at a new baud
        jp c,active_failed
        ld a,(baud_factor)
        push af
        call baud_menu
        jp c,exit_baud_menu
        pop af
        ld hl,baud_factor
        cp (hl)
        jp z,main_loop
        jp apply_baud
exit_baud_menu:
        pop af
        jp exit_terminal
tap_shortcut:
        ld a,(shortcut_pending)
        ld b,a
        xor a
        ld (shortcut_pending),a
        ld a,b
        cp &89
        jr z,tapped_transfer
        cp &85
        jr nc,tapped_arrow
        cp &80
        jp z,change_case
        cp &81
        jp z,change_width
        jp clear_key
held_arrow:
        sub &85
        ld e,a
        ld a,(modem_wait)
        or a
        jp nz,main_loop
        ld d,0
        ld hl,arrow_suffixes
        add hl,de
        ld a,(hl)
        push af
        ld a,27
        call ansi_send_byte
        ld a,(ansi_app_cursor)
        or a
        ld a,91
        jr z,arrow_prefix_ready
        ld a,79
arrow_prefix_ready:
        call ansi_send_byte
        pop af
        call ansi_send_byte
        call sound_key_click
        jp main_loop
tapped_arrow:
        sub &85
        ld e,a
        ld d,0
        ld hl,arrow_punctuation
        add hl,de
        ld a,(hl)
        jp send_key
tapped_transfer:
        ld a,91
        jp send_key
toggle_video_key:
        call toggle_video
        jp main_loop
open_help:
        call flow_pause
        jp c,active_failed
        ld hl,help_text
        ld a,1
        call text_overlay
        jp c,exit_terminal
        jp main_loop

; The menu borrows the mirror bitmap. Keep the primary bitmap and its
; cursor state intact, then rebuild the mirror before returning.
baud_menu:
        ld hl,speed_menu
        xor a
text_overlay:
        ld (help_open),a
        ld (overlay_text),hl
        xor a
        ld (glyph_inverse+1),a
        ld hl,(raster_base+1)
        push hl
        ld hl,(row_bitmap)
        push hl
        ld hl,(column)
        push hl

        ld hl,mirror
        ld de,mirror+1
        ld bc,screen_size-1
        ld (hl),0
        call copy_with_receive
        ld hl,mirror
        ld (raster_base+1),hl
        ld (row_bitmap),hl
        ld hl,0
        ld (column),hl
        ld hl,(overlay_text)
        call print_string
        ld a,(baud_factor)
        or a
        call z,sound_intro       ; first menu only
select_baud:
        call sound_tick
        call connection_clock
        call service_display_receive
        call keyboard
        cp &84
        jr z,cancel_baud
        cp 13
        jr z,overlay_enter
        ld b,a
        ld a,(help_open)
        or a
        jr nz,select_baud
        ld a,b
        sub 49
        cp 4
        jr nc,select_baud
        ld e,a
        ld d,0
        ld hl,baud_factors
        add hl,de
        ld a,(hl)
set_baud_factor:
        ld (baud_factor),a
        or a
        jr restore_baud_screen
keep_baud:
        ld a,(baud_factor)
        or a
        jr nz,restore_baud_screen
        inc a                    ; initial Enter selects 1200
        jr set_baud_factor
overlay_enter:
        ld a,(help_open)
        or a
        jr nz,restore_baud_screen
        jr keep_baud
cancel_baud:
        scf
restore_baud_screen:
        pop hl
        ld (column),hl
        pop hl
        ld (row_bitmap),hl
        push af                 ; keep the cancel flag across serial service
        ld hl,bitmap
        ld de,mirror
        ld bc,screen_size
        call copy_with_receive
        call ansi_update_inverse
        pop af
        pop hl
        ld (raster_base+1),hl
        ret

active_failed:
        ld sp,(session_sp)
        call stop_display
        ld hl,serial_message
        jr native_message
serial_stalled:
        ld sp,(session_sp)
        call stop_display
        ld hl,stalled_message
        jr native_message
ram_failed:
        ld a,c
        ld (de),a
        ld (hl),b
        ld hl,ram_message
native_message:
        ld de,display_file+1
        ld bc,32
        ldir
        ld bc,0
        ret

stop_display:
        call sound_stop
        call rom_fast
        ld a,&1e
        ld i,a
        ld ix,rom_display
        jp rom_slow

; Firmware-M serial command interface. A = baud rate / 1200.
; Carry indicates a busy timeout.
serial_init:
        ld d,a
        call serial_stage
        ret c
        ld a,&cb
        jr serial_command
serial_count:
        ld a,&c5
        jr serial_query
serial_read:
        ld a,&c7
serial_query:
        call serial_command
        ret c
        in a,(c)
        ret
serial_send:
        ld d,a
        call serial_stage
        ret c
        ld a,&c6
serial_command:
        ld bc,&e007
        out (c),a
        jr serial_wait
serial_stage:
        ld bc,&0007
        out (c),c
        call serial_wait
        ret c
        ld bc,&4007
        out (c),d
serial_wait:
        ld hl,0
busy_loop:
        in a,(&17)
        and &80
        ret z
        dec hl
        ld a,h
        or l
        jr nz,busy_loop
        scf
        ret

flow_pause:
        ld a,(active_baud)
        cp 2
        jr c,flow_idle
        ld a,(flow_paused)
        or a
        ret nz
        ld a,19                  ; XOFF
        call serial_send
        ret c
        ld a,1
        ld (flow_paused),a
        ret
flow_idle:
        or a
        ret
flow_resume:
        ld a,(flow_paused)
        or a
        ret z
        ld a,17                  ; XON
        call serial_send
        ret c
        xor a
        ld (flow_paused),a
        ret

; A frozen controller can replay a stale count and byte indefinitely.
; Probe its independent ID command only after several matching batches.
; Genuine repeated text still passes when the controller responds.
capture_serial_id:
        xor a
        ld (rx_streak),a
        ld (serial_id),a
        ld a,(baud_factor)
        cp 2
        jr c,skip_serial_id
        ld a,&1d
        call serial_query
        ret c
        cp 5                     ; ZXpand+
        jr z,save_serial_id
        cp &80                   ; classic ZXpand
        jr nz,skip_serial_id
save_serial_id:
        ld (serial_id),a
skip_serial_id:
        or a
        ret

check_receive_progress:
        ld a,(serial_id)
        or a
        ret z
        ld hl,(rx_signature)
        ld a,(rx_poll_count)
        ld e,a
        ld a,(rx_data)
        ld d,a
        ld (rx_signature),de
        or a
        sbc hl,de
        jr nz,reset_rx_streak
        ld hl,rx_streak
        inc (hl)
        ld a,(hl)
        cp 6
        jr nc,probe_serial_id
        or a
        ret
reset_rx_streak:
        xor a
        ld (rx_streak),a
        ret
probe_serial_id:
        call reset_rx_streak
        call verify_serial_id
        ret nc
verify_serial_id:
        ld a,&1d
        call serial_query
        ret c
        ld hl,serial_id
        cp (hl)
        ret z
        scf
        ret

reset_receive_queue:
        ld hl,rx_queue
        ld (rx_head),hl
        ld (rx_tail),hl
        xor a
        ld (rx_overflow),a
        ld a,8
        ld (print_budget),a
        ret

queue_depth:
        ld hl,(rx_head)
        ld de,(rx_tail)
        or a
        sbc hl,de
        ld a,h
        and (rx_queue_size-1)/256
        ld h,a
        ret

fast_receive_cycle:
        call collect_fast_receive
        call queue_depth
        ld a,h
        or a
        jr nz,draw_fast_full_batch
        ld a,l
        cp rx_resume_at+1
        jr nc,draw_fast_limit
        call flow_resume
        jp c,active_failed
        call queue_depth
        ld a,l
        or a
        jp z,poll_keyboard
draw_fast_limit:
        ld b,a
select_draw_limit:
        ld a,(active_baud)
        cp 8
        ld a,rx_batch
        jr nz,draw_fast_count
        ld a,rx_fast_batch
draw_fast_count:
        cp b
        jr c,draw_fast_batch
        ld a,b
        jr draw_fast_batch
draw_fast_full_batch:
        ld b,rx_batch
        jr select_draw_limit
draw_fast_batch:
        ld (rx_draw_count),a
        call toggle_cursor
draw_queued_char:
        ld hl,(rx_tail)
        ld a,(hl)
        ld b,a
        inc hl
        ld a,h
        cp (rx_queue+rx_queue_size)/256
        jr nz,queue_tail_ready
        ld h,rx_queue/256
queue_tail_ready:
        ld (rx_tail),hl
        ld a,b
        call receive_char
        ld hl,rx_draw_count
        dec (hl)
        jr nz,draw_queued_char
        call toggle_cursor
        jp poll_keyboard

; Drain the hardware independently of text rendering. If the modem
; ignores XOFF and the queue fills, drain excess bytes to keep ZXpand
; responsive and latch a visible indication that data was lost.
collect_fast_receive:
        call serial_count
        jp c,active_failed
        ld (rx_poll_count),a
        or a
        jp z,reset_rx_streak
        cp rx_pause_at
        jr nc,pause_fast_receive
        call queue_depth
        ld a,h
        or a
        jr nz,pause_fast_receive
        ld a,l
        cp rx_queue_pause_at
        jr c,queue_read_first
pause_fast_receive:
        call flow_pause
        jp c,active_failed
queue_read_first:
        ld a,(rx_poll_count)
        ld (rx_remaining),a
        ld de,(rx_head)
        call serial_read
        jp c,active_failed
        ld (rx_data),a
        jr queue_store
queue_read_next:
        call serial_read
        jp c,active_failed
queue_store:
        ld (de),a
        inc de
        ld a,d
        cp (rx_queue+rx_queue_size)/256
        jr nz,check_queue_space
        ld d,rx_queue/256
check_queue_space:
        ld hl,(rx_tail)
        or a
        sbc hl,de
        jr z,drop_queued_byte
        ld (rx_head),de
        jr queue_count_byte
drop_queued_byte:
        ld de,(rx_head)
        ld a,(rx_overflow)
        or a
        jr nz,queue_count_byte
        inc a
        ld (rx_overflow),a
        ld hl,status_dirty
        set 2,(hl)
        xor a
        ld (escape_state),a
        ld (carrier_match),a
        ld (response_len),a
queue_count_byte:
        ld hl,rx_remaining
        dec (hl)
        jr nz,queue_read_next
        call check_receive_progress
        jp c,serial_stalled
        ret

; Called between chunks of long display operations and in the menus.
; Resuming the modem is the job of the normal text loop.
service_display_receive:
        ld a,(active_baud)
        cp 2
        ret c
        push bc
        push de
        push hl
        call collect_fast_receive
        pop hl
        pop de
        pop bc
        ret

copy_with_receive:
        ld a,(active_baud)
        cp 2
        jr c,copy_tail
copy_video_page:
        ld a,b
        or a
        jr z,copy_tail
        dec b
        push bc
        ld bc,256
        ldir
        pop bc
        call service_display_receive
        jr copy_video_page
copy_tail:
        ld a,b
        or c
        ret z
        ldir
        ret

; Two matching video-frame samples confirm a press or release.
; A held key produces one byte, even if a single scan misses it.
keyboard:
        ld a,(rom_frames)
        ld hl,key_frame
        cp (hl)
        jr z,key_none
        ld (hl),a
        call scan_keyboard
        ld hl,key_candidate
        cp (hl)
        ld (hl),a
        jr nz,key_none
        ld c,a
        and &7f
        ld hl,last_key
        cp (hl)
        jr z,key_none
        ld (hl),a
        or a
        ret z
        ld e,a
        dec e
        ld d,0
        bit 7,c
        ld hl,shifted_keys
        jr nz,key_lookup
        ld hl,normal_keys
key_lookup:
        add hl,de
        ld a,(hl)
        cp 65
        ret c
        cp 91
        ret nc
        ld b,a
        ld a,(lowercase)
        or a
        ld a,b
        ret z
        add a,32
        ret
key_none:
        xor a
        ret

; Scan positions in the same order as the translation tables.
; Return one-based key index, plus bit 7 for shifted keys, or zero.
scan_keyboard:
        ld bc,&fefe
        in a,(c)
        and 1
        ld (shift_up),a
        ld e,0
key_row:
        in a,(c)
        cpl
        and &1f
        ld h,a
        ld a,b
        cp &fe
        ld a,h
        jr nz,key_bits
        and &1e
key_bits:
        ld d,5
key_bit:
        inc e
        rrca
        jr c,key_found
        dec d
        jr nz,key_bit
        rlc b
        jr c,key_row
        xor a
        ret
key_found:
        ld a,(shift_up)
        or a
        ld a,e
        ret nz
        or &80
        ret

normal_keys:
        db 0,"ZXCV","ASDFG","QWERT","12345","09876","POIUY"
        db 13,"LKJH"," .MNB"
shifted_keys:
        ; Native ZX81 ASCII legends plus terminal shortcuts and extra symbols.
        db 0,":;?/"
        db &80,"#",&89,"%_"
        db 27,9,&82,"]",92
        db "!@&",39,&85
        db 8,&83,&88,&87,&86
        db 34,")($~"
        db &81,"=+-^"
        db &84,",><*"
shortcut_keys:
        db 6,31,0,22,0,20,25,24,23,8 ; A, Enter, 9, 5/6/7/8, D
arrow_suffixes: db "DBAC"       ; left, down, up, right
arrow_punctuation: db 96,"}{|"

; Route ANSI commands and suppress terminal control strings.
receive_char:
        ld b,a
        ld a,(escape_state)
        or a
        jp z,rx_text
        ld c,a
        ld a,b
        cp 24                   ; CAN and SUB cancel an escape sequence
        jp z,rx_reset
        cp 26
        jp z,rx_reset
        ld a,c
        cp 1
        jr z,rx_esc
        cp 2
        jp z,rx_csi
        cp 5
        jp z,rx_ignore_csi
        cp 6
        jp z,rx_charset
        cp 7
        jp z,rx_ignore_esc
        cp 4
        jr z,rx_string_end
        ld a,b
        cp 7
        jr z,rx_string_bell
        cp 27
        ret nz
        ld a,4
        jp rx_state
rx_string_end:
        ld a,b
        cp 92
        jp z,rx_reset
        cp 7
        jr z,rx_string_bell
        cp 27
        ret z
        ld a,3
        jp rx_state
rx_string_bell:
        ld a,(escape_string_bel)
        or a
        jp nz,rx_reset
        ld a,3
        jp rx_state
rx_esc:
        xor a
        ld (escape_state),a
        ld a,b
        cp 91
        jp z,ansi_begin_csi
        cp 93
        jr z,rx_start_osc
        cp 80
        jr z,rx_start_string
        cp 88
        jr z,rx_start_string
        cp 94
        jr z,rx_start_string
        cp 95
        jr z,rx_start_string
        cp 40
        jr z,rx_start_charset
        cp 55
        jp z,ansi_save
        cp 56
        jp z,ansi_restore
        cp 68
        jp z,ansi_index
        cp 69
        jp z,newline
        cp 77
        jp z,ansi_reverse_index
        cp 99
        jp z,ansi_reset_screen
        cp 27
        jp z,rx_start_esc
        sub 32                  ; unsupported ESC intermediates
        cp 16
        ret nc
        ld a,7
        jp rx_state
rx_start_osc:
        ld a,1
        jr rx_set_string
rx_start_string:
        xor a
rx_set_string:
        ld (escape_string_bel),a
        ld a,3
        jp rx_state
rx_start_charset:
        ld a,6
        jp rx_state
rx_charset:
        xor a
        ld (ansi_graphics),a
        ld a,b
        cp 48
        jr nz,rx_reset
        ld a,1
        ld (ansi_graphics),a
        jp rx_reset
rx_ignore_esc:
        ld a,b
        cp 27
        jp z,rx_start_esc
        cp 48
        ret c
        jp rx_reset
rx_csi:
        ld a,b
        cp 27
        jp z,rx_start_esc
        jp ansi_csi
rx_ignore_csi:
        ld a,b
        cp 27
        jp z,rx_start_esc
        cp 64
        ret c
rx_reset:
        xor a
rx_state:
        ld (escape_state),a
        ret
rx_text:
        ld a,b
        cp 7
        jp z,sound_bell
        cp 27
        jr nz,track_received_text
rx_start_esc:
        ld a,1
        jp rx_state
track_received_text:
        push af
        call track_modem_response
        pop af
        jp ansi_graphic_char

display_char:
        cp 13
        jr z,carriage_return
        cp 10
        jp z,ansi_linefeed
        cp 8
        jr z,backspace
        cp 9
        jr z,tab
        cp 32
        ret c
        cp 127
        ret nc
display_printable:
        ld b,a
        ld a,(width)
        ld hl,column
        cp (hl)
        push bc
        call z,wrap_or_overwrite
        pop bc
        ld a,b
        jp plot_char

carriage_return:
        ld hl,column
        ld (hl),0
        ret
backspace:
        ld hl,column
        ld a,(hl)
        or a
        jr nz,erase_previous
        call previous_wrapped_row
        ret nc
        ld hl,column
erase_previous:
        dec (hl)
        ld a,32
        call plot_char           ; erase the cell, leaving the cursor there
        ld hl,column
        dec (hl)
        ret

; A continuation can be edited across the right margin while its
; preceding row is still on screen. Carry means the cursor moved.
previous_wrapped_row:
        ld hl,(row_bitmap)
        ld a,(raster_base+2)
        cp h
        ret z
        call row_wrap_flag
        rrca
        ret nc
        ld hl,(row_bitmap)
        dec h
        bit 7,h
        jr nz,previous_row_ready
        ld h,last_page
previous_row_ready:
        ld (row_bitmap),hl
        ld hl,rows_used
        dec (hl)
        ld a,(width)
        ld (column),a
        scf
        ret
tab:
        ld a,32
        call display_char
        ld a,(column)
        and 7
        jr nz,tab
        ret

; Two copies let the raster read the text contiguously across a ring wrap.
wrap_or_overwrite:
        ld a,(ansi_autowrap)
        or a
        jr nz,wrap_line
        ld a,(width)
        dec a
        ld (column),a
        ret
wrap_line:
        call newline
        call row_wrap_flag
        ld (hl),1
        ret
newline:
        xor a
        ld (column),a
        ld hl,(row_bitmap)
        call next_bitmap_page
        ld (row_bitmap),hl
        ld a,h
        cp mirror_page
        call c,reset_wrap_flag   ; only the primary terminal tracks wraps
        ld hl,(row_bitmap)
        ld a,h
        cp mirror_page
        ld a,(rows_used)
        jr nc,count_rows        ; overlays fit in their separate bitmap
        cp text_rows-1
        jr z,scroll
count_rows:
        inc a
        ld (rows_used),a
        ret
scroll:
        ; HL points to the spare row, outside the displayed text window.
        ; Clear it before exposing it to the raster.
        call ansi_background_byte
        call fill_text_row
        ld hl,(raster_base+1)
        call next_bitmap_page
        ld (raster_base+1),hl
        ret

next_bitmap_page:
        inc h
        ld a,h
        cp mirror_page
        ret nz
        ld h,&80
        ret

reset_wrap_flag:
        call row_wrap_flag
        ld (hl),0
        ret

row_wrap_flag:
        ld a,(row_bitmap+1)
        sub &80
        ld e,a
        ld d,0
        ld hl,wrap_flags
        add hl,de
        ld a,(hl)
        ret

; HL is a page-aligned address. Preserve it across clearing both copies.
fill_text_row:
        push hl
        call fill_page
        pop hl
        push hl
        ld b,a
        ld a,h
        add a,ring_rows
        ld h,a
        ld a,b
        call fill_page
        pop hl
        ret
fill_page:
        ld d,h
        ld e,1
        ld bc,255
        ld (hl),a
        ldir
        ret

clear_screen:
        xor a
blank_text_screen:
        ld hl,bitmap
        ld de,bitmap+1
        ld bc,2*screen_size-1
        ld (hl),a
        call copy_with_receive
        ld hl,bitmap
        ld (raster_base+1),hl
        ld (row_bitmap),hl
        xor a
        ld (column),a
        ld (rows_used),a
        ld hl,wrap_flags
        ld b,ring_rows
clear_wrap_flags:
        ld (hl),a
        inc hl
        djnz clear_wrap_flags
        ret

print_string:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        call display_char
        pop hl
        call maybe_service_print
        jr print_string
maybe_service_print:
        ld a,(print_budget)
        dec a
        ld (print_budget),a
        ret nz
        ld a,8
        ld (print_budget),a
        jp service_display_receive

; Font rows are left aligned in the byte. Compute the two byte masks
; once, then merge each of the eight rows into the bitmap and its copy.
plot_char:
        cp 176
        jp nc,ansi_plot_graphic
        sub 32
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,font40
        ld a,(width)
        cp 40
        jr z,font_chosen
        ld de,font64
font_chosen:
        add hl,de
        push hl
        ld a,(column)
        call cell_address
        ex de,hl
        pop hl
        jr draw_glyph

; A = column. Return the first bitmap byte in HL and set the masks.
cell_address:
        ld c,a
        ld a,(width)
        cp 40
        jr z,pixel40
        cp 64
        ld a,c
        jr z,pixel64
        add a,a
        add a,c
        ld d,&e0
        jr pixel_margin
pixel40:
        ld a,c
        add a,a
        add a,c
        add a,a
        ld d,&fc
pixel_margin:
        add a,8
        jr pixel_ready
pixel64:
        add a,a
        add a,a
        ld d,&f0
pixel_ready:
        ld c,a
        and 7
        ld (pixel_shift),a
        ld b,a
        ld e,0
        xor a
        or b
        jr z,mask_ready
mask_shift:
        srl d
        rr e
        djnz mask_shift
mask_ready:
        ld a,d
        cpl
        ld (glyph_left_mask+1),a
        ld a,e
        cpl
        ld (glyph_right_mask+1),a
        srl c
        srl c
        srl c
        ld b,0
        ld hl,(row_bitmap)
        add hl,bc
        ret

draw_glyph:
        ld a,(pixel_shift)
        rrca
        ld b,a
        and 3
        add a,glyph_shifts/256
        ld (glyph_shift_page+1),a
        ld a,b
        and &80
        ld (glyph_shift_half+1),a
        ld a,8
glyph_row:
        push af
        ld a,(hl)
glyph_inverse:
        xor 0                    ; patched to &fc while drawing the bars
        rrca                     ; six left-aligned bits become a word index
glyph_shift_half:
        or 0
        push hl
        ld l,a
glyph_shift_page:
        ld h,0
        ld c,(hl)
        inc l
        ld a,(hl)
        ex de,hl
        ld b,a
glyph_left_mask:
        ld a,0
        and (hl)
        or b
        store_glyph_pixels
glyph_right_mask:
        ld a,0
        cp &ff
        jr z,next_scanline
        inc hl
        and (hl)
        or c
        store_glyph_pixels
        dec hl
next_scanline:
        ld bc,32
        add hl,bc
        ex de,hl
        pop hl
        inc hl
        pop af
        dec a
        jr nz,glyph_row
        ld hl,column
        inc (hl)
        ret

; Invert the current cell without changing its glyph or cursor position.
; A pending wrap keeps the block on the last column until text advances.
toggle_cursor:
        ld a,(cursor_visible)
        or a
        ret z
        ld a,(column)
        ld hl,width
        cp (hl)
        jr c,cursor_column
        dec a
cursor_column:
        call cell_address
        ld a,8
cursor_row:
        push af
        ld a,(glyph_left_mask+1)
        cpl
        xor (hl)
        ld (hl),a
        call write_mirror
        ld a,(glyph_right_mask+1)
        cpl
        jr z,cursor_next_row
        inc hl
        xor (hl)
        ld (hl),a
        call write_mirror
        dec hl
cursor_next_row:
        ld bc,32
        add hl,bc
        pop af
        dec a
        jr nz,cursor_row
        ret

write_mirror:
        ld b,a
        ld a,h
        cp mirror_page
        ret nc                  ; overlays and status bars need no duplicate
        add a,ring_rows
        ld h,a
        ld (hl),b
        sub ring_rows
        ld h,a
        ret

; The status strips always use the readable 40-column font.
status_begin:
        ld hl,(width)
        ld (status_saved_width),hl
        ld hl,(row_bitmap)
        ld (status_saved_row),hl
        ld hl,40
        ld (width),hl
        ld a,&fc
        ld (glyph_inverse+1),a
        ret
status_end:
        ld hl,(status_saved_width)
        ld (width),hl
        ld hl,(status_saved_row)
        ld (row_bitmap),hl
        jp ansi_update_inverse

draw_status_bars:
        xor a
        ld (status_dirty),a
        call status_begin
        ld hl,top_bar
        ld (row_bitmap),hl
        ld a,&ff
        call fill_page
        ld hl,status_title
        call print_string
        call draw_top_baud
        call draw_top_notice
        call select_bottom_status
        ld hl,(row_bitmap)
        ld a,&ff
        call fill_page
        xor a
        ld (column),a
        ld a,(status_saved_width)
        ld hl,status_mode40
        cp 40
        jr z,draw_status_width
        ld hl,status_mode64
        cp 64
        jr z,draw_status_width
        ld hl,status_mode80
draw_status_width:
        call print_string
        ld a,33
        ld (column),a
        ld hl,status_help
        call print_string
        call draw_connection
        call draw_elapsed
        jp status_end

refresh_baud_status:
        call status_begin
        ld hl,top_bar
        ld (row_bitmap),hl
        call draw_top_baud
        call draw_top_notice
        jp status_end
draw_top_baud:
        ld a,31
        ld (column),a
        ld hl,status_bauds
        ld de,10
        ld a,(baud_factor)
baud_text_index:
        srl a
        jp c,print_string
        add hl,de
        jr baud_text_index

draw_top_notice:
        ld hl,top_bar
        ld (row_bitmap),hl
        ld a,14
        ld (column),a
        ld a,(rx_overflow)
        or a
        ld hl,status_rx_lost
        jp nz,print_string
        ld a,(modem_wait)
        or a
        ld hl,status_no_notice
        jp z,print_string
        ld hl,status_modem_wait
        jp print_string

select_bottom_status:
        ld hl,bottom_bar
        ld (row_bitmap),hl
        ret
draw_connection:
        ld a,9
        ld (column),a
        ld a,(connected)
        or a
        ld hl,status_disconnected
        jp z,print_string
        ld hl,status_connected
        jp print_string
draw_elapsed:
        ld a,23
        ld (column),a
        ld hl,connection_time
        jp print_string

update_status:
        call modem_wait_clock
        call connection_clock
        ld a,(status_dirty)
        or a
        ret z
        push af
        xor a
        ld (status_dirty),a
        call status_begin
        pop af
        push af
        bit 2,a
        call nz,draw_top_notice
        pop af
        and 3
        jp z,status_end
        push af
        call select_bottom_status
        pop af
        bit 1,a
        call nz,draw_connection
        call draw_elapsed
        jp status_end

; Keep reading during the startup wait. Only the Wi-Fi success banner
; completes it early. READY and ERROR can both arrive before association.
begin_modem_wait:
        ld hl,(rom_frames)
        ld (modem_wait_start),hl
        ld a,(frames_per_second)
        ld e,a
        ld d,0
        ld hl,0
        ld b,modem_wait_seconds
modem_wait_frames:
        add hl,de
        djnz modem_wait_frames
        ld (modem_wait_duration),hl
        ld a,1
        ld (modem_wait),a
        ret
modem_wait_clock:
        ld a,(modem_wait)
        or a
        ret z
        ld hl,(modem_wait_start)
        ld de,(rom_frames)
        or a
        sbc hl,de
        res 7,h                  ; FRAMES rolls over after 32768 frames
        ld de,(modem_wait_duration)
        or a
        sbc hl,de
        ret c
end_modem_wait:
        xor a
        ld (modem_wait),a
        ld hl,status_dirty
        set 2,(hl)
        ret

; Match textual Hayes result lines. The Wi-Fi banner does not start
; the BBS session timer.
track_modem_response:
        cp 97
        jr c,response_case_ready
        cp 123
        jr nc,response_case_ready
        sub 32
response_case_ready:
        ld b,a
        ld a,(connected)
        or a
        ld a,b
        jr z,buffer_modem_response
        push af
        call track_carrier_loss
        pop af
buffer_modem_response:
        cp 13
        jr z,check_modem_response
        cp 10
        jr z,check_modem_response
        cp 32
        ret c
        ld b,a
        ld hl,response_len
        ld a,(hl)
        cp response_limit
        ret nc
        inc (hl)
        ld e,a
        ld d,0
        ld hl,response_text
        add hl,de
        ld (hl),b
        ret
check_modem_response:
        ld hl,response_len
        ld a,(hl)
        or a
        ret z
        ld (hl),0
        ld e,a
        ld d,0
        ld hl,response_text
        add hl,de
        ld (hl),0
        ld a,(modem_wait)
        or a
        jr z,check_hayes_result
        ld de,result_wifi
        call match_modem_result
        jp z,end_modem_wait
check_hayes_result:
        ld de,result_connect
        call match_modem_result
        jr z,mark_connected
        ld de,result_ready
        call match_modem_result
        ret nz
mark_disconnected:
        ld a,(connected)
        or a
        ret z
        xor a
        ld (connected),a
        ld (carrier_match),a
        jr connection_dirty
mark_connected:
        ld a,(modem_wait)
        or a
        call nz,end_modem_wait
        ld a,(connected)
        or a
        ret nz
        inc a
        ld (connected),a
        call reset_connection_time
        ld a,(rom_frames)
        ld hl,frames_per_second
        sub (hl)
        ld (connection_deadline),a
connection_dirty:
        ld hl,status_dirty
        ld a,(hl)
        or 3
        ld (hl),a
        ret

match_modem_result:
        ld hl,response_text
match_result_byte:
        ld a,(de)
        or a
        jr z,result_suffix
        cp (hl)
        ret nz
        inc hl
        inc de
        jr match_result_byte
result_suffix:
        ld a,(hl)
        or a
        ret z
        cp 32
        ret nz
        inc hl
        ld a,(hl)
        sub 48
        cp 10
        jr nc,invalid_result_suffix
        xor a
        ret
invalid_result_suffix:
        ld a,1
        or a
        ret

; A modem may append NO CARRIER to text already on the current line.
; Recognize it incrementally, before the next CR/LF or numeric suffix.
track_carrier_loss:
        ld hl,carrier_match
        cp 13
        jr z,carrier_end
        cp 10
        jr z,carrier_end
        ld b,a
        ld a,(hl)
        cp carrier_length
        jr nc,carrier_suffix
        ld e,a
        ld d,0
        ld hl,result_no_carrier
        add hl,de
        ld a,b
        cp (hl)
        jr nz,carrier_restart
        ld hl,carrier_match
        inc (hl)
        ret
carrier_suffix:
        ld a,b
        cp 32
        jr z,carrier_space
        cp 9
        jr z,carrier_space
        ld a,(hl)
        cp carrier_length+1
        jr nz,carrier_restart
        ld a,b
        sub 48
        cp 10
        jp c,mark_disconnected
carrier_restart:
        ld hl,carrier_match
        ld (hl),0
        ld a,b
        cp 78                   ; a mismatch can start a new "NO CARRIER"
        ret nz
        inc (hl)
        ret
carrier_space:
        ld (hl),carrier_length+1
        ret
carrier_end:
        ld a,(hl)
        ld (hl),0
        cp carrier_length
        jp nc,mark_disconnected
        ret

reset_connection_time:
        ld hl,time_zero
        ld de,connection_time
        ld bc,9
        ldir
        ret

connection_clock:
        ld a,(connected)
        or a
        ret z
        ld a,(rom_frames)
        ld hl,connection_deadline
        sub (hl)
        jr z,advance_connection_clock
        ret p
advance_connection_clock:
        ld a,(frames_per_second)
        ld b,a
        ld a,(hl)
        sub b
        ld (hl),a
        ld hl,status_dirty
        set 0,(hl)
        ld hl,connection_time+7
        ld b,6
clock_digit:
        inc (hl)
        ld a,(hl)
        cp 58
        ret c
        ld (hl),48
        dec hl
        dec b
        ret z
        ld a,b
        cp 5
        jr z,clock_tens
        cp 3
        jr nz,clock_digit
clock_tens:
        inc (hl)
        ld a,(hl)
        cp 54
        ret c
        ld (hl),48
        dec hl
        dec hl
        dec b
        jr clock_digit

; Use channel A with no noise. The sequence advances
; against the ROM's frame counter while the menu and serial loop run.
sound_intro:
        call sound_stop
        ld a,7
        out (ay_select),a
        ld a,ay_tone_a
        out (ay_write),a
        ld hl,intro_notes
        ld (sound_next),hl
        jr sound_next_note

sound_bell:
        ld hl,0
        ld (sound_next),hl      ; a bell takes priority over the intro
        ld hl,103
        ld d,5
        ld e,10
        jr sound_play

sound_key_click:
        ld a,(sound_active)
        or a
        ret nz                  ; melody and bell take priority

        ; Give the beeper-like pitch a short, self-silencing AY envelope
        ; so it is audible through the expansion's audio output.
        xor a
        out (ay_select),a
        ld a,65
        out (ay_write),a
        ld a,1
        out (ay_select),a
        xor a
        out (ay_write),a
        ld a,11
        out (ay_select),a
        ld a,64                 ; decay time about 10 ms at 1.625 MHz
        out (ay_write),a
        ld a,12
        out (ay_select),a
        xor a
        out (ay_write),a
        ld a,13
        out (ay_select),a
        ld a,9                  ; decay once, then hold at zero
        out (ay_write),a
        ld a,8
        out (ay_select),a
        ld a,&10                ; channel A follows the envelope
        out (ay_write),a
        ret

sound_tick:
        ld a,(sound_active)
        or a
        ret z
        ld a,(rom_frames)
        ld hl,sound_deadline
        sub (hl)
        jr z,sound_next_note
        ret p                   ; positive difference means time remains
sound_next_note:
        ld hl,(sound_next)
        ld a,h
        or l
        jr z,sound_stop
        ld a,(hl)
        or a
        jr z,sound_stop
        ld d,a
        inc hl
        ld e,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld (sound_next),hl
        ld h,a
        ld l,e
        ld e,10
sound_play:
        ld a,(rom_frames)
        sub d
        ld (sound_deadline),a
        ld a,1
        ld (sound_active),a
        xor a
        out (ay_select),a
        ld a,l
        out (ay_write),a
        ld a,1
        out (ay_select),a
        ld a,h
        out (ay_write),a
        ld a,8
        out (ay_select),a
        ld a,e
        out (ay_write),a
        ret

sound_stop:
        ld a,8
        out (ay_select),a
        xor a
        out (ay_write),a
        ld (sound_active),a
        ld hl,0
        ld (sound_next),hl
        ret

; Cycle-timed WRX raster using ZX81 ROM display entry points.
; See Kelly Abrantes Murta's ZXpand Commander text viewer for timing.
toggle_video:
        ld a,(raster_top_call+1)
        cp scanline & 255
        jr nz,normal_video
        ld a,scanline_inverse & 255
        ld b,scanline_z_inverse & 255
        jr set_video_calls
normal_video:
        ld a,scanline & 255
        ld b,scanline_z & 255
set_video_calls:
        ; All four scanline routines share a page. Only the low
        ; bytes of the CALL targets change, so scanline timing is fixed.
        ld (raster_top_call+1),a
        ld (raster_text_call+1),a
        ld (raster_bottom_call+1),a
        ld a,b
        ld (raster_top_end_call+1),a
        ld (raster_text_start_call+1),a
        ld (raster_text_end_call+1),a
        ld (raster_bottom_start_call+1),a
        ret

raster:
        xor (hl)
        ld b,7
raster_delay:
        djnz raster_delay
        dec b
        ld hl,top_bar
        ld de,32
        ld b,7
raster_top:
        ld a,h
        ld i,a
        ld a,l
raster_top_call:
        call scanline+&8000
        add hl,de
        dec b
        jp nz,raster_top

        ; DEC B left Z set. Use the matching 11-cycle return for
        ; this line and the next. Between them LD HL, LD BC and the
        ; untaken RET NZ cost 25 cycles, like ADD HL, DEC B and JP.
        ld a,h
        ld i,a
        ld a,l
raster_top_end_call:
        call scanline_z+&8000
raster_base:
        ld hl,bitmap
        ld bc,(text_lines-1)*256
        ret nz

        ld a,h
        ld i,a
        ld a,l
raster_text_start_call:
        call scanline_z+&8000
        add hl,de
        dec b
        jp raster_text
raster_text:
        ld a,h
        ld i,a
        ld a,l
raster_text_call:
        call scanline+&8000
        add hl,de
        dec b
        jp nz,raster_text

        ld a,h
        ld i,a
        ld a,l
raster_text_end_call:
        call scanline_z+&8000
        ld hl,bottom_bar
        ld bc,8*256
        ret nz

        ld a,h
        ld i,a
        ld a,l
raster_bottom_start_call:
        call scanline_z+&8000
        add hl,de
        dec b
        jp raster_bottom
raster_bottom:
        ld a,h
        ld i,a
        ld a,l
raster_bottom_call:
        call scanline+&8000
        add hl,de
        dec b
        jp nz,raster_bottom
        ; Give the extra picture lines back from the bottom border.
        ; The ROM rebuilds MARGIN for the next top border at &0220.
        ld a,(rom_margin)
        sub extra_lines
        ld (rom_margin),a
        call &0292
        call &0220
        ld ix,raster
        jp &02a4

        align 256
scanline:
        ld r,a
        defs 32
        ret nz
scanline_z:
        ld r,a
        defs 32
        ret z
scanline_inverse:
        ld r,a
        repeat 32
        db &80                    ; ULA inverts these 8 pixels
        rend
        ret nz
scanline_z_inverse:
        ld r,a
        repeat 32
        db &80
        rend
        ret z

width:          db 40
column:         db 0
rows_used:      db 0
session_sp:     dw 0
shortcut_pending: db 0
shortcut_pressed: db 0
baud_factor:    db 0
help_open:      db 0
overlay_text:   dw 0
row_bitmap:     dw bitmap
wrap_flags:     defs ring_rows
lowercase:      db 0
local_echo:     db 0
shift_up:       db 1
last_key:       db 0
key_candidate:  db 0
key_frame:      db 0
rx_remaining:   db 0
rx_draw_count:  db 0
rx_data:        defs rx_batch
flow_paused:    db 0
active_baud:    db 0
rx_head:        dw rx_queue
rx_tail:        dw rx_queue
rx_overflow:    db 0
print_budget:   db 8
serial_id:      db 0
rx_poll_count:  db 0
rx_signature:   dw 0
rx_streak:      db 0
escape_state:   db 0
escape_string_bel: db 0
pixel_shift:    db 0
sound_active:   db 0
sound_deadline: db 0
sound_next:     dw 0
status_dirty:   db 0
status_saved_width: dw 0
status_saved_row: dw 0
connected:      db 0
frames_per_second: db 50
connection_deadline: db 0
modem_wait:     db 0
modem_wait_start: dw 0
modem_wait_duration: dw 0
connection_time: defs 9
time_zero:      db "00:00:00",0
response_len:   db 0
carrier_match:  db 0
response_text:  defs response_limit+1
result_wifi:    db "CONNECTED TO ",0
result_connect: db "CONNECT",0
result_no_carrier: db "NO CARRIER"
carrier_length  equ $-result_no_carrier
result_ready:   db "READY.",0
status_title:   db "ZX81TERM v1.0",0
status_no_notice: db "                 ",0
status_rx_lost: db "   RX LOST       ",0
status_modem_wait: db "WAITING FOR WIFI ",0
status_bauds:   db "1200 BAUD",0
                db "2400 BAUD",0
                db "4800 BAUD",0
                db "9600 BAUD",0
status_mode40:  db "40 COL",0
status_mode64:  db "64 COL",0
status_mode80:  db "80 COL",0
status_connected: db " CONNECTED   ",0
status_disconnected: db "DISCONNECTED ",0
status_help:    db "S9-HELP",0
intro_notes:    db 5
                dw 194
                db 5
                dw 154
                db 5
                dw 129
                db 9
                dw 97
                db 0
speed_menu:     db "ZX81TERM - SELECT SERIAL SPEED",13,10,13,10
                db "1  1200",13,10
                db "2  2400",13,10
                db "3  4800",13,10
                db "4  9600",13,10,13,10
                db "2400+ needs modem XON/XOFF",13,10
                db "ENTER keeps current speed",13,10
                db "SHIFT+SPACE returns to BASIC",0
help_text:      db "ZX81TERM HELP (S = SHIFT)",13,10,13,10
                db "S+ENTER tap: 40 / 64 / 80 columns",13,10
                db "S+ENTER hold: baud menu",13,10
                db "S+9 tap: clear text; hold: help",13,10
                db "S+A tap: uppercase/lowercase",13,10
                db "S+A hold: inverse screen",13,10
                db "S+E: local echo on/off",13,10
                db "ENTER: send carriage return",13,10
                db "S+0: backspace   S+Q: Escape",13,10
                db "S+W: tab         S+SPACE: BASIC",13,10,13,10
                db "S+5/6/7/8 hold: left/down/up/right",13,10
                db "S+D hold: SD file transfer",13,10,13,10
                db "Shifted punctuation (same order):",13,10
                db "ZXCV  :;?/     POIU  ",34,")($",13,10
                db "LKJ   =+-      .MNB  ,><*",13,10
                db "SDFG  #[%_     RT    ]",92,13,10
                db "12345 !@&",39,96,"    876   |{}",13,10
                db "YH    ~^",13,10,13,10
                db "ENTER returns to terminal",0
baud_factors:   db 1,2,4,8
; Native ZX81 screen codes, padded to 32 bytes.
ram_message:
        db 42,51,38,39,49,42,0,63,61,53,38,51,41,0,45,46,44,45,0,55,38,50
        defs 10
serial_message:
        db 63,61,53,38,51,41,0,56,42,55,46,38,49,0,57,46,50,42,52,58,57
        defs 11
stalled_message:
        db 63,61,53,38,51,41,0,55,61,0,56,57,38,49,49,42,41
        defs 15

        read "ansi.asm"
        read "transfer.asm"
        read "xmodem.asm"
        read "zmodem.asm"

        align 256
glyph_shifts:
        ; 64 possible six-bit glyph rows, pre-shifted for each pixel offset.
        let shift_entry=0
        repeat 512
        dw (shift_entry & 63)*1024 >> (shift_entry/64)
        let shift_entry=shift_entry+1
        rend

        align 256
rx_queue:
        defs rx_queue_size

        read "fonts.inc"
        db &76
rem_end:
run_line:
        db 0,10
        dw display_file-run_line-4
        db &f9,&d4,&c5,&0b,&1d,&22,&21,&1d,&20,&0b,&76 ; RAND USR VAL "16514"
display_file:
        db &76
        repeat 24
        defs 32
        db &76
        rend
variables:
        db &80
image_end:
