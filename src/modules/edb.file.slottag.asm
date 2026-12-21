* FILE......: edb.file.slottag.asm
* Purpose...: Top status line slot tag "(#N)" (M2.1, Q10)

***************************************************************
* edb.file.slottag
* Draw the active slot tag after the top status line filename
***************************************************************
*  bl  @edb.file.slottag        (via rom.farjump: bank 6, slot 31)
*--------------------------------------------------------------
* INPUT
* none - reads resident state only
*--------------------------------------------------------------
* OUTPUT
* Draws " (#N)" on the top status line directly after the
* filename (at column = filename length), N = the active slot
* number (edb.slot.num, 1-based, Q10): "DSK1.A (#2)".
*--------------------------------------------------------------
* Remarks
* Called from pane.topline (bank 4) right after the padded
* filename is displayed and before the M1/M2 markers. The tag
* belongs to the filename display: when the top line is in
* search-message mode (edb.srch.matches <> 0 - the same test
* pane.topline uses to pick the branch) the driver does
* nothing, so the call site needs no mode branch of its own
* (bank 4 has 20 B free - the driver-side check keeps the
* bank-4 delta at the single bl).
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
* Placement: the tag must fit the padded-filename region
* (columns 0..49; the M1 marker starts at 52, the overlay
* message region 50..71 is untouched). Names so long that
* " (#N)" would not fit (length > 50 - taglen) show no tag
* rather than collide with the markers. The one-shot overlay
* ("Load completed" at column 52) never overlaps the tag.
*
* Digit build follows fm.delfile.guard / edb.file.bufrow:
* characters are MSB-aligned, movb stores the high byte, and
* A leaves its sum in the second operand. Slot numbers run
* 1..edb.table.max (15), so one or two digits. The length
* byte is written through the cursor register (no absolute
* movb form exists in this codebase).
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
        jhe   edb.file.slottag.exit          ; > 15
        ;------------------------------------------------------
        ; Tag length: 6 for two digits (N is 10..15), else 5.
        ;------------------------------------------------------
        li    tmp3,5
        ci    tmp0,>000a
        jl    edb.file.slottag.fit
        li    tmp3,6
edb.file.slottag.fit:
        ;------------------------------------------------------
        ; x = filename length (column right after the name).
        ; The length byte loads MSB-aligned; shift it down.
        ;------------------------------------------------------
        mov   @edb.filename.ptr,tmp1
        movb  *tmp1,tmp1               ; len<<8 | first char
        srl   tmp1,8                   ; len
        ;------------------------------------------------------
        ; Fit check: x + taglen must stay within columns 0..49
        ; (skip when the sum exceeds 50; ci >0033 = 51, jhe is
        ; unsigned >=).
        ;------------------------------------------------------
        mov   tmp1,tmp2
        a     tmp3,tmp2                ; tmp2 <- x + taglen (sum in op2)
        ci    tmp2,>0033
        jhe   edb.file.slottag.exit    ; does not fit -> no tag
        ;------------------------------------------------------
        ; Build " (#" + digit(s) + ")" in rambuf. x moves to
        ; tmp4; tmp1 becomes the build cursor.
        ;------------------------------------------------------
        mov   tmp1,tmp4                ; save x
        li    tmp1,rambuf
        sla   tmp3,8                   ; taglen<<8 for the length byte
        movb  tmp3,*tmp1               ; rambuf[0] = length
        inc   tmp1
        li    tmp3,>2000               ; ' '
        movb  tmp3,*tmp1
        inc   tmp1
        li    tmp3,>2800               ; '('
        movb  tmp3,*tmp1
        inc   tmp1
        li    tmp3,>2300               ; '#'
        movb  tmp3,*tmp1
        inc   tmp1
        ;---- Digit(s) ----
        ci    tmp0,>000a
        jhe   edb.file.slottag.two
        sla   tmp0,8                  ; N into the high byte
        li    tmp2,>3000              ; '0'
        a     tmp0,tmp2               ; tmp2 <- '0' + N
        movb  tmp2,*tmp1
        inc   tmp1
        li    tmp3,>2900              ; ')'
        movb  tmp3,*tmp1
        jmp   edb.file.slottag.show
edb.file.slottag.two:
        li    tmp2,>3100              ; '1' (N is 10..15)
        movb  tmp2,*tmp1
        inc   tmp1
        ai    tmp0,-10                ; Unit digit 0..5
        sla   tmp0,8
        li    tmp2,>3000              ; '0'
        a     tmp0,tmp2               ; tmp2 <- '0' + unit
        movb  tmp2,*tmp1
        inc   tmp1
        li    tmp3,>2900              ; ')'
        movb  tmp3,*tmp1
edb.file.slottag.show:
        ;------------------------------------------------------
        ; Display at (0, x) - y = 0, x = filename length.
        ;------------------------------------------------------
        mov   tmp4,@wyx
        li    tmp1,rambuf
        bl    @xutst0                 ; \ i  tmp1 = string, @wyx = position
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edb.file.slottag.exit:
        .popregs 0