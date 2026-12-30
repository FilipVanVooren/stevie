***************************************************************
* FILE......: edk.act.quit.key.asm
* Purpose...: Quit-confirm key routing (raise/discard/back/enter)
***************************************************************
* Quit-confirm key routing: raise (gate entry), discard, back and
* enter handling plus the exit path, for the M2.4b/M2.5 quit-confirm
* mode. Small router - the confirm dialog itself and its rows live
* with the dialog code.
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* edk.act.quit.key
* Quit dialog keys (WIP §17.5)
***************************************************************
*  b   @edk.act.quit.key        (keyboard action, via vector;
*                               bank 8, slot 29)
*--------------------------------------------------------------
* INPUT
* @keycode1 = the scanned key (plain byte)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1 (.pushregs 2)
*--------------------------------------------------------------
* Remarks
* ENTER: save all dirty buffers, then re-scan - none dirty ->
* quit (winrestore + tv.quit, the quit.final body); any remain
* (a nameless New file, a special file) -> re-raise with the
* updated list. F6: discard and quit - straight to
* winrestore + tv.quit, no proceed re-execution (SAMS is
* volatile; §11.20's resident-dirty-clear trap does not apply).
* SPACE stays bound in the keymap ONLY to be swallowed here:
* discarding is destructive, so it takes the deliberate FCTN/6
* chord (the ID >= 100 range fallback would otherwise close
* the dialog on a stray SPACE). F9: back to the editor
* (cmdb.dialog.close restores the view over the rows, the
* buffer dialog's F9 proves the mechanism).
* Everything else is swallowed.
********|*****|*********************|**************************
edk.act.quit.key:
        .pushregs 2
        mov   @keycode1,tmp0
        ci    tmp0,key.enter
        jeq   edk.act.quit.key.enter
        ci    tmp0,key.fctn.6
        jeq   edk.act.quit.key.discard
        ci    tmp0,key.fctn.9
        jeq   edk.act.quit.key.back
        b     @edk.act.quit.key.exit
edk.act.quit.key.discard:
        bl    @edb.file.winrestore      ; same module
        b     @tv.quit                  ; resident - leave for the monitor
edk.act.quit.key.back:
        bl    @cmdb.dialog.close        ; bank 6 stub
        b     @edk.act.quit.key.exit
edk.act.quit.key.enter:
        bl    @edb.file.saveall         ; same module
        bl    @edb.file.dirty.list      ; same module - outparm1 = dirty count
        mov   @outparm1,tmp0
        ci    tmp0,0
        jne   edk.act.quit.key.raise
        bl    @edb.file.winrestore
        b     @tv.quit
edk.act.quit.key.raise:
        ; Some buffers could not be saved - a nameless New
        ; file or a special file, which saveall skips. The
        ; list would need a redraw to clear the saved
        ; buffers' marks; that is deferred (it needs a
        ; bank-8 -> bank-3 stub for dialog.bufs, and the
        ; bank-8 stub area is range-tight - WIP §17.5). The
        ; dialog stays as it is - F6 discards and quits,
        ; F9 goes back - and the saved buffers are saved
        ; either way; only their marks are stale.
edk.act.quit.key.exit:
        .popregs 2
