* FILE......: edk.fb.misc.asm
* Purpose...: Actions for miscelanneous keys in frame buffer pane.

*---------------------------------------------------------------
* Quit stevie
*---------------------------------------------------------------
* b   @edk.act.quit
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none - either leaves via tv.quit or raises the confirmation
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
* M2.5 (WIP §3.6): the gate asks the FCB table about EVERY open
* buffer, not just the resident flag - an inactive slot's dirty bit
* lives in its FCB snapshot, and the old check would walk straight
* into tv.quit and destroy those edits unasked.
*
* Re-entered from inside the confirmation with the resident flag
* cleared, the user confirmed via proceed (F6/SPACE): it clears
* edb.dirty and re-executes the pending action, which is this
* routine - leave without asking again. The scan would otherwise
* find the same snapshot bits and loop forever (trap 4, §11.17).
********|*****|*********************|**************************
edk.act.quit:
        ;-------------------------------------------------------
        ; Inside the confirmation with the resident flag cleared?
        ; (proceed ran and re-executed the pending action - the
        ; user confirmed "discard & quit")
        ;-------------------------------------------------------
        mov   @cmdb.dialog,tmp0
        ci    tmp0,id.dialog.unsaved
        jne   edk.act.quit.scan
        mov   @edb.dirty,tmp0
        ci    tmp0,0
        jne   edk.act.quit.scan
        b     @tv.quit
        ;-------------------------------------------------------
        ; Scan all open buffers (one temporary map) and compose the
        ; confirmation message; any dirty -> raise the dialog
        ;-------------------------------------------------------
edk.act.quit.scan:
        bl    @edb.file.dirty.list
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   edk.act.quit.clean
        ;-------------------------------------------------------
        ; Show dialog "Unsaved changes" (static setup), then
        ; overwrite the info line with the composed list and
        ; disarm the drawer so later refreshes leave it alone.
        ;-------------------------------------------------------
        bl    @dialog.unsaved
        bl    @hchar
              byte pane.botrow-cmdb.rows+2,2,32,76
              data EOL
        bl    @at
              byte pane.botrow-cmdb.rows+2,2
        li    tmp1,rambuf+32
        bl    @xutst0
        clr   @cmdb.paninfo
        b     @edkey.keyscan.hook.debounce
        ;-------------------------------------------------------
        ; Quit Stevie (nothing dirty)
        ;-------------------------------------------------------
edk.act.quit.clean:
        b     @tv.quit


*---------------------------------------------------------------
* Copy code block or open "Insert from clipboard" dialog
*---------------------------------------------------------------
edk.act.copyblock_or_clipboard:
        c     @edb.block.m1,@w$ffff ; Marker M1 unset?
        jeq   !
        b     @edk.act.block.copy
                                    ; Copy code block
!       b     @dialog.clipboard     ; Open "Insert from clipboard" dialog


*---------------------------------------------------------------
* Delete code block or open "Delete file" dialog
*---------------------------------------------------------------
edk.act.delblock_or_filedel:
        c     @edb.block.m1,@w$ffff ; Marker M1 unset?
        jeq   !
        b     @edk.act.block.delete ; Delete code block
!       b     @dialog.delete        ; Open "Delete file" dialog
