* FILE......: edb.file.slottag.asm
* Purpose...: Top status line slot tag "#N" (M2.1, Q10)

***************************************************************
* edb.file.slottag
* Draw the active slot tag in the leading 3-column field
* of the top status line
***************************************************************
*  bl  @edb.file.slottag        (via rom.farjump: bank 6, slot 31)
*--------------------------------------------------------------
* INPUT
* none - reads resident state only
*--------------------------------------------------------------
* OUTPUT
* Draws "#N" in a fixed 3-column field at column 0 of the
* top status line, N = the active slot number (edb.slot.num,
* 1-based, Q10). Single-digit numbers are space-padded on
* the right ("#1 DSK1.A..."); two-digit numbers fill the
* field exactly ("#10DSK1.B...").
*--------------------------------------------------------------
* Remarks
* Called from pane.topline (bank 4) before the padded filename
* is displayed - the filename starts at column 3, so the tag
* owns columns 0..2. The driver no-ops in search-message mode
* (edb.srch.matches <> 0 - the same test pane.topline uses to
* pick the branch), so the call site needs no mode branch of
* its own (bank 4 has 20 B free - the driver-side check keeps
* the bank-4 delta at the single bl).
*
* Placement: the field is fixed and always fully overwritten
* (single-digit tags carry a trailing space), so it can never
* leave stale characters and never collides with anything:
* the padded filename starts at column 3, the search message
* replaces the whole line, the M1 marker starts at 52. The
* one-shot overlay ("Load completed" at column 52) never
* overlaps the tag either.
*
* Bank choice: the sketch (§11.17) said "bank 8 driver", but
* pane.topline reaches the driver through a generated bank-4
* stub, and a bank-8 target would need a new
* _trampoline.bank8.ret (~14 B) plus the stub (~7 B) plus the
* call site (~4 B) - over bank 4's 20 B of headroom. Bank 6
* already has a trampoline in bank 4's stub file, so the
* marginal bank-4 cost is just the stub (~11 B). The driver
* touches neither SAMS nor the FCB table (it reads the
* resident slot-number mirror edb.slot.num exactly so panes
* never map the table), so bank 6's low-level character fits.
*
* Digit build follows fm.delfile.guard / edb.file.bufrow:
* characters are MSB-aligned, movb stores the high byte, and
* A leaves its sum in the second operand. Slot numbers run
* 1..edb.table.max (10), so one or two digits; the field is
* three columns wide either way. The length byte is written
* through the cursor register (no absolute movb form exists in
* this codebase).
*
* Register usage
* tmp0 (frame-pushed), tmp1, tmp2, tmp3, tmp4 - all clobbered
* (pane.topline holds no state across the call; the trampoline
* preserves r11). xutst0 clobbers tmp1-tmp3 and reads @wyx.
********|*****|*********************|**************************
edb.file.slottag:
        .pushregs 0
        ;------------------------------------------------------
        ; Search-message mode? The tag belongs to the filename
        ; display only - same test pane.topline uses to pick
        ; the branch (abs sets the flags; matches = 0 -> file).
        ;------------------------------------------------------
        abs   @edb.srch.matches
        jne   edb.file.slottag.exit
        ;------------------------------------------------------
        ; Slot number validity: 1..edb.table.max. After boot
        ; sams.pool.init seeds 1 and edb.table.load keeps the
        ; mirror fresh; an out-of-range word (RAM garbage on a
        ; path that never ran the seed) draws nothing.
        ;------------------------------------------------------
        mov   @edb.slot.num,tmp0
        ci    tmp0,1
        jl    edb.file.slottag.exit          ; 0 or negative
        ci    tmp0,edb.table.max
        jh    edb.file.slottag.exit          ; above the maximum
        ;------------------------------------------------------
        ; Build the fixed 3-column field in rambuf: '#' followed
        ; by the digit(s), space-padded when N is single-digit so
        ; the field is always fully overwritten - nothing else
        ; ever writes columns 0..2 (the padded filename starts at
        ; column 3), so an unpadded tag would leave stale
        ; characters behind.
        ;------------------------------------------------------
        li    tmp1,rambuf
        li    tmp3,>0300
        movb  tmp3,*tmp1               ; rambuf[0] = length (3)
        inc   tmp1
        li    tmp3,>2300              ; '#'
        movb  tmp3,*tmp1               ; rambuf[1] = '#'
        inc   tmp1
        ci    tmp0,>000a
        jhe   edb.file.slottag.two
        sla   tmp0,8                  ; N into the high byte
        li    tmp2,>3000              ; '0'
        a     tmp0,tmp2               ; tmp2 <- '0' + N
        movb  tmp2,*tmp1               ; rambuf[2] = digit
        inc   tmp1
        li    tmp3,>2000              ; ' ' - pad the field
        movb  tmp3,*tmp1               ; rambuf[3] = ' '
        jmp   edb.file.slottag.show

edb.file.slottag.two:
        li    tmp2,>3100              ; '1' (N is 10)
        movb  tmp2,*tmp1               ; rambuf[2] = '1'
        inc   tmp1
        ai    tmp0,-10                ; Unit digit 0
        sla   tmp0,8
        li    tmp2,>3000              ; '0'
        a     tmp0,tmp2               ; tmp2 <- '0' + unit
        movb  tmp2,*tmp1               ; rambuf[3] = unit

edb.file.slottag.show:
        ;------------------------------------------------------
        ; Display the field at column 0 (@wyx = 0,0).
        ;------------------------------------------------------
        clr   tmp4                    ; x = 0 - the field is fixed
        mov   tmp4,@wyx                ; y = 0 in the high byte
        li    tmp1,rambuf
        bl    @xutst0                 ; \ i  tmp1 = string, @wyx = position
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.file.slottag.exit:
        .popregs 0
