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
        ; Dynamic pending-changes prompt (user directive): reuse
        ; the M2.5 composer - edb.file.dirty.list walks the FCB
        ; table and leaves "[len][chars]" at rambuf+32 plus the
        ; dirty count in @outparm1. It maps >b000 to the table
        ; page internally (_edb.table.enter; its exit restores
        ; the shadow), so it MUST run before the dialog pages
        ; claim >b000/>c000 below. rambuf is resident RAM and
        ; survives the page switches untouched; the count stays
        ; readable in @outparm1 until the overwrite at the tail.
        ; Count 0 keeps the static warning (defensive: every
        ; raiser checks dirtiness first).
        ;-------------------------------------------------------
        bl    @edb.file.dirty.list  ; cross-bank: bank 8 slot 24 via the bank3 stub
        ;-------------------------------------------------------
        ; Copy the composed list OUT of the shared compose area into
        ; dialog-owned stable storage (WIP §38): pane.cmdb.draw stages
        ; the padded info row through rambuf BASE while reading the
        ; paninfo string, so a paninfo pointing into rambuf+32 is eaten
        ; by its own renderer. Fixed-width 80-byte move - no length
        ; parse, no edge cases; the composer keeps its +32 contract for
        ; every other tenant untouched.
        ;-------------------------------------------------------
        li    tmp0,rambuf+32           ; source: composed [len][chars]
        li    tmp1,tv.unsaved.msg      ; destination: stable copy
        li    tmp2,80                  ; worst-tier width, fixed
        bl    @xpym2m                  ; clobbers tmp0-tmp2 (reload later)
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
        ;-------------------------------------------------------
        ; Overwrite the static warning with the composed pending
        ; list when the table reports dirty slots. @outparm1
        ; still carries the composer's count - nothing between
        ; the call at the top and here touches it.
        ;-------------------------------------------------------
        mov   @outparm1,tmp0
        jeq   dialog.unsav.nolist
        li    tmp0,tv.unsaved.msg      ; stable copy survives the render pass
        mov   tmp0,@cmdb.paninfo       ; Info line shows the list
dialog.unsav.nolist:
        ;------------------------------------------------------
        ; Restore current SAMS pages
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.off ; Turn off SAMS pages #2 (>b000) and #3 (>c000)             
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
dialog.unsaved.exit:
        .popregs 0                  ; Pop registers and return to caller
