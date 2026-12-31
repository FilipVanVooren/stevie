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
* The confirmation no longer re-enters this gate through proceed:
* the WIP §17.5 quit-confirm dialog owns the departure and routes
* its keys through edk.act.quit.key - ENTER saves all dirty
* buffers (edk.act.quit.enter) and quits when none remain, FCTN/6
* discards and quits directly, F9 goes back. SPACE stays bound
* only so the action can swallow it: discarding is the deliberate
* FCTN/6 chord (txt.keys.quit in data.dialogs.asm), never F6/SPACE.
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
        ; (The proceed re-execution short-circuit is gone: the
        ; quit confirm is its own dialog now (WIP §17.5) and
        ; never rides dialog.unsaved/proceed - its F6 discard
        ; (the deliberate FCTN/6 chord; SPACE is bound only to
        ; be swallowed) goes straight to winrestore + tv.quit.
        ; A stale cmdb.action.ptr re-run hazard is noted, not
        ; fixed.)
        ;-------------------------------------------------------
        ; Scan all open buffers (one temporary map); any dirty ->
        ; raise the quit-confirm dialog
        ;-------------------------------------------------------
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
        ; Raise the quit-confirm dialog (WIP §17.5): set the
        ; quit-mode flag and let dialog.bufs (bank 3, slot 51)
        ; draw it - the same ten slot rows (dirty ones marked),
        ; but with the "Unsaved changes" header and the quit
        ; keys. ENTER saves all and quits when none remain,
        ; F6 discards and quits (SPACE is swallowed), F9 back.
        ; The old info-line
        ; overwrite of dialog.unsaved is gone: no 76-char
        ; truncation. The dialog-page strings stay in bank 3 -
        ; bank 8 cannot address them (WIP §17.5).
        ;-------------------------------------------------------
edk.act.quit.raise:
        seto  @dialog.quitmode       ; Quit mode: dialog.bufs draws the
        bl    @dialog.bufs           ; quit-confirm dialog, not the list
        clr   @dialog.quitmode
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
