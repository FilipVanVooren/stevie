* FILE......: dialog.unsaved.asm
* Purpose...: Dialog "Unsaved changes"

***************************************************************
* dialog.unsaved
* Dialog "Unsaved changes"
***************************************************************
* bl @dialog.unsaved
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
dialog.unsaved:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Set SAMS pages that have dialog data
        ;-------------------------------------------------------        
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)               
        ;-------------------------------------------------------
        ; Setup dialog
        ;-------------------------------------------------------
        li    tmp0,id.dialog.unsaved
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.unsaved
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        li    tmp0,txt.info.unsaved
        mov   tmp0,@cmdb.paninfo    ; Info message instead of input prompt
        clr   @cmdb.panmarkers      ; No key markers

        li    tmp0,txt.hint.unsaved
        mov   tmp0,@cmdb.panhint    ; Hint in bottom line
        li    tmp0,txt.hint2.unsav
        mov   tmp0,@cmdb.panhint2   ; Key-explainer line (user directive)

        li    tmp0,txt.keys.unsaved
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.unsaved
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers        

        bl    @hchar
              byte pane.botrow-4,2,32,70  
              data EOL              ; Remove markers

        bl    @pane.cursor.hide     ; Hide cursor
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)             
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
dialog.unsaved.exit:
        .popregs 0                  ; Pop registers and return to caller
