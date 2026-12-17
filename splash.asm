; Startup image for the 192-line body of the WRX raster.
show_splash:
        call rom_fast
        ld hl,splash_bitmap
        ld de,mirror
        call dzx0_standard

        ; ZX0 expands byte columns into the off-screen mirror. Copy each
        ; column into the active row-major bitmap before starting the raster.
        ld hl,mirror
        ld de,bitmap
        ld c,32
splash_column:
        push de
        ld b,text_lines
splash_row:
        ld a,(hl)
        ld (de),a
        inc hl
        ld a,e
        add a,32
        ld e,a
        jr nc,splash_row_ready
        inc d
splash_row_ready:
        djnz splash_row
        pop de
        inc de
        dec c
        jr nz,splash_column

        ld hl,bitmap
        ld (raster_base+1),hl
        ld hl,top_bar
        xor a
        call fill_page
        ld hl,bottom_bar
        call fill_page
        call toggle_video        ; show white graphics on a black field
        call rom_slow
        ld ix,raster
        call sound_intro

        ld hl,(rom_frames)
        ld (splash_start),hl
        ld a,(frames_per_second)
        ld e,a
        ld d,0
        ld hl,0
        ld b,5
splash_duration_frames:
        add hl,de
        djnz splash_duration_frames
        ld (splash_duration),hl
        call splash_keys
        ld (splash_key_state),a
splash_wait:
        call sound_tick
        call splash_keys
        jr z,splash_released
        ld a,(splash_key_state)
        cp &1f
        jr z,splash_finished
        jr splash_clock
splash_released:
        ld (splash_key_state),a  ; require a new press after LOAD or RUN
splash_clock:
        ld hl,(splash_start)
        ld de,(rom_frames)
        or a
        sbc hl,de
        res 7,h                 ; FRAMES rolls over after 32768 frames
        ld de,(splash_duration)
        or a
        sbc hl,de
        jr c,splash_wait
splash_finished:
        call sound_stop
        call rom_fast
        call normal_video
        call clear_screen
        call rom_slow
        ld ix,raster
        call scan_keyboard       ; consume a held splash key before the menu
        ld (key_candidate),a
        and &7f
        ld (last_key),a
        ret

splash_keys:
        ld bc,&00fe             ; select all keyboard rows, including Shift
        in a,(c)
        and &1f
        cp &1f
        ret

splash_start:    dw 0
splash_duration: dw 0
splash_key_state: db 0

; -----------------------------------------------------------------------------
; ZX0 decoder by Einar Saukas & Urusergi
; Copyright (c) 2021, Einar Saukas. See ZX0-LICENSE.txt.
; "Standard" version (68 bytes only)
; -----------------------------------------------------------------------------
; Parameters:
;   HL: source address (compressed data)
;   DE: destination address (decompressing)
; -----------------------------------------------------------------------------

dzx0_standard:
        ld      bc, &ffff               ; preserve default offset 1
        push    bc
        inc     bc
        ld      a, &80
dzx0s_literals:
        call    dzx0s_elias             ; obtain length
        ldir                            ; copy literals
        add     a, a                    ; copy from last offset or new offset?
        jr      c, dzx0s_new_offset
        call    dzx0s_elias             ; obtain length
dzx0s_copy:
        ex      (sp), hl                ; preserve source, restore offset
        push    hl                      ; preserve offset
        add     hl, de                  ; calculate destination - offset
        ldir                            ; copy from offset
        pop     hl                      ; restore offset
        ex      (sp), hl                ; preserve offset, restore source
        add     a, a                    ; copy from literals or new offset?
        jr      nc, dzx0s_literals
dzx0s_new_offset:
        pop     bc                      ; discard last offset
        ld      c, &fe                  ; prepare negative offset
        call    dzx0s_elias_loop        ; obtain offset MSB
        inc     c
        ret     z                       ; check end marker
        ld      b, c
        ld      c, (hl)                 ; obtain offset LSB
        inc     hl
        rr      b                       ; last offset bit becomes first length bit
        rr      c
        push    bc                      ; preserve new offset
        ld      bc, 1                   ; obtain length
        call    nc, dzx0s_elias_backtrack
        inc     bc
        jr      dzx0s_copy
dzx0s_elias:
        inc     c                       ; interlaced Elias gamma coding
dzx0s_elias_loop:
        add     a, a
        jr      nz, dzx0s_elias_skip
        ld      a, (hl)                 ; load another group of 8 bits
        inc     hl
        rla
dzx0s_elias_skip:
        ret     c
dzx0s_elias_backtrack:
        add     a, a
        rl      c
        rl      b
        jr      dzx0s_elias_loop
; -----------------------------------------------------------------------------

; Column-major ZX0 stream generated from splash.png. See ZX0-LICENSE.txt.
splash_bitmap:
        incbin "splash.zx0"
