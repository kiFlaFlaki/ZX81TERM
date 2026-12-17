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

        ld a,(frames_per_second)
        add a,a
        ld b,a
        ld a,(rom_frames)
        sub b
        ld (splash_deadline),a
splash_wait:
        call sound_tick
        ld a,(rom_frames)
        ld hl,splash_deadline
        sub (hl)
        jr z,splash_finished
        jp p,splash_wait
splash_finished:
        call rom_fast
        call normal_video
        call clear_screen
        call rom_slow
        ld ix,raster
        ret

splash_deadline: db 0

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
