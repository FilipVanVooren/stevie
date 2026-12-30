***************************************************************
* FILE......: edk.act.quit.enter.asm
* Purpose...: ENTER on the quit-confirm dialog - save-all + rescan + retry re-raise
***************************************************************
* The ENTER body of the M2.5 quit-confirm dialog, split out of
* edk.act.quit.key (bank 8) under its headroom ceiling: bank 8 sits
* at ~20B spare, too tight for the context-restore + fresh-re-raise
* flow this round adds, and bank 9 already hosts the moved key/action
* machinery (edk.act.cmdb.load.buf, ruling seq 33c). The router keeps
* the four-way key dispatch and reaches here through one stub.
*
* Flow (user spec, quit-dialog UX round):
*   remember the pre-save active slot -> edb.file.saveall (the skip
*   policy is untouched: nameless New files and special files are
*   NOT savable silently and ENTER never discards them) -> re-scan
*   with edb.file.dirty.list:
*     - nothing dirty remains  -> winrestore + tv.quit (the old
*       quit.final body);
*     - something remains      -> the save walk activated every
*       savable inactive slot in turn and would otherwise leave the
*       view parked on the LAST SAVED slot (disorienting: the user
*       never asked to move there), so reactivate the PRE-SAVE slot
*       first, then re-raise the dialog FRESH through dialog.bufs
*       with @dialog.quitmode = dialog.quitretry. The fresh draw
*       rebuilds every row from the refreshed FCB snapshots, so the
*       saved slots lose their stale '*' marks without any mark
*       patching (the deferred-redraw reason the old raise arm was
*       inert is gone), and the info line lists only what REMAINS.
*       dialog.bufs swaps the explainer row to the manual-handling
*       wording for the retry marker.
***************************************************************

***************************************************************
* edk.act.quit.enter
* ENTER body of the quit-confirm dialog
***************************************************************
*  b   @edk.act.quit.enter       (called by edk.act.quit.key,
*                               bank 8, via stub - bank 9, slot 10)
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none - the machine ends in the editor (dialog re-raised over the
* restored pre-save view) or leaves for the monitor (tv.quit)
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1 (.pushregs 2). The pre-save slot number rides the
* stack across the save chain - every call below clobbers tmp0-tmp3.
*--------------------------------------------------------------
* Remarks
* Cross-bank callees: edb.file.saveall / edb.file.dirty.list /
* edb.file.winrestore / edb.file.activate are bank-8 stubs;
* dialog.bufs goes through the PLAIN call+return trampoline
* (_trampoline.bank3.ret) - NOT the bank1 quit-gate show-stub, whose
* tail (edk.act.cmdb.show -> hook.debounce) exits the keyhook
* without returning: dialog.bufs draws everything itself (cursor
* hide included) and consumes @dialog.quitmode on the way, so a
* plain return keeps this routine's stack balanced and lets the key
* action finish through its own popregs exit. tv.quit is resident
* (ram.resident). The dialog stays up across the whole flow -
* dialog.bufs.show clears the screen and repaints, which is also
* what retires the stale rows.
********|*****|*********************|**************************
edk.act.quit.enter:
        .pushregs 2
        mov   @edb.slot.num,tmp0        ; pre-save active slot (#)
        dect  stack
        mov   tmp0,*stack               ; [slot#] across the save chain
        bl    @edb.file.saveall         ; bank-8 stub: bulk save core
        bl    @edb.file.dirty.list      ; bank-8 stub: rescan (syncactive inside)
        mov   @outparm1,tmp0            ; remaining dirty count
        ci    tmp0,0
        jeq   edk.act.quit.enter.done   ; nothing left to save -> quit
        ;---- restore the pre-save view: the walk activated every
        ; savable inactive slot in turn and can leave the LAST SAVED
        ; one active; and even when the pre-save slot never moved, the
        ; save ran under the covered screen and left the frame buffer
        ; stale (fm.savefile unpacks into row 0 - F9 then revealed
        ; leftover rows). Unconditional pure activate of the pre-save
        ; slot covers both: same-slot self-activate is the proven-safe
        ; shape (the "saving then activating the same buffer" case)
        ; and rebuilds the view from the slot's own runs. ----
        mov   *stack+,tmp0              ; slot# back
        ai    tmp0,-1                   ; slot INDEX for activate
        mov   tmp0,@parm1
        bl    @edb.file.activate        ; bank-9 lean stub: full switch + redraw
        ;---- re-raise fresh under the retry wording ----
edk.act.quit.enter.raise:
        li    tmp0,dialog.quitretry     ; retry marker: dialog.bufs picks
        mov   tmp0,@dialog.quitmode     ; the manual-handling explainer
        bl    @dialog.bufs              ; bank-9 stub (.ret form): header,
                                        ; fresh rows/marks/info under the
                                        ; retry wording - returns normally
        clr   @dialog.quitmode          ; belt-and-braces: dialog.bufs
                                        ; consumes the marker itself
        b     @edk.act.quit.enter.exit
        ;---- nothing dirty remains: hand the machine over ----
edk.act.quit.enter.done:
        ai    stack,2                   ; pop the unused [slot#] - balance
        bl    @edb.file.winrestore      ; bank-8 stub: windows to the active file
        b     @tv.quit                  ; resident - leave for the monitor
edk.act.quit.enter.exit:
        .popregs 2                      ; Pop registers and return to caller