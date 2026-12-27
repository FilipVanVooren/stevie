***************************************************************
* FILE......: edk.act.save.all.asm
* Purpose...: FCTN+M key action: bulk save + result message
***************************************************************
* The FCTN+M key action wrapping edb.file.saveall: runs the bulk
* save and composes the result message (saved count, skipped New
* files) through the _sa.* scratch helpers. Bound through the
* keymap (data.keymap.actions.asm).
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* edk.act.save.all
* Save every dirty buffer - the FCTN+M chord (WIP §17). The
* editor scope and the Save dialog share the chord; the quit
* dialog's ENTER reaches the same core (edb.file.saveall).
***************************************************************
*  b   @edk.act.save.all        (keyboard action, via vector;
*                               bank 8, slot 28 - the rebalancing
*                               playbook: bank 1 sits at the
*                               ceiling, the action lives with
*                               the file machinery)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none - the message "<saved> saved[, <skipped> skipped]"
* reports the outcome on the error line
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1 (.pushregs 2); the counts ride the outparm words
* across the copies (xpym2m clobbers tmp0-tmp2 and advances
* tmp0/tmp1 by the byte count)
********|*****|*********************|**************************
edk.act.save.all:
        .pushregs 2
        bl    @edb.file.saveall         ; same module
        ;---- message at rambuf+24 (length byte +24, chars
        ; +25.. - rambuf[0..23] stays the mknum scratch) ----
        li    tmp1,rambuf+25            ; wp
        mov   @outparm1,tmp0
        bl    @_sa.num                  ; the digit(s)
        li    tmp0,txt.saveall.saved+1  ; ' saved' (skip the
        li    tmp2,6                    ; length byte)
        bl    @xpym2m                   ; tmp1 advances by 6
        mov   @outparm2,tmp0
        ci    tmp0,0
        jeq   _sa.msg.done
        li    tmp0,txt.saveall.comma+1  ; ', '
        li    tmp2,2
        bl    @xpym2m
        mov   @outparm2,tmp0
        bl    @_sa.num
        li    tmp0,txt.saveall.skipped+1 ; ' skipped'
        li    tmp2,8
        bl    @xpym2m
_sa.msg.done:
        ;---- length byte = chars + 1: error.display copies len
        ; bytes total (the length byte + len-1 chars, WIP §11.17
        ; trap 1) ----
        mov   tmp1,tmp0
        li    tmp2,rambuf+25
        s     tmp2,tmp0                 ; chars (diff -> op2)
        inc   tmp0
        sla   tmp0,8
        li    tmp1,rambuf+24
        movb  tmp0,*tmp1
        ;---- the odd-source copies above set CONFIG bit 0 and
        ; never clear it (spectra2's cpyodd word-copy flag, WIP
        ; §11.19 bug 2) - clear it before anything reads it
        ; (the pane.topline idiom) ----
        andi  config,>7fff
        li    tmp0,rambuf+24
        mov   tmp0,@parm1
        bl    @error.display            ; bank-8 stub (trmp form)
        .popregs 2

***************************************************************
* _sa.num
* Append the decimal digits of N (0..10) at *tmp1, advance tmp1
***************************************************************
*  bl  @_sa.num                 (private - module callers only)
*--------------------------------------------------------------
* INPUT
* tmp0 = N (0..10), tmp1 = write pointer
*--------------------------------------------------------------
* Notes
* Characters are MSB-aligned and movb stores the high byte, so
* the digit is built as '0' + (N << 8); A leaves its sum in the
* second operand (the guard/bufrow idiom). N <= 10, so one or
* two digits.
********|*****|*********************|**************************
_sa.num:
        ci    tmp0,>000a
        jlt   _sa.num.one               ; (xas99 has no JGE)
        li    tmp2,>3100                ; '1'
        movb  tmp2,*tmp1
        inc   tmp1
        li    tmp2,>3000                ; '0'
        movb  tmp2,*tmp1
        inc   tmp1
        b     *r11
_sa.num.one:
        sla   tmp0,8                    ; N into the high byte
        li    tmp2,>3000                ; '0'
        a     tmp0,tmp2                 ; tmp2 <- '0' + N
        movb  tmp2,*tmp1
        inc   tmp1
        b     *r11

***************************************************************
* Save All message fragments - the module's own data in bank 8
* (the resident string segment has no headroom, WIP §11.20)
***************************************************************
txt.saveall.saved   stri ' saved'
txt.saveall.comma   stri ', '
txt.saveall.skipped stri ' skipped'

