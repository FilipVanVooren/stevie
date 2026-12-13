* FILE......: dialog.replace.asm
* Purpose...: Dialog "Replace"

***************************************************************
* dialog.replace
* Dialog "Replace" - step 1 asks for the text to replace
***************************************************************
* bl @dialog.replace
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
* Replacing reuses the find functionality: the same search string,
* the same match index and the same walk over the matches. Block
* markers M1/M2 limit the range, exactly like a search does. The
* prompt shows the current case state; ^C toggles it (see
* edk.act.cmdb.case.toggle).
********|*****|*********************|**************************
dialog.replace:
        .pushregs 2                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Replace must include the current edit. Commit it before
        ; dialog data replaces the index/text memory windows.
        ;-------------------------------------------------------
        c     @fb.row.dirty,@w$ffff
        jne   dialog.replace.map_dialogs
        bl    @edb.line.pack
        clr   @fb.row.dirty
        bl    @fb.calc.pointer      ; Preserve the cursor if Replace is cancelled
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------
dialog.replace.map_dialogs:
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)
        ;-------------------------------------------------------
        ; Setup dialog
        ;-------------------------------------------------------
        li    tmp0,id.dialog.replace
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.replace
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        clr   @cmdb.paninfo         ; No info message
        clr   @cmdb.panmarkers      ; No letter markers

        li    tmp0,txt.ws1
        mov   tmp0,@cmdb.panhint    ; Blank the hint above the input line

        mov   @edb.srch.case,tmp0   ; Case-insensitive search?
        jeq   dialog.replace.hint
        li    tmp0,txt.hint.replace.ci
        jmp   dialog.replace.hint2
dialog.replace.hint:
        li    tmp0,txt.hint.replace
dialog.replace.hint2:
        mov   tmp0,@cmdb.panhint2   ; Show 'Enter text to replace.' + case state

        li    tmp0,txt.keys.replace
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.replace
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers

        bl    @cpym2m
              data edb.srch.str,cmdb.cmdall,80
                                    ; Set input value to search string

        bl    @pane.cursor.blink    ; Show cursor
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
dialog.replace.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* dialog.replace.with
* Dialog "Replace" - step 2 asks for the replacement text
***************************************************************
* b   @dialog.replace.with
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
********|*****|*********************|**************************
dialog.replace.with:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)
        ;-------------------------------------------------------
        ; Setup dialog
        ;-------------------------------------------------------
        li    tmp0,id.dialog.replace.with
        mov   tmp0,@cmdb.dialog     ; Set dialog ID (step 2)

        li    tmp0,txt.head.replace
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        clr   @cmdb.paninfo         ; No info message
        clr   @cmdb.panmarkers      ; No letter markers

        li    tmp0,txt.ws1
        mov   tmp0,@cmdb.panhint    ; Blank the hint above the input line

        mov   @edb.srch.case,tmp0   ; Case-insensitive search?
        jeq   dialog.replace.with.hint
        li    tmp0,txt.hint.replace.with.ci
        jmp   dialog.replace.with.hint2
dialog.replace.with.hint:
        li    tmp0,txt.hint.replace.with
dialog.replace.with.hint2:
        mov   tmp0,@cmdb.panhint2   ; Show 'Enter replacement text...' + case state

        li    tmp0,txt.keys.replace
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.replace
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers

        bl    @cpym2m
              data edb.rpl.str,cmdb.cmdall,80
                                    ; Set input value to replacement string

        bl    @cmdb.cmd.cursor_eol  ; Put cursor past the input
        seto  @cmdb.dirty           ; Redraw command buffer pane
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
dialog.replace.with.exit:
        .popregs 0                  ; Pop registers and return to caller