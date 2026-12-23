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
*
* Hardware bugfix (quit lockup with loaded/changed buffers): two
* guards keep the departure deterministic.
*
* 1. The resident flag is re-checked after the table scan. Both
*    sources must agree on "clean" or the confirmation is raised,
*    so a walker that reports zero dirty slots on a stale temporary
*    map can no longer walk straight into tv.quit and destroy an
*    edited buffer unasked.
*
* 2. Every exit path passes through edk.act.quit.final, which
*    re-syncs the window registers and the tv.sams shadows from the
*    resident structures (edb.file.winrestore) before tv.quit runs.
*    A scan or dialog flow that leaves the >b000 window mapped to
*    the table page (or any other transient state) can no longer
*    hand a half-mapped window to the host environment - the
*    machine died mid-startup after such a handoff, showing only
*    the first line of the title screen before locking up.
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
        b     @edk.act.quit.final
        ;-------------------------------------------------------
        ; Scan all open buffers (one temporary map) and compose the
        ; confirmation message; any dirty -> raise the dialog
        ;-------------------------------------------------------
edk.act.quit.scan:
        bl    @edb.file.dirty.list
        mov   @outparm1,tmp0
        ci    tmp0,0
        jne   edk.act.quit.raise
        ;-------------------------------------------------------
        ; The table says nothing is dirty - verify against the
        ; resident flag before believing it. Only when both sources
        ; agree on "clean" may Stevie leave; an edited buffer is
        ; never destroyed unasked.
        ;-------------------------------------------------------
        mov   @edb.dirty,tmp0
        ci    tmp0,0
        jne   edk.act.quit.raise
        b     @edk.act.quit.final
        ;-------------------------------------------------------
        ; Show dialog "Unsaved changes" (static setup), then
        ; overwrite the info line with the composed list and
        ; disarm the drawer so later refreshes leave it alone.
        ;-------------------------------------------------------
edk.act.quit.raise:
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
        ; Leave: re-sync the window registers and the shadows from
        ; the resident structures before handing the machine over.
        ; Whatever transient page state a previous flow left
        ; programmed, the host environment always sees the active
        ; file's mapping - never a half-mapped window.
        ;-------------------------------------------------------
edk.act.quit.final:
        bl    @edb.file.winrestore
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
