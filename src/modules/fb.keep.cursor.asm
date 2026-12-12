* FILE......: fb.keep.cursor.asm
* Purpose...: Keep the editor view and cursor in place across file operations

***************************************************************
* fb.keep.cursor
* Refresh frame buffer with specified top-row and put the VDP
* cursor back to fb.row/fb.column.
***************************************************************
* bl @fb.keep.cursor
*--------------------------------------------------------------
* INPUT
* @parm1  = Line in editor buffer to rebuild the frame buffer
*           at (normally @fb.topline, which the operation left
*           alone)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
* File operations that leave the editor buffer alone (save,
* print, block to clipboard) unpack every record into row 0 of
* the frame buffer on their way through, so the mirror no longer
* matches the screen. Their exits used to jump to goto.toprow
* with a row offset of 0: the top line survived, but the cursor
* was reset to the top of the screen, column 0. This rebuilds
* the mirror from the editor buffer and restores the cursor to
* the position it had before the operation - fb.row and
* fb.column are not touched by the file path itself.
***************************************************************
fb.keep.cursor:
        .pushregs 0                 ; Push return address on stack
        ;------------------------------------------------------
        ; Refresh frame buffer with the original top row
        ;------------------------------------------------------
        seto  @fb.status.dirty      ; Trigger refresh of status lines

        bl    @fb.refresh           ; \ Refresh frame buffer
                                    ; | i  @parm1 = Line to start with
                                    ; /             (becomes @fb.topline)
        ;------------------------------------------------------
        ; Restore the derived cursor state
        ;------------------------------------------------------
        bl    @fb.calc.pointer      ; Calculate position in frame buffer
                                    ; \ i   @fb.row   = Row in frame buffer
                                    ; | i   @fb.column = Column in frame buffer
                                    ; / o   @fb.current = Updated pointer

        bl    @edb.line.getlength2  ; \ Get length current line
                                    ; | i  @fb.row = Row in frame buffer
                                    ; / o  @fb.row.length = Length of row
        ;------------------------------------------------------
        ; Position the VDP cursor at the cursor's row and column
        ;------------------------------------------------------
        mov   @fb.row,tmp0          ; \
        sla   tmp0,8                ; | Row in the high byte,
        a     @fb.column,tmp0       ; | column in the low byte
        mov   tmp0,@wyx             ; / Position VDP cursor
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.keep.cursor.exit:
        .popregs 0                  ; Pop registers and return to caller