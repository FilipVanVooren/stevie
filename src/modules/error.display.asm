***************************************************************
* error.display / info.display
* Display a message on the message pane (error or info)
***************************************************************
* bl  @error.display     ; error pane: white on dark red, as always
* bl  @info.display      ; info pane: dialog title-bar colour
*                        ; (@tv.cmdb.hcolor - owner directive
*                        ;  2026-12-31: parity with dialogs)
*                        ; + dialog-style title-bar header (see
*                        ;   txt.pane.header.* in pane.errline.asm)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to message ([len][chars], len = char count -
*          the copy below adds the length byte back, WIP §22.3/§26
*          history; storing chars+1 over-copies one byte past the
*          text - the trailing-garbage glyph bug this branch fixes)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Remarks
* Both entries arm @tv.pane.type explicitly on every call, so a
* stale info type can never leak into a later error render (the
* scheme-cycle recolour in pane.colorscheme.load reads the same
* word while the pane is visible; errpane.init - resident, boot +
* every hide - restores the error default for the direct
* pane.errline.show callers, which never arm it).
*
* The two bodies are deliberately duplicated and FLAT: xpym2m's
* aligned-copy path returns through scratchpad machine code that
* does not preserve the live r11 (measured), so nothing may sit
* between a bl @xpym2m and the caller's .popregs relying on r11 -
* the house pattern is one frame per public entry (the baseline
* shape). Do not refactor the bodies into a shared subroutine
* reached by bl: that broke the keyboard hook exactly this way
* once already (render worked, later keystrokes were swallowed).
*
* The pair moved from ceiling-bound bank 4 to bank 6 under the
* rebalancing playbook (docs/devs/function-bank-overview.md);
* bank 6 homes vdp.colors.line, so pane.errline's colour pass
* stays local inside the TMGR key-hook window.
********|*****|*********************|**************************
error.display:
        .pushregs 2                 ; Push return address and registers on stack
        clr   @tv.pane.type         ; Error pane: the classic red default
        ;------------------------------------------------------
        ; Display message
        ;------------------------------------------------------
        mov   @parm1,tmp0           ; \ Get length of string
        movb  *tmp0,tmp2            ; |
        srl   tmp2,8                ; / Right align
        inc   tmp2                  ; xpym2m copies exactly N bytes and the
                                    ; copy includes the length prefix: N = chars+1,
                                    ; else the LAST char of every message dropped (§26)

        mov   @parm1,tmp0           ; Get error message
        li    tmp1,tv.error.msg     ; Set error message

        bl    @xpym2m               ; Copy length-prefix string to buffer
                                    ; \ i  tmp0 = Source CPU memory address
                                    ; | i  tmp1 = Target CPU memory address
                                    ; / i  tmp2 = Number of bytes to copy

        bl    @pane.errline.show    ; Display message (local: same bank)
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
error.display.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* info.display
* Info-pane entry: theme colour + info header
***************************************************************
* bl  @info.display      (see error.display for the INPUT block)
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
info.display:
        .pushregs 2                 ; Push return address and registers on stack
        li    tmp0,pane.type.info
        mov   tmp0,@tv.pane.type    ; Info pane: follows the active color scheme
        ;------------------------------------------------------
        ; Display message (flat duplicate of the error.display body -
        ; see the Remarks above before "merging" these)
        ;------------------------------------------------------
        mov   @parm1,tmp0           ; \ Get length of string
        movb  *tmp0,tmp2            ; |
        srl   tmp2,8                ; / Right align
        inc   tmp2

        mov   @parm1,tmp0           ; Get error message
        li    tmp1,tv.error.msg     ; Set error message

        bl    @xpym2m               ; Copy length-prefix string to buffer

        bl    @pane.errline.show    ; Display message (local: same bank)
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
info.display.exit:
        .popregs 2                  ; Pop registers and return to caller