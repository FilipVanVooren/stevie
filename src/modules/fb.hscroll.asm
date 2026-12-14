* FILE......: fb.hscroll.asm
* Purpose...: Horizontal scroll frame buffer window

***************************************************************
* fb.hscroll.asm
* Horizontal scroll frame buffer window
***************************************************************
*  bl   @fb.hscroll.asm
*--------------------------------------------------------------
* INPUT
* @parm1 = View Window Column Offset
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
fb.hscroll:
        .pushregs 2                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Set View Window Column Offset
        ;-------------------------------------------------------
        mov   @parm1,@fb.vwco       ; Set View Window Column Offset
        ;-------------------------------------------------------
        ; Crunch current row if dirty
        ;-------------------------------------------------------
        ; The refresh below unpacks every row anew from the editor
        ; buffer, so an uncommitted edit in the frame buffer would
        ; otherwise be lost. The other move routines crunch the
        ; current row before they refresh (see fb.cursor.down).
        ;-------------------------------------------------------
        c     @fb.row.dirty,@w$ffff
        jne   fb.hscroll.refresh
        bl    @edb.line.pack.fb     ; Copy line to editor buffer
        clr   @fb.row.dirty         ; Current row no longer dirty
        ;-------------------------------------------------------
        ; Refresh frame buffer with the new window offset
        ;-------------------------------------------------------
fb.hscroll.refresh:
        seto  @fb.status.dirty      ; Trigger refresh of status lines
        seto  @fb.dirty             ; Trigger refresh

        mov   @fb.topline,@parm1
        bl    @fb.refresh           ; \ Refresh frame buffer
                                    ; | i  @parm1 = Line to start with
                                    ; /             (becomes @fb.topline)
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.hscroll.exit:
        .popregs 2                  ; Pop registers and return to caller                
