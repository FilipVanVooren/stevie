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
* ENTER delegates to edk.act.quit.enter (bank 9, via stub - this
* module sits in ceiling-bound bank 8): save all dirty buffers,
* then re-scan - none dirty -> quit; any remain (a nameless New
* file, a special file) -> restore the pre-save view and re-raise
* fresh under the retry wording. F6: discard and quit - straight to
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
        ; The whole ENTER body lives in edk.act.quit.enter (bank 9,
        ; reached through the stub below): save-all, rescan, pre-save
        ; view restore and the fresh retry re-raise or the quit tail.
        ; Bank 8 sits at its headroom ceiling (~20B spare), too tight
        ; to grow - the same rebalancing move as edk.act.cmdb.load.buf
        ; (ruling seq 33c).
        bl    @edk.act.quit.enter
edk.act.quit.key.exit:
        .popregs 2
